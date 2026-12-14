// vtest vflags: -ownership -enable-globals -nocache -no-parallel
// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

import sync.arc

fn sample_request() LanguageModelRequest {
	return LanguageModelRequest{
		messages: [LanguageModelRequestMessage{
			role:    .user
			content: [Content{ kind: .text, text: 'hello' }]
		}]
	}
}

fn test_chat_options_and_unicode_whitespace() {
	request := LanguageModelRequest{
		messages:          [
			LanguageModelRequestMessage{
				role:    .user
				content: [
					Content{ kind: .text, text: '\u00a0\u2003\u3000' },
					Content{ kind: .text, text: 'one' },
					Content{ kind: .text, text: 'two' },
				]
			},
		]
		thread_id:         'thread'
		prompt_cache_key:  'cache'
		max_output_tokens: 12
		speed:             .fast
	}
	converted := fixture_chat(request, 'model', true, true, 10, .max_tokens, none, false) or { panic(err) }
	assert converted.messages.len == 1
	assert !converted.messages[0].plain_content
	parts := chat_message_copy_content_parts(&converted.messages[0])
	assert parts.len == 2 && parts[0].text == 'one' && parts[1].text == 'two'
	assert converted.max_tokens == ?u64(10) && converted.max_completion_tokens == none
	assert converted.temperature == ?f32(1.0) && converted.service_tier == ?ServiceTier(.priority)
	assert converted.prompt_cache_key == ?string('cache') && converted.parallel_tool_calls == none
	value := fixture_json(chat_request_to_json(&converted)) or { panic(err) }
	fields := json_value_object(&value) or { panic(err) }
	assert 'stream_options' in fields && 'max_tokens' in fields && 'max_completion_tokens' !in fields
	assert fixture_temperature('gpt-6-sol', f32(0.5), none) == none
	assert fixture_temperature('gpt-6-sol', f32(0.5), .none) == ?f32(0.5)
	assert fixture_temperature('gpt-6-astra', f32(0.5), .none) == none
	assert service_tier_for(.standard) == none
	assert service_tier_for(.ultrafast) == ?ServiceTier(.ultrafast)
}

fn test_chat_interleaved_reasoning_and_shared_metadata() {
	value := fixture_json('{"reason":"retained"}') or { panic(err) }
	details := shared_json(value)
	name := shared_text('lookup')
	request := LanguageModelRequest{
		messages: [
			LanguageModelRequestMessage{
				role:              .assistant
				reasoning_details: [details.clone()]
				content:           [
					Content{ kind: .thinking, text: 'think' },
					Content{ kind: .tool_use, tool_use: ToolUse{ id: 'call', name: name.clone(), raw_input: '{}', input: JsonValue{ json_text: '{}' }, thought_signature: 'signed' } },
					Content{ kind: .text, text: 'answer' },
				]
			},
		]
	}
	converted := fixture_chat(request, 'gpt-6.1-sol', true, false, none, .max_completion_tokens, none, true) or { panic(err) }
	assert converted.messages.len == 2
	assert converted.messages[0].reasoning_content == ?string('think')
	assert converted.messages[0].content == none
	assert converted.messages[0].tool_calls[0].thought_signature == ?string('signed')
	assert converted.messages[1].reasoning_content == none
	assert converted.temperature == none
	metadata := converted.messages[0].reasoning_details[0].clone()
	assert shared_json_copy(&metadata).json_text == shared_json_copy(&details).json_text
	assert details.strong_count() >= 3
	assert shared_text_copy(&name) == 'lookup'
}

fn test_chat_rejects_custom_tools() {
	request := LanguageModelRequest{ tools: [RequestTool{ kind: .custom, name: 'custom' }] }
	_ := fixture_chat(request, 'model', false, false, none, .max_completion_tokens, none, false) or {
		assert err.msg().contains('does not support custom tools')
		return
	}
	assert false
}

