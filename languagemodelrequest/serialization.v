// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelrequest

import json2
import encoding.utf8

// serde_json strings and object keys must be valid UTF-8. JSON2 also supports
// lone UTF-16 surrogate escapes as WTF-8, so reject that extra input here.
fn validate_json_utf8(value &json2.Any) ! {
	match value {
		string {
			if !utf8.validate_str(value) {
				return error('invalid unicode code point in JSON string')
			}
		}
		map[string]json2.Any {
			for key, item in value {
				if !utf8.validate_str(key) {
					return error('invalid unicode code point in JSON object key')
				}
				validate_json_utf8(item)!
			}
		}
		[]json2.Any {
			for item in value { validate_json_utf8(item)! }
		}
		else {}
	}
}

fn decode_json(source &string) !json2.Any {
	value := json2.decode[json2.Any](source.clone())!
	validate_json_utf8(&value)!
	return value
}

pub fn parse_json(source &string) !JsonValue {
	value := decode_json(source)!
	return JsonValue{canonical_json(value)}
}

fn canonical_json(value &json2.Any) string {
	match value {
		map[string]json2.Any {
			mut fields := []string{}
			for key, item in value {
				fields << '${quoted(&key)}:${canonical_json(item)}'
			}
			return '{' + fields.join(',') + '}'
		}
		[]json2.Any {
			mut items := []string{}
			for item in value { items << canonical_json(item) }
			return '[' + items.join(',') + ']'
		}
		else { return value.json_str() }
	}
}

fn quoted(text &string) string { return json2.Any(text.clone()).json_str() }

fn quoted_owned(text string) string { return quoted(&text) }

fn pretty_json(value &json2.Any) string {
	encoded := canonical_json(value)
	owned_value := json2.decode[json2.Any](encoded.clone()) or { return encoded }
	return json2.encode[json2.Any](owned_value, prettify: true, indent_string: '  ')
}

// The pinned workspace enables serde_json's preserve_order feature. The last
// matching key in insertion order wins, including a final nonstring value.
pub fn image_from_json(object &map[string]json2.Any) ?LanguageModelImage {
	mut has_source := false
	mut source := ''
	for key, value in object {
		if !utf8.validate_str(key) { return none }
		if key.to_lower() == 'source' {
			if value is string {
				if !utf8.validate_str(value) { return none }
				source = value.clone()
				has_source = true
			} else {
				source = ''
				has_source = false
			}
		}
	}
	if !has_source { return none }
	return new_image(source)
}

fn get_field(object &map[string]json2.Any, field &string) ?JsonValue {
	for key, value in object {
		if key.to_lower() == field.to_lower() {
			return JsonValue{canonical_json(value)}
		}
	}
	return none
}

fn json_string(value &JsonValue) ?string {
	decoded := json2.decode[json2.Any](value.encoded.clone()) or { return none }
	if decoded is string { return decoded.clone() }
	return none
}

pub fn deserialize_content(source &string) !LanguageModelToolResultContent {
	value := decode_json(source)!
	return content_from_json_value(&value)
}

fn content_from_json_value(value &json2.Any) !LanguageModelToolResultContent {
	// 1. Try as plain string
	if value is string { return content_from_str(value) }
	// 2. Try as object
	if value is map[string]json2.Any {
		borrowed_literal_1 := 'type'
		if type_value := get_field(value, &borrowed_literal_1) {
			borrowed_literal_2 := 'text'
			if text_value := get_field(value, &borrowed_literal_2) {
				if type_string := json_string(&type_value) {
					if type_string.to_lower() == 'text' {
						if text := json_string(&text_value) { return content_from_string(text) }
					}
				}
			}
		}
		if value.len == 1 {
			borrowed_literal_3 := 'text'
			if text_value := get_field(value, &borrowed_literal_3) {
				if text := json_string(&text_value) { return content_from_string(text) }
			}
			borrowed_literal_4 := 'image'
			if image_value := get_field(value, &borrowed_literal_4) {
				decoded := json2.decode[json2.Any](image_value.encoded.clone())!
				if decoded is map[string]json2.Any {
					if image := image_from_json(&decoded) { return content_from_image(image) }
				}
			}
		}
		if image := image_from_json(value) { return content_from_image(image) }
	}
	return error('data did not match any variant of LanguageModelToolResultContent. Expected either a string, an object with \'type\': \'text\', a wrapped variant like {"Text": "..."}, or an image object. Got: ${pretty_json(value)}')
}

pub fn deserialize_content_vec(source &string) ![]LanguageModelToolResultContent {
	value := decode_json(source)!
	mut result := []LanguageModelToolResultContent{}
	if value is []json2.Any {
		for item in value { result << content_from_json_value(&item)! }
	} else {
		result << content_from_json_value(&value)!
	}
	return result
}

pub fn serialize_content(content &LanguageModelToolResultContent) string {
	return match content {
		ToolText { '{"Text":${quoted(content.text.borrow())}}' }
		LanguageModelImage { '{"Image":{"source":${quoted(content.source.borrow())}}}' }
	}
}

pub fn serialize_content_vec(content &[]LanguageModelToolResultContent) string {
	mut parts := []string{}
	for index in 0 .. content.len { parts << serialize_content(&(*content)[index]) }
	return '[' + parts.join(',') + ']'
}

pub fn serialize_provider_state(state &ProviderCompactionState) string {
	return '{"provider_id":${quoted(state.provider_id())},"format":${quoted(state.format())},"payload":${quoted(state.payload())}}'
}

