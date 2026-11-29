// SPDX-License-Identifier: GPL-3.0-or-later
// AcpThread cancellation/rewind production logic, acp_thread.rs:7924-8291.
// Async executor boundaries are explicit task/completion pairs.
module acpthread

// Receipt sessions wait for reported Idle without withdrawing pending prompt RPCs.
pub fn (mut self AcpThread) cancel(mut cx App) Task {
	return self.request_cancellation(RequestPermissionOutcome{ kind: .cancelled }, mut cx) or { failed_task(err.msg()) }
}

// Asks the agent to stop one tool call, without cancelling the rest of the session's work.
pub fn (self &AcpThread) cancel_tool_call(tool_call_id string, mut cx App) Task {
	// The agent must only receive tool_call/cancel for a tool call that advertises it.
	_, call := self.tool_call(tool_call_id.clone()) or { return failed_task('Unknown tool call') }
	if !call.can_cancel() { return failed_task('This tool call cannot be stopped') }
	return self.connection.request('tool_call/cancel:${tool_call_id}', mut cx) or { failed_task(err.msg()) }
}

// Asks the agent to stop an agent-run terminal's process. Its output stays available.
pub fn (self &AcpThread) cancel_terminal(terminal_id string, mut cx App) Task {
	// The agent must only receive terminal/cancel for a terminal that advertises it.
	terminal := self.terminals[terminal_id] or { return failed_task('This terminal cannot be stopped') }
	if !terminal.can_cancel() { return failed_task('This terminal cannot be stopped') }
	return self.connection.request('terminal/cancel:${terminal_id}', mut cx) or { failed_task(err.msg()) }
}

fn (mut self AcpThread) request_cancellation(permission_outcome RequestPermissionOutcome, mut cx App) !Task {
	if association := self.subagent_association {
		if !association.can_cancel {
			return error("This subagent's parent does not allow cancelling it")
		}
	}
	self.flush_streaming_text(mut cx)
	if self.uses_reported_activity() {
		self.activity.ensure_observable()!
		if self.foreground_activity() != .idle || self.has_unsettled_submissions() {
			self.connection.request('session/cancel:${self.session_info.session_id}', mut cx)!
			if self.activity.in_progress() && !self.connection.answers_permission_requests_on_cancel {
				self.mark_foreground_tool_calls_cancelled(mut cx)
			}
		}
		if self.connection.answers_permission_requests_on_cancel {
			if self.subagent_association != none {
				// The subagents RFD has a cancelled subagent answer all of its permission
				// requests, including the tool-call ones a v1 subagent makes.
				ids := self.permission_requests.keys()
				for id in ids { self.cancel_permission_request(PermissionRequestId(id), mut cx) }
			} else {
				self.cancel_generic_permission_requests(mut cx)
			}
		}
		self.activity.ensure_observable()!
		if self.foreground_activity() == .idle { return ready_task() }
		return cx.queue_task('cancellation.wait_idle:${self.session_info.session_id}')
	}
	// A v1 parent can act on a child's results after its own prompt response. An
	// explicit stop still names the parent; starting a new prompt is not such a stop.
	if self.running_turn != none || (permission_outcome.kind == .cancelled && self.connection.announces_subagents && self.subagents.len != 0) {
		self.connection.request('session/cancel:${self.session_info.session_id}', mut cx)!
	}
	self.cancel_outstanding_elicitations(mut cx)
	if turn := self.running_turn {
		owned_turn := turn.clone()
		self.running_turn = none
		self.shrink_message_source_capacity(owned_turn.first_entry_index)
		self.mark_pending_entries_as_canceled(permission_outcome, mut cx)
		self.set_foreground_state(AcpStateUpdate{ phase: .idle }, mut cx)
		cx.emit(AcpThreadEvent{ kind: .status_changed })
		// Wait for the send task to complete; its error does not replace cancellation.
		if owned_turn.send_task.state != .pending { return ready_task() }
		return cx.queue_task('cancellation.wait_send:${owned_turn.send_task.id}')
	}
	ids := self.permission_requests.keys()
	for id in ids {
		self.cancel_permission_request_with_outcome(PermissionRequestId(id), permission_outcome.clone(), mut cx)
	}
	return ready_task()
}

