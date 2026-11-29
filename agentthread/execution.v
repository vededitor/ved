// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import rand

// Native continuations replace spawned futures. Each requested provider stream,
// tool, or timer stays pending until its matching completion is supplied. The
// old prompt ID is retained when a canceled turn outlives its successor.
pub fn new_running_turn(prompt_id string, stream ThreadEventStream, tools []ToolSpec, cancellation_id u64, task_id u64) RunningTurn {
	return RunningTurn{ prompt_id: prompt_id, stream: stream, tools: tools, cancellation_id: cancellation_id, task_id: task_id }
}

pub fn (mut turn RunningTurn) cancel(mut cx ThreadRuntime) u64 {
	cx.cancellations[turn.cancellation_id] = true
	turn.stream.send_canceled(mut cx)
	return turn.task_id
}

pub fn (mut self Thread) cancel(mut cx ThreadRuntime) u64 {
	for id in self.running_subagents {
		if id in cx.alive_threads {
			cx.effect(HostEffect{ kind: .cancel_subagent, thread_id: id.clone(), generation: cx.alive_threads[id] })
		}
	}
	self.running_subagents.clear()
	mut turn := self.running_turn_snapshot() or {
		self.flush_pending_message(mut cx)
		return 0
	}
	self.running_turn = none
	task_id := turn.cancel(mut cx)
	for op in self.tool_operations {
		if op.prompt_id == turn.prompt_id && op.permission_stream_id != 0 {
			cx.permissions.set_cancelled(ToolCallEventStream{ id: op.permission_stream_id }, true) or { cx.errors << err.msg() }
		}
	}
	for _, id in turn.streaming_tool_inputs { ToolInputSender{ id: id }.close(mut cx) }
	turn.streaming_tool_inputs.clear()
	if turn.stream_effect_id != 0 && !turn.stream_released {
		cx.effect(HostEffect{ kind: .cancel_stream, thread_id: self.thread_id.clone(), stream_id: turn.stream_effect_id, target: 'turn canceled' })
	} else {
		turn.stream_released = true
	}
	turn.stream_finished = true
	turn.phase = .canceling
	self.detached_turns << turn
	self.drive_ready_tool_results(mut cx) or { cx.errors << err.msg() }
	return task_id
}

pub fn (mut self Thread) request_cancel(mut cx ThreadRuntime) u64 {
	cx.effect(HostEffect{ kind: .cancellation_requested, thread_id: self.thread_id.clone() })
	return self.cancel(mut cx)
}

pub fn (cx &ThreadRuntime) task_complete(id u64) bool { return id == 0 || cx.completed_tasks[id] }

pub fn (mut self Thread) resume(mut cx ThreadRuntime) !ThreadEventStream {
	self.advance_prompt_id()
	self.messages << Message{ kind: .resume }
	self.notify(mut cx)
	return self.run_turn(mut cx)
}

pub fn (mut self Thread) send(id string, content []UserMessageContent, mut cx ThreadRuntime) !ThreadEventStream {
	self.upsert_user_message(id, content, mut cx)
	return self.send_existing(mut cx)
}

pub fn (mut self Thread) send_existing(mut cx ThreadRuntime) !ThreadEventStream {
	_ = self.model() or { return error(NoModelConfiguredError{}.str()) }
	self.advance_prompt_id()
	return self.run_turn(mut cx)
}

pub fn (mut self Thread) run_turn(mut cx ThreadRuntime) !ThreadEventStream {
	self.flush_pending_message(mut cx)
	self.cancel(mut cx)
	stream := new_thread_event_stream(mut cx)
	self.clear_summary(mut cx)
	cancellation_id := cx.allocate_id()
	task_id := cx.allocate_id()
	mut turn := new_running_turn(self.prompt_id.value.clone(), stream, self.enabled_tools(&cx), cancellation_id, task_id)
	turn.user_message_id = self.last_user_message_id()
	turn.original_message_ix = max(0, self.messages.len - 1)
	self.running_turn = turn
	self.run_turn_internal(mut cx)!
	return stream
}

