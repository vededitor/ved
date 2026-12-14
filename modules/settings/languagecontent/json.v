// SPDX-License-Identifier: GPL-3.0-or-later
module languagecontent

import json2
import math
import strconv

// Keep numeric tokens intact: serde rejects integer coercion from 1.0/1e0,
// and Prettier options must not lose integer precision through f64 decoding.
fn json_validate(source &string) ! {
	root := json_root_span(source)!
	json_validate_span(source, root, 0)!
}
fn json_validate_span(source &string, span JsonSpan, depth int) ! {
	if depth > 128 { return error('JSON recursion limit exceeded') }
	first := (*source)[span.start]
	if first == `{` {
		for member in json_members(source, span)! { json_validate_span(source, member.value, depth + 1)! }
		return
	}
	if first == `[` {
		for child in json_array_spans(source, span)! { json_validate_span(source, child, depth + 1)! }
		return
	}
	raw := &(*source)[span.start..span.end]
	if first == `"` { _ = json2.decode[string](*raw, strict: true)!; return }
	if *raw in ['null', 'true', 'false'] { return }
	// json2 supplies JSON number grammar; the explicit finite check matches
	// serde_json::Value without treating unsigned integers as floating point.
	_ = json2.decode[JsonNumber](*raw, strict: true)!
}
struct JsonNumber { mut: text string }
fn (mut value JsonNumber) from_json_number(raw string) ! {
	number := strconv.atof64(raw, allow_extra_chars: false)!
	if math.is_inf(number, 0) || math.is_nan(number) { return error('JSON number exceeds finite range') }
	value.text = raw
}

fn decode_all_language_settings_content(source &string, path &string, mut context ParseContext) !AllLanguageSettingsContent {
	// The Rust flattened macro first builds a serde_json map, so duplicate
	// keys use the last value, unlike ordinary typed struct deserialization.
	normalized := normalize_value(source)!
	mut fields := json_map_from_json(&normalized)!
	mut result := AllLanguageSettingsContent{}
	if raw := fields['edit_predictions'] {
		if raw.raw != 'null' {
			child_path := *path + '.edit_predictions'
			mut decoded_ok := true
			decoded := decode_edit_prediction_settings_content(&raw.raw, &child_path, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << err.msg()
				decoded_ok = false
				EditPredictionSettingsContent{}
			}
			if decoded_ok { result.edit_predictions = decoded }
		}
		fields.delete('edit_predictions')
	}
	if raw := fields['file_types'] {
		if raw.raw != 'null' {
			mut decoded_ok := true
			decoded := file_type_map_from_json(&raw.raw) or {
				if !context.recover { return error(err.msg()) }
				context.issues << err.msg()
				decoded_ok = false
				FileTypeMap{}
			}
			// A failed option must remain None, including errors inside its map.
			if decoded_ok { result.file_types = decoded }
		}
		fields.delete('file_types')
	}
	if raw := fields['languages'] {
		mut languages := map[string]LanguageSettingsContent{}
		for member in json_members(&raw.raw, json_root_span(&raw.raw)!)! {
			child_path := *path + '.languages.' + member.name
			text := &raw.raw[member.value.start..member.value.end]
			languages[member.name.clone()] = decode_language_settings_content(text, &child_path, mut context)!
		}
		result.languages = LanguageToSettingsMap{values: languages}
		fields.delete('languages')
	}
	rest := json_map_to_json(&fields)
	result.defaults = decode_language_settings_content(&rest, path, mut context)!
	return result
}

// serde_json::Value recursively collects objects before the flattened macro
// visits their typed fields; duplicate keys at every depth use the last value.
fn normalize_value(source &string) !string {
	root := json_root_span(source)!
	if (*source)[root.start] == `{` {
		mut fields := map[string]JsonValue{}
		for member in json_members(source, root)! {
			raw := &(*source)[member.value.start..member.value.end]
			fields[member.name.clone()] = JsonValue{raw: normalize_value(raw)!}
		}
		return json_map_to_json(&fields)
	}
	if (*source)[root.start] == `[` {
		mut items := []string{}
		for child in json_array_spans(source, root)! { items << normalize_value(&(*source)[child.start..child.end])! }
		return '[' + items.join(',') + ']'
	}
	return (*source)[root.start..root.end]
}

fn equal_json(left &string, right &string) !bool {
	a := json_root_span(left)!
	b := json_root_span(right)!
	first := (*left)[a.start]
	second := (*right)[b.start]
	if first == `{` || second == `{` {
		if first != second { return false }
		lhs := json_map_from_json(left)!
		rhs := json_map_from_json(right)!
		if lhs.len != rhs.len { return false }
		for key, value in &lhs {
			if key !in rhs { return false }
			other := rhs[key].clone()
			if !equal_json(&value.raw, &other.raw)! { return false }
		}
		return true
	}
	if first == `[` || second == `[` {
		if first != second { return false }
		lhs := json_array_spans(left, a)!
		rhs := json_array_spans(right, b)!
		if lhs.len != rhs.len { return false }
		for index in 0 .. lhs.len {
			if !equal_json(&(*left)[lhs[index].start..lhs[index].end], &(*right)[rhs[index].start..rhs[index].end])! { return false }
		}
		return true
	}
	if first == `"` || second == `"` {
		if first != second { return false }
		return json2.decode[string](*left, strict: true)! == json2.decode[string](*right, strict: true)!
	}
	// serde_json Number distinguishes integer and floating point storage.
	lhs := (*left)[a.start..a.end]
	rhs := (*right)[b.start..b.end]
	if lhs in ['null','true','false'] || rhs in ['null','true','false'] { return lhs == rhs }
	left_float := lhs.contains('.') || lhs.contains('e') || lhs.contains('E') || lhs == '-0'
	right_float := rhs.contains('.') || rhs.contains('e') || rhs.contains('E') || rhs == '-0'
	if left_float != right_float { return false }
	if left_float { return strconv.atof64(lhs)! == strconv.atof64(rhs)! }
	return lhs == rhs
}

