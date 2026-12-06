// SPDX-License-Identifier: GPL-3.0-or-later
module bitbucketprovider

import net.urllib
import os
import strings
import sync.arc

// Owned URL adapter for the missing Rust url crate boundary. URL construction
// validates an absolute scheme; all callers retain their borrowed source text.
pub struct Url implements IClone {
pub:
	text string
}

pub fn parse_url(text &string) !Url {
	mut parsed := urllib.parse(text.clone())!
	if parsed.scheme.len == 0 {
		return error('relative URL without a base')
	}
	parsed.scheme = parsed.scheme.to_lower()
	if parsed.host.len > 0 {
		parsed.host = parsed.host.to_lower()
		if parsed.path.len == 0 {
			parsed.path = '/'
		}
	}
	if parsed.scheme in ['https', 'http'] && parsed.host.len == 0 {
		return error('empty host')
	}
	return Url{ text: parsed.str() }
}

pub fn (url &Url) str() string {
	return url.text.clone()
}

fn (url &Url) host() ?string {
	parsed := urllib.parse(url.text.clone()) or { return none }
	if parsed.host.len == 0 {
		return none
	}
	return parsed.hostname()
}

fn (url &Url) join(relative &string) Url {
	parsed := urllib.parse(url.text.clone()) or { panic(err) }
	joined := parsed.parse(relative.clone()) or { panic(err) }
	return Url{ text: joined.str() }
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
	path      string
	selection ?LineSelection
}

// This boundary handles URL and scp-style Git remotes. Parsing is shared by the
// self-hosted detector and remote-owner/repository parser, as in the Rust module.
struct RemoteUrl {
	host string
	path string
}

fn parse_remote(text &string) !RemoteUrl {
	if text.contains('://') {
		parsed := urllib.parse(text.clone())!
		if parsed.host.len == 0 { return error('remote URL has no host') }
		return RemoteUrl{ host: parsed.hostname().to_lower(), path: parsed.escaped_path().trim_string_left('/') }
	}
	colon := text.index(':') or { return error('remote URL has no host') }
	prefix := (*text)[..colon]
	host := if at := prefix.last_index('@') {
		prefix[at + 1..].to_lower()
	} else {
		prefix.to_lower()
	}
	if host.len == 0 || host.contains('/') { return error('remote URL has no host') }
	return RemoteUrl{ host: host, path: (*text)[colon + 1..].trim_string_left('/') }
}

pub struct HttpRequest {
pub:
	url              string
	headers          map[string]string
	follow_redirects bool
}

pub struct HttpResponse {
pub:
	status int
	body   []u8
}

// Typed integration placeholder for the missing asynchronous HTTP runtime.
// The task retains the Arc; send executes only when the caller polls run().
pub struct HttpClient {
pub:
	send        fn (&HttpRequest) !HttpResponse = missing_http_send
	environment fn (&string) ?string            = process_environment
}

pub fn new_http_client(send fn (&HttpRequest) !HttpResponse) arc.Arc[HttpClient] {
	return arc.new(HttpClient{ send: send })
}

fn missing_http_send(_ &HttpRequest) !HttpResponse {
	return error('HTTP client is not connected')
}

fn process_environment(name &string) ?string {
	return os.getenv_opt(name.clone())
}

// Match String::from_utf8_lossy for the HTTP diagnostic. A malformed sequence
// replaces its valid prefix once; an invalid following byte is reconsidered.
fn lossy_utf8(data &[]u8) string {
	mut out := strings.new_builder(data.len)
	mut index := 0
	for index < data.len {
		lead := (*data)[index]
		if lead < 0x80 {
			out.write_u8(lead)
			index++
			continue
		}
		length := if lead >= 0xc2 && lead <= 0xdf {
			2
		} else if lead >= 0xe0 && lead <= 0xef {
			3
		} else if lead >= 0xf0 && lead <= 0xf4 {
			4
		} else {
			0
		}
		if length == 0 {
			out.write_string('\ufffd')
			index++
			continue
		}
		mut valid_prefix := 1
		for valid_prefix < length && index + valid_prefix < data.len {
			byte := (*data)[index + valid_prefix]
			if byte < 0x80 || byte > 0xbf { break }
			if valid_prefix == 1 && ((lead == 0xe0 && byte < 0xa0)
				|| (lead == 0xed && byte >= 0xa0) || (lead == 0xf0 && byte < 0x90)
				|| (lead == 0xf4 && byte >= 0x90)) {
				break
			}
			valid_prefix++
		}
		if valid_prefix == length {
			for offset in 0 .. length { out.write_u8((*data)[index + offset]) }
		} else {
			out.write_string('\ufffd')
		}
		index += valid_prefix
	}
	return out.str()
}

// Rust str::lines recognizes LF and CRLF; a bare CR remains in the line.
fn first_rust_line(text &string) ?string {
	if text.len == 0 { return none }
	if newline := text.index('\n') {
		end := if newline > 0 && (*text)[newline - 1] == `\r` { newline - 1 } else { newline }
		return (*text)[..end]
	}
	return text.clone()
}
