// SPDX-License-Identifier: GPL-3.0-or-later
module copilotmodel

fn tool_result_parts(host &Host, result &ToolResult, vision bool) []Part {
	mut parts := []Part{}
	for part in result.content {
		if part.kind == .text {
			parts << Part{ kind: .text, text: part.text.clone() }
		} else if vision {
			parts << Part{ kind: .image, image_url: part.image_url.clone() }
		} else {
			message := 'This should be caught at ${result.tool_name} level'
			host.debug_panic(&message)
			parts << Part{ kind: .text, text: '[Tool responded with an image, but this model does not support vision]' }
		}
	}
	return parts
}

fn chat_content(parts &[]Part) ChatContent {
	if parts.len == 1 && parts[0].kind == .text {
		return ChatContent{ kind: .plain, plain: parts[0].text.clone() }
	}
	mut retained := []Part{}
	for part in parts { retained << part.clone() }
	return ChatContent{ kind: .multipart, parts: retained }
}

pub fn into_copilot_chat(host &Host, model &Model, request Request) !ChatRequest {
	max_tokens := if request.max_output_tokens != none {
		host.effective_max_output_tokens(&request, model.max_output_tokens)
	} else {
		?u64(none)
	}
	mut merged := []Message{}
	for message in request.messages {
		if merged.len > 0 && merged[merged.len - 1].role == message.role {
			for content in message.content { merged[merged.len - 1].content << content.clone() }
		} else {
			merged << message.clone()
		}
	}
	mut messages := []ChatMessage{}
	for message in merged {
		match message.role {
			.user {
				for content in message.content {
					if content.kind == .tool_result {
						parts := tool_result_parts(host, &content.tool_result, model.supports_vision)
						messages << ChatMessage{ role: 'tool', tool_call_id: content.tool_result.tool_use_id.clone(), content: chat_content(&parts) }
					}
				}
				mut parts := []Part{}
				for content in message.content {
					if content.kind in [.text, .thinking] && content.text.len > 0 {
						if parts.len > 0 && parts[parts.len - 1].kind == .text {
							combined := parts[parts.len - 1].text + content.text
							parts[parts.len - 1] = Part{ kind: .text, text: combined }
						} else {
							parts << Part{ kind: .text, text: content.text.clone() }
						}
					} else if content.kind == .image && model.supports_vision {
						parts << Part{ kind: .image, image_url: content.image_url.clone() }
					}
				}
				if parts.len > 0 {
					messages << ChatMessage{ role: 'user', content: chat_content(&parts) }
				}
			}
			.assistant {
				mut calls := []ToolCall{}
				mut text := ''
				for content in message.content {
					if content.kind == .tool_use {
						tool := &content.tool_use
						if tool.custom {
							return error('Copilot Chat does not support custom tool calls')
						}
						calls << ToolCall{ id: tool.id.clone(), name: tool.name.clone(), arguments: host.encode_json(&tool.input)!, thought_signature: tool.copy_signature() }
					} else if content.kind == .text {
						text += content.text
					}
				}
				details := if value := message.reasoning_details {
					host.reasoning_details(&value)
				} else {
					ReasoningDetails{}
				}
				body := if text.len == 0 {
					ChatContent{ kind: .multipart }
				} else {
					ChatContent{ kind: .plain, plain: text }
				}
				messages << ChatMessage{ role: 'assistant', content: body, tool_calls: calls, reasoning_opaque: details.opaque, reasoning_text: details.text }
			}
			.system {
				messages << ChatMessage{ role: 'system', content: ChatContent{ kind: .plain, plain: host.string_contents(&message) } }
			}
		}
	}
	tools := converted_tools(&request.tools)!
	mut budget := ?u32(none)
	if request.thinking_allowed && model.supports_thinking {
		limit := model.max_output_tokens or { max_tokens or { u64(0) } }
		if model.max_output_tokens != none || max_tokens != none {
			budget = compute_thinking_budget(model.min_thinking_budget, model.max_thinking_budget, clamp_output(limit))
		}
	}
	return ChatRequest{ stream: model.uses_streaming, temperature: request.temperature or { 0.1 }, model: model.id.clone(), messages: messages, max_tokens: max_tokens, tools: tools, tool_choice: request.tool_choice, thinking_budget: budget }
}

