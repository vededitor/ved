// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/git_hosting_providers/src/providers/azure.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 865).
module azureprovider

import net.urllib

// The fixed, anchored pattern has no mutable matcher state. Keeping its prefix
// in a value avoids a global lazy allocation while retaining the Rust match.
struct PullRequestPattern { prefix string }
fn pull_request_regex() PullRequestPattern { return PullRequestPattern{prefix: 'Merged PR '} }

fn (pattern &PullRequestPattern) number(line &string) ?u32 {
	if !line.starts_with(pattern.prefix) { return none }
	mut i := pattern.prefix.len
	start := i
	mut number := u64(0)
	for i < line.len && (*line)[i] >= `0` && (*line)[i] <= `9` {
		number = number * 10 + u64((*line)[i] - `0`)
		if number > 0xffffffff { return none }
		i++
	}
	if i == start || i == line.len || (*line)[i] != `:` { return none }
	return u32(number)
}

pub struct Azure {}

fn (_ &Azure) parse_dev_azure_com_url(url &RemoteUrl) ?ParsedGitRemote {
	segments := url.path.split('/')
	if url.host == 'ssh.dev.azure.com' {
		// SSH format: git@ssh.dev.azure.com:v3/{organization}/{project}/{repo}
		if segments.len < 4 { return none }
		return ParsedGitRemote{owner: '${segments[1]}/${segments[2]}', repo: trim_git_suffix(&segments[3])}
	}
	if url.host != 'dev.azure.com' { return none }
	// HTTPS format: https://dev.azure.com/{organization}/{project}/_git/{repo}
	// or: https://{organization}@dev.azure.com/{organization}/{project}/_git/{repo}
	if segments.len < 4 { return none }
	return ParsedGitRemote{owner: '${segments[0]}/${segments[1]}', repo: trim_git_suffix(&segments[3])}
}

fn (_ &Azure) parse_visualstudio_com_url(url &RemoteUrl) ?ParsedGitRemote {
	if !url.host.ends_with('.visualstudio.com') { return none }
	organization := url.host[..url.host.len - '.visualstudio.com'.len]
	// HTTPS format: https://{organization}.visualstudio.com/{project}/_git/{repo}
	// or with DefaultCollection: https://{organization}.visualstudio.com/DefaultCollection/{project}/_git/{repo}
	segments := url.path.split('/')
	index := if segments.len > 0 && segments[0] == 'DefaultCollection' { 1 } else { 0 }
	if segments.len < index + 3 { return none }
	return ParsedGitRemote{owner: '${organization}/${segments[index]}', repo: trim_git_suffix(&segments[index + 2])}
}

pub fn (_ &Azure) name() string { return 'Azure DevOps'.to_owned() }
pub fn (_ &Azure) base_url() Url { return Url{text: 'https://dev.azure.com/'} }
pub fn (_ &Azure) supports_avatars() bool { return false }
pub fn (_ &Azure) format_line_number(line u32) string {
	return 'line=${line}&lineEnd=${line}&lineStartColumn=1&lineEndColumn=1'
}
pub fn (_ &Azure) format_line_numbers(start_line u32, end_line u32) string {
	return 'line=${start_line}&lineEnd=${end_line}&lineStartColumn=1&lineEndColumn=1'
}
pub fn (provider &Azure) parse_remote_url(text &string) ?ParsedGitRemote {
	url := parse_remote(text) or { return none }
	if remote := provider.parse_dev_azure_com_url(&url) { return remote }
	return provider.parse_visualstudio_com_url(&url)
}
pub fn (provider &Azure) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	base := provider.base_url()
	path := '${remote.owner}/_git/${remote.repo}/commit/${params.sha}'
	url := base.join(&path) or { panic('failed to build commit permalink: ${err}') }
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	parsed.raw_query = ''
	return Url{text: parsed.str()}
}
pub fn (provider &Azure) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	base := provider.base_url()
	path := '${remote.owner}/_git/${remote.repo}'
	url := base.join(&path) or { panic('failed to build permalink: ${err}') }
	mut query := 'path=/${params.path}&version=GC${params.sha}'
	if selection := params.selection { query += '&${provider.line_fragment(selection)}' }
	return with_query(&url, &query)
}
pub fn (provider &Azure) build_create_pull_request_url(remote &ParsedGitRemote, source_branch &string) ?Url {
	encoded_source := encode_component(source_branch)
	base := provider.base_url()
	path := '${remote.owner}/_git/${remote.repo}/pullrequestcreate'
	url := base.join(&path) or { return none }
	query := 'sourceRef=${encoded_source}'
	return with_query(&url, &query)
}
pub fn (provider &Azure) extract_pull_request(remote &ParsedGitRemote, message &string) ?PullRequest {
	if message.len == 0 { return none }
	end := message.index('\n') or { message.len }
	first_line := (*message)[..end]
	pattern := pull_request_regex()
	number := pattern.number(&first_line) or { return none }
	base := provider.base_url()
	path := '${remote.owner}/_git/${remote.repo}/pullrequest/${number}'
	url := base.join(&path) or { return none }
	return PullRequest{number: number, url: url}
}

fn (provider &Azure) line_fragment(selection LineSelection) string {
	return if selection.start == selection.end { provider.format_line_number(selection.start + 1) }
		else { provider.format_line_numbers(selection.start + 1, selection.end + 1) }
}
