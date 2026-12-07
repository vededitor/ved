// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import json2
import encoding.utf8
import strconv
import math

// Inspect original JSON before map decoding loses duplicate member names.
// Serde rejects repeated known fields, but permits repeated ignored fields
// and HashMap keys. Spans retain positions without borrowing input storage.
struct JsonSpan {
	start int
	end   int
}

struct JsonMember {
	name  string
	value JsonSpan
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
	// Typed json2 decoding checks literal spellings and numeric ranges.
	return index
}

fn json_root_span(source &string) !JsonSpan {
	if !utf8.validate_str(*source) { return error('JSON input must be valid UTF-8') }
	start := json_skip_space(source, 0)
	end := json_value_end(source, start, 0)!
	if json_skip_space(source, end) != source.len { return error('trailing JSON input') }
	return JsonSpan{ start: start, end: end }
}

fn json_members(source &string, object JsonSpan) ![]JsonMember {
	if (*source)[object.start] != u8(123) { return error('expected JSON object') }
	mut members := []JsonMember{}
	mut index := json_skip_space(source, object.start + 1)
	if index < object.end && (*source)[index] == u8(125) { return members }
	for index < object.end {
		key_end := json_string_end(source, index)!
		raw_key := (*source)[index..key_end].clone()
		name := json2.decode[string](raw_key, strict: true)!
		index = json_skip_space(source, key_end)
		if index >= object.end || (*source)[index] != u8(58) { return error('expected JSON colon') }
		value_start := json_skip_space(source, index + 1)
		value_end := json_value_end(source, value_start, 0)!
		members << JsonMember{ name: name, value: JsonSpan{ start: value_start, end: value_end } }
		index = json_skip_space(source, value_end)
		if (*source)[index] == u8(125) { break }
		if (*source)[index] != u8(44) { return error('expected JSON comma') }
		index = json_skip_space(source, index + 1)
	}
	return members
}

fn json_array_spans(source &string, array JsonSpan) ![]JsonSpan {
	if (*source)[array.start] != u8(91) { return error('expected JSON array') }
	mut values := []JsonSpan{}
	mut index := json_skip_space(source, array.start + 1)
	if index < array.end && (*source)[index] == u8(93) { return values }
	for index < array.end {
		end := json_value_end(source, index, 0)!
		values << JsonSpan{ start: index, end: end }
		index = json_skip_space(source, end)
		if (*source)[index] == u8(93) { break }
		if (*source)[index] != u8(44) { return error('expected JSON comma') }
		index = json_skip_space(source, index + 1)
	}
	return values
}

fn reject_known_duplicates(members &[]JsonMember, known &[]string) ! {
	mut seen := map[string]bool{}
	for member in members {
		if member.name !in *known { continue }
		if member.name in seen { return error('duplicate field `${member.name}`') }
		seen[member.name.clone()] = true
	}
}

// Serde's derived structs also accept positional JSON arrays. Preserve raw
// field values while naming those positions, so nested duplicates remain visible.
fn json_struct_text(source &string, fields &[]string) !string {
	root := json_root_span(source)!
	if (*source)[root.start] == u8(123) { return (*source)[root.start..root.end].clone() }
	values := json_array_spans(source, root)!
	if values.len > fields.len { return error('too many positional struct fields') }
	mut members := []string{cap: values.len}
	for index, value in values {
		members << json2.encode((*fields)[index]) + ':' + (*source)[value.start..value.end]
	}
	return '{' + members.join(',') + '}'
}

// Reused lexical adapter from the existing themecontent translation.
struct JsonNumber {
mut:
	text string
}

fn (mut value JsonNumber) from_json_number(raw string) ! {
	number := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(number, 0) || math.is_nan(number) {
		return error('JSON number exceeds finite range')
	}
	value.text = raw
}

fn json_validate(source &string) ! { json_validate_span(source, json_root_span(source)!, 0)! }

fn json_validate_span(source &string, span JsonSpan, depth int) ! {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	first := (*source)[span.start]
	if first == `{` {
		for member in json_members(source, span)! {
			json_validate_span(source, member.value, depth + 1)!
		}
		return
	}
	if first == `[` {
		for child in json_array_spans(source, span)! {
			json_validate_span(source, child, depth + 1)!
		}
		return
	}
	raw := &(*source)[span.start..span.end]
	if first == `"` {
		_ = json2.decode[string](*raw, strict: true)!
		return
	}
	if *raw in ['null', 'true', 'false'] { return }
	_ = json2.decode[JsonNumber](*raw, strict: true)!
}
