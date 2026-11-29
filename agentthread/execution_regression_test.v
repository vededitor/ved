module agentthread

fn engine_model() LanguageModel {
	return LanguageModel{ provider: 'test', id: 'm', name: 'M', telemetry_id: 'm', supports_images: true, max_tokens: 200000, max_input_tokens: 200000, max_total_tokens: 200000, max_output_tokens: 20000 }
}

fn engine_context() ThreadRuntime {
	model := engine_model()
	return ThreadRuntime{
		settings:            AgentSettings{
			auto_generate_thread_titles: false
			profiles:                    {
				'write': Profile{
					id:    'write'
					tools: {
						'read': true
					}
				}
			}
		}
		project:             ProjectState{ id: 1, snapshot_ready: true }
		models:              [model.clone()]
		default_model:       model
		prompt_dependencies: RenderedPromptDependencies{ rendered: 'system' }
		tool_dependencies:   JsonToolDependencies{}
		now_ms:              10
	}
}

fn engine_effect(mut cx ThreadRuntime, kind EffectKind) HostEffect {
	effects := cx.take_effects()
	for effect in effects { if effect.kind == kind { return effect.clone() } }
	panic('missing effect ${kind}')
}

fn engine_add_tool(mut session Thread, streaming bool) {
	session.add_tool(ToolSpec{ name: 'read', supports_input_streaming: streaming, allow_in_restricted_mode: true })
}

fn engine_begin(mut session Thread, mut cx ThreadRuntime) (ThreadEventStream, HostEffect) {
	stream := session.send('u', [user_message_content_from_str('prompt')], mut cx) or { panic(err) }
	request := engine_effect(mut cx, .stream_completion)
	return stream, request
}

fn engine_tool_event(id string, complete bool) CompletionEvent {
	return CompletionEvent{ kind: .tool_use, tool_use: ToolUse{ id: id, name: 'read', input_json: '{"path":"file"}', is_input_complete: complete } }
}

fn engine_output(text string) AgentToolOutput {
	return AgentToolOutput{ llm_output: [ToolResultPart{ kind: .text, text: text }], raw_output: '{"result":"ok"}' }
}

fn test_native_turn_remains_pending_until_actual_stream_completion() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	stream, request := engine_begin(mut session, mut cx)
	assert !session.is_turn_complete()
	session.feed_completion(request.id, [
		CompletionEvent{ kind: .text, text: 'hello' },
		CompletionEvent{ kind: .text, text: ' world' },
	], false, none, mut cx) or { panic(err) }
	assert session.messages.len == 1
	assert session.is_streaming_message()
	session.feed_completion(request.id, [CompletionEvent{ kind: .stop, stop_reason: .end_turn }], false, none, mut cx) or { panic(err) }
	assert !session.is_turn_complete()
	session.feed_completion(request.id, []CompletionEvent{}, true, none, mut cx) or { panic(err) }
	assert session.is_turn_complete()
	assert session.messages.len == 2
	assert session.messages[1].agent.content[0].text == 'hello world'
	assert stream.take_events(mut cx).last().stop_reason == .end_turn
}

fn test_thinking_signature_and_last_nonempty_reasoning_details_are_preserved() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	_, request := engine_begin(mut session, mut cx)
	events := [CompletionEvent{ kind: .thinking, text: 'a', signature: 'signed' },
		CompletionEvent{ kind: .thinking, text: 'b' },
		CompletionEvent{ kind: .reasoning_details, json: '[{"encrypted":"yes"}]' },
		CompletionEvent{ kind: .reasoning_details, json: '[]' },
		CompletionEvent{ kind: .redacted_thinking, text: 'redacted' }]
	session.feed_completion(request.id, events, true, none, mut cx) or { panic(err) }
	message := session.messages[1].agent.clone()
	assert message.content[0].text == 'ab'
	assert message.content[0].signature or { '' } == 'signed'
	assert message.reasoning_details or { '' } == '[{"encrypted":"yes"}]'
	assert message.content[1].kind == .redacted_thinking
}

