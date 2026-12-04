// SPDX-License-Identifier: GPL-3.0-or-later
module tasktemplate

import json2

// Inspect original JSON before map decoding loses duplicate member names.
// Serde rejects repeated known fields, but permits repeated ignored fields
// and HashMap keys. Spans retain positions without borrowing input storage.
struct JsonSpan {
	start int
	end   int
}

struct JsonMember {
	name  string
	value JsonSpan
}

fn json_skip_space(source &string, offset int) int {
	mut index := offset
	for index < source.len && (*source)[index] in [u8(9), 10, 13, 32] { index++ }
	return index
}

fn json_string_end(source &string, offset int) !int {
	if offset >= source.len || (*source)[offset] != u8(34) { return error('expected JSON string') }
	mut index := offset + 1
	for index < source.len {
		match (*source)[index] {
			34 { return index + 1 }
			92 { index += 2 }
			else { index++ }
		}
	}
	return error('unterminated JSON string')
}

fn json_value_end(source &string, offset int, depth int) !int {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	mut index := json_skip_space(source, offset)
	if index >= source.len { return error('expected JSON value') }
	if (*source)[index] == u8(34) { return json_string_end(source, index) }
	if (*source)[index] == u8(123) {
		index = json_skip_space(source, index + 1)
		if index < source.len && (*source)[index] == u8(125) { return index + 1 }
		for {
			index = json_skip_space(source, json_string_end(source, index)!)
			if index >= source.len || (*source)[index] != u8(58) {
				return error('expected JSON colon')
			}
			index = json_skip_space(source, json_value_end(source, index + 1, depth + 1)!)
			if index >= source.len { return error('unterminated JSON object') }
			if (*source)[index] == u8(125) { return index + 1 }
			if (*source)[index] != u8(44) { return error('expected JSON comma') }
			index = json_skip_space(source, index + 1)
		}
	}
	if (*source)[index] == u8(91) {
		index = json_skip_space(source, index + 1)
		if index < source.len && (*source)[index] == u8(93) { return index + 1 }
		for {
			index = json_skip_space(source, json_value_end(source, index, depth + 1)!)
			if index >= source.len { return error('unterminated JSON array') }
			if (*source)[index] == u8(93) { return index + 1 }
			if (*source)[index] != u8(44) { return error('expected JSON comma') }
			index = json_skip_space(source, index + 1)
		}
	}
	start := index
	for index < source.len && (*source)[index] !in [u8(9), 10, 13, 32, 44, 93, 125] { index++ }
	if index == start { return error('expected JSON scalar') }
	// Typed json2 decoding checks literal spellings and numeric ranges.
	return index
}

fn json_root_span(source &string) !JsonSpan {
	start := json_skip_space(source, 0)
	end := json_value_end(source, start, 0)!
	if json_skip_space(source, end) != source.len { return error('trailing JSON input') }
	return JsonSpan{ start: start, end: end }
}

fn json_members(source &string, object JsonSpan) ![]JsonMember {
	if (*source)[object.start] != u8(123) { return error('expected JSON object') }
	mut members := []JsonMember{}
	mut index := json_skip_space(source, object.start + 1)
	if index < object.end && (*source)[index] == u8(125) { return members }
	for index < object.end {
		key_end := json_string_end(source, index)!
		raw_key := (*source)[index..key_end].clone()
		name := json2.decode[string](raw_key, strict: true)!
		index = json_skip_space(source, key_end)
		if index >= object.end || (*source)[index] != u8(58) { return error('expected JSON colon') }
		value_start := json_skip_space(source, index + 1)
		value_end := json_value_end(source, value_start, 0)!
		members << JsonMember{ name: name, value: JsonSpan{ start: value_start, end: value_end } }
		index = json_skip_space(source, value_end)
		if (*source)[index] == u8(125) { break }
		if (*source)[index] != u8(44) { return error('expected JSON comma') }
		index = json_skip_space(source, index + 1)
	}
	return members
}