pub fn (value &AllLanguageSettingsContent) to_json() string {
	defaults := value.defaults.to_json()
	mut fields := []string{}
	if defaults.len > 2 { fields << defaults[1..defaults.len - 1] }
	if predictions := value.edit_predictions { fields << '"edit_predictions":' + predictions.to_json() }
	fields << '"languages":' + value.languages.to_json()
	if types := value.file_types { fields << '"file_types":' + types.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn formatter_list_from_json(source &string) !FormatterList {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] != `[` {
		return FormatterList{is_single: true, values: [formatter_from_json(source)!]}
	}
	mut values := []Formatter{}
	for span in json_array_spans(source, root)! { values << formatter_from_json(&(*source)[span.start..span.end])! }
	return FormatterList{values: values}
}
pub fn (value &FormatterList) to_json() string {
	if value.is_single {
		assert value.values.len == 1
		return value.values[0].to_json()
	}
	mut values := []string{}
	for item in &value.values { values << item.to_json() }
	return '[' + values.join(',') + ']'
}

pub fn language_server_formatter_specifier_from_json(source &string) !LanguageServerFormatterSpecifier {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		name := json2.decode[string](*source, strict: true)!
		if name != 'language_server' { return error('expected language_server') }
		return LanguageServerFormatterSpecifier{}
	}
	members := json_members(source, root)!
	known := ['language_server']
	reject_known_duplicates(&members, &known)!
	for member in &members {
		if member.name != 'language_server' { continue }
		raw := &(*source)[member.value.start..member.value.end]
		names := ['name']
		normalized := json_struct_text(raw, &names)!
		properties := json_members(&normalized, json_root_span(&normalized)!)!
		reject_known_duplicates(&properties, &names)!
		for property in &properties {
			if property.name != 'name' { continue }
			text := &normalized[property.value.start..property.value.end]
			if *text == 'null' { return LanguageServerFormatterSpecifier{} }
			return specifier_from_variant(LanguageServerVariantContent{is_specific: true, name: json2.decode[string](*text, strict: true)!})
		}
		return LanguageServerFormatterSpecifier{}
	}
	return error('missing language_server field')
}
pub fn (value &LanguageServerFormatterSpecifier) to_json() string {
	if value.kind == .current { return '"language_server"' }
	return '{"language_server":{"name":' + json2.encode(value.name) + '}}'
}

pub fn formatter_from_json(source &string) !Formatter {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		name := json2.decode[string](*source, strict: true)!
		return match name {
			'auto' { Formatter{} }
			'none' { Formatter{kind: .none_} }
			'prettier' { Formatter{kind: .prettier} }
			'language_server' { Formatter{kind: .language_server} }
			else { return error('unknown formatter') }
		}
	}
	members := json_members(source, root)!
	if members.len == 1 {
		member := &members[0]
		raw := &(*source)[member.value.start..member.value.end]
		if member.name in ['auto', 'none', 'prettier'] && *raw == 'null' {
			return Formatter{kind: match member.name { 'auto' { FormatterKind.auto } 'none' { .none_ } else { .prettier } }}
		}
		if member.name == 'code_action' { return Formatter{kind: .code_action, action: json2.decode[string](*raw, strict: true)!} }
		if member.name == 'external' {
			known := ['command', 'arguments']
			normalized := json_struct_text(raw, &known)!
			properties := json_members(&normalized, json_root_span(&normalized)!)!
			reject_known_duplicates(&properties, &known)!
			mut command := ?string(none)
			mut arguments := ?[]string(none)
			for property in &properties {
				text := &normalized[property.value.start..property.value.end]
				if property.name == 'command' { command = json2.decode[string](*text, strict: true)! }
				else if property.name == 'arguments' && *text != 'null' { arguments = strings_from_json(text)! }
			}
			return Formatter{kind: .external, command: command or { return error('missing formatter command') }, arguments: arguments}
		}
	}
	return Formatter{kind: .language_server, language_server: language_server_formatter_specifier_from_json(source)!}
}
pub fn (value &Formatter) to_json() string {
	return match value.kind {
		.auto { '"auto"' }
		.none_ { '"none"' }
		.prettier { '"prettier"' }
		.code_action { '{"code_action":' + json2.encode(value.action) + '}' }
		.external {
			arguments := if args := value.arguments { json2.encode(args) } else { 'null' }
			'{"external":{"command":' + json2.encode(value.command) + ',"arguments":' + arguments + '}}'
		}
		.language_server { value.language_server.to_json() }
	}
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

