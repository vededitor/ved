// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

struct PendingResponseFunctionCall implements IClone {
mut:
	call_id   string
	name      SharedText
	arguments string
}

struct PendingResponseCustomToolCall implements IClone {
mut:
	call_id string
	name    SharedText
	input   string
}

struct SummaryPart implements IClone {
	item_id string
	index   u64
}

pub struct OpenAiResponseEventMapper implements Owned {
mut:
	// This is the backend that produced the stream, not merely its protocol.
	// Every emitted compaction state is stamped with this owner for safe replay.
	compaction_state_owner         string
	function_calls_by_item         map[string]PendingResponseFunctionCall
	custom_tool_calls_by_item      map[string]PendingResponseCustomToolCall
	reasoning_items                []ResponseReasoningInputItem
	current_reasoning_summary_part ?SummaryPart
	current_message_phase          ?string
	pending_stop_reason            ?StopReason
	pending_compaction_items       u64
	adapters                       CompletionAdapters
pub mut:
	diagnostics []string
}

pub fn new_open_ai_response_event_mapper(compaction_state_owner string) OpenAiResponseEventMapper {
	return OpenAiResponseEventMapper{ compaction_state_owner: compaction_state_owner }
}

pub fn set_adapters(mut mapper OpenAiResponseEventMapper, adapters CompletionAdapters) {
	mapper.adapters = adapters
}

pub fn map_event(mut mapper OpenAiResponseEventMapper, event ResponseStreamEvent) []CompletionResult {
	return map_event_borrowed(mut mapper, &event)
}

fn map_event_borrowed(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	return match event.kind {
		.output_item_added { return map_response_output_item_added(mut mapper, event) }
		.reasoning_summary_text_delta {
			return map_response_reasoning_summary_text_delta(mut mapper, event)
		}
		.reasoning_delta, .reasoning_text_delta {
			return map_response_reasoning_delta(mut mapper, event)
		}
		.output_text_delta { return map_response_output_text_delta(mut mapper, event) }
		.refusal_delta, .refusal_done { return map_response_refusal_delta(mut mapper, event) }
		.function_call_arguments_delta {
			return map_response_function_call_arguments_delta(mut mapper, event)
		}
		.function_call_arguments_done {
			return map_response_function_call_arguments_done(mut mapper, event)
		}
		.custom_tool_call_input_delta {
			return map_response_custom_tool_call_input_delta(mut mapper, event)
		}
		.custom_tool_call_input_done {
			return map_response_custom_tool_call_input_done(mut mapper, event)
		}
		.completed { return map_response_completed(mut mapper, event) }
		.incomplete { return map_response_incomplete(mut mapper, event) }
		.failed { return map_response_failed(mut mapper, event) }
		.error, .generic_error { return map_response_error(mut mapper, event) }
		.reasoning_summary_part_added {
			return map_response_reasoning_summary_part_added(mut mapper, event)
		}
		.output_item_done { return map_response_output_item_done(mut mapper, event) }
		.output_text_done, .content_part_added, .content_part_done, .reasoning_summary_text_done,
		.reasoning_text_done, .reasoning_summary_part_done, .reasoning_done, .created,
		.in_progress, .unknown {
			return map_response_output_text_done(mut mapper, event)
		}
	}
}

fn map_response_output_item_added(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	mut events := []CompletionResult{}
	match event.item.kind {
		.message {
			if id := owned_optional(event.item.message.id) {
				events << success(CompletionEvent{ kind: .start_message, id: id.clone() })
			}
			events << capture_message_phase(mut mapper, &event.item.message)
		}
		.function_call { register_response_function_call(mut mapper, &event.item.function_call) }
		.custom_tool_call {
			register_response_custom_tool_call(mut mapper, &event.item.custom_tool_call)
		}
		.compaction {
			mapper.pending_compaction_items++
			events << success(CompletionEvent{ kind: .compaction_started })
		}
		.reasoning, .unknown {}
	}
	return events
}

fn map_response_reasoning_summary_text_delta(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.delta.len == 0 { return []CompletionResult{} }
	mut events := begin_reasoning_summary_part(mut mapper, &event.item_id, event.summary_index)
	events << success(CompletionEvent{ kind: .thinking, text: event.delta.clone() })
	return events
}

fn map_response_reasoning_delta(mut _ OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.delta.len == 0 { return []CompletionResult{} }
	return [success(CompletionEvent{ kind: .thinking, text: event.delta.clone() })]
}

