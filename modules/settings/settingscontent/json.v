// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

import json2
import math
import strconv
import modules.settings.settingsjson

struct DecodeContext {
mut:
	recover bool
	issues  []string
}

fn quote_text(text &string) string { return json2.encode(*text) }

fn raw_fields(members &[]JsonMember) map[string]JsonSpan {
	mut result := map[string]JsonSpan{}
	for member in members { result[member.name.clone()] = member.value }
	return result
}

fn object_without(source &string, members &[]JsonMember, keys &[]string) string {
	mut result := []string{}
	for member in members {
		if member.name !in keys {
			result << quote_text(&member.name) + ':' + (*source)[member.value.start..member.value.end]
		}
	}
	return '{' + result.join(',') + '}'
}

fn combine_objects(first &string, second &string) string {
	mut fields := []string{}
	if first.len > 2 { fields << (*first)[1..first.len - 1] }
	if second.len > 2 { fields << (*second)[1..second.len - 1] }
	return '{' + fields.join(',') + '}'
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
	raw := (*source)[span.start..span.end]
	if first == `"` {
		_ = json2.decode[string](raw, strict: true)!
		return
	}
	if raw in ['null', 'true', 'false'] { return }
	_ = json2.decode[JsonNumber](raw, strict: true)!
}

struct JsonNumber {
mut:
	raw string
}

fn (mut number JsonNumber) from_json_number(raw string) ! {
	value := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(value, 0) || math.is_nan(value) {
		return error('JSON number exceeds finite range')
	}
	number.raw = raw
}

fn normalize_json(source &string) !string {
	json_validate(source)!
	parsed := settingsjson.parse_json(source, false)!
	return parsed.str()
}

fn string_from_json(source &string) !string { return json2.decode[string](*source, strict: true)! }

fn bool_from_json(source &string) !bool {
	return match *source {
		'true' { true }
		'false' { false }
		else { return error('expected boolean') }
	}
}

fn parse_rust_u64(source &string) !u64 {
	text := if source.starts_with('+') { (*source)[1..] } else { source.clone() }
	if text.len == 0 { return error('expected unsigned integer') }
	for byte in text.bytes() {
		if byte < `0` || byte > `9` { return error('expected unsigned integer') }
	}
	return strconv.parse_uint(text, 10, 64)!
}

fn u64_from_json(source &string) !u64 {
	if source.starts_with('+') { return error('expected unsigned JSON integer') }
	return parse_rust_u64(source)!
}

fn u16_from_json(source &string) !u16 {
	value := u64_from_json(source)!
	if value > 65535 { return error('integer exceeds u16') }
	return u16(value)
}

fn string_map_from_json(source &string) !map[string]string {
	mut result := map[string]string{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := (*source)[member.value.start..member.value.end]
		result[member.name.clone()] = string_from_json(&raw)!
	}
	return result
}

fn string_map_to_json(value &map[string]string, sorted bool) string {
	mut keys := value.keys()
	if sorted { keys.sort() }
	mut result := []string{}
	for key in keys { result << quote_text(&key) + ':' + json2.encode((*value)[key]) }
	return '{' + result.join(',') + '}'
}

fn shared_string_map_from_json(source &string) !SharedStringMap {
	mut result := SharedStringMap{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := (*source)[member.value.start..member.value.end]
		text := string_from_json(&raw)!
		item := shared_string(text)
		key := member.name.clone()
		result.insert(key, item)
	}
	return result
}

pub fn (value &SharedStringMap) to_json() string {
	mut result := []string{}
	for key, text in &value.values { result << quote_text(&key) + ':' + quote_text(text.as_ref()) }
	return '{' + result.join(',') + '}'
}

// The recovering entrypoint uses Deserialize directly, consuming the first
// JSON value; the strict JSONC entrypoint checks the complete input instead.
fn first_jsonc_value(source &string) string {
	mut depth := 0
	mut quoted := false
	mut escaped := false
	mut line_comment := false
	mut block_comment := false
	mut start := -1
	mut index := 0
	for index < source.len {
		byte := (*source)[index]
		next := if index + 1 < source.len { (*source)[index + 1] } else { u8(0) }
		if line_comment {
			if byte == `\n` { line_comment = false }
			index++
			continue
		}
		if block_comment {
			if byte == `*` && next == `/` {
				block_comment = false
				index += 2
			} else {
				index++
			}
			continue
		}
		if quoted {
			if escaped {
				escaped = false
			} else if byte == `\\` {
				escaped = true
			} else if byte == `"` {
				quoted = false
			}
			index++
			continue
		}
		if byte == `/` && next == `/` {
			line_comment = true
			index += 2
			continue
		}
		if byte == `/` && next == `*` {
			block_comment = true
			index += 2
			continue
		}
		if start < 0 {
			if byte in [u8(32), 9, 10, 13] {
				index++
				continue
			}
			start = index
			if byte == `n` && source.len >= index + 4 && (*source)[index..index + 4] == 'null' {
				return (*source)[..index + 4]
			}
			if byte != `{` && byte != `[` { return source.clone() }
		}
		if byte == `"` { quoted = true }
		if byte == `{` || byte == `[` { depth++ }
		if byte == `}` || byte == `]` {
			depth--
			if depth == 0 { return (*source)[..index + 1] }
		}
		index++
	}
	return source.clone()
}

fn clean_jsonc(source &string, first_only bool) !string {
	text := if first_only { first_jsonc_value(source) } else { source.clone() }
	parsed := settingsjson.parse_json_with_comments(&text)!
	clean := parsed.str()
	json_validate(&clean)!
	return clean
}
