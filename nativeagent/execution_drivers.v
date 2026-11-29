// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn (connection &NativeAgentConnection) send_and_wait_for_completion(session_id string,
	content []ContentBlock, mut cx NativeContext) TaskHandle {
	submission := connection.submit_native(session_id, content.clone(), mut cx)
	mut agent := connection.agent(cx) or { return cx.failed_task(err.msg()) }
	session := agent.sessions[session_id] or { return cx.failed_task('Session was released') }
	if !session.acp_thread.live { return cx.failed_task('Session was released') }
	task := cx.pending_task()
	delivery_request := cx.execution_request(ExecutionRequest{
		operation:  .submit_receipt
		agent_id:   agent.id
		session_id: session_id.clone()
		content:    content.clone()
		payload:    {
			'receipt_task_id':    submission.receipt.id.str()
			'completion_task_id': submission.completion.id.str()
		}
	})
	agent.execution.completion_waits[task.id] = CompletionWait{
		task:             task.clone()
		receipt:          submission.receipt.clone()
		completion:       submission.completion.clone()
		session_id:       session_id.clone()
		content:          content.clone()
		delivery_request: delivery_request
	}
	agent.poll_execution(mut cx)
	return cx.task(task.id) or { task.clone() }
}

pub fn (connection &NativeAgentConnection) submit_native(session_id string, content ?[]ContentBlock,
	mut cx NativeContext) Submission {
	completion := cx.pending_task()
	if prompt := content {
		connection.validate_prompt_content(prompt) or {
			receipt := cx.failed_task(err.msg())
			mut closed := completion.clone()
			closed.state = .failed
			closed.error = 'Native completion channel closed before acceptance'
			cx.complete_task(closed)
			return Submission{ receipt: receipt.clone(), completion: closed.clone() }
		}
	}
	mut agent := connection.agent(cx) or {
		return failed_native_submission(completion, err.msg(), mut cx)
	}
	session := agent.sessions[session_id] or {
		return failed_native_submission(completion, 'Session not found', mut cx)
	}
	// Subscribe before scheduling acceptance. Cancellation therefore fences
	// receipts that have not been polled; a later submission starts fresh.
	mut receipt := cx.pending_task()
	receipt.session_id = session_id.clone()
	cx.complete_task(receipt)
	agent.execution.submissions[receipt.id] = PendingSubmission{
		id:                      receipt.id
		session_id:              session_id.clone()
		content:                 execution_optional_content(content)
		cancellation_generation: session.pending_cancellation
		receipt:                 receipt.clone()
		completion:              completion.clone()
	}
	agent.execution.submission_order << receipt.id
	cx.request(HostRequest{ agent_id: agent.id, session_id: session_id.clone(), kind: 'schedule_native_receipt' })
	return Submission{ receipt: receipt.clone(), completion: completion.clone() }
}

fn failed_native_submission(completion TaskHandle, message string, mut cx NativeContext) Submission {
	receipt := cx.failed_task(message)
	mut closed := completion.clone()
	closed.state = .failed
	closed.error = 'Native completion channel closed before acceptance'
	cx.complete_task(closed)
	return Submission{ receipt: receipt.clone(), completion: closed.clone() }
}

fn (mut agent NativeAgent) fail_submission(submission &PendingSubmission, message string, cancelled bool, mut cx NativeContext) {
	mut receipt := submission.receipt.clone()
	receipt.state = if cancelled { TaskState.cancelled } else { TaskState.failed }
	receipt.error = message.clone()
	cx.complete_task(receipt)
	mut driver_retains_completion := false
	if session := agent.sessions[submission.session_id] {
		if execution := session.execution {
			driver_retains_completion = execution.completion.id == submission.completion.id
		}
	}
	if !driver_retains_completion {
		mut completion := submission.completion.clone()
		completion.state = .failed
		completion.error = 'Native completion channel closed before acceptance'
		cx.complete_task(completion)
	}
	agent.execution.submissions.delete(submission.id)
}