pub fn (mut self Thread) run_turn_internal(mut cx ThreadRuntime) ! {
	if !cx.thread_alive(self.thread_id, self.generation) { return error('thread was released') }
	mut turn := self.running_turn_snapshot() or { return }
	if cx.cancellations[turn.cancellation_id] { return }
	if turn.phase == .start {
		if self.perform_compaction_if_needed(mut cx)! { return }
		turn = self.running_turn_snapshot() or { return }
		model := turn.refusal_fallback_model or {
			self.model() or {
				self.finish_turn(CompletionError{ message: NoModelConfiguredError{}.str() }, mut cx)
				return
			}
		}
		self.refresh_turn_tools(&cx)
		request := self.build_completion_request(turn.intent, &cx) or {
			self.finish_turn(CompletionError{ message: err.msg() }, mut cx)
			return
		}
		self.current_request_token_usage = TokenUsage{}
		cx.effect(HostEffect{ kind: .completion_telemetry, thread_id: self.thread_id.clone(), prompt_id: self.prompt_id.value.clone(), model: model.clone(), target: 'completion', attempt: int(turn.attempt), parent_thread_id: self.parent_thread_id() })
		id := cx.effect(HostEffect{ kind: .stream_completion, thread_id: self.thread_id.clone(), prompt_id: turn.prompt_id.clone(), generation: self.generation, stream_id: turn.stream.id, model: model, request: request })
		mut updated := self.running_turn_snapshot() or { return }
		updated.phase = .requesting
		updated.stream_effect_id = id
		updated.stream_finished = false
		updated.stream_released = false
		updated.error = none
		updated.refusal_error = none
		updated.had_tools = false
		updated.pending_tools.clear()
		self.running_turn = updated
		return
	}
	if turn.phase in [.streaming, .requesting, .waiting_tools] && turn.stream_finished && turn.stream_released {
		self.finish_iteration(mut cx)!
	}
}

pub fn (mut self Thread) feed_completion(effect_id u64, events &[]CompletionEvent, finished bool, failure ?CompletionError, mut cx ThreadRuntime) ! {
	if !cx.thread_alive(self.thread_id, self.generation) { return error('thread was released') }
	// Cancellation wins before already-ready provider events, matching the
	// select_biased! branch. Released old streams never mutate a successor.
	for ix, detached in self.detached_turns {
		if detached.stream_effect_id == effect_id {
			if finished { self.detached_turns[ix].stream_released = true }
			self.drive_ready_tool_results(mut cx)!
			return
		}
	}
	mut turn := self.running_turn_snapshot() or { return error('no active turn for provider completion') }
	if turn.stream_effect_id != effect_id { return error('stale provider stream completion') }
	if cx.cancellations[turn.cancellation_id] { return }
	if turn.stream_finished {
		if finished { self.acknowledge_stream_release(effect_id, mut cx)! }
		return
	}
	if turn.phase == .compacting {
		self.feed_compaction(events, finished, failure, mut cx)!
		return
	}
	turn.phase = .streaming
	self.running_turn = turn.clone()
	for event in events {
		if problem := event.error {
			mut current := self.running_turn_snapshot() or { return }
			current.error = problem.clone()
			current.stream_finished = true
			self.running_turn = current
			break
		}
		handled := self.handle_completion_event(event, turn.stream, mut cx) or {
			mut current := self.running_turn_snapshot() or { return }
			kind := if event.kind == .stop && event.stop_reason == .refusal {
				ErrorKind.refusal
			} else if event.kind == .stop && event.stop_reason == .max_tokens {
				ErrorKind.max_tokens
			} else {
				ErrorKind.other
			}
			problem := CompletionError{ kind: kind, message: err.msg() }
			if kind == .refusal { current.refusal_error = problem } else { current.error = problem }
			current.stream_finished = true
			self.running_turn = current
			break
		}
		if task_id := handled.task_id {
			mut current := self.running_turn_snapshot() or { return }
			current.pending_tools << task_id
			current.had_tools = true
			self.running_turn = current
		}
	}
	self.notify(mut cx)
	mut current := self.running_turn_snapshot() or { return }
	if problem := failure {
		current.error = problem.clone()
		current.stream_finished = true
	}
	if finished {
		current.stream_finished = true
		current.stream_released = true
	}
	if current.stream_finished && !current.stream_released {
		cx.effect(HostEffect{ kind: .cancel_stream, thread_id: self.thread_id.clone(), stream_id: effect_id, target: 'completion batch ended stream' })
	}
	self.running_turn = current
	self.run_turn_internal(mut cx)!
}

