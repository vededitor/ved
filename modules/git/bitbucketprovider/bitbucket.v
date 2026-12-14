// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/git_hosting_providers/src/providers/bitbucket.rs.
module bitbucketprovider

import encoding.utf8
import json2
import net.urllib
import strconv
import sync.arc

struct CommitDetails {
	author Author @[required]
}

struct Author {
	user Account @[required]
}

struct Account {
	links AccountLinks @[required]
}

struct AccountLinks {
	avatar ?Link
}

struct Link {
	href string @[required]
}

struct CommitDetailsSelfHosted {
	author AuthorSelfHosted @[required]
}

struct AuthorSelfHosted {
	avatar_url ?string @[json: 'avatarUrl']
}

pub struct AvatarResult {
pub:
	url ?Url
}

pub struct AuthorResult {
pub:
	avatar_url ?string
}

pub struct Bitbucket implements IClone {
	name_value string
	base       Url
}

pub fn pull_request_regex() string {
	// This matches Bitbucket PR reference pattern: (pull request #xxx)
	return r'\(pull request #(\d+)\)'
}

pub fn new(name string, base_url Url) Bitbucket {
	return Bitbucket{ name_value: name, base: base_url }
}

pub fn public_instance() Bitbucket {
	text := 'https://bitbucket.org'
	return new('Bitbucket', parse_url(&text) or { panic(err) })
}

pub fn from_remote_url(remote_url &string) !Bitbucket {
	remote := parse_remote(remote_url)!
	if remote.host == 'bitbucket.org' { return error('the BitBucket instance is not self-hosted') }
	// TODO: detecting self hosted instances by checking whether "bitbucket" is in the url or not
	// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
	// information.
	if !remote.host.contains('bitbucket') { return error('not a BitBucket URL') }
	base := 'https://${remote.host}'
	return new('BitBucket Self-Hosted', parse_url(&base)!)
}

pub fn (provider &Bitbucket) is_self_hosted() bool {
	host := provider.base.host() or { return false }
	return host != 'bitbucket.org'
}

pub fn (provider &Bitbucket) fetch_bitbucket_commit_author(owner &string, repo &string, commit &string, client &arc.Arc[HttpClient]) !AuthorResult {
	host := provider.base.host() or { return error('failed to get host from bitbucket base url') }
	self_hosted := provider.is_self_hosted()
	url := if self_hosted {
		'https://${host}/rest/api/latest/projects/${*owner}/repos/${*repo}/commits/${*commit}?avatarSize=128'
	} else {
		'https://api.${host}/2.0/repositories/${*owner}/${*repo}/commit/${*commit}'
	}
	request := HttpRequest{
		url:              url.clone()
		headers:          {
			'Content-Type': 'application/json'
		}
		follow_redirects: true
	}
	response := client.get().send(&request) or { return error('error fetching BitBucket commit details at "${url}": ${err.msg()}') }
	if response.status >= 400 && response.status < 500 {
		return error('status error ${response.status}, response: ${lossy_utf8(&response.body)}')
	}
	if !utf8.validate(response.body.data, response.body.len) {
		return error('invalid UTF-8 in BitBucket commit details')
	}
	if self_hosted {
		details := json2.decode[CommitDetailsSelfHosted](response.body.bytestr(), strict: true) or { return error('failed to deserialize BitBucket commit details: ${err.msg()}') }
		return AuthorResult{ avatar_url: details.author.avatar_url }
	}
	details := json2.decode[CommitDetails](response.body.bytestr(), strict: true) or { return error('failed to deserialize BitBucket commit details: ${err.msg()}') }
	avatar := details.author.user.links.avatar or { return AuthorResult{} }
	return AuthorResult{ avatar_url: avatar.href }
}

pub fn (provider &Bitbucket) name() string { return provider.name_value.clone() }

pub fn (provider &Bitbucket) base_url() Url { return provider.base.clone() }

pub fn (provider &Bitbucket) supports_avatars() bool { return true }

pub fn (provider &Bitbucket) format_line_number(line u32) string {
	if provider.is_self_hosted() { return '${line}' }
	return 'lines-${line}'
}

pub fn (provider &Bitbucket) format_line_numbers(start_line u32, end_line u32) string {
	if provider.is_self_hosted() { return '${start_line}-${end_line}' }
	return 'lines-${start_line}:${end_line}'
}

