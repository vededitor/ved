// SPDX-License-Identifier: GPL-3.0-or-later
module agentskills

import net
import net.urllib

// The source depends on url 2.5.8. Its non-special URL parser is needed here:
// Go-style URL parsing has different whitespace, port and percent-error rules.
// Contract references:
// https://github.com/servo/rust-url/blob/v2.5.8/url/src/parser.rs
// https://github.com/servo/rust-url/blob/v2.5.8/url/src/host.rs
struct SkillShareUrl {
	scheme    string
	host      string
	raw_query string
}

fn (url &SkillShareUrl) hostname() string {
	return url.host.clone()
}

// Rust's Input first trims C0 controls and space at the two ends, then ignores
// ASCII tab, carriage return and line feed while reading every URL component.
fn normalized_share_url_input(link &string) string {
	mut start := 0
	mut end := link.len
	for start < end && (*link)[start] <= 0x20 { start++ }
	for end > start && (*link)[end - 1] <= 0x20 { end-- }
	mut bytes := []u8{cap: end - start}
	for index in start .. end {
		byte := (*link)[index]
		if byte !in [u8(9), 10, 13] { bytes << byte }
	}
	return bytes.bytestr()
}

fn share_url_ascii_alpha(byte u8) bool {
	return (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`)
}

fn share_url_query(input &string, from int) string {
	mut start := from
	for start < input.len {
		if (*input)[start] == `#` { return ''.to_owned() }
		if (*input)[start] == `?` {
			mut end := start + 1
			for end < input.len && (*input)[end] != `#` { end++ }
			// Query serialization percent-encodes controls, spaces and Unicode;
			// query_pairs immediately decodes them back. Keeping these bytes
			// directly preserves the form-decoded key/value pairs, including
			// malformed percent escapes and the first matching data parameter.
			return input[start + 1..end].clone()
		}
		start++
	}
	return ''.to_owned()
}

// Port parsing stops at a path/query/fragment delimiter and rejects an
// accumulated value above u16::MAX immediately. Leading zeroes and an empty
// port remain valid. Rust also treats a backslash as a port terminator for
// non-special schemes, although it is forbidden in their opaque hostname.
fn share_url_port_end(input &string, from int) !int {
	mut index := from
	mut port := u32(0)
	for index < input.len {
		byte := (*input)[index]
		if byte >= `0` && byte <= `9` {
			port = port * 10 + u32(byte - `0`)
			if port > 65535 { return error('invalid port number') }
			index++
		} else if byte in [`/`, `\\`, `?`, `#`] {
			break
		} else {
			return error('invalid port number')
		}
	}
	return index
}

fn validate_share_url_opaque_host(host &string) ! {
	if host.starts_with('[') {
		if !host.ends_with(']') { return error('invalid IPv6 address') }
		address := host[1..host.len - 1]
		// V's RFC 4291 parser accepts leading-zero IPv4 octets; the URL
		// parser's embedded IPv4 grammar rejects them explicitly.
		if address.contains('.') {
			start := (address.last_index(':') or { -1 }) + 1
			for octet in address[start..].split('.') {
				if octet.len > 1 && octet[0] == `0` { return error('invalid IPv6 address') }
			}
		}
		_ := net.canonical_ipv6(address.clone()) or { return error('invalid IPv6 address') }
		return
	}
	for byte in host.bytes() {
		if byte in [u8(0), 9, 10, 13, 32, `#`, `/`, `:`, `<`, `>`, `?`, `@`, `[`, `\\`, `]`, `^`,
			`|`] {
			return error('invalid domain character')
		}
	}
	// Non-special hosts are opaque: case and percent-escape spelling remain
	// significant. Percent-encoding their other controls cannot turn a host
	// into "skill", so their original spelling suffices for the local check.
}

fn parse_skill_share_url(link &string) !SkillShareUrl {
	input := normalized_share_url_input(link)
	scheme_end := input.index(':') or { return error('relative URL without a base') }
	if scheme_end == 0 || !share_url_ascii_alpha(input[0]) {
		return error('relative URL without a base')
	}
	for byte in input[..scheme_end].bytes() {
		if !share_url_ascii_alpha(byte) && !(byte >= `0` && byte <= `9`) && byte !in [
			`+`,
			`-`,
			`.`,
		] {
			return error('relative URL without a base')
		}
	}
	scheme := input[..scheme_end].to_lower()
	if scheme in ['http', 'https', 'ws', 'wss', 'ftp', 'file'] {
		// These schemes can never pass the source's zed-scheme check. Keep
		// their existing external parser validation, without exposing an
		// unretained view of the standard library URL's internal strings.
		_ := urllib.parse(input.clone())!
		return SkillShareUrl{ scheme: scheme }
	}
	authority_start := scheme_end + 3
	if !input[scheme_end + 1..].starts_with('//') {
		return SkillShareUrl{ scheme: scheme }
	}
	mut authority_end := authority_start
	mut last_at := -1
	for authority_end < input.len && input[authority_end] !in [`/`, `?`, `#`] {
		if input[authority_end] == `@` { last_at = authority_end }
		authority_end++
	}
	mut host_start := authority_start
	mut has_credentials := false
	if last_at >= 0 {
		host_start = last_at + 1
		userinfo := &input[authority_start..last_at]
		has_credentials = userinfo.len > 0 && *userinfo != ':'
		if last_at == authority_start && host_start == authority_end && authority_end < input.len {
			return error('empty host')
		}
	}
	mut host_end := host_start
	mut inside_brackets := false
	for host_end < authority_end {
		byte := input[host_end]
		if byte == `:` && !inside_brackets { break }
		if byte == `[` { inside_brackets = true }
		if byte == `]` { inside_brackets = false }
		host_end++
	}
	host := &input[host_start..host_end]
	validate_share_url_opaque_host(host)!
	mut path_start := host_end
	if host_end < input.len && input[host_end] == `:` {
		if host.len == 0 { return error('empty host') }
		path_start = share_url_port_end(&input, host_end + 1)!
	}
	if host.len == 0 && has_credentials { return error('empty host') }
	return SkillShareUrl{ scheme: scheme, host: host.clone(), raw_query: share_url_query(&input, path_start) }
}
