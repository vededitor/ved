// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

enum ReplayToolKind {
	function
	custom
}

struct ReplayState {
mut:
	provider_items                  []JsonValue
	input_items                     []ResponseInputItem
	replayed_reasoning_item_indexes map[string]int
	tool_use_kinds_by_id            map[string]ReplayToolKind
}

// Only provider-native compaction state owned by this backend may be replayed.
// Encrypted state from another backend falls back to the full transcript.
pub fn into_open_ai_response(request LanguageModelRequest, model_id &string,
	supports_parallel_tool_calls bool, supports_prompt_cache_key bool, model_max_output_tokens ?u64,
	default_reasoning_effort ?ReasoningEffort, supports_none_reasoning_effort bool, compaction_state_owner &string) !ResponseRequest {
	validate_reasoning_cardinality(&request)!
	return convert_response_request(&request, model_id, supports_parallel_tool_calls, supports_prompt_cache_key,
		model_max_output_tokens, default_reasoning_effort, supports_none_reasoning_effort, compaction_state_owner)
}

fn convert_response_request(request &LanguageModelRequest, model_id &string,
	supports_parallel_tool_calls bool, supports_prompt_cache_key bool,
	model_max_output_tokens ?u64, default_reasoning_effort ?ReasoningEffort,
	supports_none_reasoning_effort bool, compaction_state_owner &string) !ResponseRequest {
	max_output_tokens := language_model_request_effective_max_output_tokens(request, model_max_output_tokens)
	stream := !model_id.starts_with('o1-')
	mut replay := ReplayState{}
	mut system_instructions := []string{}
	mut in_initial_system_prompt := true
	for index, message in request.messages {
		// Keep the initial prompt outside any compaction replacement window.
		// Instructions arriving later must retain their position in the input.
		if message.role == .system && in_initial_system_prompt {
			for content in message.content {
				if content.kind == .text && !is_blank(&content.text) {
					system_instructions << content.text.clone()
				}
			}
			continue
		}
		if !language_model_request_message_contents_empty(&message) {
			in_initial_system_prompt = false
		}
		append_message_to_response_items(&message, index, compaction_state_owner, mut replay)!
	}
	mut tools := []WireTool{cap: request.tools.len}
	for tool in request.tools {
		match tool.kind {
			.function {
				tools << WireTool{
					kind:        .function
					name:        tool.name.clone()
					description: tool.description.clone()
					parameters:  tool.input_schema.clone()
					strict:      false
				}
			}
			.custom {
				tools << WireTool{
					kind:        .custom
					name:        tool.name.clone()
					description: if tool.description.len == 0 {
						?string(none)
					} else {
						tool.description.clone()
					}
					format:      if value := owned_optional(tool.format) {
						custom_tool_format_into_open_ai(value.clone())
					} else {
						none
					}
				}
			}
		}
	}
	mut default_effort := default_reasoning_effort
	if default_effort == ?ReasoningEffort(.none) { default_effort = none }
	mut reasoning_effort := ?ReasoningEffort(none)
	if request.thinking_allowed {
		if raw := owned_optional(request.thinking_effort) {
			if parsed := parse_reasoning_effort(&raw) {
				if parsed != .none { reasoning_effort = parsed }
			}
		}
		if reasoning_effort == none { reasoning_effort = default_effort }
	} else if supports_none_reasoning_effort {
		reasoning_effort = ReasoningEffort.none
	}
	reasoning := if effort := reasoning_effort {
		?ReasoningConfig(ReasoningConfig{ effort: effort, summary_auto: effort != .none })
	} else {
		none
	}
	mut include_reasoning := false
	if config := reasoning { include_reasoning = config.effort != .none }
	for item in replay.input_items { if item.kind == .reasoning { include_reasoning = true } }
	mut leading := []ResponseInputItem{}
	if system_instructions.len > 0 {
		// Match Codex: current system prompt precedes the unchanged provider window.
		leading << ResponseInputItem{
			kind:  .message
			role:  .developer
			parts: [ContentPart{ kind: .text, text: system_instructions.join('\n\n') }]
		}
	}
	return ResponseRequest{
		model:                               model_id.clone()
		input:                               ResponseInput{ leading_items: leading, provider_items: replay.provider_items.clone(), items: replay.input_items.clone() }
		store:                               false
		include_reasoning_encrypted_content: include_reasoning
		stream:                              stream
		temperature:                         temperature_for_model(model_id, request.temperature, reasoning_effort)
		max_output_tokens:                   max_output_tokens
		parallel_tool_calls:                 if tools.len == 0 {
			?bool(none)
		} else {
			supports_parallel_tool_calls
		}
		tool_choice:                         request.tool_choice
		tools:                               tools
		prompt_cache_key:                    if supports_prompt_cache_key {
			language_model_request_cache_key(request)
		} else {
			none
		}
		reasoning:                           reasoning
		service_tier:                        service_tier_for(request.speed)
		compact_at_tokens:                   request.compact_at_tokens
	}
}

