// SPDX-License-Identifier: GPL-3.0-or-later
module settingsjson

import strconv
import math
import encoding.utf8

pub fn json_null() JsonValue { return JsonValue{} }

pub fn json_string(value string) JsonValue { return JsonValue{ kind: .string_value, text: value } }

pub fn json_bool(value bool) JsonValue { return JsonValue{ kind: .boolean_value, boolean: value } }

pub fn json_number(value string) JsonValue { return JsonValue{ kind: .number_value, text: value } }

pub fn json_array(values []JsonValue) JsonValue {
	return JsonValue{ kind: .array_value, children: values }
}

pub fn json_object() JsonValue { return JsonValue{ kind: .object_value } }

pub fn (value &JsonValue) key_index(key &string) int {
	for i, candidate in value.keys { if candidate == *key { return i } }
	return -1
}

pub fn (mut value JsonValue) put(key string, item JsonValue) {
	assert value.kind == .object_value
	i := value.key_index(&key)
	if i >= 0 {
		value.children[i] = item
	} else {
		value.keys << key
		value.children << item
	}
}

pub fn (value &JsonValue) equals(other &JsonValue) bool {
	if value.kind != other.kind { return false }
	match value.kind {
		.null_value { return true }
		.string_value { return value.text == other.text }
		.number_value {
			left_float := value.text.contains_any('.eE')
			right_float := other.text.contains_any('.eE')
			if left_float != right_float { return false }
			if left_float { return value.text.f64() == other.text.f64() }
			return value.text == other.text
		}
		.boolean_value { return value.boolean == other.boolean }
		.array_value {
			if value.children.len != other.children.len { return false }
			for i in 0 .. value.children.len {
				if !value.children[i].equals(&other.children[i]) { return false }
			}
			return true
		}
		.object_value {
			if value.keys.len != other.keys.len { return false }
			for i, key in value.keys {
				j := other.key_index(&key)
				if j < 0 || !value.children[i].equals(&other.children[j]) { return false }
			}
			return true
		}
	}
}

pub fn json_quote(text &string) string {
	mut out := '"'.to_owned()
	for c in text.bytes() {
		match c {
			`"` { out += '\\"' }
			`\\` { out += '\\\\' }
			`\n` { out += '\\n' }
			`\r` { out += '\\r' }
			`\t` { out += '\\t' }
			8 { out += '\\b' }
			12 { out += '\\f' }
			else {
				if c < 32 { out += '\\u00${c:02x}' } else { out += c.ascii_str() }
			}
		}
	}
	out += '"'
	return out
}

pub fn (value &JsonValue) str() string {
	match value.kind {
		.null_value { return 'null'.to_owned() }
		.string_value { return json_quote(&value.text) }
		.number_value { return value.text.clone() }
		.boolean_value { return if value.boolean { 'true'.to_owned() } else { 'false'.to_owned() } }
		.array_value {
			mut text := '['.to_owned()
			for i in 0 .. value.children.len {
				if i > 0 { text += ',' }
				text += value.children[i].str()
			}
			return text + ']'
		}
		.object_value {
			mut text := '{'.to_owned()
			for i in 0 .. value.keys.len {
				if i > 0 { text += ',' }
				text += json_quote(&value.keys[i]) + ':' + value.children[i].str()
			}
			return text + '}'
		}
	}
}

// Standalone serde_json_lenient compatibility implementation. JSONC
// allows comments and trailing commas, but not JSON5 unquoted keys/single quotes.
struct JsonParser {
mut:
	text     string
	position int
	comments bool
	tolerant bool
}

pub fn parse_json(text &string, comments bool) !JsonValue {
	mut parser := JsonParser{ text: text.clone(), comments: comments }
	value := parser.value()!
	parser.skip()!
	if parser.position != parser.text.len {
		return error('unexpected text after JSON value at byte ${parser.position}')
	}
	return value
}

fn (mut parser JsonParser) skip() ! {
	for parser.position < parser.text.len {
		c := parser.text[parser.position]
		if parser.tolerant && c >= 0x80 {
			first := parser.text[parser.position..].runes()[0]
			if utf8.is_space(first) { parser.position += first.str().len; continue }
		}
		if c in [u8(32), 9, 10, 13] {
			parser.position++
			continue
		}
		if !parser.comments || c != `/` || parser.position + 1 >= parser.text.len { return }
		next := parser.text[parser.position + 1]
		if next == `/` {
			parser.position += 2
			for parser.position < parser.text.len && parser.text[parser.position] != `\n` {
				parser.position++
			}
		} else if next == `*` {
			parser.position += 2
			for parser.position + 1 < parser.text.len && !(parser.text[parser.position] == `*` && parser.text[parser.position + 1] == `/`) {
				parser.position++
			}
			if parser.position + 1 >= parser.text.len { return error('unterminated JSON comment') }
			parser.position += 2
		} else {
			return
		}
	}
}

