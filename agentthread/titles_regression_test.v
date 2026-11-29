// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

fn test_clear_summary_cancels_pending_native_request_and_preserves_completed_polling_result() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	pending := session.summary(mut cx)
	session.clear_summary(mut cx)
	assert session.pending_summary_generation == none
	effects := cx.take_effects()
	assert !effects.any(it.kind == .generate_summary && it.id == pending.id)
	assert effects.any(it.kind == .cancel_stream && it.stream_id == pending.id)
	assert (cx.title_task(pending.id) or { panic('missing pending result') }).done
	completed := session.summary(mut cx)
	cx.take_effects()
	session.feed_title(completed.id, [CompletionEvent{ kind: .text, text: 'completed value' }], true, none, mut cx) or { panic(err) }
	cx.take_effects()
	session.clear_summary(mut cx)
	saved := cx.title_task(completed.id) or { panic('missing completed polling result') }
	assert saved.done && saved.has_value && saved.title == 'completed value'
	assert !cx.take_effects().any(it.kind == .cancel_stream && it.stream_id == completed.id)
	cx.release_thread(session.thread_id.clone())
	after_release := cx.title_task(completed.id) or { panic('missing retained shared result') }
	assert after_release.has_value && after_release.title == 'completed value'
}

fn test_polling_thread_fields_does_not_consume_canonical_pending_title_or_model() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	assert session.regenerate_title(mut cx)
	task := title_pending_id(&session)
	assert session.title_task_snapshot() != none
	assert session.title_task_snapshot() != none
	session.feed_title(task, [CompletionEvent{ kind: .text, text: 'first' }], true, none, mut cx) or { panic(err) }
	assert session.summarization_model() != none
	session.set_title('first', mut cx)
	assert session.title() or { '' } == 'first'
	assert session.regenerate_title(mut cx)
}

fn title_fixture(mut cx ThreadRuntime) Thread {
	cx.project.snapshot_ready = true
	mut session := new_thread(none, mut cx)
	session.summarization_model_value = LanguageModel{ provider: 'fixture', id: 'summarizer', name: 'Fixture summarizer', default_temperature: f32(0.8) }
	cx.take_effects()
	return session
}

fn title_pending_id(session &Thread) u64 {
	return (session.pending_title_generation or { panic('expected pending title task') }).id
}

fn test_summary_without_model_is_ready_none_and_cached_empty_is_some() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	session.summarization_model_value = none
	missing := session.summary(mut cx)
	assert missing.done && !missing.has_value && missing.summary
	assert cx.errors == ['No summarization model available']
	session.summary_value = ''
	cached := session.summary(mut cx)
	assert cached.done && cached.has_value && cached.title == ''
	assert cx.take_effects().len == 0
}

fn test_summary_requests_are_shared_pending_and_preserve_history_and_temperature() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	cx.settings.temperature_overrides = [ModelTemperature{ provider: 'fixture', model: 'summarizer', temperature: f32(0.25) }]
	session.messages = [Message{ kind: .user, user: UserMessage{ id: 'u', content: [UserMessageContent{ kind: .text, text: 'history' }] } }]
	first := session.summary(mut cx)
	second := session.summary(mut cx)
	assert first.id == second.id && !first.done && !first.has_value
	effects := cx.take_effects()
	assert effects.len == 1 && effects[0].kind == .generate_summary
	assert effects[0].request.intent == .thread_context_summarization
	assert effects[0].request.temperature or { f32(-1) } == f32(0.25)
	assert effects[0].request.messages[0].content[0].text == 'history'
	assert effects[0].request.messages.last().content[0].text == cx.detailed_summary_prompt
}

fn test_summary_takes_first_line_of_each_chunk_without_stopping_stream() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	task := session.summary(mut cx)
	cx.take_effects()
	session.feed_title(task.id, [
		CompletionEvent{ kind: .text, text: 'α\r\nignored' },
		CompletionEvent{ kind: .thinking, text: 'hidden' },
		CompletionEvent{ kind: .text, text: 'β\r' },
		CompletionEvent{ kind: .text, text: '\nignored' },
		CompletionEvent{ kind: .text, text: 'γ\nignored' },
	], false, none, mut cx) or { panic(err) }
	assert session.summary_value == none
	partial := cx.title_task(task.id) or { panic('task') }
	assert !partial.done && partial.title == 'αβ\rγ'
	session.feed_title(task.id, [], true, none, mut cx) or { panic(err) }
	assert session.summary_value or { '' } == 'αβ\rγ'
	assert session.pending_summary_generation == none
	assert cx.take_effects().filter(it.kind == .cancel_stream).len == 1
}

