// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaclient

import encoding.utf8
import json2
import math

struct RawField { key string value string }
struct RawObject { fields []RawField }

fn json_whitespace(value u8) bool { return value == ` ` || value == `\t` || value == `\n` || value == `\r` }
fn skip_whitespace(value &string, offset int) int {
	mut pos := offset
	for pos < value.len && json_whitespace((*value)[pos]) { pos++ }
	return pos
}
fn string_end(value &string, offset int) int {
	mut pos := offset + 1
	for pos < value.len {
		if (*value)[pos] == `\\` { pos += 2; continue }
		if (*value)[pos] == `"` { return pos + 1 }
		pos++
	}
	return pos
}
fn value_end(value &string, offset int) int {
	mut pos := offset
	mut depth := 0
	for pos < value.len {
		ch := (*value)[pos]
		if ch == `"` { pos = string_end(value, pos); continue }
		if ch == `{` || ch == `[` { depth++ }
		if ch == `}` || ch == `]` { if depth == 0 { return pos }; depth-- }
		if ch == `,` && depth == 0 { return pos }
		pos++
	}
	return pos
}
// Validate first, then retain every object member in encounter order. Converting
// ModelShow's root directly to a map would lose its visitor's duplicate handling.
fn raw_object(text &string) !RawObject {
	if !utf8.validate_str(*text) { return error('JSON input is not valid UTF-8') }
	_ := json2.decode[json2.Any](*text, strict: true)!
	mut pos := skip_whitespace(text, 0)
	if pos == text.len || (*text)[pos] != `{` { return error('expected an object') }
	pos++
	mut fields := []RawField{}
	for {
		pos = skip_whitespace(text, pos)
		if (*text)[pos] == `}` { break }
		end_key := string_end(text, pos)
		key := json2.decode[string]((*text)[pos..end_key], strict: true)!
		pos = skip_whitespace(text, end_key) + 1
		pos = skip_whitespace(text, pos)
		end_value := value_end(text, pos)
		fields << RawField{ key: key, value: (*text)[pos..end_value].trim_space() }
		pos = skip_whitespace(text, end_value)
		if (*text)[pos] == `}` { break }
		pos++
	}
	return RawObject{ fields: fields }
}
fn (object &RawObject) field(key string, required bool) !string {
	mut found := -1
	for i in 0 .. object.fields.len {
		if object.fields[i].key == key {
			if found >= 0 { return error('duplicate field `${key}`') }
			found = i
		}
	}
	if found >= 0 { return object.fields[found].value.clone() }
	if required { return error('missing field `${key}`') }
	return 'null'
}
fn (object &RawObject) last_field(key &string) ?string {
	mut i := object.fields.len
	for i > 0 { i--; if object.fields[i].key == *key { return object.fields[i].value.clone() } }
	return none
}

pub fn json_value(text &string) !JsonValue {
	_ := json2.decode[json2.Any](*text, strict: true)!
	return JsonValue{ raw: text.clone() }
}
fn trim_unicode(text &string) string {
	values := text.runes()
	mut start := 0
	mut end := values.len
	for start < end && utf8.is_space(values[start]) { start++ }
	for end > start && utf8.is_space(values[end - 1]) { end-- }
	return values[start..end].string()
}
fn parse_rust_u64(text &string, allow_plus bool) ?u64 {
	if text.len == 0 { return none }
	start := if allow_plus && (*text)[0] == `+` { 1 } else { 0 }
	if start == text.len { return none }
	mut value := u64(0)
	for i in start .. text.len {
		ch := (*text)[i]
		if ch < `0` || ch > `9` { return none }
		digit := u64(ch - `0`)
		if value > (u64(18446744073709551615) - digit) / 10 { return none }
		value = value * 10 + digit
	}
	return value
}
fn decode_thinking_value(text &string) !ThinkingValue {
	value := json2.decode[json2.Any](*text, strict: true)!
	match value {
		bool { return ThinkingValue(value) }
		string { return ThinkingValue(value.clone()) }
		else { return error('expected a boolean or a thinking level string') }
	}
}
fn decode_thinking(text &string) !Thinking {
	object := raw_object(text)!
	values_raw := object.field('values', true)!
	values := json2.decode[[]json2.Any](values_raw, strict: true)!
	mut decoded := []ThinkingValue{}
	for value in values {
		match value {
			bool { decoded << ThinkingValue(value) }
			string { decoded << ThinkingValue(value.clone()) }
			else { return error('expected a boolean or a thinking level string') }
		}
	}
	default_raw := object.field('default', true)!
	return Thinking{ values: decoded, default_value: decode_thinking_value(&default_raw)! }
}

pub fn model_show_expecting() string { return 'a ModelShow object' }

