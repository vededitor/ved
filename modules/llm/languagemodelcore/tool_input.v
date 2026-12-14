// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelcore

import json2
import modules.llm.providers.openaiclient as wire

pub enum ToolInputKind {
	json
	text
}

pub struct LanguageModelToolUseInput implements IClone {
pub:
	kind       ToolInputKind
	json_value JsonValue
	text       string
}

pub fn tool_input_json(raw &string) !LanguageModelToolUseInput {
	return LanguageModelToolUseInput{ kind: .json, json_value: wire.json_value(raw)! }
}

pub fn tool_input_text(text string) LanguageModelToolUseInput {
	return LanguageModelToolUseInput{ kind: .text, text: text }
}

pub fn (input &LanguageModelToolUseInput) serialize() string {
	value := if input.kind == .json {
		input.json_value.to_json()
	} else {
		json2.encode(input.text.clone())
	}
	return '{"type":' + json2.encode(input.kind.str()) + ',"value":' + value + '}'
}

pub fn deserialize_tool_input(raw &string) !LanguageModelToolUseInput {
	value := wire.json_value(raw)!
	if fields := json_object_fields(raw) {
		if fields.len == 2 && 'type' in fields && 'value' in fields {
			if kind := json2.decode[string](fields['type'].clone(), strict: true) {
				if kind == 'json' {
					raw_value := fields['value'].clone()
					return tool_input_json(&raw_value)!
				}
				if kind == 'text' {
					text := json2.decode[string](fields['value'].clone(), strict: true) or { return error('text tool input must be a string') }
					return tool_input_text(text)
				}
			}
		}
	}
	return LanguageModelToolUseInput{ kind: .json, json_value: value }
}

pub fn (input &'a LanguageModelToolUseInput) as_json['a]() ?&'a JsonValue {
	if input.kind == .json { return &input.json_value }
	return none
}

pub fn (input &LanguageModelToolUseInput) parse[T]() !T {
	if input.kind == .text { return error('custom tool text input cannot be parsed as JSON') }
	return json2.decode[T](input.json_value.to_json(), strict: true) or { return error('failed to parse JSON tool input: ' + err.msg()) }
}

pub fn (input LanguageModelToolUseInput) into_json() !JsonValue {
	if input.kind == .text { return error('custom tool text input cannot be used as JSON') }
	return input.json_value
}

pub fn (input &LanguageModelToolUseInput) to_display_json() JsonValue {
	if input.kind == .json { return input.json_value.clone() }
	encoded := json2.encode(input.text.clone())
	return wire.json_value(&encoded) or { panic(err) }
}

// serde_json object access without a float roundtrip: retain each validated
// value's exact token span, including unsigned integers through u64::MAX.
fn json_object_fields(raw &string) !map[string]string {
	_ = wire.json_value(raw)!
	text := raw.trim_space()
	if !text.starts_with('{') { return error('expected JSON object') }
	mut result := map[string]string{}
	mut cursor := 1
	for cursor < text.len {
		for cursor < text.len && text[cursor].is_space() { cursor++ }
		if text[cursor] == `}` { break }
		key_start := cursor
		cursor++
		for cursor < text.len {
			if text[cursor] == `\\` {
				cursor += 2
				continue
			}
			if text[cursor] == `"` {
				cursor++
				break
			}
			cursor++
		}
		key := json2.decode[string](text[key_start..cursor], strict: true)!
		for cursor < text.len && text[cursor].is_space() { cursor++ }
		cursor++ // validated colon
		for cursor < text.len && text[cursor].is_space() { cursor++ }
		value_start := cursor
		mut nesting := 0
		mut quoted := false
		for cursor < text.len {
			ch := text[cursor]
			if quoted {
				if ch == `\\` {
					cursor += 2
					continue
				}
				if ch == `"` { quoted = false }
			} else {
				if ch == `"` {
					quoted = true
				} else if ch in [`[`, `{`] {
					nesting++
				} else if ch in [`]`, `}`] {
					if nesting == 0 { break }
					nesting--
				} else if ch == `,` && nesting == 0 {
					break
				}
			}
			cursor++
		}
		result[key] = text[value_start..cursor].trim_space().clone()
		if text[cursor] == `}` { break }
		cursor++
	}
	return result
}

fn object_field(fields &map[string]string, key string) ?string {
	if key !in *fields { return none }
	return (*fields)[key].clone()
}