fn test_summary_stream_failure_retains_shared_none_result_until_clear() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	task := session.summary(mut cx)
	cx.take_effects()
	session.feed_title(task.id, [CompletionEvent{ error: CompletionError{ message: 'transport failed' } }], false, none, mut cx) or { panic(err) }
	assert session.summary_value == none
	assert (session.pending_summary_generation or { panic('shared task') }).id == task.id
	result := session.summary(mut cx)
	assert result.done && !result.has_value && result.failure or { '' } == 'transport failed'
	session.feed_title(task.id, [], true, none, mut cx) or { panic(err) }
	assert cx.errors == ['transport failed']
	assert cx.take_effects().filter(it.kind == .generate_summary).len == 0
	session.clear_summary(mut cx)
	assert session.summary(mut cx).id != task.id
}

fn test_title_regeneration_guards_drop_unused_fn_once_capture() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	session.summarization_model_value = none
	assert !session.regenerate_title_with_callback(11, mut cx)
	session.generate_title(mut cx)
	effects := cx.take_effects()
	assert effects.len == 1 && effects[0].kind == .release_callback && effects[0].input_channel == 11
}

fn test_duplicate_title_request_preserves_original_and_drops_new_callback() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	assert session.regenerate_title_with_callback(11, mut cx)
	id := title_pending_id(session)
	assert !session.regenerate_title_with_callback(12, mut cx)
	assert title_pending_id(session) == id
	effects := cx.take_effects()
	assert effects.filter(it.kind == .generate_title).len == 1
	releases := effects.filter(it.kind == .release_callback)
	assert releases.len == 1 && releases[0].input_channel == 12
}

fn test_title_uses_settings_temperature_and_first_cr_or_lf_then_invokes_callback_once() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	cx.settings.temperature_overrides = [ModelTemperature{ provider: 'fixture', model: 'summarizer', temperature: f32(0.1) }]
	assert session.regenerate_title_with_callback(42, mut cx)
	id := title_pending_id(session)
	requests := cx.take_effects().filter(it.kind == .generate_title)
	assert requests[0].request.temperature or { f32(-1) } == f32(0.1)
	assert requests[0].request.intent == .thread_summarization
	session.feed_title(id, [CompletionEvent{ kind: .text, text: 'First ' },
		CompletionEvent{ kind: .thinking, text: 'ignored' }], false, none, mut cx) or { panic(err) }
	assert session.title_value == none && session.is_generating_title()
	session.feed_title(id, [CompletionEvent{ kind: .text, text: 'line\rnot a title' },
		CompletionEvent{ error: CompletionError{ message: 'unread later error' } }], false, none, mut cx) or { panic(err) }
	assert session.title_value or { '' } == 'First line'
	assert !session.is_generating_title() && !session.has_failed_title_generation()
	effects := cx.take_effects()
	assert effects[0].kind == .cancel_stream
	callbacks := effects.filter(it.target == 'on_generated_title')
	assert callbacks.len == 1 && callbacks[0].kind == .title_updated && callbacks[0].input_channel == 42
	assert (cx.title_task(id) or { panic('task') }).callback_id == 0
	session.feed_title(id, [CompletionEvent{ kind: .text, text: 'duplicate' }], true, none, mut cx) or { panic(err) }
	assert cx.take_effects().len == 0
}

fn test_empty_title_eof_is_success_and_releases_stream() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	session.generate_title(mut cx)
	id := title_pending_id(session)
	cx.take_effects()
	session.feed_title(id, [], true, none, mut cx) or { panic(err) }
	assert session.title_value != none && (session.title_value or { 'missing' }) == ''
	assert cx.take_effects().filter(it.kind == .cancel_stream).len == 1
}

fn test_provider_failure_sets_context_error_and_releases_callback() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	assert session.regenerate_title_with_callback(13, mut cx)
	id := title_pending_id(session)
	cx.take_effects()
	session.feed_title(id, [], false, 'provider not found', mut cx) or { panic(err) }
	assert session.title_generation_error() or { '' } == 'failed to generate thread title: provider not found'
	assert !session.is_generating_title() && session.can_generate_title()
	effects := cx.take_effects()
	assert effects.filter(it.kind == .cancel_stream).len == 1
	assert effects.filter(it.kind == .release_callback).len == 1
	assert effects.filter(it.kind == .title_updated && it.target == 'on_generated_title').len == 0
}

fn test_stream_error_keeps_previous_title_and_generation_error_clears_on_retry() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	session.set_title('previous', mut cx)
	session.generate_title(mut cx)
	id := title_pending_id(session)
	cx.take_effects()
	session.feed_title(id, [CompletionEvent{ kind: .text, text: 'partial' },
		CompletionEvent{ error: CompletionError{ message: 'stream failed' } }], true, none, mut cx) or { panic(err) }
	assert session.title_value or { '' } == 'previous'
	assert session.has_failed_title_generation()
	session.generate_title(mut cx)
	assert !session.has_failed_title_generation() && session.is_generating_title()
}