// Resume the awaited cancellation closure after a reported state update or a
// send-task completion. A still-running remote session stays pending.
pub fn (mut self AcpThread) complete_cancellation(task_id u64, send_finished bool, mut cx App) Task {
	for i, task in cx.tasks {
		if task.id != task_id { continue }
		if task.operation.starts_with('cancellation.wait_idle:') {
			if self.activity.closed {
				cx.tasks[i].state = .failed
				cx.tasks[i].error_message = 'Agent connection lost before cancellation was confirmed'
			} else if self.foreground_activity() == .idle {
				cx.tasks[i].state = .ready
			}
		} else if task.operation.starts_with('cancellation.wait_send:') {
			if send_finished { cx.tasks[i].state = .ready }
		} else {
			return failed_task('not a cancellation wait task')
		}
		return cx.tasks[i].clone()
	}
	return failed_task('unknown cancellation task')
}

fn (mut self AcpThread) update_idle_sleep_prevention(mut cx App) {
	if !cx.prevent_idle_sleep || self.foreground_activity() != .running {
		if self.idle_sleep_prevention.kind == .acquiring {
			cancel_owned_task(self.idle_sleep_prevention.task.id, mut cx)
		} else if self.idle_sleep_prevention.kind == .active {
			cx.queue_task('release_idle_sleep:${self.idle_sleep_prevention.guard_id}')
		}
		self.idle_sleep_prevention = IdleSleepPrevention{ kind: .inactive }
		return
	}
	if self.idle_sleep_prevention.kind != .inactive { return }
	acquisition := cx.queue_task('prevent_idle_sleep:Agent thread in progress')
	self.idle_sleep_prevention = IdleSleepPrevention{ kind: .acquiring, task: acquisition }
}

// Completion of the OS activity-guard acquisition. A dropped acquisition task
// cannot reactivate the guard after the thread has become inactive.
pub fn (mut self AcpThread) complete_idle_sleep_prevention(task_id u64, guard_id ?u64, error_message ?string, mut cx App) {
	if self.idle_sleep_prevention.kind != .acquiring || self.idle_sleep_prevention.task.id != task_id {
		if guard := guard_id { cx.queue_task('release_idle_sleep:${guard}') }
		return
	}
	if message := error_message {
		cx.log_error('Failed to prevent idle sleep: ${message}')
		self.idle_sleep_prevention = IdleSleepPrevention{ kind: .failed }
	} else if guard := guard_id {
		self.idle_sleep_prevention = IdleSleepPrevention{ kind: .active, guard_id: guard }
	}
}

fn (mut self AcpThread) cleanup_local_turn(reason AcpStopReason, is_same_turn bool, mut cx App) {
	if reason in [.cancelled, .max_tokens, .error] && is_same_turn {
		self.cancel_pending_turn_entries(mut cx)
	} else if reason == .refusal {
		self.had_error = true
		if is_same_turn { self.cancel_generic_permission_requests(mut cx) }
		if user_message_index, _ := self.last_user_message() {
			// Completed tool output makes this a tool-result refusal, not a
			// refusal of the user's prompt, so its history must be retained.
			mut has_completed_tool_output := false
			for index := user_message_index + 1; index < self.entries.len; index++ {
				if self.entries[index].kind == .tool_call && self.entries[index].tool_call.status() == .completed && self.entries[index].tool_call.raw_output != none {
					has_completed_tool_output = true
					break
				}
			}
			if !has_completed_tool_output {
				end_index := self.entries.len
				if user_message_index < end_index {
					self.truncate_entries(user_message_index, mut cx)
					cx.emit(AcpThreadEvent{ kind: .entries_removed, index: user_message_index, end_index: end_index })
				}
			}
		}
	}
}

fn (mut self AcpThread) cancel_pending_turn_entries(mut cx App) {
	self.mark_pending_entries_as_canceled(RequestPermissionOutcome{ kind: .cancelled }, mut cx)
	self.cancel_outstanding_elicitations(mut cx)
}

pub fn (mut self AcpThread) cancel_local_actions(outcome RequestPermissionOutcome, mut cx App) {
	self.mark_pending_entries_as_canceled(outcome.clone(), mut cx)
	ids := self.permission_requests.keys()
	for id in ids {
		self.cancel_permission_request_with_outcome(PermissionRequestId(id), outcome.clone(), mut cx)
	}
	self.cancel_outstanding_elicitations(mut cx)
}

fn (mut self AcpThread) mark_foreground_tool_calls_cancelled(mut cx App) {
	mut background := []AcpBackgroundWork{}
	if state := self.activity.state_value {
		if items := state.background { background = items.clone() }
	}
	for index := self.activity.first_entry_index(); index < self.entries.len; index++ {
		if index < 0 || self.entries[index].kind != .tool_call { continue }
		if self.entries[index].tool_call.underlying_status() !in [.pending, .in_progress, .paused] {
			continue
		}
		mut is_background := false
		for item in background {
			if item.kind == .tool_call && item.tool_call_id == self.entries[index].tool_call.id {
				is_background = true
				break
			}
			if item.kind == .terminal {
				for terminal in self.entries[index].tool_call.terminals() {
					if terminal.id == item.terminal_id {
						is_background = true
						break
					}
				}
			}
			if is_background { break }
		}
		if !is_background {
			// This is a display hint. The next reported status replaces it.
			self.entries[index].tool_call.set_local_status(.canceled)
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
			cx.notify()
		}
	}
}