fn map_response_output_text_delta(mut _ OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.delta.len == 0 { return []CompletionResult{} }
	return [success(CompletionEvent{ kind: .text, text: event.delta.clone() })]
}

fn map_response_refusal_delta(mut mapper OpenAiResponseEventMapper, _ &ResponseStreamEvent) []CompletionResult {
	refusal_text := 'refusal'
	mapper.pending_stop_reason = refusal_stop_reason(&refusal_text)
	return []CompletionResult{}
}

fn map_response_function_call_arguments_delta(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.item_id !in mapper.function_calls_by_item { return []CompletionResult{} }

	mut entry := mapper.function_calls_by_item[event.item_id].clone()
	entry.arguments += event.delta
	mapper.function_calls_by_item[event.item_id.clone()] = entry.clone()
	if fixed := mapper.adapters.fix_streamed_json(&entry.arguments) {
		if input := parse_json(&fixed) {
			return [success(CompletionEvent{
				kind:     .tool_use
				tool_use: ToolUse{
					id:                entry.call_id.clone()
					name:              entry.name.clone()
					input_kind:        .json
					input:             input
					raw_input:         entry.arguments.clone()
					is_input_complete: false
				}
			})]
		}
	}

	return []CompletionResult{}
}

fn map_response_function_call_arguments_done(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.item_id !in mapper.function_calls_by_item { return []CompletionResult{} }

	mut entry := mapper.function_calls_by_item[event.item_id].clone()
	mapper.function_calls_by_item.delete(event.item_id)
	if event.arguments.len > 0 { entry.arguments = event.arguments.clone() }
	mapper.pending_stop_reason = StopReason{ kind: .tool_use }
	return [function_call_result(&mapper, &entry.call_id, &entry.name, &entry.arguments)]
}

fn map_response_custom_tool_call_input_delta(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.item_id !in mapper.custom_tool_calls_by_item { return []CompletionResult{} }

	mut entry := mapper.custom_tool_calls_by_item[event.item_id].clone()
	entry.input += event.delta
	mapper.custom_tool_calls_by_item[event.item_id.clone()] = entry.clone()
	return [success(CompletionEvent{
		kind:     .tool_use
		tool_use: ToolUse{
			id:                entry.call_id.clone()
			name:              entry.name.clone()
			input_kind:        .text
			text_input:        entry.input.clone()
			raw_input:         entry.input.clone()
			is_input_complete: false
		}
	})]
}

fn map_response_custom_tool_call_input_done(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	if event.item_id in mapper.custom_tool_calls_by_item {
		if event.input.len > 0 {
			mut entry := mapper.custom_tool_calls_by_item[event.item_id].clone()
			entry.input = event.input.clone()
			mapper.custom_tool_calls_by_item[event.item_id.clone()] = entry
		}
	}
	return finish_pending_custom_tool_call(mut mapper, &event.item_id, none)
}

fn map_response_completed(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	return handle_completion(mut mapper, event.response.clone(), StopReason{ kind: .end_turn })
}

fn map_response_incomplete(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	refusal_text := 'refusal'
	content_filter_text := 'content_filter'
	reason := owned_optional(event.response.incomplete_reason) or { '' }
	mut stop_reason := StopReason{ kind: .end_turn }
	if reason in ['max_tokens', 'max_output_tokens'] {
		stop_reason = StopReason{ kind: .max_tokens }
	} else if reason == 'content_filter' {
		stop_reason = refusal_stop_reason(&content_filter_text)
		mapper.pending_stop_reason = stop_reason.clone()
	} else {
		if pending := owned_optional(mapper.pending_stop_reason) {
			stop_reason = pending.clone()
		}
		mapper.pending_stop_reason = none
	}
	mut events := capture_reasoning_items_from_output(mut mapper, &event.response.output)
	if response_output_contains_refusal(&event.response.output) && stop_reason.kind != .max_tokens {
		if stop_reason.kind != .refusal { stop_reason = refusal_stop_reason(&refusal_text) }
		mapper.pending_stop_reason = stop_reason.clone()
	}
	if mapper.pending_stop_reason == none {
		events << emit_tool_calls_from_output(mut mapper, &event.response.output)
	}
	if usage := event.response.usage {
		events << success(CompletionEvent{ kind: .usage_update, usage: token_usage_from_response_usage(&usage) })
	}
	events << success(CompletionEvent{ kind: .stop, stop_reason: stop_reason })
	return events
}

