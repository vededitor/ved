// SPDX-License-Identifier: GPL-3.0-or-later
module copilotmodel

pub struct RawToolCall implements IClone {
pub mut:
	id                string
	name              string
	arguments         string
	thought_signature ?string
}

pub struct ChatEventMapper implements Owned {
pub:
	is_streaming bool
pub mut:
	tool_calls_by_index map[int]RawToolCall
	reasoning_opaque    ?string
	reasoning_text      ?string
}

fn event_result(event CompletionEvent) CompletionResult { return CompletionResult{ event: event } }

fn failure(message string) CompletionResult {
	return CompletionResult{ error: CompletionError{ message: message } }
}

fn tool_event(host &Host, call &RawToolCall, complete bool) CompletionResult {
	input := host.parse_tool_arguments(&call.arguments) or {
		return event_result(CompletionEvent{ kind: .tool_use_json_parse_error, tool_id: call.id.clone(), tool_name: call.name.clone(), raw_input: call.arguments.clone(), json_parse_error: err.msg() })
	}
	return event_result(CompletionEvent{ kind: .tool_use, tool_use: ToolUse{ id: call.id.clone(), name: call.name.clone(), input: input, is_input_complete: complete, raw_input: call.arguments.clone(), thought_signature: call.copy_signature() } })
}

pub fn map_to_language_model_completion_events(host Host, events NativeStream, is_streaming bool, permit NativeResource) CompletionStream {
	return CompletionStream{ host: host, permit: permit, kind: .chat, upstream: events, chat_mapper: ChatEventMapper{ is_streaming: is_streaming } }
}

pub fn (mut mapper ChatEventMapper) map_chat_event(host &Host, event ChatResponseEvent) []CompletionResult {
	mut output := []CompletionResult{}
	mapper.append_chat_event(host, event, mut output)
	return output
}

fn (mut mapper ChatEventMapper) append_chat_event(host &Host, event ChatResponseEvent, mut output []CompletionResult) {
	if event.choices.len == 0 {
		output << failure('Response contained no choices')
		return
	}
	choice := &event.choices[0]
	delta := if mapper.is_streaming {
		choice.delta or {
			output << failure('Response contained no delta')
			return
		}
	} else {
		choice.message or {
			output << failure('Response contained no delta')
			return
		}
	}
	if content := delta.content {
		output << event_result(CompletionEvent{ kind: .text, text: content.clone() })
	}
	if opaque := delta.reasoning_opaque { mapper.reasoning_opaque = opaque.clone() }
	if text := delta.reasoning_text { mapper.reasoning_text = text.clone() }
	for index, tool in delta.tool_calls {
		tool_index := tool.index or { index }
		mut entry := if value := mapper.tool_calls_by_index[tool_index] {
			value.clone()
		} else {
			RawToolCall{}
		}
		if id := tool.id { entry.id = id.clone() }
		if function := tool.function {
			if name := function.name { entry.name = name.clone() }
			if arguments := function.arguments { entry.arguments += arguments }
			if signature := function.thought_signature {
				entry.thought_signature = signature.clone()
			}
		}
		if entry.id.len > 0 && entry.name.len > 0 {
			repaired := host.fix_streamed_json(&entry.arguments)
			if input := host.parse_json(&repaired) {
				output << event_result(CompletionEvent{ kind: .tool_use, tool_use: ToolUse{ id: entry.id.clone(), name: entry.name.clone(), input: input, is_input_complete: false, raw_input: entry.arguments.clone(), thought_signature: entry.copy_signature() } })
			}
		}
		mapper.tool_calls_by_index[tool_index] = entry
	}
	if usage := event.usage {
		output << event_result(CompletionEvent{ kind: .usage, usage: Usage{ input_tokens: usage.input_tokens, output_tokens: usage.output_tokens } })
	}
	if reason := choice.finish_reason {
		match reason {
			'stop' { output << event_result(CompletionEvent{ kind: .stop, stop_reason: .end_turn }) }
			'tool_calls' {
				if mapper.reasoning_opaque != none || mapper.reasoning_text != none {
					details := ReasoningDetails{ opaque: mapper.copy_opaque(), text: mapper.copy_text() }
					mapper.reasoning_opaque = none
					mapper.reasoning_text = none
					if encoded := host.encode_reasoning_details(&details) {
						output << event_result(CompletionEvent{ kind: .reasoning_details, details: encoded })
					} else {
						output << failure(err.msg())
					}
				}
				keys := mapper.tool_calls_by_index.keys()
				for key in keys {
					call := mapper.tool_calls_by_index[key].clone()
					mapper.tool_calls_by_index.delete(key)
					output << tool_event(host, &call, true)
				}
				output << event_result(CompletionEvent{ kind: .stop, stop_reason: .tool_use })
			}
			else {
				message := 'Unexpected Copilot Chat stop_reason: ${reason}'
				host.log_error(&message)
				output << event_result(CompletionEvent{ kind: .stop, stop_reason: .end_turn })
			}
		}
	}
}

pub struct CopilotResponsesEventMapper implements Owned {
pub mut:
	pending_stop_reason ?StopReason
	reasoning_items     []ReasoningItem
}

pub fn new_responses_mapper() CopilotResponsesEventMapper { return CopilotResponsesEventMapper{} }