fn test_responses_system_prompt_and_custom_tools() {
	request := LanguageModelRequest{
		messages:          [
			LanguageModelRequestMessage{ role: .system, content: [Content{ text: 'first' }] },
			LanguageModelRequestMessage{ role: .user, content: [Content{ text: '\u2003' }] },
			LanguageModelRequestMessage{ role: .system, content: [Content{ text: 'second' }] },
			LanguageModelRequestMessage{ role: .user, content: [Content{ text: 'question' }] },
			LanguageModelRequestMessage{ role: .system, content: [Content{ text: 'later' }] },
		]
		tools:             [RequestTool{ kind: .custom, name: 'grammar', format: CustomToolFormat{ kind: .grammar, syntax: .lark, definition: 'start: WORD' } }]
		thinking_allowed:  false
		compact_at_tokens: 0
		speed:             .ultrafast
	}
	result := fixture_response(request, 'model', false, true, none, .high, true, 'openai') or { panic(err) }
	assert result.input.leading_items.len == 1
	assert result.input.leading_items[0].parts[0].text == 'first\n\nsecond'
	assert result.input.items.len == 2 && result.input.items[1].role == .developer
	assert result.parallel_tool_calls == ?bool(false)
	assert result.reasoning or { panic('reasoning') }.effort == .none
	assert !result.include_reasoning_encrypted_content
	assert result.tools[0].description == none
	assert result.service_tier == ?ServiceTier(.ultrafast)
	payload := fixture_json(response_request_to_json(&result)) or { panic(err) }
	fields := json_value_object(&payload) or { panic(err) }
	assert 'context_management' in fields && 'instructions' !in fields && 'include' !in fields
}

fn test_compaction_supersedes_prior_items_but_preserves_prompt() {
	window := fixture_json('{"type":"compaction","encrypted_content":"secret","unknown":7}') or { panic(err) }
	state := provider_compaction_state_from_items('backend', [window]) or { panic(err) }
	request := LanguageModelRequest{
		messages: [
			LanguageModelRequestMessage{ role: .system, content: [Content{ text: 'system' }] },
			LanguageModelRequestMessage{ role: .user, content: [Content{ text: 'old' }] },
			LanguageModelRequestMessage{
				role:    .assistant
				content: [
					Content{ text: 'superseded' },
					Content{ kind: .compaction, compaction: state.clone() },
					Content{ text: 'new' },
				]
			},
		]
	}
	result := fixture_response(request, 'model', false, false, none, none, false, 'backend') or { panic(err) }
	assert result.input.provider_items.len == 1
	assert result.input.items.len == 1 && result.input.items[0].parts[0].text == 'new'
	assert result.input.leading_items[0].parts[0].text == 'system'
	assert response_request_to_json(&result).contains('"unknown":7')
	foreign := LanguageModelRequest{
		messages: [LanguageModelRequestMessage{
			role:    .user
			content: [
				Content{ text: 'kept' },
				Content{ kind: .compaction, compaction: state.clone() },
			]
		}]
	}
	replayed := fixture_response(foreign, 'model', false, false, none, none, false, 'other') or { panic(err) }
	assert replayed.input.provider_items.len == 0 && replayed.input.items[0].parts[0].text == 'kept'
}

fn test_reasoning_metadata_deduplicates_replay_and_filters_unknown_parts() {
	mut mapper := new_open_ai_response_event_mapper('openai')
	reasoning := ResponseReasoningItem{
		id:                'reason'
		summary:           [
			ReasoningSummaryPart{ kind: .summary_text, text: 'summary' },
			ReasoningSummaryPart{ kind: .unknown, text: 'ignored' },
		]
		content:           [
			ReasoningContentPart{ kind: .reasoning_text, text: 'reason' },
			ReasoningContentPart{ kind: .other },
		]
		encrypted_content: 'encrypted'
	}
	first := capture_reasoning_item(mut mapper, &reasoning)
	assert first.len == 1
	assert capture_reasoning_item(mut mapper, &reasoning).len == 0
	updated := ResponseReasoningItem{ id: 'reason', encrypted_content: 'new' }
	assert capture_reasoning_item(mut mapper, &updated).len == 1
	assert mapper.reasoning_items.len == 1
	assert capture_message_phase(mut mapper, &ResponseOutputMessage{ phase: 'commentary' }).len == 1
	reset := capture_message_phase(mut mapper, &ResponseOutputMessage{})
	event := completion_result_event_copy(&reset[0]) or { panic('metadata') }
	metadata := response_message_metadata_from_details(&event.details) or { panic('metadata decode') }
	assert metadata.phase == none && metadata.reasoning_items.len == 1
	assert metadata.reasoning_items[0].encrypted_content == ?string('new')
	details := shared_json(event.details.clone())
	request := LanguageModelRequest{
		messages: [
			LanguageModelRequestMessage{ role: .assistant, reasoning_details: [details.clone()], content: [Content{ text: 'one' }] },
			LanguageModelRequestMessage{
				role:              .assistant
				reasoning_details: [details.clone()]
				content:           [
					Content{ kind: .thinking, text: 'not replayed' },
					Content{ text: 'two' },
				]
			},
		]
	}
	replayed := fixture_response(request, 'model', false, false, none, none, false, 'openai') or { panic(err) }
	assert replayed.input.items.len == 3
	assert replayed.input.items[0].kind == .reasoning
	assert replayed.include_reasoning_encrypted_content
}

