// SPDX-License-Identifier: GPL-3.0-or-later
// acp_thread.rs:4720-4848 and7549-7927. Async closures are translated into
// dispatch/completion pairs; the GPUI/task executor remains an external adapter.
module acpthread

import rand

pub enum TurnRequestKind {
	prompt
	retry
}

pub struct TurnRequest implements IClone {
pub mut:
	kind                 TurnRequestKind
	prompt               []AcpContentBlock
	display_user_message bool
	content              MessageContent
	client_id            ?string
}

pub struct SubmissionCompletion implements IClone {
pub mut:
	response         ?SubmissionResponse
	error_message    ?string
	cancelled        bool
	disconnected     bool
	observer_dropped bool
}

fn (mut t AcpThread) track_submission(id u64, task Task, applied ?u64, mut cx App) Submission {
	for mut record in t.submissions.records {
		if record.id == id {
			record.task = task.clone()
			break
		}
	}
	if applied != none { cx.queue_task('submission.${id}.ack_after_application') }
	return Submission{ id: id, task: task }
}

// Complete the asynchronous closure inside track_submission. Settlement belongs
// to the thread even after its response observer has gone away.
// Source rationale (acp_thread.rs:4919-4919):
// The thread owns settlement even when the response observer has gone away.
pub fn (mut t AcpThread) complete_submission(id u64, completion &SubmissionCompletion, mut cx App) {
	if t.submissions.transport == .receipt && completion.disconnected {
		t.handle_connection_lost(mut cx)
	}
	mut new_state := SubmissionState.cancelled
	mut receipt := ?AcpPromptResponse(none)
	mut echoed := false
	mut message := ''
	if !completion.cancelled {
		if e := completion.error_message {
			new_state = .failed
			message = e.clone()
		} else if response := completion.response {
			if response.kind == .accepted {
				new_state = .accepted
				receipt = response.response.clone()
				for entry in t.entries {
					if entry.kind == .user_message && entry.user.identity.kind == .keyed && entry.user.identity.id == ?string(response.response.message_id) {
						echoed = true
						break
					}
				}
			} else {
				new_state = .completed
			}
		}
	}
	mut changed := false
	for mut record in t.submissions.records {
		if record.id != id { continue }
		// Losing observation does not change whether the server accepted a prompt.
		if record.state == .disconnected && new_state == .failed { break }
		changed = record.state != new_state || record.echoed != echoed || record.error_message != message
		record.state = new_state
		record.receipt = receipt
		record.echoed = echoed
		record.error_message = message
		break
	}
	if completion.observer_dropped && completion.error_message != none {
		cx.log_error('Submission observer was dropped')
	}
	if changed {
		cx.emit(AcpThreadEvent{ kind: .submission_updated, submission_id: id })
		cx.notify()
	}
	t.settle_close_retention()
}

fn (mut t AcpThread) failed_submission(id u64, message string, mut cx App) Submission {
	t.complete_submission(id, &SubmissionCompletion{ error_message: message.clone() }, mut cx)
	return t.track_submission(id, failed_task(message), none, mut cx)
}

pub fn (mut t AcpThread) send(message []AcpContentBlock, mut cx App) Submission {
	return t.submit(message, true, mut cx)
}

// Sends a prompt without a user bubble. Native slash commands such as /compact
// produce their own entry; the typed command is not an ordinary user turn.
// Source rationale (acp_thread.rs:7548-7551):
// Sends a prompt without displaying a user-message bubble for it.
// This is used for native slash commands (e.g. `/compact`) that run a turn
// which produces its own thread entry (like the compaction summary). The
// typed command isn't sent to the model as an ordinary user turn.
pub fn (mut t AcpThread) send_command(message []AcpContentBlock, mut cx App) Submission {
	return t.submit(message, false, mut cx)
}

fn (mut t AcpThread) submit(message []AcpContentBlock, display bool, mut cx App) Submission {
	id := t.register_submission(message.clone(), mut cx)
	match t.submissions.transport {
		.receipt {
			task := t.connection.request('receipt.submit:${id}', mut cx) or { return t.failed_submission(id, err.msg(), mut cx) }
			return t.track_receipt_submission(id, ReceiptSubmission{ task: task }, mut cx)
		}
		.completion { return t.send_inner(id, message, display, mut cx) }
		.agent_owned { return t.reject_agent_owned_submission(id, mut cx) }
	}
}

fn (mut t AcpThread) reject_agent_owned_submission(id u64, mut cx App) Submission {
	return t.failed_submission(id, 'The agent owns this session, so it does not accept prompts', mut cx)
}

pub fn (mut t AcpThread) submit_receipt(content []AcpContentBlock, request ReceiptSubmission, mut cx App) Submission {
	id := t.register_submission(content, mut cx)
	return t.track_receipt_submission(id, request, mut cx)
}

fn (mut t AcpThread) track_receipt_submission(id u64, request ReceiptSubmission, mut cx App) Submission {
	return t.track_submission(id, request.task, request.applied, mut cx)
}

