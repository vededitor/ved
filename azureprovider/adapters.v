module azureprovider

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
pub struct PullRequest { pub: number u32; url Url }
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

fn encode_component(text &string) string {
	mut output := []u8{cap: text.len}
	hex := '0123456789ABCDEF'
	for byte in text.bytes() {
		if (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || (byte >= `0` && byte <= `9`) || byte in [`-`, `_`, `.`, `~`] {
			output << byte
		} else { output << `%`; output << hex[byte >> 4]; output << hex[byte & 15] }
	}
	return output.bytestr()
}

fn with_query(url &Url, query &string) Url {
	mut parsed := urllib.parse(url.text.clone()) or { panic(err) }
	mut output := []u8{cap: query.len}
	hex := '0123456789ABCDEF'
	for byte in query.bytes() {
		if byte <= 32 || byte >= 127 || byte in [`"`, `#`, `<`, `>`, `'`] {
			output << `%`; output << hex[byte >> 4]; output << hex[byte & 15]
		} else { output << byte }
	}
	parsed.raw_query = output.bytestr()
	return Url{text: parsed.str()}
}
