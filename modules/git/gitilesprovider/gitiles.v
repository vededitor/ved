// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/git_hosting_providers/src/providers/gitiles.rs.
module gitilesprovider

pub struct Gitiles implements IClone {
	display_name string
	base Url
}

pub fn new(name string, base_url Url) Gitiles {
	return Gitiles{display_name: name, base: base_url}
}

/// Joins `path` onto the base URL, preserving any existing path prefix.
///
/// `Url::join` cannot be used here because it drops the base path prefix
/// (e.g. `/plugins/gitiles`) when resolving a relative reference.
fn (provider &Gitiles) build_url(path &string) Url {
	// Insert before the query or fragment. The base is already escaped.
	base := &provider.base.text
	mut end := base.len
	for i, b in *base {
		if b == `?` || b == `#` {
			end = i
			break
		}
	}
	prefix := (*base)[..end].trim_right('/')
	return Url{text: '${prefix}/${encode_path(path)}${(*base)[end..]}'}
}

pub fn (provider &Gitiles) name() string { return provider.display_name.clone() }

pub fn (provider &Gitiles) base_url() Url { return provider.base.clone() }

pub fn (_ &Gitiles) supports_avatars() bool { return false }

pub fn (_ &Gitiles) format_line_number(line u32) string { return line.str() }

pub fn (_ &Gitiles) format_line_numbers(start u32, _ u32) string { return start.str() }

pub fn (provider &Gitiles) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := parse_remote(text) or { return none }
	if remote.host != provider.base.host()? { return none }
	mut end := remote.path.len
	for end >= 4 && remote.path[end - 4..end] == '.git' { end -= 4 }
	return ParsedGitRemote{repo: remote.path[..end].clone()}
}

pub fn (provider &Gitiles) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '${remote.repo}/+/${params.sha}'
	return provider.build_url(&path)
}

pub fn (provider &Gitiles) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.repo}/+/${params.sha}/${params.path}'
	url := provider.build_url(&path)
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
