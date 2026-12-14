// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/git_hosting_providers/src/providers/chromium.rs.
module chromiumprovider

import encoding.utf8
import modules.settings.settingsjson
import strconv
import sync.arc

const review_url = 'https://chromium-review.googlesource.com'
const chromium_host = 'chromium.googlesource.com'

pub struct Chromium {}

pub struct PullRequest {
pub:
	number u32
	url Url
}

/// https://gerrit-review.googlesource.com/Documentation/rest-api-changes.html
pub struct AccountInfo {
pub:
	id u64
}

pub fn (_ &Chromium) name() string { return 'Chromium' }

pub fn (_ &Chromium) base_url() Url { return Url{text: 'https://${chromium_host}/'} }

pub fn (_ &Chromium) supports_avatars() bool { return true }

pub fn (_ &Chromium) format_line_number(line u32) string { return line.str() }

pub fn (_ &Chromium) format_line_numbers(start u32, _ u32) string { return start.str() }

pub fn (_ &Chromium) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	if remote.host != chromium_host { return none }
	mut end := remote.path.len
	for end >= 4 && remote.path[end - 4..end] == '.git' { end -= 4 }
	return ParsedGitRemote{repo: remote.path[..end].clone()}
}

pub fn (provider &Chromium) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '${remote.repo}/+/${params.sha}'
	return provider.base_url().join(&path)
}

pub fn (provider &Chromium) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.repo}/+/${params.sha}/${params.path}'
	url := provider.base_url().join(&path)
	base := url.text.all_before('#')
	if selection := params.selection {
		line := if selection.start == selection.end {
			provider.format_line_number(selection.start + 1)
		} else {
			provider.format_line_numbers(selection.start + 1, selection.end + 1)
		}
		return Url{text: '${base}#${line}'}
	}
	return Url{text: base.clone()}
}

struct Review {
	repo string
	number u32
	url Url
}

/// Parses Gerrit URLs like
/// https://chromium-review.googlesource.com/c/chromium/src/+/3310961.
fn pull_request_regex(message &string) ?Review {
	prefix := 'Reviewed-on: ${review_url}/c/'
	for line in message.split('\n') {
		offset := line.index(prefix) or { continue }
		start := offset + prefix.len
		// The repository capture is greedy within a line.
		mut end := line.len
		for end > start {
			separator := line[start..end].last_index('/+/') or { break }
			end = start + separator
			first := end + 3
			mut last := first
			for last < line.len && line[last].is_digit() { last++ }
			if last == first { continue }
			number := strconv.parse_uint(line[first..last], 10, 32) or { return none }
			text := line[offset + 'Reviewed-on: '.len..last]
			return Review{repo: line[start..end].clone(), number: u32(number), url: parse_url(&text) or { return none }}
		}
	}
	return none
}

pub fn (_ &Chromium) extract_pull_request(remote &ParsedGitRemote, message &string) ?PullRequest {
	review := pull_request_regex(message) or { return none }
	if review.repo != remote.repo { return none }
	return PullRequest{number: review.number, url: review.url}
}

fn account_info(body &string) !AccountInfo {
	root := settingsjson.parse_json(body, false)!
	owner := root.keys.index('owner')
	if owner < 0 || 'owner' in root.duplicate_keys { return error('expected one owner') }
	account := &root.children[owner]
	index := account.keys.index('_account_id')
	if index < 0 || '_account_id' in account.duplicate_keys { return error('expected one _account_id') }
	value := &account.children[index]
	raw := (*body)[value.range.start..value.range.end]
	if value.kind != .number_value || raw.contains_any('-.eE') { return error('invalid _account_id') }
	return AccountInfo{id: strconv.parse_uint(raw, 10, 64)!}
}

pub fn (_ &Chromium) fetch_chromium_commit_author(_ &string, commit &string, client &arc.Arc[HttpClient]) !AccountInfo {
	url := '${review_url}/changes/${*commit}'
	request := HttpRequest{
		url: url.clone()
		headers: {'Content-Type': 'application/json'}
		follow_redirects: true
	}
	response := client.get().send(&request) or {
		return error('error fetching Gerrit commit details at "${url}": ${err.msg()}')
	}
	if response.status >= 400 && response.status < 500 {
		text := lossy_utf8(&response.body)
		return error('status error ${response.status}, response: ${settingsjson.json_quote(&text)}')
	}
	if !utf8.validate(response.body.data, response.body.len) { return error('invalid UTF-8 in Gerrit change info') }
	// Remove XSSI protection prefix.
	text := response.body.bytestr()
	mut start := 0
	for start + 4 <= text.len && text[start..start + 4] == ")]}'" { start += 4 }
	body := text[start..]
	return account_info(&body) or { return error('failed to deserialize Gerrit change info: ${err.msg()}') }
}

pub struct AvatarTask implements Owned {
	repo string
	commit string
	client arc.Arc[HttpClient]
}

pub struct AvatarResult {
pub:
	url ?Url
}

pub fn (_ &Chromium) commit_author_avatar_url(_ &string, repo &string, commit string, _ ?string, client arc.Arc[HttpClient]) AvatarTask {
	return AvatarTask{repo: repo.clone(), commit: commit, client: client}
}

pub fn (task AvatarTask) run() !AvatarResult {
	mut owned := task
	defer { owned.client.drop() }
	author := Chromium{}.fetch_chromium_commit_author(&owned.repo, &owned.commit, &owned.client)!
	return AvatarResult{url: Url{text: '${review_url}/accounts/${author.id}/avatar?size=128'}}
}