pub fn (mut self Thread) acknowledge_stream_release(effect_id u64, mut cx ThreadRuntime) ! {
	for ix, detached in self.detached_turns {
		if detached.stream_effect_id == effect_id {
			self.detached_turns[ix].stream_released = true
			self.drive_ready_tool_results(mut cx)!
			return
		}
	}
	mut turn := self.running_turn_snapshot() or { return error('unknown released stream') }
	if turn.stream_effect_id != effect_id { return error('stale stream release') }
	turn.stream_released = true
	turn.stream_finished = true
	self.running_turn = turn
	if active := self.running_turn_snapshot() {
		if active.phase == .compacting {
			if failure := active.error {
				self.fail_compaction(failure, mut cx)
				return
			}
		}
	}
	self.run_turn_internal(mut cx)!
}

fn (mut self Thread) close_streaming_inputs() []u64 {
	mut turn := self.running_turn_snapshot() or { return []u64{} }
	ids := turn.streaming_tool_inputs.values()
	turn.streaming_tool_inputs.clear()
	self.running_turn = turn
	return ids
}

pub fn (mut self Thread) drive_ready_tool_results(mut cx ThreadRuntime) ! {
	mut eligible := map[string]bool{}
	if turn := self.running_turn_snapshot() {
		if turn.stream_finished && turn.stream_released && turn.refusal_error == none {
			eligible[turn.prompt_id] = true
		}
	}
	for turn in self.detached_turns { if turn.stream_released { eligible[turn.prompt_id] = true } }
	mut ready := self.tool_operations.filter(it.ready && !it.delivered && eligible[it.prompt_id])
	ready.sort(a.completion_sequence < b.completion_sequence)
	for op in ready {
		if op.ready && !op.delivered && eligible[op.prompt_id] {
			self.process_tool_result(op.stream, op.prompt_id.clone(), op.user_message_id, op.owning_message_ix, op.result.clone(), mut cx)
			for mut operation in self.tool_operations {
				if operation.id == op.id {
					operation.delivered = true
					break
				}
			}
			if mut turn := self.running_turn_snapshot() {
				if turn.prompt_id == op.prompt_id {
					turn.pending_tools = turn.pending_tools.filter(it != op.id)
					self.running_turn = turn
				}
			}
			for mut turn in self.detached_turns {
				if turn.prompt_id == op.prompt_id {
					turn.pending_tools = turn.pending_tools.filter(it != op.id)
				}
			}
		}
	}
	mut retained := []RunningTurn{}
	for turn in self.detached_turns {
		if turn.stream_released && turn.pending_tools.len == 0 {
			cx.completed_tasks[turn.task_id] = true
			if self.prompt_id.value == turn.prompt_id {
				self.flush_pending_message(mut cx)
				self.emit_compaction_telemetry_outcome('canceled', none, mut cx)
			}
		} else {
			retained << turn.clone()
		}
	}
	self.detached_turns = retained
}