fn test_unknown_tool_is_a_real_error_result_and_next_request_contains_it() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	next := engine_effect(mut cx, .stream_completion)
	assert !session.is_turn_complete()
	result := session.messages[1].agent.tool_results[0].clone()
	assert result.is_error
	assert result.content[0].text == 'No tool named read exists'
	assert next.request.messages.last().content[0].tool_result.content[0].text == result.content[0].text
}

fn test_non_streaming_partial_tool_input_waits_for_full_input() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', false)], false, none, mut cx) or { panic(err) }
	assert !cx.take_effects().any(it.kind == .run_tool)
	session.feed_completion(request.id, [engine_tool_event('call', true)], false, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	assert task.input_channel != 0
	input := ToolInput{ id: task.input_channel, type_name: task.input_type.clone() }
	read := input.recv(mut cx)
	assert read.ready
	assert read.payload.is_final
	assert read.payload.json == '{"path":"file"}'
}

fn test_streaming_tool_has_one_task_partial_updates_and_final_channel_delivery() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, true)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', false)], false, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	input := ToolInput{ id: task.input_channel, type_name: task.input_type.clone() }
	partial := input.next(mut cx)
	assert partial.ready && !partial.payload.is_final
	assert !input.recv(mut cx).ready
	session.feed_completion(request.id, [engine_tool_event('call', true)], false, none, mut cx) or { panic(err) }
	assert !cx.take_effects().any(it.kind == .run_tool)
	final_input := input.recv(mut cx)
	assert final_input.ready && final_input.payload.is_final
}

fn test_early_successful_tool_result_waits_until_provider_stream_releases() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], false, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	session.complete_tool(task.id, engine_output('done'), false, mut cx) or { panic(err) }
	assert session.pending_message().tool_results.len == 0
	assert !cx.take_effects().any(it.kind == .stream_completion)
	session.feed_completion(request.id, []CompletionEvent{}, true, none, mut cx) or { panic(err) }
	next := engine_effect(mut cx, .stream_completion)
	assert next.id != request.id
	assert session.messages[1].agent.tool_results[0].content[0].text == 'done'
}

fn test_early_tool_results_preserve_completion_order_in_next_request() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('a', true), engine_tool_event('b', true)], false, none, mut cx) or { panic(err) }
	tasks := cx.take_effects().filter(it.kind == .run_tool)
	assert tasks.len == 2
	session.complete_tool(tasks[1].id, engine_output('B first'), false, mut cx) or { panic(err) }
	session.complete_tool(tasks[0].id, engine_output('A second'), false, mut cx) or { panic(err) }
	session.feed_completion(request.id, []CompletionEvent{}, true, none, mut cx) or { panic(err) }
	next := engine_effect(mut cx, .stream_completion)
	assert session.messages[1].agent.tool_results.map(it.tool_use_id) == ['b', 'a']
	assert next.request.messages.last().content.map(it.tool_result.tool_use_id) == ['b', 'a']
}

fn test_streaming_tool_error_drops_partial_channel_after_stream_release() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, true)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', false)], false, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	input := ToolInput{ id: task.input_channel }
	_ = input.next(mut cx)
	session.complete_tool(task.id, engine_output('failed early'), true, mut cx) or { panic(err) }
	cancellation := engine_effect(mut cx, .cancel_stream)
	assert cancellation.stream_id == request.id
	assert !input.next(mut cx).ready
	session.acknowledge_stream_release(request.id, mut cx) or { panic(err) }
	assert input.next(mut cx).failure or { '' } == 'tool input was not fully received'
	assert session.messages[1].agent.tool_results[0].is_error
}

fn test_tool_error_after_final_input_does_not_interrupt_parallel_tool_streaming() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, true)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], false, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	session.complete_tool(task.id, engine_output('failed'), true, mut cx) or { panic(err) }
	assert !cx.take_effects().any(it.kind == .cancel_stream)
	assert !(session.running_turn_snapshot() or { panic('missing') }).stream_finished
}

fn test_json_parse_error_reaches_existing_streaming_tool_instead_of_second_run() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, true)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', false)], false, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	input := ToolInput{ id: task.input_channel }
	_ = input.next(mut cx)
	malformed := CompletionEvent{ kind: .tool_use_json_parse_error, tool_use: ToolUse{ id: 'call', name: 'read', raw_input: '{broken' }, text: 'expected closing brace' }
	session.feed_completion(request.id, [malformed], false, none, mut cx) or { panic(err) }
	assert !cx.take_effects().any(it.kind == .run_tool)
	assert input.recv(mut cx).failure or { '' } == 'Error parsing input JSON: expected closing brace'
	assert session.pending_message().content[0].tool_use.raw_input == '{broken'
}