pub fn (mapper CopilotResponsesEventMapper) map_stream(host Host, events NativeStream, permit NativeResource) CompletionStream {
	return CompletionStream{ host: host, permit: permit, kind: .responses, upstream: events, response_mapper: mapper }
}

pub fn (mut mapper CopilotResponsesEventMapper) map_response_event(host &Host, event ResponsesEvent) []CompletionResult {
	mut output := []CompletionResult{}
	mapper.append_response_event(host, event, mut output)
	return output
}

fn (mut mapper CopilotResponsesEventMapper) append_response_event(host &Host, event ResponsesEvent, mut output []CompletionResult) {
	match event.kind {
		.output_item_added {
			if event.item.kind == .message {
				output << event_result(CompletionEvent{ kind: .start_message, message_id: event.item.id.clone() })
			}
		}
		.output_text_delta {
			if event.delta.len > 0 {
				output << event_result(CompletionEvent{ kind: .text, text: event.delta.clone() })
			}
		}
		.output_item_done {
			match event.item.kind {
				.message {}
				.function_call {
					call := RawToolCall{ id: event.item.call_id.clone(), name: event.item.name.clone(), arguments: event.item.arguments.clone(), thought_signature: event.item.copy_signature() }
					output << tool_event(host, &call, true)
					mapper.pending_stop_reason = .tool_use
					output << event_result(CompletionEvent{ kind: .stop, stop_reason: .tool_use })
				}
				.reasoning {
					if blocks := event.item.summary {
						mut text := ''
						for block in blocks { text += block.text }
						if text.len > 0 {
							output << event_result(CompletionEvent{ kind: .thinking, text: text })
						}
					}
					if item := reasoning_input_item_from_output(&event.item.id, event.item.copy_encrypted()) {
						events := mapper.capture_reasoning_item(host, item)
						for result in events { output << result.clone() }
					}
				}
			}
		}
		.completed {
			if usage := event.usage {
				output << event_result(CompletionEvent{ kind: .usage, usage: Usage{ input_tokens: usage.input_tokens, output_tokens: usage.output_tokens } })
			}
			previous := mapper.pending_stop_reason
			mapper.pending_stop_reason = none
			if previous != ?StopReason(.tool_use) {
				output << event_result(CompletionEvent{ kind: .stop, stop_reason: .end_turn })
			}
		}
		.incomplete {
			mut reason := StopReason.end_turn
			if incomplete := event.incomplete_reason {
				if incomplete == .max_output_tokens {
					reason = .max_tokens
				} else if incomplete == .content_filter {
					reason = .refusal
				} else {
					reason = mapper.pending_stop_reason or { StopReason.end_turn }
					mapper.pending_stop_reason = none
				}
			} else {
				reason = mapper.pending_stop_reason or { StopReason.end_turn }
				mapper.pending_stop_reason = none
			}
			if usage := event.usage {
				output << event_result(CompletionEvent{ kind: .usage, usage: Usage{ input_tokens: usage.input_tokens, output_tokens: usage.output_tokens } })
			}
			output << event_result(CompletionEvent{ kind: .stop, stop_reason: reason })
		}
		.failed {
			if native_error := event.error {
				category := category_from_copilot_error(host, &native_error.code, &native_error.message)
				output << CompletionResult{ error: CompletionError{ provider: provider_name, code: native_error.code.clone(), message: native_error.message.clone(), category: category } }
			} else {
				output << CompletionResult{ error: CompletionError{ provider: provider_name, code: 'response.failed', message: 'response.failed' } }
			}
		}
		.generic_error {
			if native_error := event.error {
				category := category_from_copilot_error(host, &native_error.code, &native_error.message)
				output << CompletionResult{ error: CompletionError{ provider: provider_name, code: native_error.code.clone(), message: native_error.message.clone(), category: category } }
			}
		}
		.created, .unknown {}
	}
}

pub fn (mut mapper CopilotResponsesEventMapper) capture_reasoning_item(host &Host, item ReasoningItem) []CompletionResult {
	for existing in mapper.reasoning_items { if existing == item { return []CompletionResult{} } }
	mut replacement := -1
	if id := item.id {
		for i, existing in mapper.reasoning_items {
			if existing_id := existing.id {
				if existing_id == id {
					replacement = i
					break
				}
			}
		}
	}
	if replacement >= 0 {
		mapper.reasoning_items[replacement] = item
	} else {
		mapper.reasoning_items << item
	}
	return mapper.emit_response_message_metadata(host)
}

pub fn (mapper &CopilotResponsesEventMapper) emit_response_message_metadata(host &Host) []CompletionResult {
	mut items := []ReasoningItem{}
	for item in mapper.reasoning_items { items << item.clone() }
	metadata := Metadata{ reasoning_items: items }
	encoded := host.encode_metadata(&metadata) or { return [failure(err.msg())] }
	return [event_result(CompletionEvent{ kind: .reasoning_details, details: encoded })]
}

pub fn category_from_copilot_error(host &Host, code &string, message &string) ErrorCategory {
	if code.len != 3 { return .other }
	mut status := 0
	for c in code.bytes() {
		if c < `0` || c > `9` { return .other }
		status = status * 10 + int(c - `0`)
	}
	if status < 100 { return .other }
	return host.http_error_category(status, message)
}

fn (call &RawToolCall) copy_signature() ?string {
	if value := call.thought_signature { return value.clone() }
	return none
}