fn (mut self Thread) abandon_turn_tools(turn &RunningTurn, mut cx ThreadRuntime) {
	for ix in 0 .. self.tool_operations.len {
		op := self.tool_operations[ix].clone()
		if op.prompt_id == turn.prompt_id && op.id in turn.pending_tools {
			if !op.ready {
				cx.effect(HostEffect{ kind: .cancel_tool, thread_id: self.thread_id.clone(), input_channel: op.id, permission_stream_id: op.permission_stream_id })
			}
			self.tool_operations[ix].delivered = true
			if op.permission_stream_id != 0 {
				cx.permissions.set_cancelled(ToolCallEventStream{ id: op.permission_stream_id }, true) or { cx.errors << err.msg() }
			}
		}
	}
}

fn (mut self Thread) finish_iteration(mut cx ThreadRuntime) ! {
	for id in self.close_streaming_inputs() { ToolInputSender{ id: id }.close(mut cx) }
	mut turn := self.running_turn_snapshot() or { return }
	if refusal := turn.refusal_error {
		model := turn.refusal_fallback_model or {
			self.model() or {
				self.finish_turn(refusal, mut cx)
				return
			}
		}
		mut fallback := ?LanguageModel(none)
		if fallback_id := model.refusal_fallback_model_id {
			for candidate in cx.models {
				if candidate.provider == model.provider && candidate.id == fallback_id {
					fallback = candidate.clone()
					break
				}
			}
		}
		self.abandon_turn_tools(&turn, mut cx)
		if chosen := fallback {
			self.pending_message_value = none
			self.set_model(chosen.clone(), mut cx)
			turn.stream.send_retry(RetryStatus{ last_error: 'Safety filter triggered', attempt: 1, max_attempts: 1, started_at: cx.now_ms, duration_ms: ~u64(0), fallback_name: chosen.name.clone() }, mut cx)
			turn.refusal_fallback_model = chosen
			turn.refusal_error = none
			turn.pending_tools.clear()
			turn.phase = .start
			self.running_turn = turn
			self.run_turn_internal(mut cx)!
			return
		}
		self.finish_turn(refusal, mut cx)
		return
	}
	self.drive_ready_tool_results(mut cx)!
	turn = self.running_turn_snapshot() or { return }
	if turn.pending_tools.len > 0 {
		turn.phase = .waiting_tools
		self.running_turn = turn
		return
	}
	self.flush_pending_message(mut cx)
	if self.title_value == none && cx.settings.auto_generate_thread_titles {
		self.generate_title(mut cx)
	}
	if cx.cancellations[turn.cancellation_id] { return }
	if failure := turn.error {
		turn.attempt++
		self.running_turn = turn.clone()
		self.retry_completion_error(failure, turn.attempt, false, mut cx)
		return
	}
	if !turn.had_tools || self.end_turn_at_next_boundary_value {
		self.finish_turn(none, mut cx)
		return
	}
	turn.intent = .tool_results
	turn.attempt = 0
	turn.phase = .start
	self.running_turn = turn
	self.run_turn_internal(mut cx)!
}

fn (mut self Thread) finish_turn(failure ?CompletionError, mut cx ThreadRuntime) {
	turn := self.running_turn_snapshot() or { return }
	if cx.cancellations[turn.cancellation_id] { return }
	self.flush_pending_message(mut cx)
	if problem := failure {
		match problem.kind {
			.refusal {
				turn.stream.send_stop(.refusal, mut cx)
				self.remove_messages_from(turn.original_message_ix)
			}
			.max_tokens { turn.stream.send_stop(.max_tokens, mut cx) }
			else { turn.stream.send_error(problem.message.clone(), mut cx) }
		}
	} else {
		turn.stream.send_stop(.end_turn, mut cx)
	}
	cx.completed_tasks[turn.task_id] = true
	self.running_turn = none
}