pub fn decode_model_show(text &string) !ModelShow {
	object := raw_object(text) or { return error('${model_show_expecting()}: ${err.msg()}') }
	return visit_model_show(&object)!
}
fn visit_model_show(object &RawObject) !ModelShow {
	mut capabilities := []string{}
	mut architecture := ?string(none)
	mut context_length := ?u64(none)
	mut num_ctx := ?u64(none)
	mut thinking := ?Thinking(none)
	for field in object.fields {
		match field.key {
			'capabilities' { capabilities = json2.decode[[]string](field.value, strict: true)! }
			'parameters' {
				parameters := json2.decode[string](field.value, strict: true)!
				for line in parameters.split('\n') {
					if start := line.index('num_ctx') {
						part := line[start + 7..]
						trimmed := trim_unicode(&part)
						if value := parse_rust_u64(&trimmed, true) { num_ctx = value; break }
					}
				}
			}
			'thinking' { thinking = if field.value == 'null' { none } else { decode_thinking(&field.value)! } }
			'model_info' {
				if field.value.starts_with('{') {
					info := raw_object(&field.value)!
					key := 'general.architecture'
					architecture = none
					if raw := info.last_field(&key) {
						if raw.starts_with('"') { architecture = json2.decode[string](raw, strict: true)! }
					}
					if arch := architecture {
						context_key := '${arch}.context_length'
						context_length = none
						if raw := info.last_field(&context_key) { context_length = parse_rust_u64(&raw, false) }
					}
				}
			}
			else {}
		}
	}
	return ModelShow{ capabilities: capabilities, architecture: architecture,
		context_length: if value := num_ctx { value } else { context_length }, thinking: thinking }
}

fn encode_thinking_value(value &ThinkingValue) string {
	match value { bool { return json2.encode(value) } string { return json2.encode(value) } }
}
fn encode_keep_alive(value &KeepAlive) string {
	match value { i64 { return value.str() } string { return json2.encode(value) } }
}
fn encode_optional_string(value ?string) string { if text := value { return json2.encode(text) }; return 'null' }
fn encode_tool_call(call &OllamaToolCall) string {
	return '{"id":${json2.encode(call.id)},"function":{"name":${json2.encode(call.function.name)},"arguments":${call.function.arguments.raw}}}'
}
fn encode_message(message &ChatMessage) string {
	mut fields := ['"role":${json2.encode(message.role.str())}', '"content":${json2.encode(message.content)}']
	if message.role == .assistant {
		mut calls := 'null'
		if list := message.tool_calls {
			mut encoded := []string{}
			for call in list { encoded << encode_tool_call(&call) }
			calls = '[' + encoded.join(',') + ']'
		}
		fields << '"tool_calls":${calls}'
		fields << '"thinking":${encode_optional_string(message.thinking)}'
	}
	if message.role == .tool { fields << '"tool_name":${json2.encode(message.tool_name)}' }
	if message.role != .system { if images := message.images { fields << '"images":${json2.encode(images)}' } }
	return '{' + fields.join(',') + '}'
}
fn encode_float(value f32) string { return if math.is_nan(value) || math.is_inf(value, 0) { 'null' } else { json2.encode(value) } }
fn encode_options(options &ChatOptions) string {
	mut fields := []string{}
	if value := options.num_ctx { fields << '"num_ctx":${value}' }
	if value := options.num_predict { fields << '"num_predict":${value}' }
	if value := options.stop { fields << '"stop":${json2.encode(value)}' }
	if value := options.temperature { fields << '"temperature":${encode_float(value)}' }
	if value := options.top_p { fields << '"top_p":${encode_float(value)}' }
	return '{' + fields.join(',') + '}'
}
pub fn encode_request(request &ChatRequest) !string {
	mut messages := []string{}
	for message in request.messages { messages << encode_message(&message) }
	mut tools := []string{}
	for tool in request.tools {
		parameters := if value := tool.function.parameters { value.raw.clone() } else { 'null' }
		tools << '{"type":"function","function":{"name":${json2.encode(tool.function.name)},"description":${encode_optional_string(tool.function.description)},"parameters":${parameters}}}'
	}
	options := if value := request.options { encode_options(&value) } else { 'null' }
	think := if value := request.think { encode_thinking_value(&value) } else { 'null' }
	encoded := '{"model":${json2.encode(request.model)},"messages":[' + messages.join(',') + '],"stream":${request.stream},"keep_alive":${encode_keep_alive(&request.keep_alive)},"options":${options},"tools":[' + tools.join(',') + '],"think":${think}}'
	_ := json2.decode[json2.Any](encoded, strict: true)!
	return encoded
}

// The enclosing raw_object already validated the JSON. Slice each call from
// that input so duplicate keys and large integers survive until typed decoding.
fn decode_tool_calls(raw &string) ![]OllamaToolCall {
	if !raw.starts_with('[') { return error('expected an array of tool calls') }
	mut decoded := []OllamaToolCall{}
	mut pos := skip_whitespace(raw, 1)
	for pos < raw.len && (*raw)[pos] != `]` {
		end := value_end(raw, pos)
		wire := (*raw)[pos..end]
		call := raw_object(&wire)!
		id := json2.decode[string](call.field('id', true)!, strict: true)!
		function_raw := call.field('function', true)!
		function := raw_object(&function_raw)!
		name := json2.decode[string](function.field('name', true)!, strict: true)!
		call_arguments := function.field('arguments', true)!
		decoded << OllamaToolCall{ id: id, function: OllamaFunctionCall{ name: name, arguments: JsonValue{ raw: call_arguments } } }
		if end >= raw.len || (*raw)[end] == `]` { break }
		pos = skip_whitespace(raw, end + 1)
	}
	return decoded
}

