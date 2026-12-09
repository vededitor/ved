module giteaprovider

import net.urllib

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
fn (url &Url) join(relative &string) !Url {
	parsed := urllib.parse(url.text.clone())!
	joined := parsed.parse(relative.clone())!
	return Url{text: joined.str()}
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
		return RemoteUrl{host: parsed.hostname().to_lower(), path: parsed.escaped_path().trim_string_left('/')}
	}
	colon := text.index(':') or { return error('remote URL has no host') }
	prefix := (*text)[..colon]
	host := if at := prefix.last_index('@') { prefix[at + 1..].to_lower() } else { prefix.to_lower() }
	if host.len == 0 || host.contains('/') { return error('remote URL has no host') }
	return RemoteUrl{host: host, path: (*text)[colon + 1..].trim_string_left('/')}
}

fn trim_git_suffix(text &string) string {
	mut end := text.len
	for end >= 4 && (*text)[end - 4..end] == '.git' { end -= 4 }
	return (*text)[..end].clone()
}

fn (url &Url) host() ?string {
	parsed := urllib.parse(url.text.clone()) or { return none }
	if parsed.host.len == 0 { return none }
	return parsed.hostname().to_lower()
}

pub struct Header implements IClone { pub: name string; value string }
pub struct HttpRequest { pub: url string; headers []Header; follow_all_redirects bool; body []u8 }
pub struct HttpResponse { pub: status int; body []u8 }

// An Arc owns the transport callback and any captured state. Returning the
// response transfers its complete byte buffer; no body borrows escape a send.
pub struct HttpClient {
pub:
	send fn (HttpRequest) !HttpResponse @[required]
}

// Replacement decoding matches String::from_utf8_lossy for diagnostic bodies.
fn utf8_lossy(bytes &[]u8) string {
	mut result := []u8{cap: bytes.len}
	mut i := 0
	for i < bytes.len {
		byte := (*bytes)[i]
		if byte < 0x80 { result << byte; i++; continue }
		count := if byte >= 0xc2 && byte <= 0xdf { 2 }
			else if byte >= 0xe0 && byte <= 0xef { 3 }
			else if byte >= 0xf0 && byte <= 0xf4 { 4 } else { 0 }
		mut valid := count > 0
		mut consumed := 1
		for j in 1 .. count {
			if i + j >= bytes.len { valid = false; break }
			current := (*bytes)[i + j]
			if current < 0x80 || current > 0xbf || (j == 1 && ((byte == 0xe0 && current < 0xa0) || (byte == 0xed && current > 0x9f) || (byte == 0xf0 && current < 0x90) || (byte == 0xf4 && current > 0x8f))) {
				valid = false; break
			}
			consumed++
		}
		if valid {
			for j in 0 .. count { result << (*bytes)[i + j] }
			i += count
		} else { result << [u8(0xef), 0xbf, 0xbd]; i += consumed }
	}
	return result.bytestr()
}