fn test_image_result_keeps_companion_text_for_text_only_models() {
	mut cx := engine_context()
	mut model := engine_model()
	model.supports_images = false
	mut session := new_thread(model, mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	session.complete_tool(task.id, AgentToolOutput{
		llm_output: [
			ToolResultPart{ kind: .image, image: ModelImage{ source: 'png' } },
			ToolResultPart{ kind: .text, text: 'caption' },
		]
		raw_output: '{"image":"png"}'
	}, false, mut cx) or { panic(err) }
	result := session.messages[1].agent.tool_results[0].clone()
	assert !result.is_error
	assert result.content[0].kind == .text
	assert result.content[0].text.contains("doesn't support images")
	assert result.content[1].text == 'caption'
	assert result.output_json or { '' } == '{"image":"png"}'
}

fn test_image_only_result_becomes_error_when_model_cannot_see_images() {
	mut cx := engine_context()
	mut model := engine_model()
	model.supports_images = false
	mut session := new_thread(model, mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	session.complete_tool(task.id, AgentToolOutput{ llm_output: [ToolResultPart{ kind: .image, image: ModelImage{ source: 'png' } }] }, false, mut cx) or { panic(err) }
	result := session.messages[1].agent.tool_results[0].clone()
	assert result.is_error
	assert result.content[0].text == "Attempted to read an image, but this model doesn't support it."
	assert (result.output_json or { '' }).contains('"Text"')
}

fn test_workspace_restriction_is_rechecked_when_tool_runs() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.add_tool(ToolSpec{ name: 'read', allow_in_restricted_mode: false })
	_, request := engine_begin(mut session, mut cx)
	cx.project.restricted = true
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	effects := cx.take_effects()
	assert !effects.any(it.kind == .run_tool)
	assert session.messages[1].agent.tool_results[0].content[0].text == 'workspace has become restricted'
}

fn test_cancel_waits_for_actual_stream_release_and_emits_stop_once() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	stream, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: 'partial' }], false, none, mut cx) or { panic(err) }
	task := session.cancel(mut cx)
	assert !cx.task_complete(task)
	assert session.is_turn_complete()
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: 'discard' }], true, none, mut cx) or { panic(err) }
	assert cx.task_complete(task)
	assert session.messages[1].agent.content[0].text == 'partial'
	events := stream.take_events(mut cx)
	assert events.filter(it.kind == .stop).len == 1
	assert events.last().stop_reason == .cancelled
}

fn test_late_tool_result_updates_frozen_owner_without_touching_successor() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	tool := engine_effect(mut cx, .run_tool)
	session.prepare_local_turn(mut cx)
	session.upsert_user_message('successor', [user_message_content_from_str('new prompt')], mut cx)
	_ = session.send_existing(mut cx) or { panic(err) }
	successor := engine_effect(mut cx, .stream_completion)
	session.feed_completion(successor.id, [CompletionEvent{ kind: .text, text: 'new partial' }], false, none, mut cx) or { panic(err) }
	session.complete_tool(tool.id, engine_output('late old result'), false, mut cx) or { panic(err) }
	assert session.messages[1].agent.tool_results[0].content[0].text == 'late old result'
	assert session.pending_message().content[0].text == 'new partial'
	assert session.pending_message().tool_results.len == 0
	assert session.retained_history_revision == 1
}

fn test_rewinding_prevents_old_tool_result_from_reusing_message_index() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, false)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	tool := engine_effect(mut cx, .run_tool)
	session.truncate('u', mut cx) or { panic(err) }
	_ = session.send('new-user', [user_message_content_from_str('new')], mut cx) or { panic(err) }
	next := engine_effect(mut cx, .stream_completion)
	session.feed_completion(next.id, [CompletionEvent{ kind: .text, text: 'new response' }], true, none, mut cx) or { panic(err) }
	session.complete_tool(tool.id, engine_output('stale'), false, mut cx) or { panic(err) }
	assert session.messages.len == 2
	assert session.messages[1].agent.tool_results.len == 0
	assert session.messages[1].agent.content[0].text == 'new response'
}

