// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

import crypto.sha256
import modules.llm.providers.googlecompletion as content
import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire

pub fn language_model(model &Model) LanguageModel {
	mut efforts := model.supported_efforts.clone()
	if efforts.len == 0 && model.supports_max_tokens {
		for effort in core.openai_compatible_selectable { efforts << effort }
	}
	default_effort := if value := model.default_effort {
		?core.ReasoningEffort(value)
	} else {
		if model.supports_max_tokens { ?core.ReasoningEffort(.medium) } else { none }
	}
	mut levels := []EffortLevel{}
	for effort in efforts {
		levels << EffortLevel{ name: effort.label(), value: effort.value(), is_default: default_effort == ?core.ReasoningEffort(effort) }
	}
	name := if display := model.display_name { display.clone() } else { model.name.clone() }
	return LanguageModel{
		id:                          model.name.clone()
		name:                        name
		telemetry_id:                'openrouter/' + model.name
		max_token_count:             model.max_tokens
		max_input_tokens:            model.max_tokens
		max_output_tokens:           model.max_output_tokens()
		supports_tools:              model.supports_tools or { false }
		supports_thinking:           model.mode.kind in [
			.thinking,
			.adaptive,
		]
		supports_disabling_thinking: !model.mandatory_reasoning
		supported_effort_levels:     levels
		supports_images:             model.supports_images or { false }
	}
}

pub fn into_open_router(request LanguageModelRequest, model &Model, maximum ?u64) !Request {
	max_output := request.effective_max_output_tokens(maximum)
	if request.contains_custom_tool_input() {
		return error('OpenRouter does not support custom tools')
	}
	is_anthropic := model.name.trim_left('~').starts_with('anthropic/')
	session_id := open_router_session_id(clone_optional(request.thread_id))
	mut messages := []RequestMessage{}
	mut any_cache := false
	mut last_cache := ?int(none)
	for message in &request.messages {
		mut added := false
		details := if is_anthropic { ReasoningDetails{} } else { message.reasoning_details.clone() }
		if message.cache { any_cache = true }
		for part in &message.content {
			match part.kind {
				.text {
					add_message_content_part(MessagePart{ text: part.text.clone() }, message.role, mut messages, details.clone())
					added = true
				}
				.thinking, .redacted_thinking, .compaction, .reasoning_effort {}
				.image {
					add_message_content_part(MessagePart{ kind: .image, image_url: 'data:image/png;base64,' + part.image_source }, message.role, mut messages, details.clone())
					added = true
				}
				.tool_use {
					if part.tool_use.input_kind != .json {
						return error('OpenRouter does not support custom tool calls')
					}
					encoded_arguments := if value := wire.json_value(&part.tool_use.input.raw) {
						value.to_json()
					} else {
						''
					}
					call := ToolCall{ id: part.tool_use.id.clone(), name: part.tool_use.name.text(), arguments: encoded_arguments, thought_signature: clone_optional(part.tool_use.thought_signature) }
					if messages.len > 0 && messages[messages.len - 1].role == .assistant {
						messages[messages.len - 1].tool_calls << call
					} else {
						messages << RequestMessage{ role: .assistant, has_content: false, tool_calls: [call], reasoning_details: details.clone() }
					}
					added = true
				}
				.tool_result {
					mut parts := []MessagePart{}
					for result in &part.tool_result.content {
						if result.is_image {
							parts << MessagePart{ kind: .image, image_url: 'data:image/png;base64,' + result.image_source }
						} else {
							parts << MessagePart{ text: result.text.clone() }
						}
					}
					messages << RequestMessage{ role: .tool, content: content_from_parts(parts), tool_call_id: part.tool_result.tool_use_id.clone() }
					added = true
				}
			}
		}
		if message.cache && added { last_cache = messages.len - 1 }
	}
	if is_anthropic && any_cache {
		if index := last_cache {
			if messages[index].has_content {
				set_last_text_cache_control(mut messages[index].content, cache_control(none))
			}
		}
		for i in 0 .. messages.len {
			if messages[i].role == .system {
				set_last_text_cache_control(mut messages[i].content, cache_control(.one_hour))
				break
			}
		}
	}
	mut reasoning := ?Reasoning(none)
	if model.mode.kind == .adaptive && request.thinking_allowed {
		mut effort := ?core.ReasoningEffort(none)
		if value := request.thinking_effort {
			for candidate in [core.ReasoningEffort.none, .minimal, .low, .medium, .high, .xhigh,
				.max] {
				if candidate.value() == value {
					effort = candidate
					break
				}
			}
		}
		reasoning = Reasoning{ enabled: true, effort: effort }
	} else if model.mode.kind == .thinking && request.thinking_allowed {
		reasoning = Reasoning{ enabled: true, max_tokens: model.mode.budget_tokens }
	} else if model.mode.kind in [.thinking, .adaptive] && !model.mandatory_reasoning {
		reasoning = Reasoning{ enabled: false }
	}
	mut tools := []FunctionDefinition{}
	for tool in &request.tools {
		if tool.kind == .custom { return error('OpenRouter does not support custom tools') }
		parameters := wire.json_value(&tool.input_schema.raw)!
		tools << FunctionDefinition{ name: tool.name.clone(), description: tool.description.clone(), parameters: parameters }
	}
	mut choice := ?ToolChoice(none)
	if value := request.tool_choice {
		choice = match value {
			.auto { ToolChoice.auto }
			.any { ToolChoice.required }
			.none { ToolChoice.none }
		}
	}
	parallel := if request.tools.len > 0 && !model.supports_parallel_tool_calls() {
		?bool(false)
	} else {
		none
	}
	return Request{ model: model.name.clone(), messages: messages, stream: true, session_id: session_id, stop: request.stop.clone(), temperature: request.temperature or { f32(0.4) }, max_tokens: max_output, parallel_tool_calls: parallel, usage_include: true, reasoning: reasoning, tools: tools, tool_choice: choice, provider: clone_json(model.provider) }
}

pub fn open_router_session_id(thread_id ?string) ?string {
	if id := thread_id { return sha256.hexhash('zed-openrouter-session-v1\x00' + id) }
	return none
}

pub fn cache_control(ttl ?CacheTtl) CacheControl { return CacheControl{ ttl: ttl } }

pub fn (mut message RequestMessage) request_message_content_mut() ?&MessageContent {
	if message.has_content { return &message.content }
	return none
}

pub fn set_last_text_cache_control(mut value MessageContent, control CacheControl) {
	if !value.multipart {
		value.parts = [MessagePart{ text: value.text.clone(), cache_control: control }]
		value.text = ''
		value.multipart = true
		return
	}
	for i := value.parts.len - 1; i >= 0; i-- {
		if value.parts[i].kind == .text {
			value.parts[i].cache_control = control
			break
		}
	}
}

pub fn add_message_content_part(part MessagePart, role content.Role, mut messages []RequestMessage, details ReasoningDetails) {
	target := match role {
		.user { MessageRole.user }
		.assistant { MessageRole.assistant }
		.system { MessageRole.system }
	}
	if messages.len > 0 && messages[messages.len - 1].role == target && (target != .assistant || messages[messages.len - 1].has_content) {
		messages[messages.len - 1].content.push_part(part)
		return
	}
	messages << RequestMessage{
		role:              target
		content:           content_from_parts([part])
		reasoning_details: if target == .assistant {
			details
		} else {
			ReasoningDetails{}
		}
	}
}
