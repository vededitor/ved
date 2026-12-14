// SPDX-License-Identifier: GPL-3.0-or-later
module editfiletool

import encoding.utf8
import json2

pub fn input_clone(value &Input) Input { return value.clone() }

pub fn partial_clone(value &PartialInput) PartialInput { return value.clone() }

pub fn partial_default() PartialInput { return PartialInput{} }

fn decode_json(text &string) !json2.Any {
	if !utf8.validate_str(*text) { return error('invalid UTF-8 in JSON input') }
	return json2.decode[json2.Any](*text, strict: true)
}

fn json_object(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any {
		mut fields := map[string]json2.Any{}
		for key, item in value { fields[key] = clone_json(&item) }
		return fields
	}
	return error('expected an object')
}

fn required_field(value &map[string]json2.Any, key string) !json2.Any {
	for field_name, item in value { if field_name == key { return clone_json(item) } }
	return error('missing field `${key}`')
}

fn clone_json(value &json2.Any) json2.Any {
	match value {
		string { return json2.Any(value.clone()) }
		[]json2.Any {
			mut values := []json2.Any{}
			for item in value { values << clone_json(&item) }
			return json2.Any(values.clone())
		}
		map[string]json2.Any {
			mut fields := map[string]json2.Any{}
			for key, item in value { fields[key] = clone_json(&item) }
			return json2.Any(fields.clone())
		}
		else { return *value }
	}
}

fn string_value(value &json2.Any) !string {
	if value is string { return value.clone() }
	return error('expected a string')
}

fn optional_string(value &map[string]json2.Any, key string) !Text {
	if key !in value { return Text{} }
	field := required_field(value, key.clone())!
	return optional_string_value(&field)
}

fn optional_string_value(value &json2.Any) !Text {
	if value is json2.Null { return Text{} }
	return Text{ present: true, value: string_value(value)! }
}

fn edit_from_value(value &json2.Any) !Edit {
	if value is []json2.Any {
		if value.len != 2 { return error('Edit sequence requires exactly two fields') }
		return Edit{ old_text: string_value(&value[0])!, new_text: string_value(&value[1])! }
	}
	object := json_object(value)!
	old := required_field(&object, 'old_text')!
	new := required_field(&object, 'new_text')!
	return Edit{ old_text: string_value(&old)!, new_text: string_value(&new)! }
}

fn partial_edit_from_value(value &json2.Any) !PartialEdit {
	if value is []json2.Any {
		if value.len > 2 { return error('PartialEdit sequence allows at most two fields') }
		if value.len == 0 { return PartialEdit{} }
		old := optional_string_value(&value[0])!
		if value.len == 1 { return PartialEdit{ old_text: old.clone() } }
		return PartialEdit{ old_text: old.clone(), new_text: optional_string_value(&value[1])! }
	}
	object := json_object(value)!
	return PartialEdit{ old_text: optional_string(&object, 'old_text')!, new_text: optional_string(&object, 'new_text')! }
}

fn full_edits(value &json2.Any) !Edits {
	if value is []json2.Any {
		mut edits := []Edit{}
		for item in value { edits << edit_from_value(&item)! }
		return Edits{ values: edits.clone() }
	}
	return error('expected an array of edits')
}

// The sibling deserialize_maybe_stringified first tries the target type, then
// parses a string exactly once. A string containing another string is invalid.
fn maybe_stringified_edits(value &json2.Any) !Edits {
	if value is string {
		parsed := decode_json(value)!
		reject_duplicate_fields(value, 2, false)!
		return full_edits(&parsed)
	}
	return full_edits(value)
}

fn partial_edits(value &json2.Any) !PartialEdits {
	if value is json2.Null { return PartialEdits{} }
	if value is []json2.Any {
		mut edits := []PartialEdit{}
		for item in value { edits << partial_edit_from_value(&item)! }
		return PartialEdits{ present: true, values: edits.clone() }
	}
	return error('expected an optional array of partial edits')
}

fn maybe_stringified_partial_edits(value &json2.Any) !PartialEdits {
	if value is string {
		parsed := decode_json(value)!
		reject_duplicate_fields(value, 2, false)!
		return partial_edits(&parsed)
	}
	return partial_edits(value)
}

pub fn input_deserialize(text &string) !Input {
	parsed := decode_json(text)!
	reject_duplicate_fields(text, 1, true)!
	return input_from_value(&parsed)
}

// serde_json::from_value has already collapsed duplicate object keys.
pub fn input_deserialize_value(text &string) !Input {
	parsed := decode_json(text)!
	return input_from_value(&parsed)
}

fn input_from_value(value &json2.Any) !Input {
	if value is []json2.Any {
		if value.len != 2 { return error('EditFileToolInput sequence requires exactly two fields') }
		path := string_value(&value[0])!
		edits := maybe_stringified_edits(&value[1])!
		return Input{ path: path.clone(), edits: edits.values.clone() }
	}
	object := json_object(value)!
	raw_path := required_field(&object, 'path')!
	raw_edits := required_field(&object, 'edits')!
	path := string_value(&raw_path)!
	edits := maybe_stringified_edits(&raw_edits)!
	return Input{ path: path.clone(), edits: edits.values.clone() }
}