fn (mut agent NativeAgent) poll_native_submissions(mut cx NativeContext) {
	for submission_id in agent.execution.submission_order.clone() {
		pending := agent.execution.submissions[submission_id] or { continue }
		mut submission := pending.clone()
		saved := agent.sessions[submission.session_id] or {
			agent.fail_submission(submission, 'Session was released', false, mut cx)
			continue
		}
		// This is the biased cancellation branch and must precede acceptance.
		if saved.pending_cancellation != submission.cancellation_generation {
			agent.fail_submission(submission, 'Native submission was cancelled', true, mut cx)
			continue
		}
		if previous_id := submission.waiting_on {
			previous := cx.task(previous_id) or {
				agent.fail_submission(submission, 'Previous native execution was released', false, mut cx)
				continue
			}
			if previous.state == .pending { continue }
			if failure := previous.error {
				cx.logs << 'Previous native execution failed: ${failure}'
			}
			submission.waiting_on = none
		}
		// Recheck the live session after each completed wait: another queued
		// submission may already have accepted its successor in the meantime.
		if current := saved.execution {
			status := cx.task(current.completion.id) or {
				agent.fail_submission(submission, 'Previous native execution was released', false, mut cx)
				continue
			}
			if status.state == .pending {
				mut execution := current.clone()
				if execution.cancellation_sender {
					execution.cancellation_sender = false
					execution.cancellation = NativeCancellation.interrupted_by_follow_up
					mut session := saved.clone()
					session.execution = execution.clone()
					agent.sessions[submission.session_id] = session.clone()
				}
				submission.waiting_on = current.completion.id
				agent.execution.submissions[submission.id] = submission.clone()
				continue
			}
		}
		agent.accept_native_submission(submission, mut cx) or {
			agent.fail_submission(submission, err.msg(), false, mut cx)
			continue
		}
		agent.execution.submissions.delete(submission.id)
	}
	mut pending_order := []u64{}
	for id in agent.execution.submission_order {
		if id in agent.execution.submissions { pending_order << id }
	}
	agent.execution.submission_order = pending_order.clone()
}

fn (mut agent NativeAgent) accept_native_submission(submission &PendingSubmission, mut cx NativeContext) ! {
	saved := agent.sessions[submission.session_id] or { return error('Session not found') }
	if !saved.acp_thread.live { return error('Session was released') }
	mut message_id := ''
	mut retry_action := ?NativeRetryAction(none)
	if content := submission.content {
		message_id = 'message-${cx.allocate_id()}'
		state := agent.session_project_state(submission.session_id) or { return error('Project state not found for session') }
		action := NativeRetryAction.for_prompt(content.clone(), &state, cx)
		retry_action = action.clone()
		mut source := content.clone()
		if action.kind == .compact { source.clear() }
		agent.prepare_local_turn(submission.session_id, mut cx)!
		// The receipt retains a rewind target. A command enters provider history
		// only after its preparation has succeeded, so commands start empty.
		mut history_content := []ContentBlock{}
		if action.kind == .prompt { history_content = action.content.clone() }
		agent.push_thread_user(submission.session_id, message_id, history_content, mut cx)!
		agent.upsert_acp_user(submission.session_id, message_id, source, mut cx)!
	} else {
		if previous := saved.execution {
			if saved.thread.messages.any(it.role == .user && it.id == previous.message_id) {
				message_id = previous.message_id.clone()
				if action := previous.retry_action { retry_action = action.clone() }
			}
		}
		if message_id.len == 0 {
			for message in saved.thread.messages {
				if message.role == .user { message_id = message.id.clone() }
			}
		}
		if message_id.len == 0 { return error('No user message to retry') }
		agent.prepare_local_turn(submission.session_id, mut cx)!
	}
	current := agent.sessions[submission.session_id] or { return error('Session not found') }
	mut session := current.clone()
	session.execution = NativeExecution{
		driver_id:    cx.allocate_id()
		message_id:   message_id.clone()
		retry_action: retry_action
		completion:   submission.completion.clone()
	}
	agent.sessions[submission.session_id] = session.clone()
	if failure := cx.execution_host.acp_errors['set_session_state'] { return error(failure) }
	session.acp_thread.state = 'running'
	session.acp_thread.stop_reason = ''
	agent.sessions[submission.session_id] = session.clone()
	cx.execution_request(ExecutionRequest{
		operation:  .set_session_state
		agent_id:   agent.id
		session_id: submission.session_id.clone()
		text:       'running'
	})
	mut receipt := submission.receipt.clone()
	receipt.state = .succeeded
	receipt.text = message_id.clone()
	receipt.thread_id = submission.session_id.clone()
	cx.complete_task(receipt)
}

fn (mut agent NativeAgent) prepare_local_turn(session_id string, mut cx NativeContext) ! {
	saved := agent.sessions[session_id] or { return error('Session not found') }
	mut session := saved.clone()
	session.thread.preparation_generation++
	session.thread.cancellation_requested = false
	agent.sessions[session_id] = session.clone()
	cx.execution_request(ExecutionRequest{
		operation:  .prepare_local_turn
		agent_id:   agent.id
		session_id: session_id.clone()
	})
}