fn fixture_partial_json(text &string) !string {
	if *text == '{"value":' { return '{"value":null}' }
	return text.clone()
}

fn test_function_tool_deltas_errors_and_completion_deduplication() {
	mut mapper := new_open_ai_response_event_mapper('openai')
	set_adapters(mut mapper, CompletionAdapters{ fix_streamed_json: fixture_partial_json })
	assert map_event(mut mapper, ResponseStreamEvent{
		kind: .output_item_added
		item: ResponseOutputItem{ kind: .function_call, function_call: ResponseFunctionToolCall{ id: 'item', call_id: 'call', name: 'tool' } }
	}).len == 0
	partial := map_event(mut mapper, ResponseStreamEvent{ kind: .function_call_arguments_delta, item_id: 'item', delta: '{"value":' })
	partial_event := completion_result_event_copy(&partial[0]) or { panic('partial') }
	tool := completion_event_tool_copy(&partial_event) or { panic('tool') }
	assert !tool.is_input_complete && tool.input.json_text == '{"value":null}'
	finished := map_event(mut mapper, ResponseStreamEvent{ kind: .function_call_arguments_done, item_id: 'item', arguments: '{"value":7}' })
	finished_event := completion_result_event_copy(&finished[0]) or { panic('finished') }
	final_tool := completion_event_tool_copy(&finished_event) or { panic('tool') }
	assert final_tool.is_input_complete && final_tool.raw_input == '{"value":7}'
	assert tool.name.strong_count() >= 2
	done := map_event(mut mapper, ResponseStreamEvent{
		kind:     .completed
		response: ResponseSummary{
			output: [ResponseOutputItem{ kind: .function_call, function_call: ResponseFunctionToolCall{ id: 'item', call_id: 'call', name: 'tool', arguments: '{"value":7}' } }]
			usage:  ResponseUsage{ input_tokens: 1, cached_tokens: 9, output_tokens: 3 }
		}
	})
	assert done.len == 2
	usage_event := completion_result_event_copy(&done[0]) or { panic('usage') }
	assert usage_event.usage.input_tokens == 0 && usage_event.usage.cache_read_input_tokens == 9
	stop := completion_result_event_copy(&done[1]) or { panic('stop') }
	assert stop.stop_reason.kind == .tool_use
}

fn test_custom_tool_done_fallback_and_repeat_done() {
	mut mapper := new_open_ai_response_event_mapper('backend')
	_ := map_event(mut mapper, ResponseStreamEvent{
		kind: .output_item_added
		item: ResponseOutputItem{ kind: .custom_tool_call, custom_tool_call: ResponseCustomToolCall{ id: 'item', name: 'custom' } }
	})
	partial := map_event(mut mapper, ResponseStreamEvent{ kind: .custom_tool_call_input_delta, item_id: 'item', delta: 'part' })
	assert partial.len == 1
	finished := map_event(mut mapper, ResponseStreamEvent{
		kind: .output_item_done
		item: ResponseOutputItem{ kind: .custom_tool_call, custom_tool_call: ResponseCustomToolCall{ id: 'item', input: 'full' } }
	})
	event := completion_result_event_copy(&finished[0]) or { panic('event') }
	tool := completion_event_tool_copy(&event) or { panic('tool') }
	assert tool.id == 'item' && tool.text_input == 'full' && tool.is_input_complete
	assert map_event(mut mapper, ResponseStreamEvent{ kind: .custom_tool_call_input_done, item_id: 'item', input: 'duplicate' }).len == 0
}