fn decode_message(text &string) !ChatMessage {
	object := raw_object(text)!
	role := json2.decode[string](object.field('role', true)!, strict: true)!
	content := json2.decode[string](object.field('content', true)!, strict: true)!
	match role {
		'system' { return ChatMessage{ role: .system, content: content } }
		'user' { return ChatMessage{ role: .user, content: content, images: decode_string_array_option(object.field('images', false)!)!.value } }
		'tool' { return ChatMessage{ role: .tool, content: content, tool_name: json2.decode[string](object.field('tool_name', true)!, strict: true)!, images: decode_string_array_option(object.field('images', false)!)!.value } }
		'assistant' {
			calls_raw := object.field('tool_calls', false)!
			mut calls := ?[]OllamaToolCall(none)
			if calls_raw != 'null' {
				calls = decode_tool_calls(&calls_raw)!
			}
			return ChatMessage{ role: .assistant, content: content, tool_calls: calls,
				images: decode_string_array_option(object.field('images', false)!)!.value,
				thinking: decode_string_option(object.field('thinking', false)!)!.value }
		}
		else { return error('unknown role `${role}`') }
	}
}
pub fn decode_delta(text &string) !ChatResponseDelta {
	object := raw_object(text)!
	message := object.field('message', true)!
	return ChatResponseDelta{
		model: json2.decode[string](object.field('model', true)!, strict: true)!
		created_at: json2.decode[string](object.field('created_at', true)!, strict: true)!
		message: decode_message(&message)!
		done_reason: decode_string_option(object.field('done_reason', false)!)!.value
		done: json2.decode[bool](object.field('done', true)!, strict: true)!
		prompt_eval_count: decode_u64_option(object.field('prompt_eval_count', false)!)!.value
		eval_count: decode_u64_option(object.field('eval_count', false)!)!.value
	}
}

struct StringOption { value ?string }
struct StringsOption { value ?[]string }
struct U64Option { value ?u64 }
fn decode_string_option(raw string) !StringOption { return StringOption{ value: if raw == 'null' { none } else { json2.decode[string](raw, strict: true)! } } }
fn decode_string_array_option(raw string) !StringsOption { return StringsOption{ value: if raw == 'null' { none } else { json2.decode[[]string](raw, strict: true)! } } }
fn decode_u64_option(raw string) !U64Option { return U64Option{ value: if raw == 'null' { none } else { json2.decode[u64](raw, strict: true)! } } }

fn encode_thinking(thinking &Thinking) string {
	mut values := []string{}
	for value in thinking.values { values << encode_thinking_value(&value) }
	return '{"values":[' + values.join(',') + '],"default":${encode_thinking_value(&thinking.default_value)}}'
}
pub fn encode_model(model &Model) string {
	display := if model.has_display_name { json2.encode(model.display_name_override) } else { 'null' }
	keep_alive := if value := model.keep_alive { encode_keep_alive(&value) } else { 'null' }
	thinking := if value := model.thinking { encode_thinking(&value) } else { 'null' }
	return '{"name":${json2.encode(model.name)},"display_name":${display},"max_tokens":${model.max_tokens},"keep_alive":${keep_alive},"supports_tools":${json2.encode(model.supports_tools)},"supports_vision":${json2.encode(model.supports_vision)},"supports_thinking":${json2.encode(model.supports_thinking)},"thinking":${thinking},"disabled":${encode_optional_string(model.disabled)}}'
}
struct BoolOption { value ?bool }
fn decode_bool_option(raw string) !BoolOption { return BoolOption{ value: if raw == 'null' { none } else { json2.decode[bool](raw, strict: true)! } } }
pub fn decode_model(text &string) !Model {
	object := raw_object(text)!
	display := decode_string_option(object.field('display_name', false)!)!
	keep_raw := object.field('keep_alive', false)!
	mut keep_alive := ?KeepAlive(none)
	if keep_raw != 'null' {
		keep_alive = if keep_raw.starts_with('"') { KeepAlive(json2.decode[string](keep_raw, strict: true)!) } else { KeepAlive(json2.decode[i64](keep_raw, strict: true)!) }
	}
	thinking_raw := object.field('thinking', false)!
	return Model{
		name: json2.decode[string](object.field('name', true)!, strict: true)!
		display_name_override: display.value or { '' }
		has_display_name: display.value != none
		max_tokens: json2.decode[u64](object.field('max_tokens', true)!, strict: true)!
		keep_alive: keep_alive
		supports_tools: decode_bool_option(object.field('supports_tools', false)!)!.value
		supports_vision: decode_bool_option(object.field('supports_vision', false)!)!.value
		supports_thinking: decode_bool_option(object.field('supports_thinking', false)!)!.value
		thinking: if thinking_raw == 'null' { none } else { decode_thinking(&thinking_raw)! }
		disabled: decode_string_option(object.field('disabled', false)!)!.value
	}
}
