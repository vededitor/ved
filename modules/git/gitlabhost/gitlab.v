// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/git_hosting_providers/src/providers/gitlab.rs at 1ee5d079.
module gitlabhost

import encoding.utf8
import json2
import net.urllib
import strconv
import sync.arc

struct CommitDetails {
	author_email string @[required]
}

pub struct AvatarInfo {
pub:
	avatar_url string @[required]
}

pub struct AuthorResult {
pub:
	author ?AvatarInfo
}

pub struct AvatarResult {
pub:
	url ?Url
}

pub struct Gitlab implements IClone {
	name_value string
	base       Url
}

pub fn merge_request_number_regex() string {
	return r'(?:\(!(\d+)\)$|See merge request [^\s]+!(\d+))'
}

pub fn new(name string, base_url Url) Gitlab { return Gitlab{ name_value: name, base: base_url } }

pub fn public_instance() Gitlab {
	text := 'https://gitlab.com'
	return new('GitLab', parse_url(&text) or { panic(err) })
}

pub fn from_remote_url(remote_url &string) !Gitlab {
	remote := parse_remote(remote_url)!
	if remote.host == 'gitlab.com' { return error('the GitLab instance is not self-hosted') }
	if !remote.host.contains('gitlab') { return error('not a GitLab URL') }
	base := 'https://${remote.host}'
	return new('GitLab Self-Hosted', parse_url(&base)!)
}

pub fn (provider &Gitlab) fetch_gitlab_commit_author(owner &string, repo &string, commit &string, client &arc.Arc[HttpClient]) !AuthorResult {
	host := provider.base.host() or { return error('failed to get host from gitlab base url') }
	project := '${*owner}/${*repo}'
	encoded := percent_encode(&project)
	url := 'https://${host}/api/v4/projects/${encoded}/repository/commits/${*commit}'
	request := HttpRequest{
		url:              url.clone()
		headers:          {
			'Content-Type': 'application/json'
		}
		follow_redirects: true
	}
	response := client.get().send(&request) or { return error('error fetching GitLab commit details at "${url}": ${err.msg()}') }
	if response.status >= 400 && response.status < 500 {
		return error('status error ${response.status}, response: ${lossy_utf8(&response.body)}')
	}
	if !utf8.validate(response.body.data, response.body.len) {
		return error('invalid UTF-8 in GitLab commit details')
	}
	details := json2.decode[CommitDetails](response.body.bytestr(), strict: true) or { return error('failed to deserialize GitLab commit details: ${err.msg()}') }
	avatar_url := 'https://${host}/api/v4/avatar?email=${details.author_email}'
	avatar_request := HttpRequest{
		url:              avatar_url
		headers:          {
			'Content-Type': 'application/json'
		}
		follow_redirects: true
	}
	avatar_response := client.get().send(&avatar_request) or { return error('error fetching GitLab avatar info at "${url}": ${err.msg()}') }
	if avatar_response.status >= 400 && avatar_response.status < 500 {
		return error('status error ${avatar_response.status}, response: ${lossy_utf8(&avatar_response.body)}')
	}
	if !utf8.validate(avatar_response.body.data, avatar_response.body.len) {
		return error('invalid UTF-8 in GitLab avatar info')
	}
	body := avatar_response.body.bytestr()
	if body.trim_space() == 'null' { return AuthorResult{} }
	info := json2.decode[AvatarInfo](body, strict: true) or { return error('failed to deserialize GitLab avatar info: ${err.msg()}') }
	return AuthorResult{ author: info }
}

pub fn (provider &Gitlab) name() string { return provider.name_value.clone() }

pub fn (provider &Gitlab) base_url() Url { return provider.base.clone() }

pub fn (provider &Gitlab) supports_avatars() bool { return true }

pub fn (provider &Gitlab) format_line_number(line u32) string { return 'L${line}' }

pub fn (provider &Gitlab) format_line_numbers(start_line u32, end_line u32) string {
	return 'L${start_line}-${end_line}'
}

pub fn (provider &Gitlab) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	host := provider.base.host() or { return none }
	if remote.host != host { return none }
	segments := remote.path.split('/')
	if segments.len == 0 { return none }
	mut repo := segments[segments.len - 1].clone()
	for repo.ends_with('.git') { repo = repo[..repo.len - 4] }
	owner := segments[..segments.len - 1].join('/')
	return ParsedGitRemote{ owner: owner, repo: repo }
}

pub fn (provider &Gitlab) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/-/commit/${params.sha}'
	return provider.base.join(&path)
}

