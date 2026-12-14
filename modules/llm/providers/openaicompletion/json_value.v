// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

import json2

pub fn parse_json(text &string) !JsonValue {
	value := json2.decode[json2.Any](text.clone())!
	return JsonValue{ json_text: canonical_json(&value) }
}

fn canonical_json(value &json2.Any) string {
	match value {
		map[string]json2.Any {
			mut fields := map[string]string{}
			for key, item in value { fields[key.clone()] = canonical_json(&item) }
			return json_object(&fields)
		}
		[]json2.Any {
			mut pieces := []string{cap: value.len}
			for item in value { pieces << canonical_json(&item) }
			return '[' + pieces.join(',') + ']'
		}
		else { return value.json_str() }
	}
}

fn quoted(value &string) string {
	encoded := json2.Any(value.clone())
	return encoded.json_str()
}

fn json_object(fields &map[string]string) string {
	mut keys := fields.keys()
	keys.sort()
	mut pieces := []string{cap: keys.len}
	for key in keys {
		value := fields[key].clone()
		pieces << quoted(&key) + ':' + value
	}
	return '{' + pieces.join(',') + '}'
}

fn json_array(items &[]string) string { return '[' + items.join(',') + ']' }

pub fn json_value_object(value &JsonValue) !map[string]JsonValue {
	parsed := json2.decode[json2.Any](value.json_text.clone())!
	if parsed is map[string]json2.Any {
		mut result := map[string]JsonValue{}
		for key, item in parsed {
			result[key.clone()] = JsonValue{ json_text: canonical_json(&item) }
		}
		return result
	}
	return error('expected JSON object')
}

pub fn json_value_array(value &JsonValue) ![]JsonValue {
	parsed := json2.decode[json2.Any](value.json_text.clone())!
	if parsed is []json2.Any {
		mut result := []JsonValue{cap: parsed.len}
		for item in parsed { result << JsonValue{ json_text: canonical_json(&item) } }
		return result
	}
	return error('expected JSON array')
}

pub fn json_value_as_string(value &JsonValue) ?string {
	parsed := json2.decode[json2.Any](value.json_text.clone()) or { return none }
	if parsed is string { return parsed.clone() }
	return none
}

pub fn json_value_as_u64(value &JsonValue) ?u64 {
	parsed := json2.decode[json2.Any](value.json_text.clone()) or { return none }
	match parsed {
		u64 { return parsed }
		i64 {
			if parsed >= 0 { return u64(parsed) }
		}
		int {
			if parsed >= 0 { return u64(parsed) }
		}
		else {}
	}
	return none
}

pub fn json_value_is_null(value &JsonValue) bool { return value.json_text == 'null' }

fn raw_json_array(values &[]JsonValue) string {
	mut parts := []string{cap: values.len}
	for value in values { parts << value.json_text.clone() }
	return json_array(&parts)
}

fn string_json_array(values &[]string) string {
	mut parts := []string{cap: values.len}
	for value in values { parts << quoted(value) }
	return json_array(&parts)
}

fn add_optional_string(mut fields map[string]string, key string, value ?string) {
	if present := owned_optional(value) {
		fields[key] = quoted(&present)
	}
}

fn add_optional_u64(mut fields map[string]string, key string, value ?u64) {
	if present := value { fields[key] = present.str() }
}

fn add_optional_f32(mut fields map[string]string, key string, value ?f32) {
	if present := value { fields[key] = present.str() }
}

fn add_optional_bool(mut fields map[string]string, key string, value ?bool) {
	if present := value { fields[key] = present.str() }
}

// Rust str::trim and char::is_whitespace use Unicode White_Space, not an
// ASCII-only trim. These code points are the pinned Rust property's full set.
fn rust_whitespace(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028,
		0x2029, 0x202f, 0x205f, 0x3000] || (value >= 0x2000 && value <= 0x200a)
}

fn is_blank(value &string) bool {
	for ch in value.runes() { if !rust_whitespace(ch) { return false } }
	return true
}

fn rust_trim(value &string) string {
	characters := value.runes()
	mut first := 0
	mut last := characters.len
	for first < last && rust_whitespace(characters[first]) { first++ }
	for last > first && rust_whitespace(characters[last - 1]) { last-- }
	return characters[first..last].string()
}

fn quoted_owned(value string) string { return quoted(&value) }

fn json_field(fields &map[string]JsonValue, key string) ?JsonValue {
	if key in fields { return fields[key].clone() }
	return none
}