fn map_response_failed(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	provider := provider_name_for_id(&mapper.compaction_state_owner)
	if problem := owned_optional(event.response.error_value) {
		return [failure(completion_error_from_response_error(&problem, provider))]
	}
	return [failure(CompletionError{
		provider_rejection: true
		provider:           provider
		code:               'response.failed'
		message:            response_failure_message(&event.response)
		category:           .other
	})]
}

fn map_response_error(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	// responses.rs normalizes nested/top-level generic errors at the wire
	// boundary; the completion module preserves their error/code payload.
	return [failure(completion_error_from_response_error(&event.error_value, provider_name_for_id(&mapper.compaction_state_owner)))]
}

fn map_response_reasoning_summary_part_added(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	return begin_reasoning_summary_part(mut mapper, &event.item_id, event.summary_index)
}

fn map_response_output_item_done(mut mapper OpenAiResponseEventMapper, event &ResponseStreamEvent) []CompletionResult {
	match event.item.kind {
		.reasoning { return capture_reasoning_item(mut mapper, &event.item.reasoning) }
		.message { return capture_message_phase(mut mapper, &event.item.message) }
		.custom_tool_call {
			if id := owned_optional(event.item.custom_tool_call.id) {
				return finish_pending_custom_tool_call(mut mapper, &id, &event.item.custom_tool_call)
			}
			return []CompletionResult{}
		}
		.compaction {
			if mapper.pending_compaction_items > 0 { mapper.pending_compaction_items-- }
			item := ResponseInputItem{
				kind:              .compaction
				id:                (if retained := owned_optional(event.item.compaction.id) {
					?string(retained.clone())
				} else {
					none
				})
				encrypted_content: event.item.compaction.encrypted_content.clone()
			}
			value := JsonValue{ json_text: response_input_item_to_json(&item) }
			state := provider_compaction_state_from_items(mapper.compaction_state_owner.clone(), [value]) or {
				return [failure(CompletionError{ message: err.msg() })]
			}
			return [success(CompletionEvent{ kind: .compaction_finished, compaction: state })]
		}
		.function_call, .unknown { return []CompletionResult{} }
	}
}

fn map_response_output_text_done(mut _ OpenAiResponseEventMapper, _ &ResponseStreamEvent) []CompletionResult {
	return []CompletionResult{}
}

pub fn begin_reasoning_summary_part(mut mapper OpenAiResponseEventMapper, item_id &string, summary_index u64) []CompletionResult {
	if previous := owned_optional(mapper.current_reasoning_summary_part) {
		if previous.item_id == *item_id && previous.index == summary_index {
			return []CompletionResult{}
		}
	}
	separator := mapper.current_reasoning_summary_part != none
	mapper.current_reasoning_summary_part = SummaryPart{ item_id: item_id.clone(), index: summary_index }
	if separator { return [success(CompletionEvent{ kind: .thinking, text: '\n\n' })] }
	return []CompletionResult{}
}

pub fn handle_completion(mut mapper OpenAiResponseEventMapper, response ResponseSummary, default_reason StopReason) []CompletionResult {
	return handle_completion_borrowed(mut mapper, &response, &default_reason)
}

fn handle_completion_borrowed(mut mapper OpenAiResponseEventMapper, response &ResponseSummary, default_reason &StopReason) []CompletionResult {
	// An added-but-unfinished compaction means the server pruned its context
	// before the canonical replacement arrived. Do not report successful Stop.
	if mapper.pending_compaction_items > 0 {
		return [failure(CompletionError{ message: 'response completed with an unfinished compaction item' })]
	}
	refusal_text := 'refusal'
	mut events := capture_reasoning_items_from_output(mut mapper, &response.output)
	if response_output_contains_refusal(&response.output) {
		mapper.pending_stop_reason = refusal_stop_reason(&refusal_text)
	}
	if mapper.pending_stop_reason == none {
		events << emit_tool_calls_from_output(mut mapper, &response.output)
	}
	if usage := response.usage {
		events << success(CompletionEvent{ kind: .usage_update, usage: token_usage_from_response_usage(&usage) })
	}
	reason := if pending := owned_optional(mapper.pending_stop_reason) {
		pending.clone()
	} else {
		default_reason.clone()
	}
	mapper.pending_stop_reason = none
	events << success(CompletionEvent{ kind: .stop, stop_reason: reason })
	return events
}

pub fn emit_tool_calls_from_output(mut mapper OpenAiResponseEventMapper, output &[]ResponseOutputItem) []CompletionResult {
	mut events := []CompletionResult{}
	for item in output {
		match item.kind {
			.function_call {
				events << emit_function_call_from_output(mut mapper, &item.function_call)
			}
			.custom_tool_call {
				events << emit_custom_tool_call(mut mapper, &item.custom_tool_call)
			}
			else {}
		}
	}
	return events
}