fn append_message_to_response_items(message &LanguageModelRequestMessage, index int,
	compaction_state_owner &string, mut replay ReplayState) ! {
	mut content_parts := []ContentPart{}
	mut phase := ?string(none)
	if message.role == .assistant {
		if message.reasoning_details.len > 0 {
			details := &message.reasoning_details[0]
			value := shared_json_copy(details)
			phase = response_message_phase_from_details(&value)
			append_reasoning_details_to_response_items(&value, mut replay)
		}
	}
	for content in message.content {
		match content.kind {
			.text { push_response_text_part(message.role, content.text.clone(), mut content_parts) }
			.thinking, .redacted_thinking, .summary_compaction, .reasoning_effort {}
			.compaction {
				state := owned_optional(content.compaction) or { return error('compaction content requires its payload') }
				window := provider_compaction_items(&state, compaction_state_owner)!
				if window.present {
					// The canonical replacement window supersedes all accumulated
					// transcript items, current-message parts and replay bookkeeping.
					// Later windows supersede earlier ones; the last compaction wins.
					// A different backend's state is ignored, retaining the transcript.
					content_parts.clear()
					replay.input_items.clear()
					replay.replayed_reasoning_item_indexes.clear()
					replay.tool_use_kinds_by_id.clear()
					replay.provider_items.clear()
					replay.provider_items << window.items.clone()
				}
			}
			.image {
				push_response_image_part(message.role, content.image_source.clone(), mut content_parts)
			}
			.tool_use {
				flush_response_parts(message.role, index, &phase, mut content_parts, mut replay.input_items)
				tool := owned_optional(content.tool_use) or { return error('tool-use content requires its payload') }
				if tool.input_kind == .json {
					replay.tool_use_kinds_by_id[tool.id.clone()] = .function
					replay.input_items << ResponseInputItem{ kind: .function_call, call_id: tool.id.clone(), name: shared_text_copy(&tool.name), arguments: tool.raw_input.clone() }
				} else {
					replay.tool_use_kinds_by_id[tool.id.clone()] = .custom
					replay.input_items << ResponseInputItem{ kind: .custom_tool_call, call_id: tool.id.clone(), name: shared_text_copy(&tool.name), input: tool.raw_input.clone() }
				}
			}
			.tool_result {
				flush_response_parts(message.role, index, &phase, mut content_parts, mut replay.input_items)
				result := owned_optional(content.tool_result) or { return error('tool-result content requires its payload') }
				mut text_output := ?string(none)
				mut parts := []ContentPart{}
				if result.content.len == 1 && result.content[0].kind == .text {
					text_output = result.content[0].text.clone()
				} else {
					for part in result.content {
						parts << if part.kind == .image {
							ContentPart{ kind: .image, image_url: image_base64_url(&part.image_source) }
						} else {
							ContentPart{ kind: .text, text: part.text.clone() }
						}
					}
				}
				kind := replay.tool_use_kinds_by_id[result.tool_use_id] or { ReplayToolKind.function }
				replay.input_items << ResponseInputItem{
					kind:         if kind == .custom {
						.custom_tool_call_output
					} else {
						.function_call_output
					}
					call_id:      result.tool_use_id.clone()
					output_text:  text_output
					output_parts: parts
				}
			}
		}
	}
	flush_response_parts(message.role, index, &phase, mut content_parts, mut replay.input_items)
}

pub fn custom_tool_format_into_open_ai(format CustomToolFormat) CustomToolFormat {
	// Text, Lark grammar and Regex grammar preserve their exact payload.
	return format
}

fn append_reasoning_details_to_response_items(details &JsonValue, mut replay ReplayState) {
	metadata := response_message_metadata_from_details(details) or { return }
	metadata_ref := &metadata
	for item in metadata_ref.reasoning_items {
		push_replayed_reasoning_item(item.clone(), mut replay)
	}
}

fn push_replayed_reasoning_item(item ResponseReasoningInputItem, mut replay ReplayState) {
	if id := owned_optional(item.id) {
		if index := replay.replayed_reasoning_item_indexes[id] {
			replay.input_items[index] = ResponseInputItem{ kind: .reasoning, reasoning: item }
			return
		}
		replay.replayed_reasoning_item_indexes[id.clone()] = replay.input_items.len
	}
	replay.input_items << ResponseInputItem{ kind: .reasoning, reasoning: item }
}

pub fn push_response_text_part(role Role, text string, mut parts []ContentPart) {
	if is_blank(&text) { return }
	parts << ContentPart{ kind: if role == .assistant { .output_text } else { .text }, text: text }
}

pub fn push_response_image_part(role Role, image_source string, mut parts []ContentPart) {
	if role == .assistant {
		parts << ContentPart{ kind: .output_text, text: '[image omitted]' }
	} else {
		parts << ContentPart{ kind: .image, image_url: image_base64_url(&image_source) }
	}
}

pub fn flush_response_parts(role Role, _ int, phase ?&string, mut parts []ContentPart, mut input_items []ResponseInputItem) {
	if parts.len == 0 { return }
	input_items << ResponseInputItem{
		kind:  .message
		role:  if role == .system { .developer } else { role }
		parts: parts.clone()
		phase: if role == .assistant { clone_optional_string(phase) } else { none }
	}
	parts.clear()
}

fn parse_reasoning_effort(value &string) ?ReasoningEffort {
	return match *value {
		'none' { ReasoningEffort.none }
		'minimal' { ReasoningEffort.minimal }
		'low' { ReasoningEffort.low }
		'medium' { ReasoningEffort.medium }
		'high' { ReasoningEffort.high }
		'xhigh' { ReasoningEffort.xhigh }
		'max' { ReasoningEffort.max }
		else { none }
	}
}