fn test_free_title_stream_stays_pending_until_real_eof_or_newline() {
	mut cx := ThreadRuntime{}
	task := stream_thread_title(LanguageModel{ provider: 'fixture', id: 'title' }, CompletionRequest{}, mut cx)
	assert !task.done
	cx.take_effects()
	partial := cx.feed_title_task(task.id, [CompletionEvent{ kind: .text, text: 'a' },
		CompletionEvent{ kind: .usage_update }], false, none) or { panic(err) }
	assert !partial.done && !partial.has_value && partial.title == 'a'
	complete := cx.feed_title_task(task.id, [CompletionEvent{ kind: .text, text: 'b\nignored' }], false, none) or { panic(err) }
	assert complete.done && complete.has_value && complete.title == 'ab'
	assert cx.take_effects().filter(it.kind == .cancel_stream).len == 1
}

fn test_manual_title_cancels_stale_stream_and_releases_its_callback() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	assert session.regenerate_title_with_callback(21, mut cx)
	id := title_pending_id(session)
	cx.take_effects()
	session.set_title('manual', mut cx)
	session.feed_title(id, [CompletionEvent{ kind: .text, text: 'obsolete' }], true, none, mut cx) or { panic(err) }
	assert session.title_value or { '' } == 'manual'
	assert !session.is_generating_title()
	effects := cx.take_effects()
	assert effects.filter(it.kind == .cancel_stream).len == 1
	assert effects.filter(it.kind == .release_callback).len == 1
	assert effects.filter(it.target == 'on_generated_title' && it.kind != .release_callback).len == 0
}

fn test_unchanged_manual_title_clears_error_without_update_notification() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	session.set_title('same', mut cx)
	session.title_generation_error_value = 'previous error'
	cx.take_effects()
	session.set_title('same', mut cx)
	assert !session.has_failed_title_generation()
	assert cx.take_effects().len == 0
}

fn test_dead_entity_summary_returns_none_and_title_callback_is_dropped() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	summary := session.summary(mut cx)
	assert session.regenerate_title_with_callback(77, mut cx)
	title_id := title_pending_id(session)
	cx.take_effects()
	cx.alive_threads.delete(session.thread_id)
	session.feed_title(summary.id, [CompletionEvent{ kind: .text, text: 'summary' }], true, none, mut cx) or { panic(err) }
	session.feed_title(title_id, [CompletionEvent{ kind: .text, text: 'title' }], true, none, mut cx) or { panic(err) }
	assert session.summary_value == none && session.title_value == none
	result := cx.title_task(summary.id) or { panic('task') }
	assert result.done && !result.has_value && result.title == ''
	effects := cx.take_effects()
	assert effects.filter(it.kind == .release_callback).len == 1
	assert effects.filter(it.kind == .notify || it.kind == .title_updated).len == 0
}

fn test_stale_generation_cannot_write_into_reopened_entity() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	assert session.regenerate_title_with_callback(22, mut cx)
	id := title_pending_id(session)
	cx.take_effects()
	cx.alive_threads[session.thread_id] = session.generation + 1
	session.feed_title(id, [CompletionEvent{ kind: .text, text: 'stale' }], true, none, mut cx) or { panic(err) }
	assert session.title_value == none
	assert cx.take_effects().filter(it.kind == .release_callback).len == 1
}

fn test_dropped_unstarted_title_request_is_removed_from_native_queue() {
	mut cx := ThreadRuntime{}
	mut session := title_fixture(mut cx)
	assert session.regenerate_title_with_callback(23, mut cx)
	session.set_title('manual', mut cx)
	effects := cx.take_effects()
	assert effects.filter(it.kind == .generate_title).len == 0
	assert effects.filter(it.kind == .cancel_stream).len == 1
	assert effects.filter(it.kind == .release_callback).len == 1
}

fn test_owner_shutdown_cancels_only_its_title_generation_and_results_can_be_released() {
	mut cx := ThreadRuntime{}
	mut first := title_fixture(mut cx)
	mut second := title_fixture(mut cx)
	assert first.regenerate_title_with_callback(24, mut cx)
	assert second.regenerate_title_with_callback(25, mut cx)
	first_id := title_pending_id(first)
	second_id := title_pending_id(second)
	cx.take_effects()
	cx.cancel_title_tasks_for_generation(first.generation)
	assert (cx.title_task(first_id) or { panic('first') }).done
	assert !(cx.title_task(second_id) or { panic('second') }).done
	cx.release_title_task(first_id)
	assert cx.title_task(first_id) == none
	assert first_id !in cx.completed_tasks
	assert cx.take_effects().filter(it.kind == .release_callback).len == 1
}
