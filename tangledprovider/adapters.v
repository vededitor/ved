// SPDX-License-Identifier: GPL-3.0-or-later
module tangledprovider

import net.urllib
import strings

pub struct Url implements IClone {
pub:
	text string
}

pub fn (url &Url) str() string {
	return url.text.clone()
}

pub fn parse_url(text &string) !Url {
	mut parsed := urllib.parse(text.clone())!
	if parsed.scheme == '' || parsed.host == '' { return error('Expected an absolute hosting URL') }
	parsed.scheme = parsed.scheme.to_lower()
	parsed.host = parsed.host.to_lower()
	if parsed.path == '' { parsed.path = '/' }
	return Url{text: parsed.str()}
}

pub struct ParsedGitRemote implements IClone {
pub:
	owner string
	repo  string
}

pub struct LineSelection {
pub:
	start u32
	end   u32
}

pub struct BuildCommitPermalinkParams {
pub:
	sha string
}

pub struct BuildPermalinkParams {
pub:
	sha       string
	// As in git::BuildPermalinkParams, this field is already URL-escaped.
	path      string
	selection ?LineSelection
}

// RepoPath components are encoded individually, leaving directory separators intact.
pub fn new_permalink_params(sha string, path &string, selection ?LineSelection) BuildPermalinkParams {
	hex := '0123456789ABCDEF'
	mut encoded := strings.new_builder(path.len)
	for b in *path {
		if b.is_alnum() || b in [`/`, `-`, `_`, `.`, `~`] {
			encoded.write_u8(b)
		} else {
			encoded.write_u8(`%`)
			encoded.write_u8(hex[b >> 4])
			encoded.write_u8(hex[b & 15])
		}
	}
	return BuildPermalinkParams{sha: sha, path: encoded.str(), selection: selection}
}

// Match git::RemoteUrl's user@ prefix before rewriting SCP-style remotes.
fn remote_url(text &string) !urllib.URL {
	for i, b in *text {
		if b == `/` || b == `:` { break }
		if b == `@` {
			if i == 0 { break }
			return urllib.parse('ssh://' + text.replace_once(':', '/'))
		}
	}
	return urllib.parse(text.clone())
}
