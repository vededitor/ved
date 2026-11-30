// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

// Translates Speed into the corresponding service tier. Standard leaves it
// unset so the project's default applies (completion.rs:34–43).
pub fn service_tier_for(speed ?Speed) ?ServiceTier {
	if value := speed {
		return match value {
			.fast { ServiceTier.priority }
			.ultrafast { ServiceTier.ultrafast }
			.standard { none }
		}
	}
	return none
}

// Omitting effort enables reasoning on Sol/Luna/Terra, which reject temperature.
pub fn temperature_for_model(model_id &string, temperature ?f32, reasoning_effort ?ReasoningEffort) ?f32 {
	if *model_id in ['gpt-6-astra', 'gpt-6.1-sol'] { return none }
	if *model_id in ['gpt-6-sol', 'gpt-6-luna', 'gpt-6.1-terra'] && reasoning_effort != ?ReasoningEffort(.none) {
		return none
	}
	return temperature
}

pub fn into_open_ai(request LanguageModelRequest, model_id &string, supports_parallel_tool_calls bool,
	supports_prompt_cache_key bool, model_max_output_tokens ?u64, max_tokens_parameter ChatCompletionMaxTokensParameter,
	reasoning_effort ?ReasoningEffort, interleaved_reasoning bool) !ChatRequest {
	validate_reasoning_cardinality(&request)!
	return convert_chat_request(&request, model_id, supports_parallel_tool_calls, supports_prompt_cache_key,
		model_max_output_tokens, max_tokens_parameter, reasoning_effort, interleaved_reasoning)
}

fn convert_chat_request(request &LanguageModelRequest, model_id &string, supports_parallel_tool_calls bool,
	supports_prompt_cache_key bool, model_max_output_tokens ?u64,
	max_tokens_parameter ChatCompletionMaxTokensParameter, reasoning_effort ?ReasoningEffort,
	interleaved_reasoning bool) !ChatRequest {
	max_output_tokens := language_model_request_effective_max_output_tokens(request, model_max_output_tokens)
	for tool in request.tools {
		if tool.kind == .custom {
			return error('OpenAI Chat Completions does not support custom tools; use Responses API instead')
		}
	}
	stream := !model_id.starts_with('o1-')
	mut messages := []ChatMessage{}
	mut current_reasoning := ''
	mut has_current_reasoning := false
	for message in request.messages {
		reasoning_details := if interleaved_reasoning {
			message.reasoning_details.clone()
		} else {
			[]SharedJson{}
		}
		for content in message.content {
			match content.kind {
				.thinking, .text {
					if content.kind == .thinking && interleaved_reasoning {
						current_reasoning += content.text
						has_current_reasoning = true
						continue
					}
					// Whitespace-only user messages fail on some compatible APIs.
					// https://github.com/zed-industries/zed/issues/40097
					should_add := if message.role == .user {
						!is_blank(&content.text)
					} else {
						content.text.len > 0
					}
					if should_add {
						add_message_content_part(ContentPart{ kind: .text, text: content.text.clone() }, message.role,
							mut messages, clone_optional_json(&reasoning_details))
						if has_current_reasoning {
							if messages.len > 0 && messages.last().role == .assistant {
								messages[messages.len - 1].reasoning_content = current_reasoning.clone()
							}
							current_reasoning = ''
							has_current_reasoning = false
						}
					}
				}
				.redacted_thinking, .compaction, .summary_compaction, .reasoning_effort {}
				.image {
					add_message_content_part(ContentPart{ kind: .image, image_url: image_base64_url(&content.image_source) },
						message.role, mut messages, clone_optional_json(&reasoning_details))
				}
				.tool_use {
					mut tool_uses := content_tool_use_snapshot(&content)
					if tool_uses.len == 0 { return error('tool-use content requires its payload') }
					tool_use := tool_uses.pop()
					if tool_use.input_kind != .json {
						return error('OpenAI Chat Completions cannot replay custom tool call `${shared_text_copy(&tool_use.name)}`')
					}
					tool_call := ChatToolCall{
						id:                tool_use.id.clone()
						name:              shared_text_copy(&tool_use.name)
						arguments:         tool_use.input.json_text.clone()
						thought_signature: if interleaved_reasoning {
							(if retained := owned_optional(tool_use.thought_signature) {
								?string(retained.clone())
							} else {
								none
							})
						} else {
							none
						}
					}
					last_index := messages.len - 1
					existing_details := if last_index >= 0 {
						messages[last_index].reasoning_details.clone()
					} else {
						[]SharedJson{}
					}
					if last_index >= 0 && messages[last_index].role == .assistant
						&& optional_json_equal(&existing_details, &reasoning_details) {
						messages[last_index].tool_calls << tool_call
					} else {
						messages << ChatMessage{
							role:              .assistant
							tool_calls:        [tool_call]
							reasoning_content: if has_current_reasoning {
								?string(current_reasoning.clone())
							} else {
								none
							}
							reasoning_details: clone_optional_json(&reasoning_details)
						}
						current_reasoning = ''
						has_current_reasoning = false
					}
				}
				.tool_result {
					result := owned_optional(content.tool_result) or { return error('tool-result content requires its payload') }
					mut parts := []ContentPart{}
					for part in result.content {
						parts << if part.kind == .image {
							ContentPart{ kind: .image, image_url: image_base64_url(&part.image_source) }
						} else {
							ContentPart{ kind: .text, text: part.text.clone() }
						}
					}
					plain := parts.len == 1 && parts[0].kind == .text
					messages << ChatMessage{ role: .tool, content: parts, plain_content: plain, tool_call_id: result.tool_use_id.clone() }
				}
			}
		}
	}
	mut tools := []WireTool{cap: request.tools.len}
	for tool in request.tools {
		tools << WireTool{ kind: .function, name: tool.name.clone(), description: tool.description.clone(), parameters: tool.input_schema.clone() }
	}
	mut temperature := request.temperature
	if temperature == none { temperature = f32(1.0) }
	return ChatRequest{
		model:                 model_id.clone()
		messages:              messages
		stream:                stream
		stream_options:        stream
		stop:                  request.stop.clone()
		temperature:           temperature_for_model(model_id, temperature, reasoning_effort)
		max_completion_tokens: if max_tokens_parameter == .max_completion_tokens {
			max_output_tokens
		} else {
			none
		}
		max_tokens:            if max_tokens_parameter == .max_tokens {
			max_output_tokens
		} else {
			none
		}
		parallel_tool_calls:   if supports_parallel_tool_calls && request.tools.len > 0 {
			?bool(true)
		} else {
			none
		}
		prompt_cache_key:      if supports_prompt_cache_key {
			language_model_request_cache_key(request)
		} else {
			none
		}
		tools:                 tools
		tool_choice:           request.tool_choice
		reasoning_effort:      reasoning_effort
		service_tier:          service_tier_for(request.speed)
	}
}

