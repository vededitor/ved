// SPDX-License-Identifier: GPL-3.0-or-later
module gitblame

fn unicode_whitespace(r rune) bool {
	return (r >= 9 && r <= 13) || r in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (r >= 0x2000 && r <= 0x200a)
}
fn unicode_fields(text &string) []string {
	mut result := []string{}
	mut word := []rune{}
	for r in text.runes() {
		if unicode_whitespace(r) {
			if word.len > 0 { result << word.clone().string(); word.clear() }
		} else { word << r }
	}
	if word.len > 0 { result << word.clone().string() }
	return result
}
fn unicode_trim(text &string) string {
	runes := text.runes()
	mut start, mut end := 0, runes.len
	for start < end && unicode_whitespace(runes[start]) { start++ }
	for end > start && unicode_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}
fn parse_unsigned(text &string, limit u64) !u64 {
	mut i := if text.len > 0 && (*text)[0] == `+` { 1 } else { 0 }
	if i == text.len { return error('cannot parse integer from empty string') }
	mut value := u64(0)
	for i < text.len {
		byte := (*text)[i]
		if byte < `0` || byte > `9` { return error('invalid digit found in string') }
		digit := u64(byte - `0`)
		if value > (limit - digit) / 10 { return error('number too large to fit in target type') }
		value = value * 10 + digit
		i++
	}
	return value
}
fn parse_signed(text &string) !i64 {
	negative := text.len > 0 && (*text)[0] == `-`
	if negative {
		if text.len > 1 && (*text)[1] == `+` { return error('invalid digit found in string') }
		value := parse_unsigned(&text[1..], u64(max_i64) + 1)!
		return if value == u64(max_i64) + 1 { min_i64 } else { -i64(value) }
	}
	return i64(parse_unsigned(text, u64(max_i64))!)
}

pub fn unquote_git_path(value &string) string {
	if value.len < 2 || !value.starts_with('"') || !value.ends_with('"') { return value.clone() }
	mut bytes := []u8{cap: value.len - 2}
	mut i := 1
	end := value.len - 1
	for i < end {
		byte := (*value)[i]
		i++
		if byte != `\\` { bytes << byte; continue }
		if i == end { break }
		next := (*value)[i]
		i++
		match next {
			`a` { bytes << u8(7) } `b` { bytes << u8(8) } `f` { bytes << u8(12) }
			`n` { bytes << u8(10) } `r` { bytes << u8(13) } `t` { bytes << u8(9) } `v` { bytes << u8(11) }
			else {
				if next >= `0` && next <= `7` {
					mut octal := u32(next - `0`)
					for _ in 0..2 {
						if i == end { break }
						digit := (*value)[i]
						if digit < `0` || digit > `7` || octal * 8 + u32(digit - `0`) > 255 { break }
						octal = octal * 8 + u32(digit - `0`)
						i++
					}
					bytes << u8(octal)
				} else { bytes << next }
			}
		}
	}
	return lossy_utf8(&bytes)
}

// Algorithm shared with editorpersistence; invalid UTF-8 prefixes use Rust's
// replacement grouping, including incomplete multi-byte sequences at EOF.
fn lossy_utf8(raw &[]u8) string {
	mut bytes := []u8{}
	mut i := 0
	for i < raw.len {
		first := raw[i]
		if first < 0x80 { bytes << first; i++; continue }
		width := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		if width == 0 { bytes << [u8(0xef), 0xbf, 0xbd]; i++; continue }
		mut valid := 1
		for valid < width && i + valid < raw.len {
			byte := raw[i + valid]
			minimum := if valid == 1 && first == 0xe0 { u8(0xa0) } else if valid == 1 && first == 0xf0 { u8(0x90) } else { u8(0x80) }
			maximum := if valid == 1 && first == 0xed { u8(0x9f) } else if valid == 1 && first == 0xf4 { u8(0x8f) } else { u8(0xbf) }
			if byte < minimum || byte > maximum { break }
			valid++
		}
		if valid == width { bytes << raw[i..i + width] } else { bytes << [u8(0xef), 0xbf, 0xbd] }
		i += valid
	}
	return bytes.bytestr()
}