fn test_request_retry_has_real_timer_and_resume_marker_for_partial_agent_text() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	_, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: 'partial' }], true, CompletionError{ kind: .http_send, message: 'network' }, mut cx) or { panic(err) }
	timer := engine_effect(mut cx, .retry_timer)
	assert timer.duration_ms == 5000
	assert (session.running_turn_snapshot() or { panic('missing') }).phase == .retrying
	session.complete_retry_timer(timer.id, mut cx) or { panic(err) }
	next := engine_effect(mut cx, .stream_completion)
	assert next.request.messages.last().content[0].text == 'Continue where you left off'
	assert session.messages.last().kind == .resume
}

fn test_cloud_without_plan_does_not_auto_retry() {
	mut cx := engine_context()
	mut model := engine_model()
	model.provider = 'zed.dev'
	mut session := new_thread(model, mut cx)
	stream, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, []CompletionEvent{}, true, CompletionError{ kind: .http_send, message: 'offline' }, mut cx) or { panic(err) }
	assert session.is_turn_complete()
	assert !cx.take_effects().any(it.kind == .retry_timer)
	assert stream.take_events(mut cx).last().text == 'offline'
}

fn test_refusal_fallback_changes_model_discards_pending_and_reports_retry() {
	mut cx := engine_context()
	mut first := engine_model()
	first.refusal_fallback_model_id = 'fallback'
	fallback := LanguageModel{ provider: 'test', id: 'fallback', name: 'Fallback', max_tokens: 200000, max_input_tokens: 200000 }
	cx.models << fallback
	mut session := new_thread(first, mut cx)
	stream, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [
		CompletionEvent{ kind: .text, text: 'discard' },
		CompletionEvent{ kind: .stop, stop_reason: .refusal },
	], true, none, mut cx) or { panic(err) }
	next := engine_effect(mut cx, .stream_completion)
	assert next.model.id == 'fallback'
	assert !session.is_streaming_message()
	assert session.messages.len == 1
	assert stream.take_events(mut cx).any(it.kind == .retry && it.retry.fallback_name != none)
}

fn test_refusal_without_fallback_rewinds_to_original_message_boundary() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	stream, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [CompletionEvent{ kind: .stop, stop_reason: .refusal }], true, none, mut cx) or { panic(err) }
	assert session.messages.len == 0
	assert stream.take_events(mut cx).last().stop_reason == .refusal
}

fn test_max_tokens_stops_without_retry() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	stream, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [
		CompletionEvent{ kind: .text, text: 'partial' },
		CompletionEvent{ kind: .stop, stop_reason: .max_tokens },
	], true, none, mut cx) or { panic(err) }
	assert session.messages.len == 2
	assert stream.take_events(mut cx).last().stop_reason == .max_tokens
	assert !cx.take_effects().any(it.kind == .retry_timer)
}

fn test_end_at_boundary_waits_for_tools_then_stops_before_next_model_request() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	engine_add_tool(mut session, false)
	stream, request := engine_begin(mut session, mut cx)
	session.feed_completion(request.id, [engine_tool_event('call', true)], true, none, mut cx) or { panic(err) }
	task := engine_effect(mut cx, .run_tool)
	session.set_end_turn_at_next_boundary(true)
	session.complete_tool(task.id, engine_output('done'), false, mut cx) or { panic(err) }
	assert session.is_turn_complete()
	assert !cx.take_effects().any(it.kind == .stream_completion)
	assert stream.take_events(mut cx).last().stop_reason == .end_turn
}

fn test_manual_compaction_trims_unicode_and_keeps_marker_id() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.upsert_user_message('old', [user_message_content_from_str('old')], mut cx)
	stream := session.compact('marker', mut cx) or { panic(err) }
	request := engine_effect(mut cx, .stream_completion)
	assert request.target == 'compaction'
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: '\u2003 summary \u00a0' }], true, none, mut cx) or { panic(err) }
	assert session.messages.len == 3
	assert session.messages[1].user.id == 'marker'
	assert session.messages[1].user.content.len == 0
	assert session.messages[2].compaction.summary == 'summary'
	assert session.context_usage == none
	assert stream.take_events(mut cx).last().stop_reason == .end_turn
}