fn add_message_content_part(new_part ContentPart, role Role, mut messages []ChatMessage, reasoning_details []SharedJson) {
	last_index := messages.len - 1
	if last_index >= 0 {
		last := messages[last_index].clone()
		last_details := last.reasoning_details.clone()
		can_append := ((role == .user && last.role == .user) || (role == .system && last.role == .system))
			|| (role == .assistant && last.role == .assistant && last.content != none
				&& optional_json_equal(&last_details, &reasoning_details))
		if can_append {
			mut parts := chat_message_copy_content_parts(&last)
			plain := parts.len == 0 && new_part.kind == .text
			parts << new_part
			messages[last_index].content = parts.clone()
			messages[last_index].plain_content = plain
			return
		}
	}
	plain := new_part.kind == .text
	messages << ChatMessage{
		role:              role
		content:           [new_part]
		plain_content:     plain
		reasoning_details: if role == .assistant {
			clone_optional_json(&reasoning_details)
		} else {
			[]SharedJson{}
		}
	}
}

fn language_model_request_effective_max_output_tokens(request &LanguageModelRequest, maximum ?u64) ?u64 {
	if requested := request.max_output_tokens {
		if cap := maximum { return if requested < cap { requested } else { cap } }
		return requested
	}
	return maximum
}

fn language_model_request_cache_key(request &LanguageModelRequest) ?string {
	if value := owned_optional(request.prompt_cache_key) {
		return value.clone()
	}
	if value := owned_optional(request.thread_id) {
		return value.clone()
	}
	return none
}

fn image_base64_url(source &string) string { return 'data:image/png;base64,${*source}' }

fn language_model_request_message_contents_empty(message &LanguageModelRequestMessage) bool {
	for content in message.content {
		match content.kind {
			.text {
				if !is_blank(&content.text) { return false }
			}
			.thinking {
				if content.signature != none || !is_blank(&content.text) { return false }
			}
			.reasoning_effort {}
			.tool_result {
				result := owned_optional(content.tool_result) or { return false }
				for part in result.content {
					if part.kind == .image || !is_blank(&part.text) { return false }
				}
			}
			else { return false }
		}
	}
	return true
}