fn serialize_tool_use_input(input &LanguageModelToolUseInput) string {
	return match input {
		JsonToolInput { '{"type":"json","value":${input.value.encoded}}' }
		TextToolInput { '{"type":"text","value":${quoted(&input.value)}}' }
	}
}

fn serialize_compacted_context(context &CompactedContext) string {
	return match context {
		ProviderCompactionState { '{"ProviderState":${serialize_provider_state(context)}}' }
		SummaryContext {
			state := if context.provider_state != none {
				provider := context.provider_state.clone()
				serialize_provider_state(&provider)
			} else {
				'null'
			}
			'{"Summary":{"content":${quoted(context.content.borrow())},"provider_state":${state}}}'
		}
	}
}

pub fn serialize_message_content(content &MessageContent) string {
	return match content {
		Text { '{"Text":${quoted(&content.text)}}' }
		Thinking {
			signature := if value := content.signature { quoted(&value) } else { 'null' }
			'{"Thinking":{"text":${quoted(&content.text)},"signature":${signature}}}'
		}
		RedactedThinking { '{"RedactedThinking":${quoted(&content.text)}}' }
		LanguageModelImage { '{"Image":{"source":${quoted(content.source.borrow())}}}' }
		LanguageModelToolUse {
			signature := if value := content.thought_signature { quoted(&value) } else { 'null' }
			'{"ToolUse":{"id":${quoted(&content.id)},"name":${quoted(&content.name)},"raw_input":${quoted(&content.raw_input)},"input":${serialize_tool_use_input(&content.input)},"is_input_complete":${content.is_input_complete},"thought_signature":${signature}}}'
		}
		LanguageModelToolResult {
			output := if value := content.output { value.encoded.clone() } else { 'null' }
			'{"ToolResult":{"tool_use_id":${quoted(&content.tool_use_id)},"tool_name":${quoted(content.tool_name.borrow())},"is_error":${content.is_error},"content":${serialize_content_vec(&content.content)},"output":${output}}}'
		}
		Compaction { '{"Compaction":${serialize_compacted_context(&content.context)}}' }
		ReasoningEffort {
			vendor := match content.model_vendor {
				.anthropic { 'anthropic' }
				.open_ai { 'openai' }
				.google { 'google' }
				.x_ai { 'xai' }
			}
			'{"ReasoningEffort":{"model_vendor":${quoted(&vendor)},"effort":${quoted(&content.effort)}}}'
		}
	}
}

fn serialize_message(message &LanguageModelRequestMessage) string {
	mut parts := []string{}
	for index in 0 .. message.content.len {
		parts << serialize_message_content(&message.content[index])
	}
	mut result := '{"role":${quoted_owned(message.role.str())},"content":[' + parts.join(',') + '],"cache":${message.cache}'
	if message.reasoning_details != none {
		details := message.reasoning_details.clone()
		result += ',"reasoning_details":${details.get().encoded}'
	}
	return result + '}'
}

fn serialize_tool_input(input &LanguageModelRequestToolInput) string {
	return match input {
		FunctionToolInput {
			'{"Function":{"input_schema":${input.input_schema.encoded},"use_input_streaming":${input.use_input_streaming}}}'
		}
		CustomToolInput {
			mut format := 'null'
			if input.format != none {
				value := input.format.clone()
				format = match value {
					TextFormat { '"Text"' }
					GrammarFormat {
						'{"Grammar":{"syntax":${quoted_owned(value.syntax.str())},"definition":${quoted(&value.definition)}}}'
					}
				}
			}
			'{"Custom":{"format":${format}}}'
		}
	}
}

pub fn serialize_request(request &LanguageModelRequest) string {
	mut messages := []string{}
	for index in 0 .. request.messages.len {
		messages << serialize_message(&request.messages[index])
	}
	mut tools := []string{}
	for index in 0 .. request.tools.len {
		tool := &request.tools[index]
		tools << '{"name":${quoted(&tool.name)},"description":${quoted(&tool.description)},"input":${serialize_tool_input(&tool.input)}}'
	}
	mut stops := []string{}
	for index in 0 .. request.stop.len { stops << quoted(&request.stop[index]) }
	intent := if value := request.intent { quoted_owned(value.str()) } else { 'null' }
	choice := if value := request.tool_choice {
		name := match value {
			.auto { 'Auto' }
			.any { 'Any' }
			.none { 'None' }
		}
		quoted(&name)
	} else {
		'null'
	}
	temperature := if value := request.temperature { json2.Any(value).json_str() } else { 'null' }
	speed := if value := request.speed { quoted_owned(value.str()) } else { 'null' }
	thread_id := if value := request.thread_id { quoted(&value) } else { 'null' }
	prompt_id := if value := request.prompt_id { quoted(&value) } else { 'null' }
	effort := if value := request.thinking_effort { quoted(&value) } else { 'null' }
	mut result := '{"thread_id":${thread_id},"prompt_id":${prompt_id},"intent":${intent},"messages":[' +
		messages.join(',') + '],"tools":[' + tools.join(',') + '],"tool_choice":${choice},"stop":[' + stops.join(',') +
		'],"temperature":${temperature},"thinking_allowed":${request.thinking_allowed},"thinking_effort":${effort},"speed":${speed}'
	if key := request.prompt_cache_key { result += ',"prompt_cache_key":${quoted(&key)}' }
	if limit := request.compact_at_tokens { result += ',"compact_at_tokens":${limit}' }
	if limit := request.max_output_tokens { result += ',"max_output_tokens":${limit}' }
	return result + '}'
}
