// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import encoding.base64
import encoding.utf8
import json2

fn decode_base64(text &string) ![]u8 {
	if text.len % 4 != 0 { return error('invalid base64 length') }
	mut padding := 0
	for i, c in text.bytes() {
		if c == `=` {
			padding++
			if i < text.len - 2 || padding > 2 { return error('invalid base64 padding') }
		} else if padding > 0 || !((c >= `A` && c <= `Z`) || (c >= `a` && c <= `z`) || (c >= `0` && c <= `9`) || c == `+` || c == `/`) {
			return error('invalid base64 character')
		}
	}
	decoded := base64.decode(*text)
	if base64.encode(decoded) != *text { return error('invalid base64 trailing bits') }
	return decoded
}

fn normalized_json(text &string) !string {
	value := json2.decode[json2.Any](*text)!
	if value is json2.Null { return '{}' }
	return value.json_str()
}

pub fn prepare_bedrock_content(content []Content, tool_result_images_as_siblings bool) []Content {
	mut prepared := []Content{cap: content.len}
	mut images := []Content{}
	for block in content {
		if block.kind == .tool_result && tool_result_images_as_siblings {
			mut result := block.clone()
			result.parts = []Content{}
			mut has_images := false
			for part in block.parts {
				if part.kind == .image {
					has_images = true
					images << part.clone()
				} else {
					result.parts << part.clone()
				}
			}
			if has_images && result.parts.len == 0 {
				result.parts << Content{ kind: .text, text: 'See the attached image output.' }
			}
			prepared << result.clone()
		} else {
			// OpenAI expects parallel tool results before their sibling images.
			prepared << images.clone()
			images = []Content{}
			prepared << block.clone()
		}
	}
	prepared << images.clone()
	return prepared
}

pub fn into_bedrock(request LanguageModelRequest, model &ConverseModel, guardrail_identifier ?string, guardrail_version ?string) !BedrockRequest {
	if model.max_output_tokens == ?u64(0) {
		return error('available_models entry `${model.id}` sets max_output_tokens to 0; the output limit must be positive')
	}
	mut max_output_tokens := model.max_output_tokens
	if requested := request.max_output_tokens {
		max_output_tokens = if cap := model.max_output_tokens {
			if requested < cap { requested } else { cap }
		} else {
			requested
		}
	}
	openai := is_openai_model(model)
	if request.tool_choice == ?ToolChoice(.any) && !supports_forced_tool_use(model) {
		return error('${model.request_id} does not support forced tool use')
	}
	mut messages := []BedrockMessage{}
	mut system_text := ''
	mut has_tool_content := false
	for message in request.messages {
		if message.contents_empty() { continue }
		mut replay_reasoning := !openai
		if source := message.stored_reasoning_source() {
			replay_reasoning = source == reasoning_source(model)
		} else if id := anthropic_model_id(model) {
			replay_reasoning = replay_reasoning && !binds_thinking_blocks(&id)
		}
		if message.role == .system {
			if system_text.len > 0 { system_text += '\n\n' }
			system_text += message.string_contents()
			continue
		}
		// A custom tool anywhere in this message fails before content is encoded.
		for content in message.content {
			if content.kind == .tool_use && content.custom_tool {
				return error('Bedrock does not support custom tools')
			}
		}
		mut blocks := []Content{}
		for content in message.content {
			match content.kind {
				.text {
					if content.text.len > 0 { blocks << content.clone() }
				}
				.compaction, .reasoning_effort, .cache_point {}
				.thinking {
					// DeepSeek R1 rejects reasoning blocks; unsigned cancelled thoughts
					// are invalid and must not be replayed either.
					if replay_reasoning && !model.base_model_id.contains('deepseek.r1-v1:0') && content.signature != none {
						blocks << content.clone()
					}
				}
				.redacted_thinking {
					if !replay_reasoning || model.base_model_id.contains('deepseek.r1-v1:0') {
						continue
					}
					bytes := decode_base64(&content.text) or { continue }
					blocks << Content{ kind: .redacted_thinking, data: bytes }
				}
				.tool_use {
					has_tool_content = true
					input := normalized_json(&content.input_json) or { return error('invalid tool input: ${err}') }
					blocks << Content{ kind: .tool_use, id: content.id.clone(), name: content.name.clone(), input_json: input }
				}
				.tool_result {
					has_tool_content = true
					mut parts := []Content{}
					for part in content.parts {
						if part.kind == .image {
							data := decode_base64(&part.text) or {
								parts << Content{ kind: .text, text: '[Failed to decode tool result image: ${err}]' }
								continue
							}
							parts << Content{ kind: .image, data: data }
						} else {
							parts << Content{ kind: .text, text: part.text.clone() }
						}
					}
					blocks << Content{ kind: .tool_result, id: content.id.clone(), is_error: content.is_error, parts: parts }
				}
				.image {
					data := decode_base64(&content.text) or { continue }
					blocks << Content{ kind: .image, data: data }
				}
			}
		}
		for block in blocks {
			if !model.supports_tool_use && block.kind in [.tool_use, .tool_result] {
				return error('${model.display_name} cannot accept tool calls in this thread. Choose another model or start a new thread.')
			}
			mut has_image := block.kind == .image
			if block.kind == .tool_result {
				for part in block.parts { if part.kind == .image { has_image = true } }
			}
			if !model.supports_images && has_image {
				return error('${model.display_name} cannot accept images in this thread. Choose another model or start a new thread.')
			}
		}
		blocks = prepare_bedrock_content(blocks.clone(), openai)
		if message.cache && model.supports_caching && blocks.len > 0 {
			blocks << Content{ kind: .cache_point }
		}
		if blocks.len == 0 { continue }
		if messages.len > 0 && messages.last().role == message.role {
			messages[messages.len - 1].content << blocks
		} else {
			messages << BedrockMessage{ role: message.role, content: blocks }
		}
	}
	mut tools := []RequestTool{}
	if model.supports_tool_use {
		for tool in request.tools {
			if tool.custom_tool { return error('Bedrock does not support custom tools') }
			normalized_json(&tool.input_schema)!
			tools << tool.clone()
		}
	}
	// Histories with tool blocks still require toolConfig when the current
	// request exposes no tools, such as conversation summarization.
	if model.supports_tool_use && tools.len == 0 && has_tool_content {
		tools << RequestTool{ name: '_placeholder', description: 'Placeholder tool to satisfy Bedrock API requirements when conversation history contains tool usage', input_schema: '{"type":"object","properties":{}}' }
	}
	if tools.len > 0 && model.supports_caching { tools << RequestTool{ cache_point: true } }
	mut tool_config := ?ToolConfig(none)
	if tools.len > 0 {
		// None still sends Auto; deny_tool_use_events filters emitted calls.
		tool_config = ToolConfig{ tools: tools, choice: if request.tool_choice == ?ToolChoice(.any) {
			.any
		} else {
			.auto
		} }
	}
	mut system := []Content{}
	if system_text.len > 0 {
		system << Content{ kind: .text, text: system_text }
		if model.supports_caching { system << Content{ kind: .cache_point } }
	}
	thinking_allowed := request.thinking_allowed && !model.thinking_disabled
	anthropic := anthropic_model_id(model) or { '' }
	mut thinking := ?RequestThinking(none)
	if !thinking_allowed && anthropic == 'claude-sonnet-5-5' {
		thinking = RequestThinking{ kind: .between_tools }
	} else if config := model.thinking {
		mut effort := config.default_effort.clone()
		if thinking_allowed {
			if chosen := request.thinking_effort {
				if chosen in config.efforts { effort = chosen.clone() }
			}
		}
		match config.kind {
			.reasoning {
				thinking = RequestThinking{ kind: .reasoning, effort: if thinking_allowed || !config.supports_none {
					?string(effort.clone())
				} else {
					none
				} }
			}
			.adaptive {
				if thinking_allowed || config.always_on {
					thinking = RequestThinking{ kind: .adaptive, effort: effort.clone(), binding_controls_beta: if binds_thinking_blocks(&anthropic) {
						?string('thinking-binding-controls-2026-08-01')
					} else {
						none
					} }
				}
			}
			.budget {
				if thinking_allowed {
					mut budget := config.budget_tokens
					if cap := max_output_tokens {
						if cap <= budget { budget = cap / 2 }
					}
					// Leave room for the answer; budgets below 1,024 are invalid.
					if budget >= 1024 {
						thinking = RequestThinking{ kind: .enabled, budget_tokens: budget }
					}
				}
			}
		}
	}
	if thinking == none && !thinking_allowed && thinks_by_default(model) {
		thinking = RequestThinking{ kind: .disabled }
	}
	mut sends_anthropic_thinking := false
	if t := thinking {
		sends_anthropic_thinking = t.kind in [.enabled, .adaptive, .disabled, .between_tools]
		thinking = t
	}
	mut temperature := ?f64(none)
	// Anthropic reasoning and sampling controls cannot be combined.
	if model.supports_temperature && anthropic !in ['claude-sonnet-5-5', 'claude-haiku-5-5'] && !sends_anthropic_thinking && !(anthropic.len > 0 && thinking != none) {
		temperature = request.temperature
		if temperature == none { temperature = model.default_temperature }
	}
	return BedrockRequest{ model: model.request_id.clone(), messages: messages, max_tokens: max_output_tokens, system: system, tools: tool_config, thinking: thinking, temperature: temperature, guardrail_identifier: guardrail_identifier, guardrail_version: guardrail_version }
}