pub fn (provider &Bitbucket) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	host := provider.base.host() or { return none }
	if remote.host != host { return none }
	segments := remote.path.split('/')
	if segments.len == 0 { return none }
	mut repo := segments[segments.len - 1].clone()
	for repo.ends_with('.git') { repo = repo[..repo.len - 4] }
	mut start := 0
	if segments.len > 2 && segments[0] == 'scm' {
		// Skip the "scm" segment if it's not the only segment
		// https://github.com/gitkraken/vscode-gitlens/blob/a6e3c6fbb255116507eaabaa9940c192ed7bb0e1/src/git/remotes/bitbucket-server.ts#L72-L74
		start = 1
	}
	owner := segments[start..segments.len - 1].join('/')
	return ParsedGitRemote{ owner: owner, repo: repo }
}

pub fn (provider &Bitbucket) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := if provider.is_self_hosted() {
		'projects/${remote.owner}/repos/${remote.repo}/commits/${params.sha}'
	} else {
		'${remote.owner}/${remote.repo}/commits/${params.sha}'
	}
	return provider.base.join(&path)
}

pub fn (provider &Bitbucket) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := if provider.is_self_hosted() {
		'projects/${remote.owner}/repos/${remote.repo}/browse/${params.path}?at=${params.sha}'
	} else {
		'${remote.owner}/${remote.repo}/src/${params.sha}/${params.path}'
	}
	url := provider.base.join(&path)
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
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

pub fn (provider &Bitbucket) build_create_pull_request_url(remote &ParsedGitRemote, source_branch &string) ?Url {
	path := if provider.is_self_hosted() {
		'projects/${remote.owner}/repos/${remote.repo}/compare/commits'
	} else {
		'${remote.owner}/${remote.repo}/pull-requests/new'
	}
	url := provider.base.join(&path)
	mut parsed := urllib.parse(url.text.clone()) or { return none }
	if provider.is_self_hosted() {
		ref := 'refs/heads/${*source_branch}'
		parsed.raw_query = 'sourceBranch=${percent_encode(&ref)}'
	} else {
		parsed.raw_query = 'source=${percent_encode(source_branch)}'
	}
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

pub struct PullRequest {
pub:
	number u32
	url    Url
}

pub fn (provider &Bitbucket) extract_pull_request(remote &ParsedGitRemote, message &string) ?PullRequest {
	// Check first line of commit message for PR references
	line := first_rust_line(message) or { return none }
	// Try to match against our PR patterns
	prefix := '(pull request #'
	for i in 0 .. line.len {
		tail := line.substr_unsafe(i, line.len)
		if !tail.starts_with(prefix) { continue }
		mut end := prefix.len
		for end < tail.len {
			character, width := utf8.decode_rune_at(tail, end)
			if !unicode_decimal(character) { break }
			end += width
		}
		if end == prefix.len || end >= tail.len || tail[end] != `)` { continue }
		digits := tail[prefix.len..end]
		number := u32(strconv.parse_uint(digits, 10, 32) or { return none })
		// Construct the PR URL in Bitbucket format
		mut parsed := urllib.parse(provider.base.text.clone()) or { return none }
		parsed.path = if provider.is_self_hosted() {
			'/projects/${remote.owner}/repos/${remote.repo}/pull-requests/${number}'
		} else {
			'/${remote.owner}/${remote.repo}/pull-requests/${number}'
		}
		return PullRequest{ number: number, url: Url{ text: parsed.str() } }
	}
	return none
}

pub struct AvatarTask implements Owned {
	provider Bitbucket
	owner    string
	repo     string
	commit   string
	client   arc.Arc[HttpClient]
}

pub fn (provider &Bitbucket) commit_author_avatar_url(owner &string, repo &string, commit string, author_email ?string, client arc.Arc[HttpClient]) AvatarTask {
	return AvatarTask{ provider: provider.clone(), owner: owner.clone(), repo: repo.clone(), commit: commit, client: client }
}

pub fn (task AvatarTask) run() !AvatarResult {
	mut owned := task
	defer { owned.client.drop() }
	result := owned.provider.fetch_bitbucket_commit_author(&owned.owner, &owned.repo, &owned.commit, &owned.client)!
	avatar := result.avatar_url or { return AvatarResult{} }
	return AvatarResult{ url: parse_url(&avatar)! }
}