fn (mut parser JsonParser) string_value() !string {
	if parser.position >= parser.text.len || parser.text[parser.position] != `"` {
		return error('expected JSON string at byte ${parser.position}')
	}
	parser.position++
	mut bytes := []u8{}
	for parser.position < parser.text.len {
		c := parser.text[parser.position]
		parser.position++
		if c == `"` { return bytes.bytestr() }
		if c < 32 { return error('unescaped control character in JSON string') }
		if c != `\\` {
			bytes << c
			continue
		}
		if parser.position >= parser.text.len { return error('unterminated JSON escape') }
		escape := parser.text[parser.position]
		parser.position++
		match escape {
			`"`, `\\`, `/` { bytes << escape }
			`b` { bytes << u8(8) }
			`f` { bytes << u8(12) }
			`n` { bytes << u8(10) }
			`r` { bytes << u8(13) }
			`t` { bytes << u8(9) }
			`u` {
				mut cp := parser.hex4()!
				if cp >= 0xd800 && cp <= 0xdbff {
					if parser.position + 2 > parser.text.len || parser.text[parser.position..parser.position + 2] != '\\u' {
						return error('missing JSON low surrogate')
					}
					parser.position += 2
					lo := parser.hex4()!
					if lo < 0xdc00 || lo > 0xdfff { return error('invalid JSON low surrogate') }
					cp = 0x10000 + ((cp - 0xd800) << 10) + lo - 0xdc00
				} else if cp >= 0xdc00 && cp <= 0xdfff {
					return error('unexpected JSON low surrogate')
				}
				encoded := rune(cp).str()
				bytes << encoded.bytes()
			}
			else { return error('invalid JSON escape') }
		}
	}
	return error('unterminated JSON string')
}

fn (mut parser JsonParser) hex4() !int {
	if parser.position + 4 > parser.text.len { return error('short JSON unicode escape') }
	mut result := 0
	for _ in 0 .. 4 {
		c := parser.text[parser.position]
		parser.position++
		v := if c >= `0` && c <= `9` {
			int(c - `0`)
		} else if c >= `a` && c <= `f` {
			int(c - `a`) + 10
		} else if c >= `A` && c <= `F` {
			int(c - `A`) + 10
		} else {
			-1
		}
		if v < 0 { return error('invalid JSON unicode escape') }
		result = result * 16 + v
	}
	return result
}

fn (mut parser JsonParser) value() !JsonValue {
    parser.skip()!
    start := parser.position
    mut value := parser.value_inner()!
    value.range = Range{start: start, end: parser.position}
    return value
}

fn (mut parser JsonParser) value_inner() !JsonValue {
	parser.skip()!
	if parser.position >= parser.text.len { return error('expected JSON value') }
	c := parser.text[parser.position]
	if c == `"` { return json_string(parser.string_value()!) }
	if c == `[` || c == `{` {
		object := c == `{`
		end := if object { u8(`}`) } else { u8(`]`) }
		parser.position++
		mut result := JsonValue{ kind: if object { .object_value } else { .array_value } }
		parser.skip()!
		if parser.position < parser.text.len && parser.text[parser.position] == end {
			parser.position++
			return result
		}
		for {
			mut key := ''.to_owned()
			mut key_range := Range{}
			if object {
				key_range = Range{start: parser.position}
				key = parser.string_value()!
				key_range.end = parser.position
				parser.skip()!
				if parser.position >= parser.text.len || parser.text[parser.position] != `:` {
					return error('expected JSON colon')
				}
				parser.position++
			}
			item := parser.value()!
			if object {
				existing_key := result.key_index(&key)
				if existing_key >= 0 { result.duplicate_keys << key.clone() }
				if parser.tolerant {
					// Syntax operations visit every pair in source order, including
					// duplicate keys. A tree-sitter query selects the first exact
					// spelling rather than the last value retained by serde.
					result.keys << key
					result.children << item
					result.key_ranges << key_range
				} else {
					// Deserialization retains serde's last-key-wins object value.
					result.put(key, item)
					if existing_key >= 0 { result.key_ranges[existing_key] = key_range } else { result.key_ranges << key_range }
				}
			} else {
				result.children << item
			}
			parser.skip()!
			if parser.position >= parser.text.len { return error('unterminated JSON container') }
			if parser.text[parser.position] == end {
				parser.position++
				return result
			}
			if parser.text[parser.position] != `,` { return error('expected JSON comma') }
			parser.position++
			parser.skip()!
			if parser.position < parser.text.len && parser.text[parser.position] == end {
				if !parser.comments { return error('trailing comma in strict JSON') }
				parser.position++
				return result
			}
		}
	}
	for token in ['null', 'true', 'false'] {
		if parser.text[parser.position..].starts_with(token) {
			parser.position += token.len
			return if token == 'null' { json_null() } else { json_bool(token == 'true') }
		}
	}
	start := parser.position
	if c == `-` { parser.position++ }
	if parser.position >= parser.text.len { return error('invalid JSON number') }
	if parser.text[parser.position] == `0` {
		parser.position++
	} else {
		if parser.text[parser.position] < `1` || parser.text[parser.position] > `9` {
			return error('invalid JSON value')
		}
		for parser.position < parser.text.len && parser.text[parser.position].is_digit() {
			parser.position++
		}
	}
	if parser.position < parser.text.len && parser.text[parser.position] == `.` {
		parser.position++
		first := parser.position
		for parser.position < parser.text.len && parser.text[parser.position].is_digit() {
			parser.position++
		}
		if first == parser.position { return error('invalid JSON fraction') }
	}
	if parser.position < parser.text.len && parser.text[parser.position] in [u8(`e`), `E`] {
		parser.position++
		if parser.position < parser.text.len && parser.text[parser.position] in [
			u8(`+`),
			`-`,
		] {
			parser.position++
		}
		first := parser.position
		for parser.position < parser.text.len && parser.text[parser.position].is_digit() {
			parser.position++
		}
		if first == parser.position { return error('invalid JSON exponent') }
	}
	number_text := parser.text[start..parser.position]
	return json_number(normalize_number(&number_text)!)
}

fn normalize_number(text &string) !string {
	if !text.contains_any('.eE') && *text != '-0' {
		if text.starts_with('-') {
			if value := strconv.parse_int(text.clone(), 10, 64) { return value.str() }
		} else {
			if value := strconv.parse_uint(text.clone(), 10, 64) { return value.str() }
		}
	}
	value := strconv.atof64(text.clone())!
	if math.is_inf(value, 0) || math.is_nan(value) { return error('JSON number out of range') }
	return value.str()
}