fn test_manual_compaction_already_accepted_marker_does_not_compact_twice() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.messages = [Message{ kind: .user, user: UserMessage{ id: 'marker' } },
		Message{ kind: .compaction, compaction: CompactionInfo{ summary: 'existing' } }]
	stream := session.compact('marker', mut cx) or { panic(err) }
	assert !cx.take_effects().any(it.kind == .stream_completion)
	assert session.messages.len == 2
	assert stream.take_events(mut cx).last().stop_reason == .end_turn
}

fn test_empty_unicode_compaction_is_failure_not_success() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.upsert_user_message('old', [user_message_content_from_str('old')], mut cx)
	stream := session.compact('marker', mut cx) or { panic(err) }
	request := engine_effect(mut cx, .stream_completion)
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: '\u2003\u00a0' }], true, none, mut cx) or { panic(err) }
	assert session.messages.len == 1
	assert session.is_turn_complete()
	events := stream.take_events(mut cx)
	assert (events[events.len - 2].compaction_status or { CompactionStatus.in_progress }) == .failed
	assert events.last().kind == .error
	assert events.last().text == 'Compaction produced an empty summary'
}

fn test_auto_compaction_excludes_unanswered_trailing_prompt_and_defers_telemetry() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.messages = [
		Message{ kind: .user, user: UserMessage{ id: 'old', content: [user_message_content_from_str('old')] } },
		Message{ kind: .agent, agent: AgentMessage{ content: [AgentMessageContent{ kind: .text, text: 'old response' }] } },
	]
	session.record_request_usage(TokenUsage{ input_tokens: 170000 }, mut cx)
	_ = session.send('new', [user_message_content_from_str('unanswered')], mut cx) or { panic(err) }
	compact := engine_effect(mut cx, .stream_completion)
	assert compact.target == 'compaction'
	assert !compact.request.messages.any(it.content.any(it.text == 'unanswered'))
	session.feed_completion(compact.id, [CompletionEvent{ kind: .text, text: 'summary' }], true, none, mut cx) or { panic(err) }
	assert session.messages[2].kind == .compaction
	assert session.messages[3].user.id == 'new'
	assert session.pending_compaction_telemetry != none
	next := engine_effect(mut cx, .stream_completion)
	session.feed_completion(next.id, [CompletionEvent{ kind: .usage_update, usage: TokenUsage{ input_tokens: 100 } }], true, none, mut cx) or { panic(err) }
	assert session.pending_compaction_telemetry == none
	assert cx.take_effects().any(it.kind == .compaction_telemetry && it.target == 'succeeded' && it.json.contains('100'))
}

fn test_automatic_empty_summary_is_local_failure_without_retry() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.messages = [
		Message{ kind: .user, user: UserMessage{ id: 'old', content: [user_message_content_from_str('old')] } },
		Message{ kind: .agent, agent: AgentMessage{ content: [AgentMessageContent{ kind: .text, text: 'answer' }] } },
	]
	session.record_request_usage(TokenUsage{ input_tokens: 170000 }, mut cx)
	stream := session.send('new', [user_message_content_from_str('new')], mut cx) or { panic(err) }
	compact := engine_effect(mut cx, .stream_completion)
	session.feed_completion(compact.id, [CompletionEvent{ kind: .text, text: '\u2003' }], true, none, mut cx) or { panic(err) }
	assert session.is_turn_complete()
	assert !cx.take_effects().any(it.kind == .retry_timer)
	assert stream.take_events(mut cx).last().text == 'Automatic context compaction failed: Compaction produced an empty summary'
}

