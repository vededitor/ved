// SPDX-License-Identifier: GPL-3.0-or-later
module languagecontent

import json2
import strconv

// Concrete sibling contracts. SplicingVec and ExtendingSet implement their
// source merge semantics here; no GUI, process or native service is required.
pub type DelayMs = u64
pub fn (value DelayMs) to_json() string { return u64(value).str() }
fn delay_ms_from_json(source &string) !DelayMs { return DelayMs(u64_json(source)!) }

pub struct NonZeroU32 { pub: value u32 }
pub fn nonzero_u32(value u32) !NonZeroU32 {
	if value == 0 { return error('expected nonzero u32') }
	return NonZeroU32{value: value}
}
pub fn (value NonZeroU32) to_json() string { return value.value.str() }
fn non_zero_u32_from_json(source &string) !NonZeroU32 { return nonzero_u32(u32_json(source)!) }

pub struct SplicingVec implements IClone { pub mut: values []string }
pub fn (mut value SplicingVec) merge_from(other &SplicingVec) {
	mut merged := []string{}
	for item in &other.values {
		if *item == '...' {
			for inherited in &value.values { if inherited !in merged { merged << inherited.clone() } }
		} else if item !in merged { merged << item.clone() }
	}
	value.values = merged
}
pub fn (value &SplicingVec) to_json() string { return json2.encode(value.values) }
fn splicing_vec_from_json(source &string) !SplicingVec { return SplicingVec{values: strings_from_json(source)!} }

pub struct ExtendingSet implements IClone { pub mut: values []string }
pub fn extending_set(values []string) ExtendingSet {
	mut unique := []string{}
	for item in &values { if item !in unique { unique << item.clone() } }
	return ExtendingSet{values: unique}
}
pub fn (mut value ExtendingSet) merge_from(other &ExtendingSet) {
	for item in &other.values { if item !in value.values { value.values << item.clone() } }
}
pub fn (value &ExtendingSet) to_json() string { return json2.encode(value.values) }
pub fn (value &ExtendingSet) == (other &ExtendingSet) bool {
	if value.values.len != other.values.len { return false }
	for item in value.values { if item !in other.values { return false } }
	return true
}

// HashSet has the same union semantics. Its serialized order is unspecified.
pub struct StringSet implements IClone { pub mut: values []string }
pub fn (mut value StringSet) merge_from(other &StringSet) {
	for item in &other.values { if item !in value.values { value.values << item.clone() } }
}
pub fn (value &StringSet) to_json() string { return json2.encode(value.values) }
pub fn (value &StringSet) == (other &StringSet) bool {
	if value.values.len != other.values.len { return false }
	for item in value.values { if item !in other.values { return false } }
	return true
}
fn string_set_from_json(source &string) !StringSet {
	values := extending_set(strings_from_json(source)!)
	return StringSet{values: values.values}
}

pub struct JsonValue implements IClone { pub mut: raw string = 'null' }
pub fn json_value_from_json(source &string) !JsonValue {
	json_validate(source)!
	return JsonValue{raw: source.clone()}
}
pub fn (value &JsonValue) to_json() string { return value.raw.clone() }
pub fn (value &JsonValue) == (other &JsonValue) bool {
	return equal_json(&value.raw, &other.raw) or { false }
}
pub fn (mut value JsonValue) merge_from(other &JsonValue) {
	left := value.raw.trim_space()
	right := other.raw.trim_space()
	if left.starts_with('{') && right.starts_with('{') {
		mut fields := json_map_from_json(&left) or { panic(err) }
		incoming := json_map_from_json(&right) or { panic(err) }
		for key, item in &incoming {
			if existing := fields[key] {
				mut merged := existing.clone()
				merged.merge_from(item)
				fields[key.clone()] = merged
			} else { fields[key.clone()] = item.clone() }
		}
		value.raw = json_map_to_json(&fields)
	} else { value.raw = other.raw.clone() }
}