pub fn deny_tool_use_events(events []CompletionEvent) []CompletionEvent {
	mut result := []CompletionEvent{cap: events.len}
	for event in events {
		if event.kind == .tool_use {
			result << CompletionEvent{ kind: .text, text: "\n\n[Error: Tool calls are disabled in this context. Attempted to call '${event.name}']" }
		} else {
			result << event.clone()
		}
	}
	return result
}

// These value helpers follow language_model_core/src/request.rs at the same
// source revision so the provider does not lose empty-message/system semantics.
fn (message &RequestMessage) string_contents() string {
	mut result := ''
	for content in message.content {
		if content.kind in [.text, .thinking] {
			result += content.text
		} else if content.kind == .tool_result {
			for part in content.parts { if part.kind == .text { result += part.text } }
		}
	}
	return result
}

fn whitespace_only(text &string) bool {
	for character in text.runes() { if !utf8.is_space(character) { return false } }
	return true
}

fn content_empty(content &Content) bool {
	return match content.kind {
		.text { whitespace_only(&content.text) }
		.thinking { content.signature == none && whitespace_only(&content.text) }
		.reasoning_effort, .cache_point { true }
		.tool_result {
			mut empty := true
			for part in content.parts {
				if part.kind != .text || !whitespace_only(&part.text) {
					empty = false
					break
				}
			}
			empty
		}
		else { false }
	}
}

fn (message &RequestMessage) contents_empty() bool {
	for content in message.content { if !content_empty(&content) { return false } }
	return true
}

fn (message &RequestMessage) stored_reasoning_source() ?string {
	if details := message.reasoning_details {
		value := json2.decode[json2.Any](details.get().json) or { return none }
		fields := value.as_map()
		if source := fields['bedrock_model'] {
			if source is string { return source.clone() }
		}
		return none
	}
	return message.reasoning_model
}
