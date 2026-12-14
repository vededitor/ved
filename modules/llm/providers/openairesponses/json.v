// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

import json2
import math

fn quoted(text &string) string { return json2.encode(text.clone()) }

fn quoted_owned(text string) string { return quoted(&text) }

fn json_object(fields &map[string]string) string {
	mut names := fields.keys()
	names.sort()
	mut parts := []string{cap: names.len}
	for name in names { parts << quoted(&name) + ':' + fields[name] }
	return '{' + parts.join(',') + '}'
}

fn json_values(values &[]JsonValue) string {
	mut parts := []string{cap: values.len}
	for i in 0 .. values.len { parts << values[i].text.clone() }
	return '[' + parts.join(',') + ']'
}

fn field(fields &map[string]JsonValue, key string) ?JsonValue {
	if key in fields { return fields[key].clone() }
	return none
}

fn required(fields &map[string]JsonValue, key string) !JsonValue {
	return field(fields, key.clone()) or { return error('missing required field ${key}') }
}

// A zero-or-one owned slot transfers decoded strings without borrowing a
// temporary optional wrapper during the receiving value's construction.
struct OptionalString implements Owned {
mut:
	values []string
}

fn (mut value OptionalString) take() ?string {
	if value.values.len == 0 { return none }
	return value.values.pop()
}

struct OptionalNumber implements Copy {
	value ?u64
}

struct OptionalBoolean implements Copy {
	value ?bool
}

fn optional_string(fields &map[string]JsonValue, key string) !OptionalString {
	value := field(fields, key.clone()) or { return OptionalString{} }
	if value.is_null() { return OptionalString{} }
	text := value.as_string() or { return error('expected string for ${key}') }
	return OptionalString{ values: [text] }
}

fn required_string(fields &map[string]JsonValue, key string) !string {
	value := field(fields, key.clone()) or { return error('missing required string ${key}') }
	if value.is_null() { return error('missing required string ${key}') }
	return value.as_string() or { return error('expected string for ${key}') }
}

fn default_string(fields &map[string]JsonValue, key string) !string {
	value := field(fields, key.clone()) or { return '' }
	return value.as_string() or { return error('expected string for ${key}') }
}

fn optional_number(fields &map[string]JsonValue, key string) !OptionalNumber {
	value := field(fields, key.clone()) or { return OptionalNumber{} }
	if value.is_null() { return OptionalNumber{} }
	number := value.as_u64() or { return error('expected unsigned integer for ${key}') }
	return OptionalNumber{ value: number }
}

fn required_number(fields &map[string]JsonValue, key string) !u64 {
	value := optional_number(fields, key.clone())!
	return value.value or { return error('missing required unsigned integer ${key}') }
}

fn default_number(fields &map[string]JsonValue, key string) !u64 {
	value := field(fields, key.clone()) or { return 0 }
	return value.as_u64() or { return error('expected unsigned integer for ${key}') }
}

fn optional_bool(fields &map[string]JsonValue, key string) !OptionalBoolean {
	value := field(fields, key.clone()) or { return OptionalBoolean{} }
	if value.is_null() { return OptionalBoolean{} }
	if value.text == 'true' { return OptionalBoolean{ value: true } }
	if value.text == 'false' { return OptionalBoolean{ value: false } }
	return error('expected bool for ${key}')
}

fn default_array(fields &map[string]JsonValue, key string) ![]JsonValue {
	value := field(fields, key.clone()) or { return []JsonValue{} }
	return value.array()!
}

fn required_array(fields &map[string]JsonValue, key string) ![]JsonValue {
	value := required(fields, key)!
	return value.array()!
}

fn optional_json(fields &map[string]JsonValue, key string) ?JsonValue {
	value := field(fields, key) or { return none }
	if value.is_null() { return none }
	return value
}

fn add_string(mut fields map[string]string, key string, value ?string) {
	if text := value { fields[key] = quoted(&text) }
}

fn nullable_string(value ?string) string {
	if text := value { return quoted(&text) }
	return 'null'
}

fn nullable_number(value ?u64) string {
	if number := value { return number.str() }
	return 'null'
}

fn add_bool(mut fields map[string]string, key string, value ?bool) {
	if number := value { fields[key] = number.str() }
}

fn add_number(mut fields map[string]string, key string, value ?u64) {
	if number := value { fields[key] = number.str() }
}

fn add_float(mut fields map[string]string, key string, value ?f32) {
	if number := value {
		fields[key] = if math.is_nan(f64(number)) || math.is_inf(f64(number), 0) {
			'null'
		} else {
			json2.encode(number)
		}
	}
}

fn tier_name(value ServiceTier) string {
	return if value == .default_ { 'default' } else { value.str() }
}

fn choice_name(value ToolChoice) string {
	return if value == .any { 'required' } else { value.str() }
}

fn parse_tier(text &string) !ServiceTier {
	return match *text {
		'auto' { ServiceTier.auto }
		'default' { ServiceTier.default_ }
		'flex' { ServiceTier.flex }
		'scale' { ServiceTier.scale }
		'priority' { ServiceTier.priority }
		'ultrafast' { ServiceTier.ultrafast }
		else { return error('unknown service tier ${*text}') }
	}
}

fn parse_role(text &string) !Role {
	return match *text {
		'user' { Role.user }
		'assistant' { Role.assistant }
		'system' { Role.system }
		'developer' { Role.developer }
		'tool' { Role.tool }
		else { return error('unknown message role ${*text}') }
	}
}