pub struct ParseResult[T] implements Owned {
	payload ?T
pub:
	success bool
	issues []string
}
pub fn (value &ParseResult[T]) has_value[T]() bool { return value.payload != none }
pub fn (value &ParseResult[T]) clone_value[T]() ?T {
	if payload := value.payload { return payload.clone() }
	return none
}
pub fn (value ParseResult[T]) into_value[T]() ?T {
	issues := value.issues
	payload := value.payload
	drop_owned(issues)
	return payload
}
struct ParseContext implements Owned { mut: recover bool issues []string }

fn u64_json(source &string) !u64 {
	if source.len == 0 { return error('expected unsigned integer') }
	for byte in source.bytes() { if byte < `0` || byte > `9` { return error('expected unsigned integer') } }
	return strconv.parse_uint(*source, 10, 64)!
}
fn u32_json(source &string) !u32 {
	value := u64_json(source)!
	if value > 0xffffffff { return error('integer exceeds u32') }
	return u32(value)
}
fn bool_json(source &string) !bool {
	return match *source { 'true' { true } 'false' { false } else { return error('expected boolean') } }
}
fn rune_json(source &string) !rune {
	text := json2.decode[string](*source, strict: true)!
	values := text.runes()
	if values.len != 1 { return error('expected one Unicode scalar') }
	return values[0]
}
fn strings_from_json(source &string) ![]string {
	mut result := []string{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		result << json2.decode[string]((*source)[span.start..span.end], strict: true)!
	}
	return result
}
fn u64s_from_json(source &string) ![]u64 {
	mut result := []u64{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		result << u64_json(&(*source)[span.start..span.end])!
	}
	return result
}
fn servers_from_json(source &string) ![]ConfiguredLanguageServer {
	mut result := []ConfiguredLanguageServer{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		result << deserialize_language_server(&(*source)[span.start..span.end])!
	}
	return result
}
fn servers_to_json(values &[]ConfiguredLanguageServer) string {
	mut result := []string{}
	for index in 0 .. values.len { result << (*values)[index].serialize() }
	return '[' + result.join(',') + ']'
}
fn bool_map_from_json(source &string) !map[string]bool {
	mut result := map[string]bool{}
	for member in json_members(source, json_root_span(source)!)! {
		result[member.name.clone()] = bool_json(&(*source)[member.value.start..member.value.end])!
	}
	return result
}
fn string_map_from_json(source &string) !map[string]string {
	mut result := map[string]string{}
	for member in json_members(source, json_root_span(source)!)! {
		result[member.name.clone()] = json2.decode[string]((*source)[member.value.start..member.value.end], strict: true)!
	}
	return result
}
fn json_map_from_json(source &string) !map[string]JsonValue {
	mut result := map[string]JsonValue{}
	for member in json_members(source, json_root_span(source)!)! {
		result[member.name.clone()] = json_value_from_json(&(*source)[member.value.start..member.value.end])!
	}
	return result
}
fn json_map_to_json(values &map[string]JsonValue) string {
	mut result := []string{}
	for key, value in values { result << json2.encode(key) + ':' + value.to_json() }
	return '{' + result.join(',') + '}'
}
pub fn (value &LanguageToSettingsMap) to_json() string {
	mut result := []string{}
	for key, settings in &value.values { result << json2.encode(key) + ':' + settings.to_json() }
	return '{' + result.join(',') + '}'
}
pub fn (value &FileTypeMap) to_json() string {
	mut result := []string{}
	for index in 0 .. value.entries.len {
		item := &value.entries[index]
		result << json2.encode(item.name.get().text) + ':' + item.patterns.to_json()
	}
	return '{' + result.join(',') + '}'
}
fn file_type_map_from_json(source &string) !FileTypeMap {
	mut result := FileTypeMap{}
	for member in json_members(source, json_root_span(source)!)! {
		result.insert(member.name.clone(), extending_set(strings_from_json(&(*source)[member.value.start..member.value.end])!))
	}
	return result
}