pub fn (mut t AcpThread) upsert_local_user_message(id string, content []AcpContentBlock, mut cx App) ! {
	previous_count := t.entries.len
	location := t.keyed_message_location(.user, id.clone(), mut cx)!
	i := location.entry_index
	if i >= t.entries.len || t.entries[i].kind != .user_message {
		return error('user message disappeared during preparation')
	}
	t.entries[i].user.client_id = id
	t.entries[i].user.is_optimistic = false
	t.entries[i].user.content.replace_prompt(content, &t.project.languages, t.project.path_style, mut cx)
	t.emit_message_update(location, previous_count, mut cx)
	cx.notify()
}

pub fn (mut t AcpThread) finish_local_turn(reason AcpStopReason, mut cx App) {
	t.flush_streaming_text(mut cx)
	t.cleanup_local_turn(reason, true, mut cx)
}

pub fn (t &AcpThread) validate_prompt_content(content &[]AcpContentBlock) ! {
	t.connection.validate_prompt_content(content)!
}

fn (mut t AcpThread) send_inner(id u64, message []AcpContentBlock, display bool, mut cx App) Submission {
	t.validate_prompt_content(&message) or { return t.failed_submission(id, err.msg(), mut cx) }
	mut block := MessageContent{}
	for chunk in message {
		block.append_prompt(chunk.clone(), &t.project.languages, t.project.path_style, mut cx)
	}
	client_id := if t.connection.client_user_message_ids {
		?string(rand.uuid_v4())
	} else {
		?string(none)
	}
	return t.run_turn(id, TurnRequest{ prompt: message, display_user_message: display, content: block, client_id: client_id }, mut cx)
}

pub fn (t &AcpThread) can_retry(_cx &App) bool {
	if t.submissions.transport == .agent_owned || !t.connection.supports_retry { return false }
	if id := t.submissions.latest_id {
		if record := t.submissions.get(id) {
			t.validate_prompt_content(&record.content) or { return false }
		}
	}
	return true
}

pub fn (mut t AcpThread) retry(mut cx App) Submission {
	mut content := []AcpContentBlock{}
	if latest := t.submissions.latest_id {
		if record := t.submissions.get(latest) { content = record.content.clone() }
	}
	id := t.register_submission(content.clone(), mut cx)
	t.validate_prompt_content(&content) or { return t.failed_submission(id, err.msg(), mut cx) }
	match t.submissions.transport {
		.receipt {
			task := t.connection.request('receipt.retry:${id}', mut cx) or { return t.failed_submission(id, err.msg(), mut cx) }
			return t.track_receipt_submission(id, ReceiptSubmission{ task: task }, mut cx)
		}
		.agent_owned { return t.reject_agent_owned_submission(id, mut cx) }
		.completion { return t.run_turn(id, TurnRequest{ kind: .retry, prompt: content }, mut cx) }
	}
}

// Source rationale (acp_thread.rs:7764-7764):
// A continuation can extend the trailing entry rather than create a new one.
fn (mut t AcpThread) run_turn(id u64, request TurnRequest, mut cx App) Submission {
	cancellation := t.request_cancellation(RequestPermissionOutcome{ kind: .interrupted_by_follow_up }, mut cx) or { return t.failed_submission(id, err.msg(), mut cx) }
	t.clear_completed_plan_entries(mut cx)
	t.had_error = false
	t.local_execution_error = none
	t.turn_id++
	// A continuation can extend the trailing entry instead of creating another.
	turn := RunningTurn{
		id:                t.turn_id
		submission_id:     id
		first_entry_index: if t.entries.len > 0 { t.entries.len - 1 } else { 0 }
		cancellation:      cancellation.clone()
		request:           request
		send_task:         cx.queue_task('turn.${t.turn_id}.await_cancellation')
	}
	t.running_turn = turn.clone()
	t.pending_turns[t.turn_id] = turn.clone()
	t.set_foreground_state(AcpStateUpdate{ phase: .running }, mut cx)
	cx.emit(AcpThreadEvent{ kind: .status_changed })
	if cancellation.state == .ready {
		t.begin_turn(turn.id, mut cx)
	} else if cancellation.state == .failed {
		t.complete_turn(turn.id, &SubmissionCompletion{ error_message: cancellation.error_message.clone() }, false, mut cx)
	}
	return t.track_submission(id, turn.send_task, none, mut cx)
}

