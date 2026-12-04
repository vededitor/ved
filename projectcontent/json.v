// SPDX-License-Identifier: GPL-3.0-or-later
module projectcontent

import json2
import strconv

pub enum ParseStatus {
	success
	unchanged
	failed
}

pub struct ParseResult[T] implements Owned {
	payload ?T
pub:
	status ParseStatus
	issues []string
}

// Keep the optional owner private: reading a parsed result must either borrow
// it to clone the value, or consume the complete result through into_value.
pub fn (result &ParseResult[T]) has_value[T]() bool { return result.payload != none }

pub fn (result &ParseResult[T]) clone_value[T]() ?T {
	if value := result.payload { return value.clone() }
	return none
}

pub fn (result ParseResult[T]) into_value[T]() ?T {
	issues := result.issues
	value := result.payload
	drop_owned(issues)
	return value
}

struct ParseContext implements Owned {
mut:
	recover bool
	issues  []string
}

fn json_validate(source &string) ! {
	// Reject invalid string tokens before the external decoder allocates them.
	_ = json_root_span(source)!
	value := json2.decode[json2.Any](*source, strict: true)!
	drop_owned(value)
}

fn unit_variant(source &string) !string {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` { return json2.decode[string](*source, strict: true)! }
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one enum variant') }
	if (*source)[members[0].value.start..members[0].value.end] != 'null' {
		return error('unit variant payload must be null')
	}
	return members[0].name.clone()
}

fn u64_json(source &string) !u64 {
	if source.len == 0 { return error('expected unsigned integer') }
	for byte in source.bytes() {
		if byte < `0` || byte > `9` { return error('expected unsigned integer') }
	}
	return strconv.parse_uint(*source, 10, 64)!
}

fn bool_json(source &string) !bool {
	if *source == 'true' { return true }
	if *source == 'false' { return false }
	return error('expected boolean')
}

fn lenient_json(source &string) !string {
	mut out := []u8{}
	mut index := 0
	mut quoted := false
	for index < source.len {
		byte := (*source)[index]
		if quoted {
			out << byte
			index++
			if byte == `\\` && index < source.len {
				out << (*source)[index]
				index++
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		if byte == `"` {
			quoted = true
			out << byte
			index++
			continue
		}
		if byte == `/` && index + 1 < source.len {
			if (*source)[index + 1] == `/` {
				index += 2
				for index < source.len && (*source)[index] != `\n` { index++ }
				out << ` `
				continue
			}
			if (*source)[index + 1] == `*` {
				index += 2
				for index + 1 < source.len && !((*source)[index] == `*` && (*source)[index + 1] == `/`) {
					index++
				}
				if index + 1 >= source.len { return error('unterminated JSON comment') }
				index += 2
				out << ` `
				continue
			}
		}
		out << byte
		index++
	}
	clean := out.bytestr()
	mut result := []u8{}
	index = 0
	quoted = false
	for index < clean.len {
		byte := clean[index]
		if quoted {
			result << byte
			index++
			if byte == `\\` && index < clean.len {
				result << clean[index]
				index++
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		if byte == `"` { quoted = true }
		if byte == `,` {
			next := json_skip_space(&clean, index + 1)
			if next < clean.len && clean[next] in [`}`, `]`] {
				index++
				continue
			}
		}
		result << byte
		index++
	}
	return result.bytestr()
}

// Preserve number tokens while reproducing serde_json::Value's duplicate-key
// normalization at the flattened project settings boundary.
fn collapse_json_duplicates(source &string) !string {
	root := json_root_span(source)!
	if (*source)[root.start] == `{` {
		mut fields := map[string]string{}
		for member in json_members(source, root)! {
			raw := &(*source)[member.value.start..member.value.end]
			fields[member.name.clone()] = collapse_json_duplicates(raw)!
		}
		mut parts := []string{}
		for key, value in &fields { parts << json2.encode(key) + ':' + *value }
		return '{' + parts.join(',') + '}'
	}
	if (*source)[root.start] == `[` {
		mut values := []string{}
		for span in json_array_spans(source, root)! {
			raw := &(*source)[span.start..span.end]
			values << collapse_json_duplicates(raw)!
		}
		return '[' + values.join(',') + ']'
	}
	return (*source)[root.start..root.end]
}
