// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscontent

import json2
import strconv

// Concrete scalar sibling contracts; no editor runtime is needed to store,
// merge, validate or serialize these settings. DelayMs owns no allocation.
pub type DelayMs = u64

pub fn (value DelayMs) to_json() string { return u64(value).str() }

fn delay_ms_from_json(source &string) !DelayMs { return DelayMs(u64_json(source)!) }

pub struct NonZeroU32 implements Copy {
pub:
	value u32
}

pub fn nonzero_u32(value u32) !NonZeroU32 {
	if value == 0 { return error('expected nonzero u32') }
	return NonZeroU32{value}
}

pub fn (value NonZeroU32) to_json() string { return value.value.str() }

fn non_zero_u32_from_json(source &string) !NonZeroU32 { return nonzero_u32(u32_json(source)!) }

pub struct ParseResult[T] implements Owned {
	payload ?T
pub:
	success bool
	issues  []string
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

struct ParseContext implements Owned {
mut:
	recover bool
	issues  []string
}

fn u64_json(source &string) !u64 {
	if source.len == 0 { return error('expected unsigned integer') }
	for byte in source.bytes() {
		if byte < `0` || byte > `9` { return error('expected unsigned integer') }
	}
	return strconv.parse_uint(*source, 10, 64)!
}

fn u32_json(source &string) !u32 {
	value := u64_json(source)!
	if value > 0xffffffff { return error('integer exceeds u32') }
	return u32(value)
}

fn bool_json(source &string) !bool {
	return match *source {
		'true' { true }
		'false' { false }
		else { return error('expected boolean') }
	}
}

fn string_map_from_json(source &string) !map[string]string {
	mut values := map[string]string{}
	for member in json_members(source, json_root_span(source)!)! {
		values[member.name.clone()] = json2.decode[string]((*source)[member.value.start..member.value.end],
			strict: true
		)!
	}
	return values
}
