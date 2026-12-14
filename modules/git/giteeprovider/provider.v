// Zed crates/git_hosting_providers/src/providers/gitee.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1113.
module giteeprovider

import encoding.utf8
import json2
import net.urllib
import sync.arc
import modules.git.giteaprovider

pub struct Gitee {}
struct CommitDetails { author ?Author }
pub struct Author { pub: avatar_url string }
pub struct AvatarResult { pub: url ?giteaprovider.Url }

// The existing HTTP adapter owns the response bytes; Arc keeps the transport
// alive while borrowed requests execute. A native async transport is a sibling boundary.
fn (_ &Gitee) fetch_gitee_commit_author(repo_owner &string, repo &string, commit &string, client &arc.Arc[giteaprovider.HttpClient]) !CommitDetails {
	url := 'https://gitee.com/api/v5/repos/${*repo_owner}/${*repo}/commits/${*commit}'
	response := client.get().send(giteaprovider.HttpRequest{
		url: url.clone()
		headers: [giteaprovider.Header{name: 'Content-Type', value: 'application/json'}]
		follow_all_redirects: true
	}) or { return error('error fetching Gitee commit details at "${url}": ${err}') }
	if response.status >= 400 && response.status <= 499 {
		text := response.body.bytestr()
		return error('status error ${response.status}, response: ${json2.encode(text)}')
	}
	body := response.body.bytestr()
	if !utf8.validate_str(body) { return error('invalid UTF-8 in Gitee commit details') }
	return json2.decode[CommitDetails](body) or { return error('failed to deserialize Gitee commit details: ${err}') }
}
pub fn (_ &Gitee) name() string { return 'Gitee' }
pub fn (_ &Gitee) base_url() giteaprovider.Url { return giteaprovider.Url{text: 'https://gitee.com/'} }
pub fn (_ &Gitee) supports_avatars() bool { return true }
pub fn (_ &Gitee) format_line_number(line u32) string { return 'L${line}' }
pub fn (_ &Gitee) format_line_numbers(start_line u32, end_line u32) string { return 'L${start_line}-${end_line}' }
pub fn (_ &Gitee) parse_remote_url(text &string) ?giteaprovider.ParsedGitRemote {
	mut path := ''
	if text.contains('://') {
		parsed := urllib.parse(text.clone()) or { return none }
		if parsed.hostname().to_lower() != 'gitee.com' { return none }
		path = parsed.escaped_path().trim_string_left('/')
	} else {
		colon := text.index(':') or { return none }
		prefix := (*text)[..colon]
		host := if at := prefix.last_index('@') { prefix[at+1..].to_lower() } else { prefix.to_lower() }
		if host != 'gitee.com' { return none }
		path = (*text)[colon+1..].trim_string_left('/')
	}
	parts := path.split('/')
	if parts.len < 2 { return none }
	mut end := parts[1].len
	for end >= 4 && parts[1][end-4..end] == '.git' { end -= 4 }
	return giteaprovider.ParsedGitRemote{owner: parts[0].clone(), repo: parts[1][..end].clone()}
}
fn join_url(path &string) giteaprovider.Url {
	base := urllib.parse('https://gitee.com/') or { panic(err) }
	joined := base.parse(path.clone()) or { panic(err) }
	return giteaprovider.Url{text: joined.str()}
}
pub fn (_ &Gitee) build_commit_permalink(remote &giteaprovider.ParsedGitRemote, params giteaprovider.BuildCommitPermalinkParams) giteaprovider.Url {
	path := '${remote.owner}/${remote.repo}/commit/${params.sha}'
	return join_url(&path)
}
pub fn (provider &Gitee) build_permalink(remote giteaprovider.ParsedGitRemote, params giteaprovider.BuildPermalinkParams) giteaprovider.Url {
	path := '${remote.owner}/${remote.repo}/blob/${params.sha}/${params.path}'
	url := join_url(&path)
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	parsed.fragment = if selection := params.selection {
		if selection.start == selection.end { provider.format_line_number(selection.start + 1) }
		else { provider.format_line_numbers(selection.start + 1, selection.end + 1) }
	} else { '' }
	return giteaprovider.Url{text: parsed.str()}
}
pub fn (provider &Gitee) commit_author_avatar_url(repo_owner &string, repo &string, commit string, _author_email ?string, http_client arc.Arc[giteaprovider.HttpClient]) !AvatarResult {
	details := provider.fetch_gitee_commit_author(repo_owner, repo, &commit, &http_client)!
	if author := details.author {
		mut parsed := urllib.parse(author.avatar_url.clone())!
		if parsed.scheme.len == 0 { return error('relative URL without a base') }
		parsed.raw_query = 'width=128'
		return AvatarResult{url: giteaprovider.Url{text: parsed.str()}}
	}
	return AvatarResult{}
}
