// SPDX-License-Identifier: GPL-3.0-or-later
module filterlanguages

import encoding.utf8

// Validating adapter reused from themecontent/json_spans.v. It keeps serde_json
// rejection of raw controls/unpaired UTF-16 surrogates before V json2 decoding.
struct JsonSpan {
	start int
	end   int
}

fn json_skip_space(source &string, offset int) int {
	mut index := offset
	for index < source.len && (*source)[index] in [u8(9), 10, 13, 32] { index++ }
	return index
}

// JSON strings permit escaped controls and paired UTF-16 surrogates only.
// Validate before json2 decoding, whose current strict decoder accepts some
// raw controls and does not check the upper bound of a trailing surrogate.
fn json_hex_quad(source &string, offset int) !u32 {
	if offset + 4 > source.len { return error('incomplete JSON Unicode escape') }
	mut value := u32(0)
	for index in offset .. offset + 4 {
		byte := (*source)[index]
		digit := if byte >= `0` && byte <= `9` {
			u32(byte - `0`)
		} else if byte >= `a` && byte <= `f` {
			u32(byte - `a` + 10)
		} else if byte >= `A` && byte <= `F` {
			u32(byte - `A` + 10)
		} else {
			return error('JSON Unicode escape requires four hex digits')
		}
		value = value * 16 + digit
	}
	return value
}

fn json_string_end(source &string, offset int) !int {
	if offset >= source.len || (*source)[offset] != u8(34) { return error('expected JSON string') }
	mut index := offset + 1
	for index < source.len {
		byte := (*source)[index]
		if byte == u8(34) { return index + 1 }
		if byte < 0x20 { return error('unescaped control byte in JSON string') }
		if byte != u8(92) {
			index++
			continue
		}
		if index + 1 >= source.len { return error('incomplete JSON escape') }
		escape := (*source)[index + 1]
		if escape in [u8(34), 92, 47, 98, 102, 110, 114, 116] {
			index += 2
			continue
		}
		if escape != `u` { return error('invalid JSON escape') }
		first := json_hex_quad(source, index + 2)!
		index += 6
		if first >= 0xd800 && first <= 0xdbff {
			if index + 6 > source.len || (*source)[index] != u8(92) || (*source)[index + 1] != `u` {
				return error('expected low surrogate after JSON high surrogate')
			}
			second := json_hex_quad(source, index + 2)!
			if second < 0xdc00 || second > 0xdfff { return error('invalid JSON low surrogate') }
			index += 6
		} else if first >= 0xdc00 && first <= 0xdfff {
			return error('unpaired JSON low surrogate')
		}
	}
	return error('unterminated JSON string')
}

fn json_value_end(source &string, offset int, depth int) !int {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	mut index := json_skip_space(source, offset)
	if index >= source.len { return error('expected JSON value') }
	if (*source)[index] == u8(34) { return json_string_end(source, index) }
	if (*source)[index] == u8(123) {
		index = json_skip_space(source, index + 1)
		if index < source.len && (*source)[index] == u8(125) { return index + 1 }
		for {
			index = json_skip_space(source, json_string_end(source, index)!)
			if index >= source.len || (*source)[index] != u8(58) {
				return error('expected JSON colon')
			}
			index = json_skip_space(source, json_value_end(source, index + 1, depth + 1)!)
			if index >= source.len { return error('unterminated JSON object') }
			if (*source)[index] == u8(125) { return index + 1 }
			if (*source)[index] != u8(44) { return error('expected JSON comma') }
			index = json_skip_space(source, index + 1)
		}
	}
	if (*source)[index] == u8(91) {
		index = json_skip_space(source, index + 1)
		if index < source.len && (*source)[index] == u8(93) { return index + 1 }
		for {
			index = json_skip_space(source, json_value_end(source, index, depth + 1)!)
			if index >= source.len { return error('unterminated JSON array') }
			if (*source)[index] == u8(93) { return index + 1 }
			if (*source)[index] != u8(44) { return error('expected JSON comma') }
			index = json_skip_space(source, index + 1)
		}
	}
	start := index
	for index < source.len && (*source)[index] !in [u8(9), 10, 13, 32, 44, 93, 125] { index++ }
	if index == start { return error('expected JSON scalar') }
	value := (*source)[start..index]
	if value !in ['true', 'false', 'null'] && !valid_json_number(&value) {
		return error('invalid JSON scalar')
	}
	return index
}

fn json_root_span(source &string) !JsonSpan {
	if !utf8.validate_str(*source) { return error('JSON input must be valid UTF-8') }
	start := json_skip_space(source, 0)
	end := json_value_end(source, start, 0)!
	if json_skip_space(source, end) != source.len { return error('trailing JSON input') }
	return JsonSpan{ start: start, end: end }
}

fn valid_json_number(value &string) bool {
	mut index := 0
	if value.len == 0 { return false }
	if (*value)[index] == `-` { index++ }
	if index >= value.len { return false }
	if (*value)[index] == `0` {
		index++
	} else {
		if (*value)[index] < `1` || (*value)[index] > `9` { return false }
		for index < value.len && (*value)[index] >= `0` && (*value)[index] <= `9` { index++ }
	}
	if index < value.len && (*value)[index] == `.` {
		index++
		start := index
		for index < value.len && (*value)[index] >= `0` && (*value)[index] <= `9` { index++ }
		if index == start { return false }
	}
	if index < value.len && (*value)[index] in [u8(`e`), `E`] {
		index++
		if index < value.len && (*value)[index] in [u8(`+`), `-`] { index++ }
		start := index
		for index < value.len && (*value)[index] >= `0` && (*value)[index] <= `9` { index++ }
		if index == start { return false }
	}
	return index == value.len
}