pub fn (mut self Thread) retry_completion_error(failure CompletionError, attempt u8, compaction bool, mut cx ThreadRuntime) {
	if failure.kind == .prompt_too_large || failure.category == 'prompt_too_large' {
		self.mark_token_limit_exceeded(failure.tokens, mut cx)
	}
	mut turn := self.running_turn_snapshot() or { return }
	retry := self.handle_completion_error(&failure, attempt, &cx) or {
		mut problem := failure.clone()
		if compaction {
			self.emit_compaction_telemetry_outcome('failed', failure.message.clone(), mut cx)
			problem.message = 'Automatic context compaction failed: ${failure.message}'
		}
		self.finish_turn(problem, mut cx)
		return
	}
	turn.stream.send_retry(retry.clone(), mut cx)
	turn.phase = .retrying
	turn.retry_compaction = compaction
	turn.retry_timer_id = cx.effect(HostEffect{ kind: .retry_timer, thread_id: self.thread_id.clone(), prompt_id: turn.prompt_id.clone(), generation: self.generation, duration_ms: retry.duration_ms })
	self.running_turn = turn
}

pub fn (mut self Thread) complete_retry_timer(effect_id u64, mut cx ThreadRuntime) ! {
	mut turn := self.running_turn_snapshot() or { return }
	if turn.phase != .retrying || turn.retry_timer_id != effect_id {
		return error('unexpected retry timer completion')
	}
	if cx.cancellations[turn.cancellation_id] { return }
	if !cx.thread_alive(self.thread_id, self.generation) { return error('thread was released') }
	if turn.retry_compaction {
		if mut telemetry := self.pending_compaction_telemetry {
			telemetry.retries++
			self.pending_compaction_telemetry = telemetry
		}
	} else if last := self.last_message() {
		if last.kind == .agent && last.agent.tool_results.len == 0 {
			turn.intent = .user_prompt
			self.messages << Message{ kind: .resume }
		}
	}
	turn.phase = .start
	self.running_turn = turn
	self.run_turn_internal(mut cx)!
}

pub fn (mut self Thread) perform_compaction_if_needed(mut cx ThreadRuntime) !bool {
	insertion_ix := self.compaction_message_target_ix(&cx) or { return false }
	model := self.compaction_model(&cx) or { return false }
	request := self.build_compaction_request(insertion_ix, &model, &cx)
	self.current_request_token_usage = TokenUsage{}
	if self.pending_compaction_telemetry == none {
		self.pending_compaction_telemetry = self.build_compaction_telemetry('auto', &model, &cx)
	}
	self.stream_compaction(model, request, insertion_ix, '', mut cx)!
	return true
}

pub fn (mut self Thread) stream_compaction(model LanguageModel, request CompletionRequest, insertion_ix int, marker_id string, mut cx ThreadRuntime) ! {
	mut turn := self.running_turn_snapshot() or { return error('no turn for compaction') }
	if cx.cancellations[turn.cancellation_id] { return }
	turn.compaction_id = rand.uuid_v4()
	turn.compaction_summary = ''
	turn.compaction_insertion_ix = insertion_ix
	turn.compaction_marker_id = marker_id
	turn.stream.send_context_compaction(turn.compaction_id.clone(), .in_progress, mut cx)
	turn.phase = .compacting
	turn.stream_finished = false
	turn.stream_released = false
	turn.stream_effect_id = cx.effect(HostEffect{ kind: .stream_completion, thread_id: self.thread_id.clone(), prompt_id: turn.prompt_id.clone(), generation: self.generation, stream_id: turn.stream.id, model: model, request: request, target: 'compaction' })
	self.running_turn = turn
}