fn emit_function_call_from_output(mut mapper OpenAiResponseEventMapper, call &ResponseFunctionToolCall) []CompletionResult {
	call_id := if value := owned_optional(call.call_id) {
		value.clone()
	} else if value := owned_optional(call.id) {
		value.clone()
	} else {
		mapper.diagnostics << 'Function call item missing both call_id and id: ${call.arguments}'
		return []CompletionResult{}
	}
	name := shared_text(owned_optional(call.name) or { '' })
	mapper.pending_stop_reason = StopReason{ kind: .tool_use }
	return [function_call_result(&mapper, &call_id, &name, &call.arguments)]
}

fn function_call_result(mapper &OpenAiResponseEventMapper, call_id &string, name &SharedText, arguments &string) CompletionResult {
	input := mapper.adapters.parse_tool_arguments(arguments) or {
		return success(CompletionEvent{
			kind:             .tool_use_json_parse_error
			id:               call_id.clone()
			tool_name:        name.clone()
			raw_input:        shared_text(arguments.clone())
			json_parse_error: err.msg()
		})
	}
	return success(CompletionEvent{
		kind:     .tool_use
		tool_use: ToolUse{
			id:                call_id.clone()
			name:              name.clone()
			is_input_complete: true
			input_kind:        .json
			input:             input
			raw_input:         arguments.clone()
		}
	})
}

pub fn emit_custom_tool_call(mut mapper OpenAiResponseEventMapper, call &ResponseCustomToolCall) []CompletionResult {
	call_id := if value := owned_optional(call.call_id) {
		value.clone()
	} else if value := owned_optional(call.id) {
		value.clone()
	} else {
		mapper.diagnostics << 'Custom tool call item missing both call_id and id: ${call.input}'
		return []CompletionResult{}
	}
	mapper.pending_stop_reason = StopReason{ kind: .tool_use }
	return [success(CompletionEvent{
		kind:     .tool_use
		tool_use: ToolUse{
			id:                call_id
			name:              shared_text(owned_optional(call.name) or { '' })
			is_input_complete: true
			input_kind:        .text
			text_input:        call.input.clone()
			raw_input:         call.input.clone()
		}
	})]
}

pub fn finish_pending_custom_tool_call(mut mapper OpenAiResponseEventMapper, item_id &string, fallback ?&ResponseCustomToolCall) []CompletionResult {
	if *item_id !in mapper.custom_tool_calls_by_item { return []CompletionResult{} }
	mut entry := mapper.custom_tool_calls_by_item[*item_id].clone()
	mapper.custom_tool_calls_by_item.delete(*item_id)
	if value := fallback {
		if value.input.len > 0 { entry.input = value.input.clone() }
	}
	mapper.pending_stop_reason = StopReason{ kind: .tool_use }
	return [success(CompletionEvent{
		kind:     .tool_use
		tool_use: ToolUse{
			id:                entry.call_id.clone()
			name:              entry.name.clone()
			is_input_complete: true
			input_kind:        .text
			text_input:        entry.input.clone()
			raw_input:         entry.input.clone()
		}
	})]
}

fn success(event CompletionEvent) CompletionResult { return CompletionResult{ event: event } }

fn failure(problem CompletionError) CompletionResult {
	return CompletionResult{ error_value: problem }
}

fn register_response_function_call(mut mapper OpenAiResponseEventMapper, call &ResponseFunctionToolCall) {
	if item_id := owned_optional(call.id) {
		call_id := owned_optional(call.call_id) or { item_id.clone() }
		name := owned_optional(call.name) or { '' }
		mapper.function_calls_by_item[item_id.clone()] = PendingResponseFunctionCall{
			call_id:   call_id.clone()
			name:      shared_text(name.clone())
			arguments: call.arguments.clone()
		}
	}
}

fn register_response_custom_tool_call(mut mapper OpenAiResponseEventMapper, call &ResponseCustomToolCall) {
	if item_id := owned_optional(call.id) {
		call_id := owned_optional(call.call_id) or { item_id.clone() }
		name := owned_optional(call.name) or { '' }
		mapper.custom_tool_calls_by_item[item_id.clone()] = PendingResponseCustomToolCall{
			call_id: call_id.clone()
			name:    shared_text(name.clone())
			input:   call.input.clone()
		}
	}
}