fn test_refusal_max_tokens_compaction_and_errors() {
	mut mapper := new_open_ai_response_event_mapper('custom-backend')
	refusal := fixture_json('{"type":"refusal","refusal":""}') or { panic(err) }
	output := [ResponseOutputItem{ kind: .message, message: ResponseOutputMessage{ content: [refusal] } }]
	incomplete := map_event(mut mapper, ResponseStreamEvent{
		kind:     .incomplete
		response: ResponseSummary{ incomplete_reason: 'max_output_tokens', output: output.clone() }
	})
	event := completion_result_event_copy(&incomplete[incomplete.len - 1]) or { panic('stop') }
	assert event.stop_reason.kind == .max_tokens
	filtered := map_event(mut mapper, ResponseStreamEvent{
		kind:     .incomplete
		response: ResponseSummary{ incomplete_reason: 'content_filter', output: output.clone() }
	})
	refused := completion_result_event_copy(&filtered[filtered.len - 1]) or { panic('stop') }
	assert refused.stop_reason.kind == .refusal && refused.stop_reason.reason == 'content_filter'
	assert refused.stop_reason.stage == ?string('output')
	_ := map_event(mut mapper, ResponseStreamEvent{ kind: .output_item_added, item: ResponseOutputItem{ kind: .compaction } })
	unfinished := map_event(mut mapper, ResponseStreamEvent{ kind: .completed })
	assert unfinished[0].error_value != none && unfinished[0].event == none
	compacted := map_event(mut mapper, ResponseStreamEvent{
		kind: .output_item_done
		item: ResponseOutputItem{ kind: .compaction, compaction: ResponseCompactionItem{ encrypted_content: 'encrypted' } }
	})
	completion := completion_result_event_copy(&compacted[0]) or { panic('compaction') }
	state := completion_event_compaction_copy(&completion) or { panic('state') }
	assert state.provider_id == 'custom-backend'
	assert mapper.pending_compaction_items == 0
	problem := completion_error_from_response_error(&ResponseError{ code: 'unknown_code', error_type: 'cyber_policy', message: 'rejected' }, 'Provider')
	assert problem.category == .content_policy && problem.code == ?string('unknown_code')
	assert fixture_category('insufficient_quota', none, none, '').kind == .payment_required
	assert fixture_category(none, none, 400, 'prompt is too long: 123 tokens (limit)').tokens == ?u64(123)
	assert fixture_category('unknown', 'slow_down', 400, '').kind == .overloaded
}

struct FixtureSource {
mut:
	index         int
	cancellations arc.Atomic[int]
	retained      SharedText
}

fn (mut source FixtureSource) poll() SourcePoll {
	return fixture_source_poll(mut source)
}

fn fixture_source_poll(mut source FixtureSource) SourcePoll {
	source.index++
	return match source.index {
		1 { SourcePoll{ state: .pending } }
		2 { SourcePoll{ state: .ready, error_value: CompletionError{ message: 'native error' } } }
		3 {
			SourcePoll{ state: .ready, event: ResponseStreamEvent{ kind: .output_text_delta, delta: 'answer' } }
		}
		else { SourcePoll{ state: .done } }
	}
}

fn (mut source FixtureSource) cancel() {
	fixture_source_cancel(mut source)
}

fn fixture_source_cancel(mut source FixtureSource) { source.cancellations.add(1) }

fn test_owned_stream_pending_error_order_and_cancellation() {
	counter := arc.new_atomic(0)
	mapper := new_open_ai_response_event_mapper('openai')
	source_owner := shared_text('native-source'.to_owned())
	mut stream := map_stream(mapper, FixtureSource{ cancellations: counter.clone(), retained: source_owner.clone() })
	assert source_owner.strong_count() == 2
	assert mapped_response_stream_poll(mut stream).state == .pending
	second := mapped_response_stream_poll(mut stream).result or { panic('result') }
	assert second.error_value != none
	third := mapped_response_stream_poll(mut stream).result or { panic('result') }
	event := completion_result_event_copy(&third) or { panic('event') }
	assert event.text == 'answer'
	assert mapped_response_stream_poll(mut stream).state == .done
	assert counter.load() == 1
	assert source_owner.strong_count() == 1
	mapped_response_stream_close(mut stream)
	assert counter.load() == 1
}