fn (mut self Thread) feed_compaction(events &[]CompletionEvent, finished bool, failure ?CompletionError, mut cx ThreadRuntime) ! {
	mut turn := self.running_turn_snapshot() or { return }
	if cx.cancellations[turn.cancellation_id] { return }
	mut problem := failure
	for event in events {
		if error_event := event.error {
			problem = error_event.clone()
			break
		}
		if event.kind == .text {
			turn.compaction_summary += event.text
			turn.stream.send_context_compaction_update(turn.compaction_id.clone(), event.text.clone(), mut cx)
		} else if event.kind == .usage_update {
			self.accumulate_token_usage(event.usage)
		}
	}
	if problem == none && !finished {
		self.running_turn = turn
		return
	}
	turn.stream_finished = true
	turn.stream_released = finished
	if problem == none && unicode_trim(turn.compaction_summary) == '' {
		problem = CompletionError{ kind: .local, message: 'Compaction produced an empty summary' }
	}
	if error_event := problem {
		turn.stream.update_context_compaction_status(turn.compaction_id.clone(), .failed, mut cx)
		if !finished {
			cx.effect(HostEffect{ kind: .cancel_stream, thread_id: self.thread_id.clone(), stream_id: turn.stream_effect_id, target: 'compaction failed' })
		}
		turn.error = error_event.clone()
		// Releasing the provider permit precedes retrying. The completion supplied
		// by a closed stream already acknowledges this release.
		self.running_turn = turn.clone()
		if !finished { return }
		self.fail_compaction(error_event, mut cx)
		return
	}
	summary := unicode_trim(turn.compaction_summary)
	turn.stream.update_context_compaction_status(turn.compaction_id.clone(), .completed, mut cx)
	compaction := Message{ kind: .compaction, compaction: CompactionInfo{ summary: summary } }
	if turn.manual_compaction {
		self.upsert_user_message(turn.compaction_marker_id.clone(), []UserMessageContent{}, mut cx)
		self.messages << compaction
	} else {
		self.messages.insert(min(turn.compaction_insertion_ix, self.messages.len), compaction)
	}
	self.context_usage = none
	self.notify(mut cx)
	if turn.manual_compaction {
		self.running_turn = turn
		self.finish_turn(none, mut cx)
	} else {
		turn.phase = .start
		self.running_turn = turn
		self.run_turn_internal(mut cx)!
	}
}

fn (mut self Thread) fail_compaction(failure CompletionError, mut cx ThreadRuntime) {
	mut turn := self.running_turn_snapshot() or { return }
	if turn.manual_compaction {
		self.emit_compaction_telemetry_outcome('failed', failure.message.clone(), mut cx)
		self.finish_turn(failure, mut cx)
		return
	}
	if failure.kind == .local {
		self.emit_compaction_telemetry_outcome('failed', failure.message.clone(), mut cx)
		self.finish_turn(CompletionError{ kind: .local, message: 'Automatic context compaction failed: ${failure.message}' }, mut cx)
		return
	}
	turn.attempt++
	self.running_turn = turn.clone()
	self.retry_completion_error(failure, turn.attempt, true, mut cx)
}

pub fn (mut self Thread) compact(marker_id string, mut cx ThreadRuntime) !ThreadEventStream {
	model := self.compaction_model(&cx) or { return error(NoModelConfiguredError{}.str()) }
	self.flush_pending_message(mut cx)
	self.cancel(mut cx)
	mut accepted := -1
	for ix, message in self.messages {
		if message.kind == .user && message.user.id == marker_id && message.user.content.len == 0 {
			accepted = ix
			break
		}
	}
	mut target := ?int(none)
	if accepted >= 0 {
		if accepted + 1 >= self.messages.len || self.messages[accepted + 1].kind != .compaction {
			target = self.forced_compaction_target_ix_before(accepted)
		}
	} else {
		target = self.forced_compaction_target_ix()
	}
	if _ := target {
		self.advance_prompt_id()
		self.current_request_token_usage = TokenUsage{}
		self.pending_compaction_telemetry = self.build_compaction_telemetry('manual', &model, &cx)
	}
	self.clear_summary(mut cx)
	self.notify(mut cx)
	stream := new_thread_event_stream(mut cx)
	cancellation_id := cx.allocate_id()
	task_id := cx.allocate_id()
	mut turn := new_running_turn(self.prompt_id.value.clone(), stream, []ToolSpec{}, cancellation_id, task_id)
	turn.manual_compaction = true
	self.running_turn = turn
	if ix := target {
		request := self.build_compaction_request(ix, &model, &cx)
		self.stream_compaction(model, request, ix, marker_id, mut cx)!
	} else {
		self.finish_turn(none, mut cx)
	}
	return stream
}
