// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

pub fn new_mapper() ChatCompletionEventMapper { return ChatCompletionEventMapper{} }

// Move the mapper and native stream into one owner. Mapping is lazy, preserves
// per-input event order, forwards errors, and resumes on the following chunk.
pub fn (mapper ChatCompletionEventMapper) map_stream(source ResponseStream) MappedStream {
	return MappedStream{ mapper: mapper, source: source }
}

pub fn (mut stream MappedStream) next() ?CompletionResult {
	for {
		if stream.pending.len > 0 { return stream.pending.pop_left() }
		item := stream.source.next() or { return none }
		match item {
			ResponseStreamEvent { stream.pending = stream.mapper.map_event(item) }
			StreamError {
				return CompletionResult(CompletionError{ message: item.message.clone() })
			}
		}
	}
	return none
}

// Provider-neutral mapping shared by all Chat Completions dialects.
pub fn (mut mapper ChatCompletionEventMapper) map_event(event ResponseStreamEvent) []CompletionResult {
	mut events := []CompletionResult{}
	if usage := event.usage {
		if total := usage.token_usage() {
			events << CompletionEvent{ kind: .usage_update, usage: total }
		}
	}
	if event.choices.len > 0 { mapper.map_choice(&event.choices[0], mut events) }
	return events
}

fn (mut mapper ChatCompletionEventMapper) map_choice(choice &ChoiceDelta, mut events []CompletionResult) {
	if delta := owned_option(choice.delta) {
		if refusal := owned_option(delta.refusal) {
			mapper.refused = mapper.refused || refusal.len > 0
		}
		if details := owned_option(delta.reasoning_details) {
			if accumulated := mapper.reasoning_details.push(details.clone()) {
				events << CompletionEvent{ kind: .reasoning_details, reasoning_details: accumulated }
			}
		}
		// Gateways can mirror the same reasoning delta in both fields.
		mut reasoning := ''
		if text := owned_option(delta.reasoning) { reasoning = text.clone() }
		if reasoning.len == 0 {
			if text := owned_option(delta.reasoning_content) { reasoning = text.clone() }
		}
		push_thinking_event(reasoning, mut events)
		if content := owned_option(delta.content) {
			if content.is_parts {
				for part in content.parts {
					match part.kind {
						.text {
							if part.text.len > 0 {
								events << CompletionEvent{ kind: .text, text: part.text.clone() }
							}
						}
						.thinking {
							for fragment in part.thinking {
								push_thinking_event(fragment.text.clone(), mut events)
							}
						}
					}
				}
			} else if content.text.len > 0 {
				events << CompletionEvent{ kind: .text, text: content.text.clone() }
			}
		}
		if !mapper.tool_call_accumulation_failed {
			if chunks := owned_option(delta.tool_calls) {
				for chunk in chunks {
					index := mapper.tool_calls.entry(&chunk) or {
						mapper.tool_call_accumulation_failed = true
						mapper.tool_calls = ToolCallAccumulator{}
						events << CompletionError{ message: err.msg() }
						break
					}
					mut entry := &mapper.tool_calls.calls[index]
					if function := owned_option(chunk.function) {
						if name := owned_option(function.name) {
							if name.len > 0 { entry.name = name.clone() }
						}
						if arguments := owned_option(function.arguments) {
							entry.arguments += arguments
						}
						if signature := owned_option(function.thought_signature) {
							entry.thought_signature = signature.clone()
						}
					}
					if entry.id.len > 0 && entry.name.len > 0 {
						fixed := mapper.adapters.fix_streamed_json(&entry.arguments) or { continue }
						if input := parse_json(&fixed) {
							events << tool_use_event(entry, input, false)
						}
					}
				}
			}
		}
	}
	if reason := owned_option(choice.finish_reason) {
		if reason == 'content_filter' || mapper.refused {
			events << CompletionEvent{
				kind:           .stop
				stop_reason:    .refusal
				refusal_reason: if reason == 'content_filter' {
					'content_filter'
				} else {
					'refusal'
				}
				refusal_stage:  'output'
			}
		} else {
			match reason {
				'stop' { events << CompletionEvent{ kind: .stop, stop_reason: .end_turn } }
				'tool_calls' {
					if !mapper.tool_call_accumulation_failed {
						calls := mapper.tool_calls.drain()
						for call in calls {
							if input := mapper.adapters.parse_tool_arguments(&call.arguments) {
								events << tool_use_event(&call, input, true)
							} else {
								events << CompletionEvent{
									kind:             .tool_use_json_parse_error
									id:               call.id.clone()
									tool_name:        call.name.clone()
									raw_input:        call.arguments.clone()
									json_parse_error: err.msg()
								}
							}
						}
					}
					events << CompletionEvent{ kind: .stop, stop_reason: .tool_use }
				}
				'length' { events << CompletionEvent{ kind: .stop, stop_reason: .max_tokens } }
				else {
					mapper.adapters.log_unexpected_stop(&reason)
					events << CompletionEvent{ kind: .stop, stop_reason: .end_turn }
				}
			}
		}
	}
}

fn tool_use_event(call &RawToolCall, input JsonValue, complete bool) CompletionEvent {
	return CompletionEvent{
		kind:              .tool_use
		id:                call.id.clone()
		tool_name:         call.name.clone()
		is_input_complete: complete
		input:             input
		raw_input:         call.arguments.clone()
		thought_signature: copy_option(call.thought_signature)
	}
}

fn push_thinking_event(text string, mut events []CompletionResult) {
	if text.len > 0 { events << CompletionEvent{ kind: .thinking, text: text } }
}
