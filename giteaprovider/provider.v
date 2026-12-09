// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/git_hosting_providers/src/providers/gitea.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 877).
module giteaprovider

import encoding.utf8
import json2
import net.urllib
import sync.arc

struct CommitDetails { author ?User }
pub struct AvatarResult { pub: url ?Url }
pub struct User { pub: avatar_url string @[required] }

pub struct Gitea implements IClone {
	name_value string
	base Url
}

pub fn new(name string, base_url Url) Gitea {
	return Gitea{name_value: name, base: base_url}
}
pub fn public_instance() Gitea {
	base := 'https://gitea.com'
	return new('Gitea', parse_url(&base) or { panic(err) })
}
pub fn from_remote_url(remote_url &string) !Gitea {
	remote := parse_remote(remote_url)!
	if remote.host == 'gitea.com' { return error('the Gitea instance is not self-hosted') }
	// TODO: detecting self hosted instances by checking whether "gitea" is in the url or not
	// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
	// information.
	if !remote.host.contains('gitea') { return error('not a Gitea URL') }
	base := 'https://${remote.host}'
	return new('Gitea Self-Hosted', parse_url(&base)!)
}

fn (provider &Gitea) fetch_gitea_commit_author(repo_owner &string, repo &string, commit &string, client &arc.Arc[HttpClient]) !CommitDetails {
	host := provider.base.host() or { return error('failed to get host from gitea base url') }
	url := 'https://${host}/api/v1/repos/${*repo_owner}/${*repo}/git/commits/${*commit}?stat=false&verification=false&files=false'
	request := HttpRequest{url: url.clone(), headers: [Header{name: 'Content-Type', value: 'application/json'}], follow_all_redirects: true}
	response := client.get().send(request) or { return error('error fetching Gitea commit details at "${url}": ${err}') }
	if response.status >= 400 && response.status <= 499 {
		text := utf8_lossy(&response.body)
		return error('status error ${response.status}, response: ${json2.encode(text)}')
	}
	body := response.body.bytestr()
	if !utf8.validate_str(body) { return error('invalid UTF-8 in Gitea commit details') }
	details := json2.decode[CommitDetails](body) or { return error('failed to deserialize Gitea commit details: ${err}') }
	return details
}

pub fn (provider &Gitea) name() string { return provider.name_value.clone() }
pub fn (provider &Gitea) base_url() Url { return provider.base.clone() }
pub fn (_ &Gitea) supports_avatars() bool { return true }
pub fn (_ &Gitea) format_line_number(line u32) string { return 'L${line}' }
pub fn (_ &Gitea) format_line_numbers(start_line u32, end_line u32) string { return 'L${start_line}-L${end_line}' }
pub fn (provider &Gitea) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	host := provider.base.host() or { return none }
	if remote.host != host { return none }
	segments := remote.path.split('/')
	if segments.len < 2 { return none }
	return ParsedGitRemote{owner: segments[0].clone(), repo: trim_git_suffix(&segments[1])}
}
pub fn (provider &Gitea) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/commit/${params.sha}'
	return provider.base.join(&path) or { panic(err) }
}
pub fn (provider &Gitea) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/src/commit/${params.sha}/${params.path}'
	url := provider.base.join(&path) or { panic(err) }
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	parsed.fragment = if selection := params.selection {
		if selection.start == selection.end { provider.format_line_number(selection.start + 1) }
		else { provider.format_line_numbers(selection.start + 1, selection.end + 1) }
	} else { '' }
	return Url{text: parsed.str()}
}

pub fn (provider &Gitea) commit_author_avatar_url(repo_owner &string, repo &string, commit string, _author_email ?string, http_client arc.Arc[HttpClient]) !AvatarResult {
	mut client_owner := http_client
	defer { client_owner.drop() }
	details := provider.fetch_gitea_commit_author(repo_owner, repo, &commit, &client_owner)!
	if author := details.author {
		mut parsed := urllib.parse(author.avatar_url.clone())!
		if parsed.scheme.len == 0 { return error('relative URL without a base') }
		if parsed.host.len > 0 {
			host := parsed.hostname().to_lower()
			base_host := provider.base.host() or { '' }
			parsed.raw_query = if host.contains('gravatar') || host.contains('libravatar') { 's=128' }
				else if base_host.len > 0 && host.contains(base_host) { 'size=128' } else { '' }
			parsed.force_query = false
			if parsed.path.len == 0 { parsed.path = '/' }
		}
		return AvatarResult{url: Url{text: parsed.str()}}
	}
	return AvatarResult{}
}
