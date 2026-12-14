// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

import encoding.utf8

fn valid_utf8(value &string) bool { return utf8.validate_str(*value) }

// Match Rust's maximal valid prefix replacement for malformed UTF-8, including
// a single replacement for a truncated multibyte prefix. Paths remain byte
// preserving until a Rust display/to_string_lossy boundary requires this copy.
fn lossy(value &string) string {
	mut output := []u8{cap: value.len}
	mut at := 0
	for at < value.len {
		first := (*value)[at]
		if first < 0x80 {
			output << first
			at++
			continue
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			output << [u8(0xef), 0xbf, 0xbd]
			at++
			continue
		}
		mut consumed := 1
		mut valid := true
		for index in 1 .. width {
			if at + index >= value.len {
				valid = false
				break
			}
			next := (*value)[at + index]
			if next & 0xc0 != 0x80 {
				valid = false
				break
			}
			if index == 1 && ((first == 0xe0 && next < 0xa0) || (first == 0xed && next >= 0xa0) || (first == 0xf0 && next < 0x90) || (first == 0xf4 && next > 0x8f)) {
				valid = false
				break
			}
			consumed++
		}
		if valid {
			for index in 0 .. width { output << (*value)[at + index] }
			at += width
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
			at += consumed
		}
	}
	return output.bytestr()
}

fn join_component(parent &string, child &string) string {
	if parent.len == 0 { return child.clone() }
	if parent.ends_with('/') { return '${*parent}${*child}' }
	return '${*parent}/${*child}'
}

fn clone_strings(values &[]string) []string {
	mut result := []string{cap: values.len}
	for i := 0; i < values.len; i++ { result << (*values)[i].clone() }
	return result
}

fn rust_whitespace(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028,
		0x2029, 0x202f, 0x205f, 0x3000] || (value >= 0x2000 && value <= 0x200a)
}

fn trim_rust_whitespace(value string) string {
	text := OwnedText{ value: value }
	defer { drop_owned(text) }
	runes := text.value.runes()
	defer { drop_owned(runes) }
	mut first := 0
	mut last := runes.len
	for first < last && rust_whitespace(runes[first]) { first++ }
	for last > first && rust_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

fn parse_unsigned(value &string, limit u64, context string) !u64 {
	defer { drop_owned(context) }
	mut at := 0
	if value.len > 0 && (*value)[0] == `+` { at = 1 }
	if at == value.len { return error(context) }
	mut number := u64(0)
	for at < value.len {
		byte := (*value)[at]
		if byte < `0` || byte > `9` { return error(context) }
		digit := u64(byte - `0`)
		if number > (limit - digit) / 10 { return error(context) }
		number = number * 10 + digit
		at++
	}
	return number
}