pub fn (provider &Gitlab) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/-/blob/${params.sha}/${params.path}'
	url := provider.base.join(&path)
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	if params.path.ends_with('.md') { parsed.raw_query = 'plain=1' }
	if selection := params.selection {
		parsed.fragment = if selection.start == selection.end {
			provider.format_line_number(selection.start + 1)
		} else {
			provider.format_line_numbers(selection.start + 1, selection.end + 1)
		}
	} else {
		parsed.fragment = ''
	}
	return Url{ text: parsed.str() }
}

pub fn (provider &Gitlab) build_create_pull_request_url(remote &ParsedGitRemote, source_branch &string) ?Url {
	path := '${remote.owner}/${remote.repo}/-/merge_requests/new'
	url := provider.base.join(&path)
	mut parsed := urllib.parse(url.text.clone()) or { return none }
	parsed.raw_query = 'merge_request%5Bsource_branch%5D=${percent_encode(source_branch)}'
	return Url{ text: parsed.str() }
}

fn percent_encode(text &string) string {
	mut output := ''
	for byte in text.bytes() {
		if byte.is_alnum() || byte in [`-`, `_`, `.`, `~`] {
			output += byte.ascii_str()
		} else {
			output += '%${byte:02X}'
		}
	}
	return output
}

fn unicode_whitespace(c rune) bool {
	return c in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028),
		rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (c >= 0x2000 && c <= 0x200a)
}

fn number_in_message(message &string) ?u32 {
	// Capture Unicode Nd digits before the ASCII u32 conversion. A captured
	// Unicode number rejects the entire match rather than searching later text.
	for i in 0 .. message.len {
		tail := message.substr_unsafe(i, message.len)
		if tail.starts_with('(!') && tail.ends_with(')') {
			squash_digits := tail.substr_unsafe(2, tail.len - 1)
			if squash_digits.len > 0 && squash_digits.runes().all(unicode_decimal(it)) {
				return u32(strconv.parse_uint(squash_digits, 10, 32) or { return none })
			}
		}
		prefix := 'See merge request '
		if tail.starts_with(prefix) {
			mut token := ''
			for character in tail.substr_unsafe(prefix.len, tail.len).runes() {
				if unicode_whitespace(character) { break }
				token += character.str()
			}
			mut bang := token.len - 1
			for bang >= 1 {
				if token[bang] == `!` && bang + 1 < token.len && unicode_decimal(utf8.get_rune(token, bang + 1)) {
					mut end := bang + 1
					for end < token.len {
						character, width := utf8.decode_rune_at(token, end)
						if !unicode_decimal(character) { break }
						end += width
					}
					digits := token.substr_unsafe(bang + 1, end)
					return u32(strconv.parse_uint(digits, 10, 32) or { return none })
				}
				bang--
			}
		}
	}
	return none
}

pub struct PullRequest {
pub:
	number u32
	url    Url
}

pub fn (provider &Gitlab) extract_pull_request(remote &ParsedGitRemote, message &string) ?PullRequest {
	number := number_in_message(message) or { return none }
	mut parsed := urllib.parse(provider.base.text.clone()) or { return none }
	parsed.path = '/${remote.owner}/${remote.repo}/-/merge_requests/${number}'
	return PullRequest{ number: number, url: Url{ text: parsed.str() } }
}

pub struct AvatarTask implements Owned {
	provider Gitlab
	owner    string
	repo     string
	commit   string
	client   arc.Arc[HttpClient]
}

pub fn (provider &Gitlab) commit_author_avatar_url(owner &string, repo &string, commit string, author_email ?string, client arc.Arc[HttpClient]) AvatarTask {
	return AvatarTask{ provider: provider.clone(), owner: owner.clone(), repo: repo.clone(), commit: commit, client: client }
}

pub fn (task AvatarTask) run() !AvatarResult {
	result := task.provider.fetch_gitlab_commit_author(&task.owner, &task.repo, &task.commit, &task.client)!
	author := result.author or { return AvatarResult{} }
	mut parsed := urllib.parse(author.avatar_url.clone())!
	if parsed.scheme.len == 0 { return error('relative URL without a base') }
	if parsed.host.len > 0 {
		host := parsed.hostname()
		base_host := task.provider.base.host() or { '' }
		parsed.raw_query = if host.contains('gravatar') || host.contains('libravatar') {
			's=128'
		} else if base_host.len > 0 && host.contains(base_host) {
			'width=128'
		} else {
			''
		}
	}
	return AvatarResult{ url: Url{ text: parsed.str() } }
}
