// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/git_hosting_providers/src/providers/sourcehut.rs.
module sourcehutprovider

import net.urllib

// Url and the Git request records are typed adapters for the missing shared
// git/url modules. Strings returned by accessors are independent owners.
pub struct Url implements IClone {
pub:
	text string
}

pub fn parse_url(text &string) !Url {
	mut parsed := urllib.parse(text.clone())!
	if parsed.scheme.len == 0 { return error('relative URL without a base') }
	parsed.scheme = parsed.scheme.to_lower()
	if parsed.host.len > 0 {
		parsed.host = parsed.host.to_lower()
		if parsed.path.len == 0 { parsed.path = '/' }
	}
	if parsed.scheme in ['http', 'https'] && parsed.host.len == 0 { return error('empty host') }
	return Url{text: parsed.str()}
}

pub fn (url &Url) str() string { return url.text.clone() }

fn (url &Url) host() ?string {
	parsed := urllib.parse(url.text.clone()) or { return none }
	if parsed.host.len == 0 { return none }
	return parsed.hostname().to_lower()
}

fn (url &Url) join(relative &string) Url {
	parsed := urllib.parse(url.text.clone()) or { panic(err) }
	joined := parsed.parse(relative.clone()) or { panic(err) }
	return Url{text: joined.str()}
}

pub struct ParsedGitRemote implements IClone {
pub:
	owner string
	repo string
}

pub struct LineSelection {
pub:
	start u32
	end u32
}

pub struct BuildCommitPermalinkParams {
pub:
	sha string
}

pub struct BuildPermalinkParams {
pub:
	sha string
	path string
	selection ?LineSelection
}

struct RemoteUrl {
	host string
	path string
}

fn parse_remote(text &string) !RemoteUrl {
	if text.contains('://') {
		parsed := urllib.parse(text.clone())!
		if parsed.host.len == 0 { return error('remote URL has no host') }
		return RemoteUrl{host: parsed.hostname().to_lower(), path: parsed.escaped_path().trim_string_left('/')}
	}
	colon := text.index(':') or { return error('remote URL has no host') }
	prefix := (*text)[..colon]
	host := if at := prefix.last_index('@') { prefix[at + 1..].to_lower() } else { prefix.to_lower() }
	if host.len == 0 || host.contains('/') { return error('remote URL has no host') }
	return RemoteUrl{host: host, path: (*text)[colon + 1..].trim_string_left('/')}
}

pub struct SourceHut implements IClone {
	name_value string
	base Url
}

pub fn new(name &string, base_url Url) SourceHut {
	return SourceHut{name_value: name.clone(), base: base_url}
}

pub fn public_instance() SourceHut {
	name := 'SourceHut'
	base := 'https://git.sr.ht'
	return new(&name, parse_url(&base) or { panic(err) })
}

pub fn from_remote_url(remote_url &string) !SourceHut {
	remote := parse_remote(remote_url)!
	if remote.host == 'git.sr.ht' { return error('the SourceHut instance is not self-hosted') }
	// TODO: detecting self hosted instances by checking whether "sourcehut" is in the url or not
	// is not very reliable. See https://github.com/zed-industries/zed/issues/26393 for more
	// information.
	if !remote.host.contains('sourcehut') { return error('not a SourceHut URL') }
	name := 'SourceHut Self-Hosted'
	base := 'https://${remote.host}'
	return new(&name, parse_url(&base)!)
}

pub fn (provider &SourceHut) name() string { return provider.name_value.clone() }

pub fn (provider &SourceHut) base_url() Url { return provider.base.clone() }

pub fn (provider &SourceHut) supports_avatars() bool { return false }

pub fn (provider &SourceHut) format_line_number(line u32) string { return 'L${line}' }

pub fn (provider &SourceHut) format_line_numbers(start_line u32, end_line u32) string {
	return 'L${start_line}-${end_line}'
}

pub fn (provider &SourceHut) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	host := provider.base.host() or { return none }
	if remote.host != host { return none }
	segments := remote.path.split('/')
	if segments.len < 2 { return none }
	owner := segments[0].trim_left('~').clone()
	// We don't trim the `.git` suffix here like we do elsewhere, as
	// sourcehut treats a repo with `.git` suffix as a separate repo.
	//
	// For example, `git@git.sr.ht:~username/repo` and `git@git.sr.ht:~username/repo.git`
	// are two distinct repositories.
	return ParsedGitRemote{owner: owner, repo: segments[1].clone()}
}

pub fn (provider &SourceHut) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '~${remote.owner}/${remote.repo}/commit/${params.sha}'
	return provider.base.join(&path)
}

pub fn (provider &SourceHut) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '~${remote.owner}/${remote.repo}/tree/${params.sha}/item/${params.path}'
	url := provider.base.join(&path)
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	if selection := params.selection {
		parsed.fragment = if selection.start == selection.end {
			provider.format_line_number(selection.start + 1)
		} else {
			provider.format_line_numbers(selection.start + 1, selection.end + 1)
		}
	} else { parsed.fragment = '' }
	return Url{text: parsed.str()}
}