fn test_compaction_failure_waits_for_stream_drop_then_retries() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.messages = [
		Message{ kind: .user, user: UserMessage{ id: 'old', content: [user_message_content_from_str('old')] } },
		Message{ kind: .agent, agent: AgentMessage{ content: [AgentMessageContent{ kind: .text, text: 'answer' }] } },
	]
	session.record_request_usage(TokenUsage{ input_tokens: 170000 }, mut cx)
	_ = session.send('new', [user_message_content_from_str('new')], mut cx) or { panic(err) }
	compact := engine_effect(mut cx, .stream_completion)
	session.feed_completion(compact.id, []CompletionEvent{}, false, CompletionError{ kind: .http_send, message: 'transient' }, mut cx) or { panic(err) }
	assert engine_effect(mut cx, .cancel_stream).stream_id == compact.id
	session.acknowledge_stream_release(compact.id, mut cx) or { panic(err) }
	timer := engine_effect(mut cx, .retry_timer)
	session.complete_retry_timer(timer.id, mut cx) or { panic(err) }
	assert (session.pending_compaction_telemetry or { panic('missing') }).retries == 1
	retry := engine_effect(mut cx, .stream_completion)
	assert retry.target == 'compaction'
}

fn test_failed_compaction_cannot_be_resurrected_by_late_terminal_text() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.upsert_user_message('old', [user_message_content_from_str('old')], mut cx)
	stream := session.compact('marker', mut cx) or { panic(err) }
	request := engine_effect(mut cx, .stream_completion)
	session.feed_completion(request.id, []CompletionEvent{}, false, CompletionError{ kind: .http_send, message: 'original failure' }, mut cx) or { panic(err) }
	cx.take_effects()
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: 'late summary' }], true, none, mut cx) or { panic(err) }
	assert session.messages.len == 1
	assert session.is_turn_complete()
	events := stream.take_events(mut cx)
	assert events.last().kind == .error
	assert events.last().text == 'original failure'
	assert !events.any(it.kind == .context_compaction_update && it.text == 'late summary')
	assert !cx.take_effects().any(it.kind == .stream_completion)
}

fn test_dead_entity_rejects_completion_and_same_id_reopen_does_not_resurrect_it() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	_, request := engine_begin(mut session, mut cx)
	saved_id := session.thread_id.clone()
	old_generation := session.generation
	cx.release_thread(saved_id.clone())
	reopened := thread_from_db(saved_id, &DbThread{}, mut cx)
	assert reopened.generation != old_generation
	session.feed_completion(request.id, [CompletionEvent{ kind: .text, text: 'stale' }], true, none, mut cx) or {
		assert err.msg() == 'thread was released'
		return
	}
	assert false
}

fn test_saved_snapshot_task_can_complete_after_thread_owner_is_released() {
	mut cx := engine_context()
	cx.project.snapshot_ready = false
	mut session := new_thread(engine_model(), mut cx)
	save := session.to_db(mut cx)
	snapshot_id := session.initial_snapshot_task
	cx.release_thread(session.thread_id.clone())
	cx.complete_snapshot_saves(snapshot_id, ProjectSnapshot{ timestamp: 42 })
	complete := cx.poll_save(save.id) or { panic(err) }
	assert complete.done
	assert (complete.snapshot.initial_project_snapshot or { panic('missing') }).timestamp == 42
}

fn test_replay_hides_only_cancel_sentinel_and_preserves_unknown_saved_image() {
	mut cx := engine_context()
	mut session := new_thread(engine_model(), mut cx)
	session.messages = [Message{
		kind:  .agent
		agent: AgentMessage{
			content:      [
				AgentMessageContent{ kind: .tool_use, tool_use: ToolUse{ id: 'hidden', name: 'read' } },
				AgentMessageContent{ kind: .tool_use, tool_use: ToolUse{ id: 'image', name: 'offline_tool' } },
			]
			tool_results: [
				ToolResult{ tool_use_id: 'hidden', tool_name: 'read', is_error: true, content: [ToolResultPart{ kind: .text, text: tool_canceled_message }] },
				ToolResult{ tool_use_id: 'image', tool_name: 'offline_tool', content: [ToolResultPart{ kind: .image, image: ModelImage{ source: 'png' } }], output_json: '{"saved":true}' },
			]
		}
	}]
	stream := session.replay(mut cx)
	events := stream.take_events(mut cx)
	assert !events.any(it.tool_update.tool_call_id == '0:hidden')
	assert events.any(it.tool_update.tool_call_id == '0:image' && it.tool_update.content.len == 1)
	assert !cx.take_effects().any(it.kind == .run_tool)
}
