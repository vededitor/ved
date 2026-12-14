// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/git_hosting_providers/src/providers/tangled.rs.
module tangledprovider

import net.urllib

pub struct Tangled implements IClone {
	display_name string
	base         Url
}

pub fn new(name &string, base_url Url) Tangled {
	return Tangled{display_name: name.clone(), base: base_url}
}

pub fn public_instance() Tangled {
	name := 'Tangled'
	base := 'https://tangled.org'
	return new(&name, parse_url(&base) or { panic(err) })
}

/// Joins the given path to the base URL.
///
/// The path is rooted with a leading `/`, as Tangled owners may be AT
/// Protocol DIDs (e.g., `did:plc:abc123`). Passing a path starting with
/// `did:` to `Url::join` would otherwise be interpreted as an absolute URL
/// with a `did:` scheme.
fn (provider &Tangled) join_path(path &string) Url {
	base := urllib.parse(provider.base.text.clone()) or { panic(err) }
	joined := base.parse('/${*path}') or { panic(err) }
	return Url{text: joined.str()}
}

pub fn (provider &Tangled) name() string { return provider.display_name.clone() }

pub fn (provider &Tangled) base_url() Url { return provider.base.clone() }

pub fn (_ &Tangled) supports_avatars() bool { return false }

pub fn (_ &Tangled) format_line_number(line u32) string { return 'L${line}' }

pub fn (_ &Tangled) format_line_numbers(start_line u32, end_line u32) string {
	return 'L${start_line}-${end_line}'
}

pub fn (provider &Tangled) parse_remote_url(text &string) ?ParsedGitRemote {
	remote := remote_url(text) or { return none }
	base := urllib.parse(provider.base.text.clone()) or { return none }
	if remote.host == '' || remote.hostname().to_lower() != base.hostname().to_lower() { return none }
	segments := remote.escaped_path().trim_string_left('/').split('/')
	if segments.len < 2 { return none }
	// The owner is either a handle (e.g., `user.tngl.sh`, sometimes
	// prefixed with `@` in web URLs) or an AT Protocol DID (e.g.,
	// `did:plc:abc123`).
	owner := segments[0].trim_left('@')
	mut end := segments[1].len
	for end >= 4 && segments[1][end - 4..end] == '.git' { end -= 4 }
	return ParsedGitRemote{owner: owner.clone(), repo: segments[1][..end].clone()}
}

pub fn (provider &Tangled) build_commit_permalink(remote &ParsedGitRemote, params BuildCommitPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/commit/${params.sha}'
	return provider.join_path(&path)
}

pub fn (provider &Tangled) build_permalink(remote ParsedGitRemote, params BuildPermalinkParams) Url {
	path := '${remote.owner}/${remote.repo}/blob/${params.sha}/${params.path}'
	url := provider.join_path(&path)
	base := url.text.all_before('#')
	if selection := params.selection {
		fragment := if selection.start == selection.end {
			provider.format_line_number(selection.start + 1)
		} else {
			provider.format_line_numbers(selection.start + 1, selection.end + 1)
		}
		return Url{text: '${base}#${fragment}'}
	}
	return Url{text: base.clone()}
}
