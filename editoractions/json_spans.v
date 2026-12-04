// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

import json2

// JSON token spans preserve exact integer spelling. Object decoding below
// keeps the last duplicate key, matching serde_json::Value before Action::build.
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

fn json_string_end(source &string, offset int) !int {
	if offset >= source.len || (*source)[offset] != u8(34) { return error('expected JSON string') }
	mut index := offset + 1
	for index < source.len {
		match (*source)[index] {
			34 { return index + 1 }
			92 { index += 2 }
			else { index++ }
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

