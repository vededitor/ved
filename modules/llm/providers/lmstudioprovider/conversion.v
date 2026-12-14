// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import modules.llm.providers.googlecompletion as core
import modules.llm.providers.openaiclient as wire
import json2
import math

pub fn to_lmstudio_request(config &Model, request core.LanguageModelRequest) !ChatCompletionRequest {
	if request.contains_custom_tool_input() {
		return error('LM Studio does not support custom tools')
	}
	mut messages := []ChatMessage{}
	for message in request.messages {
		for content in message.content {
			match content.kind {
				.text {
					add_message_content_part(wire.MessagePart{ text: content.text.clone() }, message.role, mut messages)
				}
				.thinking, .redacted_thinking, .compaction, .reasoning_effort {}
				.image {
					add_message_content_part(wire.MessagePart{ kind: .image, image_url: wire.ImageUrl{ url: 'data:image/png;base64,' + content.image_source } }, message.role, mut messages)
				}
				.tool_use {
					if content.tool_use.input_kind != .json {
						return error('LM Studio does not support custom tool calls')
					}
					arguments_json := if value := wire.json_value(&content.tool_use.input.raw) {
						value.to_json()
					} else {
						''
					}
					call := ToolCall{ id: content.tool_use.id.clone(), name: content.tool_use.name.text(), arguments: arguments_json }
					if messages.len > 0 && messages.last().role == .assistant {
						messages[messages.len - 1].tool_calls << call
					} else {
						messages << ChatMessage{ role: .assistant, has_content: false, tool_calls: [call] }
					}
				}
				.tool_result {
					mut parts := []wire.MessagePart{}
					for part in content.tool_result.content {
						if part.is_image {
							parts << wire.MessagePart{ kind: .image, image_url: wire.ImageUrl{ url: 'data:image/png;base64,' + part.image_source } }
						} else {
							parts << wire.MessagePart{ text: part.text.clone() }
						}
					}
					messages << ChatMessage{ role: .tool, content: wire.content_from_parts(parts), tool_call_id: content.tool_result.tool_use_id.clone() }
				}
			}
		}
	}
	mut maximum := i32(-1)
	if value := request.max_output_tokens {
		if value > u64(0x7fffffff) {
			return error('out of range integral type conversion attempted')
		}
		maximum = i32(value)
	}
	mut tools := []FunctionDefinition{}
	for tool in request.tools {
		if tool.kind == .custom { return error('LM Studio does not support custom tools') }
		tools << FunctionDefinition{ name: tool.name.clone(), description: tool.description.clone(), parameters: tool.input_schema.clone() }
	}
	mut choice := ?ToolChoice(none)
	if selected := request.tool_choice {
		choice = match selected {
			.auto { ToolChoice.auto }
			.any { ToolChoice.required }
			.none { ToolChoice.none }
		}
	}
	return ChatCompletionRequest{ model: config.name.clone(), messages: messages, stream: true, stream_options: wire.StreamOptions{ include_usage: true }, max_tokens: maximum, stop: request.stop, temperature: request.temperature, tools: tools, tool_choice: choice }
}

pub fn add_message_content_part(part wire.MessagePart, role core.Role, mut messages []ChatMessage) {
	target := match role {
		.user { MessageRole.user }
		.assistant { MessageRole.assistant }
		.system { MessageRole.system }
	}
	if messages.len > 0 && messages.last().role == target && (target != .assistant || messages.last().has_content) {
		messages[messages.len - 1].content.push_part(part)
		return
	}
	messages << ChatMessage{ role: target, content: wire.content_from_parts([part]) }
}

pub fn language_model(model &Model) LanguageModel {
	name := if display := model.display_name { display.clone() } else { model.name.clone() }
	return LanguageModel{ id: model.name.clone(), name: name, telemetry_id: 'lmstudio/' + model.name, max_token_count: model.max_tokens, max_input_tokens: model.max_tokens, supports_tools: model.supports_tool_calls, tool_choice_auto: model.supports_tool_calls, tool_choice_any: model.supports_tool_calls, tool_choice_none: model.supports_tool_calls, supports_images: model.supports_images }
}

pub fn (message &ChatMessage) to_json() string {
	mut fields := ['"role":' + json2.encode(message.role.str()),
		'"content":' + if message.has_content { message.content.to_json() } else { 'null' }]
	if message.role == .assistant && message.tool_calls.len > 0 {
		mut calls := []string{}
		for call in &message.tool_calls {
			calls << '{"id":' + json2.encode(call.id) + ',"type":"function","function":{"name":' + json2.encode(call.name) + ',"arguments":' + json2.encode(call.arguments) + '}}'
		}
		fields << '"tool_calls":[' + calls.join(',') + ']'
	}
	if message.role == .tool { fields << '"tool_call_id":' + json2.encode(message.tool_call_id) }
	return '{' + fields.join(',') + '}'
}

pub fn (request &ChatCompletionRequest) encode_json() string {
	mut messages := []string{}
	for message in &request.messages { messages << message.to_json() }
	mut fields := ['"model":' + json2.encode(request.model), '"messages":[' + messages.join(',') + ']',
		'"stream":' + request.stream.str()]
	if options := request.stream_options {
		fields << '"stream_options":{"include_usage":' + options.include_usage.str() + '}'
	}
	if value := request.max_tokens { fields << '"max_tokens":' + value.str() }
	if stop := request.stop { fields << '"stop":' + json2.encode(stop) }
	if temperature := request.temperature {
		fields << '"temperature":' + if math.is_inf(temperature, 0) || math.is_nan(temperature) {
			'null'
		} else {
			temperature.str()
		}
	}
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in &request.tools {
			description := if value := tool.description { json2.encode(value) } else { 'null' }
			parameters := if value := tool.parameters { value.raw.clone() } else { 'null' }
			tools << '{"type":"function","function":{"name":' + json2.encode(tool.name) + ',"description":' + description + ',"parameters":' + parameters + '}}'
		}
		fields << '"tools":[' + tools.join(',') + ']'
	}
	if choice := request.tool_choice { fields << '"tool_choice":' + json2.encode(choice.str()) }
	return '{' + fields.join(',') + '}'
}
