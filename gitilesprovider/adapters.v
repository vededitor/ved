// SPDX-License-Identifier: GPL-3.0-or-later
module gitilesprovider

import net.urllib
import strings

// Typed adapters for the shared Git records and URL crate. Constructors move
// owners; accessors borrow, and clones make independent owned copies.
pub struct Url implements IClone { pub: text string }
pub fn (url &Url) str() string { return url.text.clone() }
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

pub struct ParsedGitRemote implements IClone { pub: owner string; repo string }
pub struct LineSelection { pub: start u32; end u32 }
pub struct BuildCommitPermalinkParams { pub: sha string }
pub struct BuildPermalinkParams { pub: sha string; path string; selection ?LineSelection }
struct RemoteUrl { host string; path string }

fn parse_remote(text &string) !RemoteUrl {
	if text.contains('://') {
		parsed := urllib.parse(text.clone())!
		if parsed.host.len == 0 { return error('remote URL has no host') }
		return RemoteUrl{host: parsed.hostname().to_lower(), path: parsed.escaped_path().trim_string_left('/').clone()}
	}
	colon := text.index(':') or { return error('remote URL has no host') }
	prefix := (*text)[..colon]
	host := if at := prefix.last_index('@') { prefix[at + 1..].to_lower() } else { prefix.to_lower() }
	if host.len == 0 || host.contains('/') { return error('remote URL has no host') }
	return RemoteUrl{host: host, path: (*text)[colon + 1..].trim_string_left('/').clone()}
}

fn (url &Url) host() ?string {
	parsed := urllib.parse(url.text.clone()) or { return none }
	if parsed.host.len == 0 { return none }
	return parsed.hostname().to_lower()
}

// URL.set_path treats '?' and '#' as path data, and keeps existing escapes.
fn encode_path(path &string) string {
	hex := '0123456789ABCDEF'
	mut encoded := strings.new_builder(path.len)
	for b in *path {
		if b <= 0x20 || b >= 0x7f || b in [`"`, `#`, `<`, `>`, `?`, `^`, `\``, `{`, `}`] {
			encoded.write_u8(`%`)
			encoded.write_u8(hex[b >> 4])
			encoded.write_u8(hex[b & 15])
		} else {
			encoded.write_u8(b)
		}
	}
	return encoded.str()
}