// Continuation after run_turn's cancellation future resolves. The host must
// call this only after cancellation completes, never while it remains pending.
pub fn (mut t AcpThread) begin_turn(turn_id u32, mut cx App) {
	mut turn := t.pending_turns[turn_id] or { return }
	if turn.request.display_user_message {
		t.push_entry(AgentThreadEntry{ kind: .user_message, user: UserMessage{ identity: MessageIdentity{ kind: .legacy }, client_id: turn.request.client_id, is_optimistic: true, content: turn.request.content.clone() } }, mut cx)
	}
	if turn.request.kind == .retry && !t.connection.supports_retry {
		t.complete_turn(turn_id, &SubmissionCompletion{ error_message: 'retrying a session is not supported' }, false, mut cx)
		return
	}
	operation := if turn.request.kind == .retry {
		'session.retry:${t.session_info.session_id}'
	} else if client := turn.request.client_id {
		'session.prompt_with_client_id:${client}'
	} else {
		'session.prompt:${t.session_info.session_id}'
	}
	turn.send_task = t.connection.request(operation, mut cx) or {
		t.complete_turn(turn_id, &SubmissionCompletion{ error_message: err.msg() }, false, mut cx)
		return
	}
	t.pending_turns[turn_id] = turn.clone()
	if t.turn_id == turn_id { t.running_turn = turn }
}

// run_turn's completion closure. Generation checks preserve a newer follow-up
// turn while a previous prompt's response is still arriving.
// Source rationale (acp_thread.rs:7799-7803):
// If the user submitted a follow up message, running_turn might
// already point to a different turn. Therefore we only want to
// take the task if it's the same turn. We do this before the
// dropped-tx guard below so the panel exits its generating
// state even when the send_task is cancelled before sender delivery.
// Source rationale (acp_thread.rs:7820-7820):
// sender dropped, just return
pub fn (mut t AcpThread) complete_turn(turn_id u32, completion &SubmissionCompletion, sender_dropped bool, mut cx App) {
	turn := t.pending_turns[turn_id] or { return }
	t.pending_turns.delete(turn_id)
	if t.turn_id == turn_id && t.parent_session_id == none {
		t.project.set_agent_location(none, mut cx)
	}
	same_turn := if active := t.running_turn { active.id == turn_id } else { false }
	// Take the task before the dropped-sender guard so canceled sends leave the
	// generating state, but never take a newer follow-up's task.
	if same_turn {
		t.running_turn = none
		t.set_foreground_state(AcpStateUpdate{ phase: .idle }, mut cx)
	}
	if t.turn_id == turn_id { t.shrink_message_source_capacity(turn.first_entry_index) }
	if sender_dropped {
		if same_turn { cx.emit(AcpThreadEvent{ kind: .status_changed }) }
		t.complete_submission(turn.submission_id, &SubmissionCompletion{}, mut cx)
		return // Sender dropped.
	}
	if t.turn_id != turn_id {
		t.complete_submission(turn.submission_id, completion, mut cx)
		return
	}
	if message := completion.error_message {
		if same_turn { cx.emit(AcpThreadEvent{ kind: .status_changed }) }
		t.flush_streaming_text(mut cx)
		if same_turn { t.cancel_pending_turn_entries(mut cx) }
		t.had_error = true
		cx.emit(AcpThreadEvent{ kind: .error })
		cx.log_error('Error in run turn: ${message}')
		t.complete_submission(turn.submission_id, completion, mut cx)
		return
	}
	if response := completion.response {
		r := &response.response
		t.flush_streaming_text(mut cx)
		if r.stop_reason == .max_tokens {
			if same_turn { cx.emit(AcpThreadEvent{ kind: .status_changed }) }
			t.had_error = true
			cx.emit(AcpThreadEvent{ kind: .error })
			cx.log_error('Max tokens reached')
			if usage := t.token_usage {
				if max_output := usage.max_output_tokens {
					if usage.output_tokens >= max_output {
						cx.log_error('Max output tokens reached')
					}
				}
			}
			t.cleanup_local_turn(.max_tokens, same_turn, mut cx)
			t.complete_submission(turn.submission_id, &SubmissionCompletion{ error_message: 'output token limit reached' }, mut cx)
			return
		}
		if reason := stop_reason_from_v1(&r.stop_reason) {
			t.cleanup_local_turn(reason, same_turn, mut cx)
		}
		if r.stop_reason == .refusal { cx.emit(AcpThreadEvent{ kind: .refusal }) }
		if cx.acp_beta_enabled {
			if usage := r.usage {
				mut stored := t.token_usage or { TokenUsage{} }
				stored.input_tokens = usage.input_tokens
				stored.output_tokens = usage.output_tokens
				t.token_usage = stored
				cx.emit(AcpThreadEvent{ kind: .token_usage_updated, output_tokens: OutputTokensUpdate{ kind: .legacy_add, activity_generation: t.activity.generation(), output_tokens: usage.output_tokens } })
			}
		}
		if same_turn { cx.emit(AcpThreadEvent{ kind: .status_changed }) }
		reason := stop_reason_from_v1(&r.stop_reason)
		t.set_foreground_state(AcpStateUpdate{ phase: .idle, stop_reason: reason }, mut cx)
		cx.emit(AcpThreadEvent{ kind: .stopped, activity_generation: t.activity.generation(), activity_duration: t.activity.duration(), stop_reason: reason })
	}
	t.complete_submission(turn.submission_id, completion, mut cx)
}