// The retained driver owns execution independently of receipt/completion
// observers. Cancellation wins ties with model completion, just as select_biased.
pub fn (mut agent NativeAgent) drive_execution(session_id string, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	current := saved.execution or { return }
	if current.phase == .completed { return }
	mut execution := current.clone()
	if cancellation := current.cancellation {
		if execution.phase != .draining {
			// Tools may ignore cancellation. Their native cleanup runs detached
			// so it cannot delay the bridge's Stop or the next accepted prompt.
			cx.execution_request(ExecutionRequest{
				operation:  .cancel_thread
				agent_id:   agent.id
				session_id: session_id.clone()
			})
			if !saved.thread.turn_complete {
				// Drain cancellation and compaction terminalization before Idle.
				execution.phase = .draining
				mut session := saved.clone()
				session.thread.cancellation_requested = true
				session.execution = execution.clone()
				agent.sessions[session_id] = session.clone()
			} else {
				agent.cancel_native_preparation(session_id.clone(), &execution, mut cx)
				agent.cancel_local_actions(session_id.clone(), cancellation, mut cx)
				agent.finish_native_execution(session_id, 'cancelled', none, mut cx)
				return
			}
		}
		if operation := execution.operation_task {
			result := cx.task(operation.id) or { return }
			if result.state == .pending { return }
			if failure := result.error { cx.logs << 'Native cancellation drain: ${failure}' }
		}
		agent.cancel_local_actions(session_id.clone(), cancellation, mut cx)
		agent.finish_native_execution(session_id, 'cancelled', none, mut cx)
		return
	}
	if execution.phase == .preparing {
		connection := NativeAgentConnection{ agent_id: agent.id }
		mut action := ?NativeRetryAction(none)
		if retry := current.retry_action { action = retry.clone() }
		operation := connection.execute_retry_action(session_id.clone(), current.message_id, action, mut cx)
		latest := agent.sessions[session_id] or { return }
		live_execution := latest.execution or { return }
		execution = live_execution.clone()
		execution.operation_task = operation.clone()
		execution.phase = .running
		mut session := latest.clone()
		session.execution = execution.clone()
		agent.sessions[session_id] = session.clone()
	}
	if operation := execution.operation_task {
		result := cx.task(operation.id) or { return }
		if result.state == .pending { return }
		agent.finish_native_execution(session_id, result.stop_reason, execution_optional_string(result.error), mut cx)
	}
}

fn (mut agent NativeAgent) cancel_native_preparation(session_id string, execution &NativeExecution, mut cx NativeContext) {
	if operation := execution.operation_task {
		cx.cancel_task(operation.id)
		if continuation := agent.execution.continuations[operation.id] {
			if continuation.request_id != 0 { cx.cancel_task(continuation.request_id) }
			agent.execution.continuations.delete(operation.id)
		}
	}
	for id in agent.execution.streams.keys() {
		if stream := agent.execution.streams[id] {
			if stream.session_id == session_id && !stream.finished {
				cx.cancel_task(id)
				agent.complete_execution_task(stream.task, 'cancelled', none, mut cx)
				mut finished := stream.clone()
				finished.finished = true
				agent.execution.streams[id] = finished.clone()
			}
		}
	}
}