pub fn append_reasoning_details_to_response_items(host &Host, details ?JsonValue, mut replayed map[string]int, mut items []ResponseInput) {
	value := details or { return }
	metadata := host.decode_metadata(&value) or { return }
	for source in metadata.reasoning_items {
		item := ReasoningItem{ id: source.copy_id(), encrypted_content: source.copy_encrypted() }
		if id := source.id {
			if index := replayed[id] {
				items[index] = ResponseInput{ kind: .reasoning, reasoning: item }
				return
			}
			replayed[id] = items.len
		}
		items << ResponseInput{ kind: .reasoning, reasoning: item }
	}
}

pub fn reasoning_input_item_from_output(id &string, encrypted_content ?string) ?ReasoningItem {
	if encrypted_content == none { return none }
	return ReasoningItem{ id: id.clone(), encrypted_content: encrypted_content }
}

pub fn into_copilot_responses(host &Host, model &Model, request Request) !ResponsesRequest {
	max_tokens := if request.max_output_tokens != none {
		host.effective_max_output_tokens(&request, model.max_output_tokens)
	} else {
		?u64(none)
	}
	mut input := []ResponseInput{}
	mut replayed := map[string]int{}
	for message in request.messages {
		match message.role {
			.user {
				for content in message.content {
					if content.kind != .tool_result { continue }
					tool := &content.tool_result
					mut output := FunctionOutput{}
					if tool.content.len == 1 && tool.content[0].kind == .text {
						output = FunctionOutput{ plain: tool.content[0].text.clone() }
					} else {
						mut parts := []ResponsePart{}
						converted := tool_result_parts(host, tool, model.supports_vision)
						for part in converted {
							if part.kind == .text {
								parts << ResponsePart{ kind: .input_text, text: part.text.clone() }
							} else {
								parts << ResponsePart{ kind: .input_image, image_url: part.image_url.clone() }
							}
						}
						output = FunctionOutput{ parts: parts }
					}
					input << ResponseInput{ kind: .function_call_output, call_id: tool.tool_use_id.clone(), output: output }
				}
				mut parts := []ResponsePart{}
				for content in message.content {
					if content.kind == .text {
						parts << ResponsePart{ kind: .input_text, text: content.text.clone() }
					} else if content.kind == .image && model.supports_vision {
						parts << ResponsePart{ kind: .input_image, image_url: content.image_url.clone() }
					}
				}
				if parts.len > 0 {
					input << ResponseInput{ kind: .message, role: 'user', content: parts }
				}
			}
			.assistant {
				if details := message.reasoning_details {
					append_reasoning_details_to_response_items(host, details.clone(), mut replayed, mut input)
				}
				for content in message.content {
					if content.kind == .tool_use {
						tool := &content.tool_use
						input << ResponseInput{ kind: .function_call, call_id: tool.id.clone(), name: tool.name.clone(), arguments: tool.raw_input.clone(), thought_signature: tool.copy_signature() }
					}
				}
				mut parts := []ResponsePart{}
				for content in message.content {
					if content.kind == .text {
						parts << ResponsePart{ kind: .output_text, text: content.text.clone() }
					} else if content.kind == .image {
						parts << ResponsePart{ kind: .output_text, text: '[image omitted]' }
					}
				}
				if parts.len > 0 {
					input << ResponseInput{ kind: .message, role: 'assistant', content: parts, status: 'completed' }
				}
			}
			.system {
				mut parts := []ResponsePart{}
				for content in message.content {
					if content.kind == .text {
						parts << ResponsePart{ kind: .input_text, text: content.text.clone() }
					}
				}
				if parts.len > 0 {
					input << ResponseInput{ kind: .message, role: 'system', content: parts }
				}
			}
		}
	}
	tools := converted_tools(&request.tools)!
	reasoning := if request.thinking_allowed {
		?ReasoningConfig(ReasoningConfig{ effort: response_effort(request.thinking_effort) })
	} else {
		?ReasoningConfig(none)
	}
	return ResponsesRequest{ model: model.id.clone(), input: input, stream: model.uses_streaming, temperature: request.temperature, max_output_tokens: max_tokens, tools: tools, tool_choice: request.tool_choice, reasoning: reasoning }
}