pub fn partial_deserialize(text &string) !PartialInput {
	parsed := decode_json(text)!
	return partial_from_value(&parsed)
}

pub fn partial_deserialize_direct(text &string) !PartialInput {
	parsed := decode_json(text)!
	reject_duplicate_fields(text, 1, true)!
	return partial_from_value(&parsed)
}

fn partial_from_value(value &json2.Any) !PartialInput {
	if value is []json2.Any {
		if value.len > 2 {
			return error('EditFileToolPartialInput sequence allows at most two fields')
		}
		if value.len == 0 { return PartialInput{} }
		path := optional_string_value(&value[0])!
		if value.len == 1 { return PartialInput{ path: path.clone() } }
		edits := maybe_stringified_partial_edits(&value[1])!
		return PartialInput{ path: path.clone(), has_edits: edits.present, edits: edits.values.clone() }
	}
	object := json_object(value)!
	path := optional_string(&object, 'path')!
	if 'edits' !in object { return PartialInput{ path: path.clone() } }
	raw_edits := required_field(&object, 'edits')!
	edits := maybe_stringified_partial_edits(&raw_edits)!
	return PartialInput{ path: path.clone(), has_edits: edits.present, edits: edits.values.clone() }
}

// Serde rejects duplicate known fields when directly deserializing a struct.
// Its intermediate Value in deserialize_maybe_stringified collapses object keys;
// the string fallback directly deserializes each Edit/PartialEdit instead.
fn reject_duplicate_fields(text &string, target_depth int, input_fields bool) ! {
	mut depth := 0
	mut target_object := false
	mut key_expected := false
	mut seen_first := false
	mut seen_second := false
	mut i := 0
	for i < text.len {
		byte := (*text)[i]
		if byte == `"` {
			start := i
			i++
			for i < text.len {
				if (*text)[i] == `\\` {
					i += 2
					continue
				}
				if (*text)[i] == `"` {
					i++
					break
				}
				i++
			}
			if depth == target_depth && target_object && key_expected {
				token := (*text)[start..i]
				key := json2.decode[string](token, strict: true)!
				first := (input_fields && key == 'path') || (!input_fields && key == 'old_text')
				second := (input_fields && key == 'edits') || (!input_fields && key == 'new_text')
				if first && seen_first { return error('duplicate field `${key}`') }
				if second && seen_second { return error('duplicate field `${key}`') }
				if first { seen_first = true }
				if second { seen_second = true }
				key_expected = false
			}
			continue
		}
		if byte in [`{`, `[`] {
			depth++
			if depth == target_depth {
				target_object = byte == `{`
				key_expected = target_object
				seen_first = false
				seen_second = false
			}
		} else if byte in [`}`, `]`] {
			depth--
		} else if byte == `,` && depth == target_depth {
			key_expected = target_object
		}
		i++
	}
}

pub fn input_serialize(value &Input) !string {
	if !utf8.validate_str(value.path) { return error('path contains invalid UTF-8 characters') }
	return json2.encode(value)
}

fn debug_string(host &Host, value &string) !string {
	validate_host(host)!
	request := Request{ op: .rust_debug_string, text: value.clone() }
	reply := call(host, &request)!
	if reply.state != .ready {
		return error('Rust string Debug adapter must complete synchronously')
	}
	return reply.text.clone()
}

fn debug_path(host &Host, value &string) !string {
	validate_host(host)!
	request := Request{ op: .rust_debug_path, path: value.clone() }
	reply := call(host, &request)!
	if reply.state != .ready {
		return error('Rust PathBuf Debug adapter must complete synchronously')
	}
	return reply.text.clone()
}

fn debug_optional(host &Host, value &Text) !string {
	if !value.present { return 'None' }
	text := debug_string(host, &value.value)!
	return 'Some(${text})'
}

pub fn input_debug(value &Input, host &Host) !string {
	path := debug_path(host, &value.path)!
	mut edits := []string{}
	for edit in value.edits {
		old := debug_string(host, &edit.old_text)!
		new := debug_string(host, &edit.new_text)!
		edits << 'Edit { old_text: ${old}, new_text: ${new} }'
	}
	return 'EditFileToolInput { path: ${path}, edits: [${edits.join(', ')}] }'
}

pub fn partial_debug(value &PartialInput, host &Host) !string {
	path := debug_optional(host, &value.path)!
	if !value.has_edits { return 'EditFileToolPartialInput { path: ${path}, edits: None }' }
	mut edits := []string{}
	for edit in value.edits {
		old := debug_optional(host, &edit.old_text)!
		new := debug_optional(host, &edit.new_text)!
		edits << 'PartialEdit { old_text: ${old}, new_text: ${new} }'
	}
	return 'EditFileToolPartialInput { path: ${path}, edits: Some([${edits.join(', ')}]) }'
}