fn (mut agent NativeAgent) finish_native_execution(session_id string, reason string, failure ?string, mut cx NativeContext) {
	saved := agent.sessions[session_id] or { return }
	current := saved.execution or { return }
	mut result_error := execution_optional_string(failure)
	if result_error != none {
		agent.cancel_local_actions(session_id.clone(), .cancelled, mut cx)
		cx.execution_request(ExecutionRequest{ operation: .cancel_thread, agent_id: agent.id, session_id: session_id.clone() })
	}
	latest := agent.sessions[session_id] or { return }
	mut session := latest.clone()
	if result_error == none {
		if !session.acp_thread.live { result_error = 'Session was released' }
		if finish_error := cx.execution_host.acp_errors['finish_local_turn'] {
			result_error = finish_error.clone()
		}
		if result_error == none {
			cx.execution_request(ExecutionRequest{
				operation:  .finish_local_turn
				agent_id:   agent.id
				session_id: session_id.clone()
				text:       reason.clone()
			})
			if state_error := cx.execution_host.acp_errors['set_session_state'] {
				result_error = state_error.clone()
			} else {
				session.acp_thread.state = 'idle'
				session.acp_thread.stop_reason = reason.clone()
				cx.execution_request(ExecutionRequest{
					operation:  .set_session_state
					agent_id:   agent.id
					session_id: session_id.clone()
					text:       'idle'
					payload:    {
						'stop_reason': reason.clone()
					}
				})
			}
		}
	} else {
		cx.execution_request(ExecutionRequest{
			operation:  .finish_local_turn
			agent_id:   agent.id
			session_id: session_id.clone()
			text:       'error'
		})
		if finish_error := cx.execution_host.acp_errors['finish_local_turn'] {
			cx.errors << 'Native error cleanup: ${finish_error}'
		}
	}
	if final_error := result_error {
		session.acp_thread.errors << final_error.clone()
		cx.execution_request(ExecutionRequest{
			operation:  .report_execution_error
			agent_id:   agent.id
			session_id: session_id.clone()
			text:       final_error.clone()
		})
		if report_error := cx.execution_host.acp_errors['report_execution_error'] {
			cx.errors << report_error.clone()
		}
		result_error = final_error.clone()
	}
	// Persist a subagent's own retry outcome. A parent-driven send subsequently
	// replaces this with the verdict from NativeSubagentHandle.send.
	if session.thread.is_subagent && session.acp_thread.state == 'idle' && session.acp_thread.stop_reason.len > 0 {
		outcome := SubagentOutcome{
			entry_count: session.acp_thread.entries.len
			stop_reason: session.acp_thread.stop_reason.clone()
		}
		last_index := session.thread.subagent_outcomes.len - 1
		if last_index >= 0 && session.thread.subagent_outcomes[last_index].entry_count == outcome.entry_count {
			session.thread.subagent_outcomes[last_index] = outcome.clone()
		} else {
			session.thread.subagent_outcomes << outcome.clone()
		}
	}
	mut execution := current.clone()
	execution.phase = .completed
	execution.cancellation_sender = false
	session.execution = execution.clone()
	session.thread.turn_complete = true
	agent.sessions[session_id] = session.clone()
	agent.complete_execution_task(current.completion, reason, result_error, mut cx)
	cx.notify(agent.id)
}

// ACP registers and settles the receipt independently of the raw native
// acceptance task. A successful native receipt can still fail ACP delivery or
// be settled as None; only a delivered Some receipt waits for model completion.
fn (mut agent NativeAgent) poll_completion_waits(mut cx NativeContext) {
	for id in agent.execution.completion_waits.keys() {
		saved := agent.execution.completion_waits[id] or { continue }
		mut waiting := saved.clone()
		if !waiting.receipt_observed {
			mut accepted := false
			mut cancelled := false
			mut delivery_error := ?string(none)
			mut delivered_message_id := ''
			if response := cx.execution_host.responses[waiting.delivery_request] {
				delivery_error = execution_optional_string(response.error)
				if outcome := response.receipt_outcome {
					accepted = outcome == .accepted
					cancelled = outcome == .cancelled
				}
				delivered_message_id = response.text.clone()
				if accepted || cancelled || delivery_error != none {
					cx.execution_host.responses.delete(waiting.delivery_request)
				}
			} else if cx.execution_host.auto_submit_receipts {
				// The opt-in adapter executes the absent ACP receipt gate using
				// the native task, with independent ACP delivery failure support.
				if failure := cx.execution_host.acp_errors['submit_receipt'] {
					delivery_error = failure.clone()
				} else {
					receipt := cx.task(waiting.receipt.id) or { continue }
					if receipt.state == .pending { continue }
					cancelled = receipt.state == .cancelled
					if !cancelled {
						delivery_error = execution_optional_string(receipt.error)
						accepted = receipt.state == .succeeded
					}
					delivered_message_id = receipt.text.clone()
				}
			}
			if failure := delivery_error {
				agent.complete_execution_task(waiting.task, '', failure.clone(), mut cx)
				agent.execution.completion_waits.delete(id)
				continue
			}
			if cancelled {
				agent.complete_execution_task(waiting.task, 'cancelled', none, mut cx)
				agent.execution.completion_waits.delete(id)
				continue
			}
			if !accepted { continue }
			waiting.receipt_observed = true
			cx.emit(NativeEvent{
				kind:       'native_submission_receipt'
				agent_id:   agent.id
				session_id: waiting.session_id.clone()
				text:       delivered_message_id.clone()
				content:    waiting.content.clone()
			})
			agent.execution.completion_waits[id] = waiting.clone()
		}
		completion := cx.task(waiting.completion.id) or {
			agent.complete_execution_task(waiting.task, '', 'Native completion channel closed', mut cx)
			agent.execution.completion_waits.delete(id)
			continue
		}
		if completion.state == .pending { continue }
		agent.complete_execution_task(waiting.task, completion.stop_reason, execution_optional_string(completion.error), mut cx)
		agent.execution.completion_waits.delete(id)
	}
}