fn (mut self AcpThread) mark_pending_entries_as_canceled(permission_outcome RequestPermissionOutcome, mut cx App) {
	mut canceled_requests := []PermissionRequestId{}
	for index in 0 .. self.entries.len {
		match self.entries[index].kind {
			.tool_call {
				if self.entries[index].tool_call.status() in [.pending, .waiting_for_confirmation,
					.in_progress] {
					self.entries[index].tool_call.set_local_status(.canceled)
					if id := self.entries[index].tool_call.authorization {
						canceled_requests << id.clone()
						self.entries[index].tool_call.authorization = none
					}
					cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
				}
			}
			.context_compaction {
				if self.entries[index].compaction.status.kind == .in_progress {
					self.entries[index].compaction.status = ContextCompactionStatus{ kind: .canceled }
					cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
				}
			}
			else {}
		}
	}
	for id in canceled_requests {
		self.resolve_permission_request(id, permission_outcome.clone(), mut cx)
	}
	self.cancel_generic_permission_requests(mut cx)
}

pub fn (mut self AcpThread) cancel_outstanding_elicitations(mut cx App) {
	for index in 0 .. self.entries.len {
		if self.entries[index].kind != .elicitation { continue }
		id := self.entries[index].elicitation_id.clone()
		if change := self.elicitations.cancel_elicitation_by_id(id.clone()) {
			emit_thread_elicitation_change(index, id, change, mut cx)
		}
	}
}

// Rewinds this thread to before the entry at index, removing it and all
// subsequent entries while rejecting any action_log changes made from that point.
pub fn (mut self AcpThread) rewind(client_id string, mut cx App) Task {
	if !self.connection.supports_truncate { return failed_task('not supported') }
	self.flush_streaming_text(mut cx)
	return self.connection.request('rewind:${client_id}', mut cx) or { failed_task(err.msg()) }
}

// Complete the asynchronous rewind closure only after the agent acknowledged
// truncation. An action-log adapter failure remains visible to the caller.
pub fn (mut self AcpThread) complete_rewind(task_id u64, client_id string, protocol_error ?string, mut cx App) Task {
	mut task_index := -1
	for index, task in cx.tasks {
		if task.id == task_id && task.operation == 'rewind:${client_id}' {
			task_index = index
			break
		}
	}
	if task_index < 0 { return failed_task('unknown rewind task') }
	if message := protocol_error {
		cx.tasks[task_index].state = .failed
		cx.tasks[task_index].error_message = message
		return cx.tasks[task_index].clone()
	}
	if cx.tasks[task_index].state != .pending { return cx.tasks[task_index].clone() }
	self.flush_streaming_text(mut cx)
	telemetry := action_log_telemetry_from_thread(&self)
	if index, _ := self.user_message_mut(client_id) {
		// Collect all terminals from entries that will be removed.
		mut terminals_to_remove := []string{}
		for i := index; i < self.entries.len; i++ {
			for terminal in self.entries[i].terminals() {
				terminals_to_remove << terminal.id.clone()
			}
		}
		end_index := self.entries.len
		self.truncate_entries(index, mut cx)
		cx.emit(AcpThreadEvent{ kind: .entries_removed, index: index, end_index: end_index })
		// Kill and remove the terminals.
		for terminal_id in terminals_to_remove {
			if mut terminal := self.terminals[terminal_id] {
				terminal.kill(mut cx)
				self.terminals.delete(terminal_id)
			}
		}
	}
	self.action_log.reject_all_edits(&telemetry) or {
		cx.tasks[task_index].state = .failed
		cx.tasks[task_index].error_message = err.msg()
		return cx.tasks[task_index].clone()
	}
	cx.tasks[task_index].state = .ready
	return cx.tasks[task_index].clone()
}

fn (mut self AcpThread) last_user_message() ?(int, &UserMessage) {
	for index := self.entries.len - 1; index >= 0; index-- {
		if self.entries[index].kind == .user_message { return index, &self.entries[index].user }
	}
	return none
}

fn (mut self AcpThread) user_message_mut(client_id string) ?(int, &UserMessage) {
	for index in 0 .. self.entries.len {
		if self.entries[index].kind == .user_message {
			if id := self.entries[index].user.client_id {
				if id == client_id { return index, &self.entries[index].user }
			}
		}
	}
	return none
}
