// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

import json2
import strconv

pub fn parse_json(text &string) !JsonValue {
	value := json2.decode[json2.Any](text.clone())!
	return JsonValue{ text: canonical_json(&value) }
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
	for key in keys { pieces << quoted(&key) + ':' + fields[key] }
	return '{' + pieces.join(',') + '}'
}

pub fn (value &JsonValue) object() !map[string]JsonValue {
	parsed := json2.decode[json2.Any](value.text.clone())!
	if parsed is map[string]json2.Any {
		mut result := map[string]JsonValue{}
		for key, item in parsed { result[key.clone()] = JsonValue{ text: canonical_json(&item) } }
		return result
	}
	return error('expected JSON object')
}

pub fn (value &JsonValue) array() ![]JsonValue {
	parsed := json2.decode[json2.Any](value.text.clone())!
	if parsed is []json2.Any {
		mut result := []JsonValue{cap: parsed.len}
		for item in parsed { result << JsonValue{ text: canonical_json(&item) } }
		return result
	}
	return error('expected JSON array')
}

pub fn (value &JsonValue) as_string() ?string {
	parsed := json2.decode[json2.Any](value.text.clone()) or { return none }
	if parsed is string { return parsed.clone() }
	return none
}

pub fn (value &JsonValue) as_u64() ?u64 {
	if value.text.len == 0 { return none }
	for c in value.text.bytes() { if c < `0` || c > `9` { return none } }
	limit := '18446744073709551615'
	if value.text.len > limit.len || (value.text.len == limit.len && value.text > limit) {
		return none
	}
	return strconv.parse_uint(value.text, 10, 64) or { return none }
}

pub fn (value &JsonValue) is_null() bool { return value.text == 'null' }

fn json_array(items &[]JsonValue) JsonValue {
	mut pieces := []string{cap: items.len}
	for item in items { pieces << item.text.clone() }
	return JsonValue{ text: '[' + pieces.join(',') + ']' }
}

fn json_fields(items &map[string]JsonValue) JsonValue {
	mut pieces := map[string]string{}
	for key, value in items { pieces[key.clone()] = value.text.clone() }
	return JsonValue{ text: json_object(&pieces) }
}

fn field(fields &map[string]JsonValue, key string) ?JsonValue {
	if key in fields { return fields[key].clone() }
	return none
}

fn optional_string(fields &map[string]JsonValue, key string) !OptionalString {
	value := field(fields, key.clone()) or { return OptionalString{} }
	if value.is_null() { return OptionalString{} }
	text := value.as_string() or { return error('expected string for ${key}') }
	return OptionalString{ value: text }
}

fn required_string(fields &map[string]JsonValue, key string) !string {
	value := optional_string(fields, key.clone())!
	return value.value or { return error('missing required string ${key}') }
}

fn optional_u64(fields &map[string]JsonValue, key string) !OptionalIndex {
	value := field(fields, key.clone()) or { return OptionalIndex{} }
	if value.is_null() { return OptionalIndex{} }
	index := value.as_u64() or { return error('expected unsigned integer for ${key}') }
	return OptionalIndex{ value: index }
}

fn copy_option(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn encode_option(value ?string) string {
	if text := value { return quoted(&text) }
	return 'null'
}

// Extracting an optional owned payload through a borrowed parent makes a fresh
// owner at this call boundary. The original optional field remains usable.
fn owned_option[T](value ?T) ?T { return value }
