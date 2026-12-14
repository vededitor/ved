// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

import json2
import math

pub enum JsonKind { null_ text number boolean array object }

// serde_json::Value adapter: numbers retain token spelling and all 64 bits,
// objects keep the last duplicate key, and names like `_type` are ordinary keys.
pub struct JsonValue implements Owned, IClone {
pub:
	kind JsonKind
	text string
	boolean bool
	array []JsonValue
	object map[string]JsonValue
}

pub fn parse_json_value(input &string) !JsonValue {
	span := json_root_span(input)!
	return parse_value_span(input,span,0)!
}

fn parse_value_span(input &string,span JsonSpan,depth int) !JsonValue {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	first := (*input)[span.start]
	if first == `"` {
		raw := (*input)[span.start..span.end].clone()
		return JsonValue{kind:.text,text:json2.decode[string](raw,strict:true)!}
	}
	if first == `[` {
		spans := json_array_spans(input,span)!
		mut values := []JsonValue{}
		for child in spans { values << parse_value_span(input,child,depth+1)! }
		return JsonValue{kind:.array,array:values}
	}
	if first == `{` {
		members := json_members(input,span)!
		mut values := map[string]JsonValue{}
		for member in members { values[member.name.clone()] = parse_value_span(input,member.value,depth+1)! }
		return JsonValue{kind:.object,object:values}
	}
	raw := (*input)[span.start..span.end].clone()
	if raw == 'null' { return JsonValue{kind:.null_} }
	if raw == 'true' || raw == 'false' { return JsonValue{kind:.boolean,boolean:raw=='true'} }
	validate_number_token(&raw)!
	return JsonValue{kind:.number,text:raw}
}

fn validate_number_token(text &string) ! {
	mut index := 0
	if text.len > 0 && (*text)[0] == `-` { index++ }
	if index >= text.len { return error('invalid JSON number') }
	if (*text)[index] == `0` { index++ }
	else {
		if (*text)[index] < `1` || (*text)[index] > `9` { return error('invalid JSON number') }
		for index < text.len && (*text)[index] >= `0` && (*text)[index] <= `9` { index++ }
	}
	if index < text.len && (*text)[index] == `.` {
		index++
		start := index
		for index < text.len && (*text)[index] >= `0` && (*text)[index] <= `9` { index++ }
		if index == start { return error('invalid JSON fraction') }
	}
	if index < text.len && (*text)[index] in [`e`,`E`] {
		index++
		if index < text.len && (*text)[index] in [`+`,`-`] { index++ }
		start := index
		for index < text.len && (*text)[index] >= `0` && (*text)[index] <= `9` { index++ }
		if index == start { return error('invalid JSON exponent') }
	}
	if index != text.len { return error('invalid JSON number') }
	// serde_json without arbitrary_precision rejects non-finite numbers.
	numeric := json2.decode[f64](*text,strict:true)!
	if math.is_inf(numeric,0) || math.is_nan(numeric) { return error('JSON number out of range') }
}

pub fn (value &JsonValue) to_json() string {
	return match value.kind {
		.null_ { 'null' }
		.text { json2.encode(value.text) }
		.number { value.text.clone() }
		.boolean { value.boolean.str() }
		.array {
			mut parts := []string{}
			for child in value.array { parts << child.to_json() }
			'['+parts.join(',')+']'
		}
		.object {
			mut parts := []string{}
			for key,child in value.object { parts << json2.encode(key)+':'+child.to_json() }
			'{'+parts.join(',')+'}'
		}
	}
}
