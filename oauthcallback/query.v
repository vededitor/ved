// SPDX-License-Identifier: GPL-3.0-or-later
module oauthcallback

// Empty duplicates never erase a value; the last nonempty duplicate wins.
// OAuth errors take precedence over missing code/state, just as upstream.
pub fn parse_query(query &string) !OAuthCallbackParams {
	mut code := ''.to_owned()
	mut state := ''.to_owned()
	mut failure := ''.to_owned()
	mut description := ''.to_owned()
	for pair in query.split('&') {
		if pair.len == 0 { continue }
		separator := pair.index('=') or { pair.len }
		key_text := pair[..separator]
		value_text := if separator < pair.len { pair[separator + 1..] } else { ''.to_owned() }
		key := form_decode(&key_text)
		value := form_decode(&value_text)
		if value.len == 0 { continue }
		match key {
			'code' { code = value }
			'state' { state = value }
			'error' { failure = value }
			'error_description' { description = value }
			else {}
		}
	}
	detail := if description.len == 0 { 'no description'.to_owned() } else { description.clone() }
	if failure.len > 0 { return error('OAuth authorization failed: ${failure} (${detail})') }
	if code.len == 0 { return error("missing 'code' parameter in OAuth callback") }
	if state.len == 0 { return error("missing 'state' parameter in OAuth callback") }
	return OAuthCallbackParams{code: code, state: state}
}

fn hex_value(byte u8) int {
	if byte >= `0` && byte <= `9` { return int(byte - `0`) }
	if byte >= `a` && byte <= `f` { return int(byte - `a`) + 10 }
	if byte >= `A` && byte <= `F` { return int(byte - `A`) + 10 }
	return -1
}

// WHATWG form decoding preserves malformed percent escapes and converts invalid
// UTF-8 sequences using the same maximal valid prefix rule as Rust from_utf8_lossy.
fn form_decode(text &string) string {
	mut bytes := []u8{cap: text.len}
	mut i := 0
	for i < text.len {
		byte := (*text)[i]
		if byte == `+` { bytes << u8(` `); i++; continue }
		if byte == `%` && i + 2 < text.len {
			high := hex_value((*text)[i + 1]); low := hex_value((*text)[i + 2])
			if high >= 0 && low >= 0 { bytes << u8(high * 16 + low); i += 3; continue }
		}
		bytes << byte; i++
	}
	mut result := []u8{cap: bytes.len}
	i = 0
	for i < bytes.len {
		first := bytes[i]
		if first < 0x80 { result << first; i++; continue }
		width := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		mut prefix := 1
		mut valid := width > 0
		if width > 0 {
			for position in 1 .. width {
				if i + position >= bytes.len { valid = false; break }
				byte := bytes[i + position]
				mut continuation := byte >= 0x80 && byte <= 0xbf
				if position == 1 {
					if first == 0xe0 { continuation = byte >= 0xa0 && byte <= 0xbf }
					if first == 0xed { continuation = byte >= 0x80 && byte <= 0x9f }
					if first == 0xf0 { continuation = byte >= 0x90 && byte <= 0xbf }
					if first == 0xf4 { continuation = byte >= 0x80 && byte <= 0x8f }
				}
				if !continuation { valid = false; break }
				prefix++
			}
		}
		if valid { for j in 0 .. width { result << bytes[i + j] }; i += width }
		else { result << [u8(0xef), 0xbf, 0xbd]; i += prefix }
	}
	return result.bytestr()
}

pub fn html_escape(input &string) string {
	mut output := []u8{cap: input.len}
	for ch in input.bytes() {
		match ch {
			`&` { output << '&amp;'.bytes() }
			`<` { output << '&lt;'.bytes() }
			`>` { output << '&gt;'.bytes() }
			`"` { output << '&quot;'.bytes() }
			`'` { output << '&#x27;'.bytes() }
			else { output << ch }
		}
	}
	return output.bytestr()
}