fn json_array_spans(source &string, array JsonSpan) ![]JsonSpan {
	if (*source)[array.start] != u8(91) { return error('expected JSON array') }
	mut values := []JsonSpan{}
	mut index := json_skip_space(source, array.start + 1)
	if index < array.end && (*source)[index] == u8(93) { return values }
	for index < array.end {
		end := json_value_end(source, index, 0)!
		values << JsonSpan{ start: index, end: end }
		index = json_skip_space(source, end)
		if (*source)[index] == u8(93) { break }
		if (*source)[index] != u8(44) { return error('expected JSON comma') }
		index = json_skip_space(source, index + 1)
	}
	return values
}

fn reject_known_duplicates(members &[]JsonMember, known &[]string) ! {
	mut seen := map[string]bool{}
	for member in members {
		if member.name !in *known { continue }
		if member.name in seen { return error('duplicate field `${member.name}`') }
		seen[member.name.clone()] = true
	}
}

fn task_template_fields() []string {
	return ['label', 'command', 'args', 'env', 'cwd', 'use_new_terminal', 'allow_concurrent_runs',
		'reveal', 'reveal_target', 'hide', 'tags', 'shell', 'show_summary', 'show_command', 'save',
		'hooks']
}

// Serde's derived structs also accept positional JSON arrays. Preserve raw
// field values while naming those positions, so nested duplicates remain visible.
fn json_struct_text(source &string, fields &[]string) !string {
	root := json_root_span(source)!
	if (*source)[root.start] == u8(123) { return (*source)[root.start..root.end].clone() }
	values := json_array_spans(source, root)!
	if values.len > fields.len { return error('too many positional struct fields') }
	mut members := []string{cap: values.len}
	for index, value in values {
		members << json2.encode((*fields)[index]) + ':' + (*source)[value.start..value.end]
	}
	return '{' + members.join(',') + '}'
}

fn guard_shell_json(source &string, value JsonSpan) ! {
	if (*source)[value.start] != u8(123) { return }
	members := json_members(source, value)!
	if members.len != 1 { return error('expected exactly one shell variant') }
	if members[0].name == 'with_arguments' {
		known := ['program', 'args', 'title_override']
		raw := (*source)[members[0].value.start..members[0].value.end].clone()
		normalized := json_struct_text(&raw, &known)!
		argument_fields := json_members(&normalized, json_root_span(&normalized)!)!
		reject_known_duplicates(&argument_fields, &known)!
		for member in argument_fields {
			if member.name == 'args' && normalized[member.value.start..member.value.end] == 'null' {
				return error('shell arguments cannot be null')
			}
		}
	}
}

fn guard_unit_variant_json(source &string, value JsonSpan) ! {
	if (*source)[value.start] == u8(123) {
		members := json_members(source, value)!
		if members.len != 1 { return error('expected exactly one unit enum variant') }
	}
}

fn guard_task_template_object(source &string, object JsonSpan) ! {
	members := json_members(source, object)!
	known := task_template_fields()
	reject_known_duplicates(&members, &known)!
	for member in members {
		if member.name in ['args', 'env', 'tags', 'hooks']
			&& (*source)[member.value.start..member.value.end] == 'null' {
			return error('field `${member.name}` cannot be null')
		}
		if member.name == 'shell' { guard_shell_json(source, member.value)! }
		if member.name in ['reveal', 'reveal_target', 'hide', 'save'] {
			guard_unit_variant_json(source, member.value)!
		}
		if member.name == 'hooks' {
			for hook in json_array_spans(source, member.value)! {
				guard_unit_variant_json(source, hook)!
			}
		}
	}
}

fn guard_task_template_json(source &string) ! {
	guard_task_template_object(source, json_root_span(source)!)!
}

fn guard_debug_request_json(source &string) ! {
	value := json_root_span(source)!
	if (*source)[value.start] != u8(123) { return }
	members := json_members(source, value)!
	if members.len != 1 { return error('expected one debug request variant') }
	if members[0].name == 'Attach' {
		known := ['process_id']
		raw := (*source)[members[0].value.start..members[0].value.end].clone()
		normalized := json_struct_text(&raw, &known)!
		fields := json_members(&normalized, json_root_span(&normalized)!)!
		reject_known_duplicates(&fields, &known)!
	}
}
