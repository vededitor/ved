// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/git_hosting_providers/src/providers/github.rs.
module githubprovider

import encoding.utf8
import json2
import net.urllib
import strconv
import sync.arc

struct CommitDetails {
	commit Commit @[required]
	author ?DecodedUser
}

struct DecodedUser {
	id         SerdeU64 @[required]
	avatar_url string   @[required]
}

// serde's u64 accepts JSON integer tokens only; json2's built-in u64 decoder
// also accepts integral floats and exponents, so keep this source contract here.
struct SerdeU64 {
mut:
	value u64
}

pub fn (mut number SerdeU64) from_json_number(raw string) ! {
	if raw.len == 0 || !raw.bytes().all(it >= `0` && it <= `9`) {
		return error('expected an unsigned JSON integer')
	}
	number.value = strconv.parse_uint(raw, 10, 64)!
}

struct Commit {
	author Author @[required]
}

struct Author {
	email string @[required]
}

pub struct User {
pub:
	id         u64    @[required]
	avatar_url string @[required]
}

pub struct AuthorResult {
pub:
	author ?User
}

pub struct AvatarResult {
pub:
	url ?Url
}

pub struct Github implements IClone {
	name_value string
	base       Url
}

pub fn pull_request_number_regex() string { return r'\(#(\d+)\)$' }

// An owned normalized snapshot preserves Rust's borrowed result without relying
// on returned-reference lifetime enforcement in the current compiler.
pub fn normalize_author_email(email &string) string {
	return email.trim_left('<').trim_right('>').clone()
}

pub fn build_cdn_avatar_url(email &string) !Url {
	normalized := normalize_author_email(email)
	text := 'https://avatars.githubusercontent.com/u/e?email=${percent_encode(&normalized)}&s=128'
	return parse_url(&text) or { return error('failed to construct avatar URL: ${err.msg()}') }
}

pub fn build_cdn_avatar_url_for_author_email(email &string) !AvatarResult {
	normalized := normalize_author_email(email)
	if normalized.ends_with('[bot]@users.noreply.github.com') { return AvatarResult{} }
	return AvatarResult{ url: build_cdn_avatar_url(&normalized)! }
}

pub fn new(name string, base_url Url) Github { return Github{ name_value: name, base: base_url } }

pub fn public_instance() Github {
	text := 'https://github.com'
	return new('GitHub', parse_url(&text) or { panic(err) })
}

pub fn from_remote_url(remote_url &string) !Github {
	remote := parse_remote(remote_url)!
	if remote.host == 'github.com' { return error('the GitHub instance is not self-hosted') }
	// TODO: detecting self hosted instances by checking whether "github" is in the url or not
	// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
	// information.
	if !remote.host.contains('github') { return error('not a GitHub URL') }
	base := 'https://${remote.host}'
	return new('GitHub Self-Hosted', parse_url(&base)!)
}

pub fn (provider &Github) fetch_github_commit_author(owner &string, repo &string, commit &string, client &arc.Arc[HttpClient]) !AuthorResult {
	host := provider.base.host() or { return error('failed to get host from github base url') }
	url := 'https://api.${host}/repos/${*owner}/${*repo}/commits/${*commit}'
	mut headers := {
		'Content-Type': 'application/json'
	}
	token_name := 'GITHUB_TOKEN'
	if token := client.get().environment(&token_name) {
		headers['Authorization'] = 'Bearer ${token}'
	}
	request := HttpRequest{ url: url.clone(), headers: headers, follow_redirects: true }
	response := client.get().send(&request) or { return error('error fetching GitHub commit details at "${url}": ${err.msg()}') }
	if response.status >= 400 && response.status < 500 {
		return error('status error ${response.status}, response: ${lossy_utf8(&response.body)}')
	}
	if !utf8.validate(response.body.data, response.body.len) {
		return error('invalid UTF-8 in GitHub commit details')
	}
	details := json2.decode[CommitDetails](response.body.bytestr(), strict: true) or { return error('failed to deserialize GitHub commit details: ${err.msg()}') }
	author := details.author or { return AuthorResult{} }
	return AuthorResult{ author: User{ id: author.id.value, avatar_url: author.avatar_url } }
}

pub fn (provider &Github) name() string { return provider.name_value.clone() }

pub fn (provider &Github) base_url() Url { return provider.base.clone() }

pub fn (provider &Github) supports_avatars() bool {
	// Avatars are not supported for self-hosted GitHub instances
	// See tracking issue: https://github.com/zed-industries/zed/issues/11043
	return provider.name_value == 'GitHub'
}

pub fn (provider &Github) format_line_number(line u32) string { return 'L${line}' }

pub fn (provider &Github) format_line_numbers(start_line u32, end_line u32) string {
	return 'L${start_line}-L${end_line}'
}

pub fn (provider &Github) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	host := provider.base.host() or { return none }
	if remote.host != host { return none }
	segments := remote.path.split('/')
	mut index := 0
	if segments.len > 0 && segments[0].len == 0 { index++ }
	if segments.len < index + 2 { return none }
	mut repo := segments[index + 1].clone()
	for repo.ends_with('.git') { repo = repo[..repo.len - 4] }
	return ParsedGitRemote{ owner: segments[index].clone(), repo: repo }
}

pub fn (provider &Github) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/commit/${params.sha}'
	return provider.base.join(&path)
}

pub fn (provider &Github) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/blob/${params.sha}/${params.path}'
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

pub fn (provider &Github) build_create_pull_request_url(remote &ParsedGitRemote, source_branch &string) ?Url {
	path := '${remote.owner}/${remote.repo}/pull/new/${percent_encode(source_branch)}'
	return provider.base.join(&path)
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

pub fn (provider &Github) extract_pull_request(remote &ParsedGitRemote, message &string) ?PullRequest {
	line := first_rust_line(message) or { return none }
	if !line.ends_with(')') { return none }
	start := line.last_index('(#') or { return none }
	digits := line[start + 2..line.len - 1]
	if digits.len == 0 || !digits.runes().all(unicode_decimal(it)) { return none }
	number := u32(strconv.parse_uint(digits, 10, 32) or { return none })
	mut parsed := urllib.parse(provider.base.text.clone()) or { return none }
	parsed.path = '/${remote.owner}/${remote.repo}/pull/${number}'
	return PullRequest{ number: number, url: Url{ text: parsed.str() } }
}

pub struct AvatarTask implements Owned {
	provider     Github
	owner        string
	repo         string
	commit       string
	author_email ?string
	client       arc.Arc[HttpClient]
}

pub fn (provider &Github) commit_author_avatar_url(owner &string, repo &string, commit string, author_email ?string, client arc.Arc[HttpClient]) AvatarTask {
	return AvatarTask{ provider: provider.clone(), owner: owner.clone(), repo: repo.clone(), commit: commit, author_email: author_email, client: client }
}

pub fn (task AvatarTask) run() !AvatarResult {
	mut owned := task
	defer { owned.client.drop() }
	if email := owned.author_email {
		cdn := build_cdn_avatar_url_for_author_email(&email)!
		if url := cdn.url { return AvatarResult{ url: url } }
	}
	result := owned.provider.fetch_github_commit_author(&owned.owner, &owned.repo, &owned.commit, &owned.client)!
	author := result.author or { return AvatarResult{} }
	url := parse_url(&author.avatar_url)!
	mut parsed := urllib.parse(url.text.clone())!
	parsed.raw_query = 'size=128'
	return AvatarResult{ url: Url{ text: parsed.str() } }
}
