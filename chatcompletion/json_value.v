// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

import json2
import math
import strconv

pub fn parse_json(text &string) !JsonValue {
	mut reader := JsonReader{ text: text.clone() }
	value := reader.value(0)!
	reader.finish()!
	return value
}

// json2.Any selects f64 for all numbers. Keep the original numeric token so
// integers above 2^53 remain exact and 1.0/1e0 remain non-integer wire values.
// Containers are decoded here so ordinary provider keys such as "_type" never
// become V sum-type discriminators. String and number syntax use json2's
// validators; only numbers use a custom decoder, without any numeric coercion.
struct JsonNumber implements IClone {
mut:
	text string
}

fn (mut number JsonNumber) from_json_number(raw string) ! {
	// serde_json also rejects numeric overflow outside its finite f64 range.
	parsed := strconv.atof64(raw, allow_extra_chars: false)!
	if math.f64_bits(parsed) & u64(0x7fffffffffffffff) == u64(0x7ff0000000000000) {
		return error('JSON number exceeds finite f64 range')
	}
	number.text = raw
}

struct JsonReader implements Owned {
	text string
mut:
	position int
}

fn (mut reader JsonReader) whitespace() {
	for reader.position < reader.text.len && reader.text[reader.position] in [` `, `\n`, `\r`,
		`\t`] {
		reader.position++
	}
}

fn (mut reader JsonReader) consume(expected u8) bool {
	reader.whitespace()
	if reader.position < reader.text.len && reader.text[reader.position] == expected {
		reader.position++
		return true
	}
	return false
}

fn (mut reader JsonReader) finish() ! {
	reader.whitespace()
	if reader.position != reader.text.len { return error('trailing data after JSON value') }
}

fn (mut reader JsonReader) string_value() !string {
	reader.whitespace()
	start := reader.position
	if !reader.consume(`"`) { return error('expected JSON string') }
	for reader.position < reader.text.len {
		ch := reader.text[reader.position]
		reader.position++
		if ch == `"` {
			return json2.decode[string](reader.text[start..reader.position].clone(), strict: true)
		}
		if ch == `\\` { reader.position++ }
	}
	return error('unterminated JSON string')
}

fn (mut reader JsonReader) object_value(depth int) !map[string]JsonValue {
	if !reader.consume(`{`) { return error('expected JSON object') }
	mut fields := map[string]JsonValue{}
	if !reader.consume(`}`) {
		for {
			key := reader.string_value()!
			if !reader.consume(`:`) { return error('expected colon after JSON object key') }
			fields[key] = reader.value(depth + 1)!
			if reader.consume(`}`) { break }
			if !reader.consume(`,`) { return error('expected comma between JSON object members') }
		}
	}
	return fields
}

fn (mut reader JsonReader) array_value(depth int) ![]JsonValue {
	if !reader.consume(`[`) { return error('expected JSON array') }
	mut items := []JsonValue{}
	if !reader.consume(`]`) {
		for {
			items << reader.value(depth + 1)!
			if reader.consume(`]`) { break }
			if !reader.consume(`,`) { return error('expected comma between JSON array elements') }
		}
	}
	return items
}

fn (mut reader JsonReader) value(depth int) !JsonValue {
	if depth >= 128 { return error('JSON recursion limit exceeded') }
	reader.whitespace()
	if reader.position >= reader.text.len { return error('expected JSON value') }
	match reader.text[reader.position] {
		`{` {
			fields := reader.object_value(depth)!
			return json_fields(&fields)
		}
		`[` {
			items := reader.array_value(depth)!
			return json_array(&items)
		}
		`"` {
			text := reader.string_value()!
			return JsonValue{ text: quoted(&text) }
		}
		else {
			start := reader.position
			for reader.position < reader.text.len && reader.text[reader.position] !in [
				` `,
				`\n`,
				`\r`,
				`\t`,
				`,`,
				`]`,
				`}`,
			] {
				reader.position++
			}
			token := reader.text[start..reader.position].clone()
			if token in ['true', 'false', 'null'] { return JsonValue{ text: token } }
			number := json2.decode[JsonNumber](token, strict: true)!
			return JsonValue{ text: number.text.clone() }
		}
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
	mut reader := JsonReader{ text: value.text.clone() }
	result := reader.object_value(0)!
	reader.finish()!
	return result
}

pub fn (value &JsonValue) array() ![]JsonValue {
	mut reader := JsonReader{ text: value.text.clone() }
	result := reader.array_value(0)!
	reader.finish()!
	return result
}

pub fn (value &JsonValue) as_string() ?string {
	if !value.text.starts_with('"') { return none }
	return json2.decode[string](value.text.clone(), strict: true) or { return none }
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