fn drop_pending_stream(counter arc.Atomic[int], retained &SharedText) {
	mapper := new_open_ai_response_event_mapper('openai')
	mut stream := map_stream(mapper, FixtureSource{ cancellations: counter, retained: retained.clone() })
	assert mapped_response_stream_poll(mut stream).state == .pending
}

fn test_scope_exit_cancels_stream() {
	counter := arc.new_atomic(0)
	retained := shared_text('source'.to_owned())
	drop_pending_stream(counter.clone(), &retained)
	assert counter.load() == 1
	assert retained.strong_count() == 1
}

fn fixture_json(text string) !JsonValue { return parse_json(&text) }

fn fixture_temperature(model string, temperature ?f32, effort ?ReasoningEffort) ?f32 {
	return temperature_for_model(&model, temperature, effort)
}

fn fixture_category(code ?string, kind ?string, status ?int, message string) ProviderErrorClassification {
	return response_error_category(&code, &kind, status, &message)
}

fn fixture_chat(request LanguageModelRequest, model string, parallel bool, cache bool, limit ?u64, tokens ChatCompletionMaxTokensParameter, effort ?ReasoningEffort, interleaved bool) !ChatRequest {
	return into_open_ai(request, &model, parallel, cache, limit, tokens, effort, interleaved)
}

fn fixture_response(request LanguageModelRequest, model string, parallel bool, cache bool, limit ?u64, effort ?ReasoningEffort, supports_none bool, owner string) !ResponseRequest {
	return into_open_ai_response(request, &model, parallel, cache, limit, effort, supports_none, &owner)
}

fn test_missing_partial_fixer_and_decoder_are_explicit() {
	mut mapper := new_open_ai_response_event_mapper('openai')
	_ := map_event(mut mapper, ResponseStreamEvent{ kind: .output_item_added, item: ResponseOutputItem{ kind: .function_call, function_call: ResponseFunctionToolCall{ id: 'item', name: 'tool' } } })
	assert map_event(mut mapper, ResponseStreamEvent{ kind: .function_call_arguments_delta, item_id: 'item', delta: '{"value":' }).len == 0
	complete := map_event(mut mapper, ResponseStreamEvent{ kind: .function_call_arguments_done, item_id: 'item', arguments: '{"value":7}' })
	assert complete.len == 1
	event := completion_result_event_copy(&complete[0]) or { panic(err) }
	tool := completion_event_tool_copy(&event) or { panic(err) }
	assert tool.is_input_complete && tool.input.json_text == '{"value":7}'
	raw := '{}'
	adapters := WireAdapters{}
	_ := adapters.decode_event(&raw) or {
		assert err.msg().contains('Missing open_ai::responses::StreamEvent decoder adapter')
		return
	}
	assert false
}

fn invalid_cardinality_request() LanguageModelRequest {
	return LanguageModelRequest{
		messages: [LanguageModelRequestMessage{
			reasoning_details: [
				shared_json(JsonValue{ json_text: '{}' }),
				shared_json(JsonValue{ json_text: '{}' }),
			]
		}]
	}
}

fn test_optional_metadata_cardinality_is_checked() {
	mut rejected := 0
	_ := fixture_chat(invalid_cardinality_request(), 'model', false, false, none, .max_tokens, none, false) or {
		rejected++
		ChatRequest{}
	}
	_ := fixture_response(invalid_cardinality_request(), 'model', false, false, none, none, false, 'openai') or {
		rejected++
		ResponseRequest{}
	}
	assert rejected == 2
}

fn convert_retained_tool_request(name &SharedText) {
	request := LanguageModelRequest{ messages: [LanguageModelRequestMessage{ role: .assistant, content: [Content{ kind: .tool_use, tool_use: ToolUse{ name: name.clone(), id: 'call', input: JsonValue{ json_text: '{}' } } }] }] }
	result := fixture_chat(request, 'model', false, false, none, .max_tokens, none, false) or { panic(err) }
	assert result.messages[0].tool_calls[0].name == 'retained'
}

fn test_optional_tool_snapshot_releases_exactly_one_owner() {
	name := shared_text('retained'.to_owned())
	convert_retained_tool_request(&name)
	assert name.strong_count() == 1
	assert shared_text_copy(&name) == 'retained'
}
