// SPDX-License-Identifier: GPL-3.0-or-later
// acp_thread.rs:4535-5125. Foreground state and retention decisions.
module acpthread

pub fn (mut t AcpThread) mark_activity_unconfirmed(mut cx App) {
	if t.uses_reported_activity() && !t.received_session_state && t.activity.generation() == 0 {
		t.activity.mark_unconfirmed()
		cx.emit(AcpThreadEvent{ kind: .status_changed })
		cx.notify()
	}
}

// Distinguishes a received snapshot from a new session's default Idle.
// Source rationale (acp_thread.rs:4553-4553):
// Distinguishes a received snapshot from the default Idle used by new sessions.
pub fn (t &AcpThread) has_received_session_state() bool { return t.received_session_state }

// Restore saved outcomes after replaying entries; the last is current only if
// no entries followed it (Zed may have quit while work was running).
// Source rationale (acp_thread.rs:4558-4560):
// Restores the outcomes a subagent reported before it was saved, each with the entry
// count when it was reported, after its entries have been replayed. The last one is
// also its current state, unless entries followed it, as when Zed quit mid-run.
pub fn (mut t AcpThread) restore_subagent_outcomes(outcomes []SubagentOutcome, mut cx App) ! {
	if t.subagent_association == none { return error('Session is not a subagent') }
	mut current := ?AcpStateUpdate(none)
	if outcomes.len > 0 && outcomes.last().entry_count == t.entries.len {
		current = outcomes.last().state.clone()
	}
	t.subagent_outcomes = outcomes
	if state := current { t.update_session_state(state, mut cx)! } else { cx.notify() }
}

// First idle state reported after the entry arrived.
// Source rationale (acp_thread.rs:4584-4584):
// The first idle state this subagent reported after the entry at `entry_ix` arrived.
pub fn (t &AcpThread) subagent_outcome_after(index int) ?AcpStateUpdate {
	for outcome in t.subagent_outcomes {
		if outcome.entry_count > index { return outcome.state.clone() }
	}
	return none
}

// Last idle state covering start..=end. A retry within that run replaces the
// outcome it retried.
// Source rationale (acp_thread.rs:4592-4594):
// The last idle state this subagent reported for the run covering entries `start..=end`:
// after the entry at `start` arrived and before any entry after `end`. A retry reports
// again within the same run, so its outcome replaces the one it retried.
pub fn (t &AcpThread) subagent_outcome_between(start int, end int) ?AcpStateUpdate {
	for i := t.subagent_outcomes.len - 1; i >= 0; i-- {
		outcome := &t.subagent_outcomes[i]
		if outcome.entry_count > start && outcome.entry_count <= end + 1 {
			return outcome.state.clone()
		}
	}
	return none
}

pub fn (t &AcpThread) foreground_activity() ForegroundActivity { return t.activity.phase() }

pub fn (t &AcpThread) activity_generation() u64 { return t.activity.generation() }

pub fn (t &AcpThread) reported_activity_output_tokens() ?u64 {
	if usage := t.reported_usage {
		if usage.activity_generation == t.activity.generation() { return usage.output_tokens }
	}
	return none
}

pub fn (t &AcpThread) activity_started_at() ?i64 { return t.activity.started_at() }

pub fn (t &AcpThread) activity_duration() ?i64 { return t.activity.duration() }

pub fn (t &AcpThread) had_error() bool { return t.had_error }

pub fn (t &AcpThread) local_execution_error() ?string {
	if e := t.local_execution_error { return e.clone() }
	return none
}

pub fn (mut t AcpThread) report_local_execution_error(message string, mut cx App) ! {
	if !t.uses_reported_activity() { return error('Session does not report foreground state') }
	t.local_execution_error = message.clone()
	t.update_session_state(AcpStateUpdate{ phase: .idle, stop_reason: .error, error_message: message }, mut cx)!
}

pub fn (t &AcpThread) is_waiting_for_confirmation() bool {
	if t.uses_reported_activity() { return t.foreground_activity() == .requires_action }
	return t.has_pending_turn_action()
}

fn (t &AcpThread) has_pending_turn_action() bool {
	for _, request in t.permission_requests { if request.generic_request() != none { return true } }
	for i := t.entries.len - 1; i >= 0; i-- {
		entry := &t.entries[i]
		if entry.kind == .user_message { return false }
		if entry.kind == .tool_call {
			if id := entry.tool_call.authorization_id() {
				if string(id) in t.permission_requests { return true }
			}
		}
		if entry.kind == .elicitation {
			if _, e := t.elicitations.elicitation(entry.elicitation_id) {
				if e.status == .pending { return true }
			}
		}
	}
	return false
}

pub fn (t &AcpThread) token_usage() ?TokenUsage { return t.token_usage }

pub fn (t &AcpThread) submission(id u64) ?SubmissionRecord { return t.submissions.get(id) }

pub fn (t &AcpThread) latest_submission_id() ?u64 { return t.submissions.latest_id }

pub fn (t &AcpThread) has_unsettled_submissions() bool { return t.submissions.has_unsettled() }

pub fn (t &AcpThread) recoverable_submissions() []SubmissionRecord {
	return t.submissions.recoverable()
}

pub fn (t &AcpThread) is_observation_closed() bool { return t.activity.closed }

pub fn (t &AcpThread) is_idle_for_retention() bool {
	if t.status() != .idle || t.has_unsettled_submissions() || t.recoverable_submissions().len > 0 || t.permission_requests.len > 0 {
		return false
	}
	for entry in t.entries {
		if entry.kind == .elicitation {
			if _, e := t.elicitations.elicitation(entry.elicitation_id) {
				if e.status == .pending { return false }
			}
		}
	}
	return true
}

pub fn (mut t AcpThread) forget_submission(id u64, mut cx App) {
	if t.submissions.forget(id) {
		cx.emit(AcpThreadEvent{ kind: .submission_updated, submission_id: id })
		cx.notify()
	}
}

// End receipt/cancellation observations without declaring remote execution stopped.
// Source rationale (acp_thread.rs:4757-4757):
// Ends receipt and cancellation observations without declaring remote execution stopped.
pub fn (mut t AcpThread) handle_connection_lost(mut cx App) {
	was_observable := !t.activity.closed
	t.activity.close_observation()
	t.invalidate_live_state(mut cx)
	changed := t.submissions.disconnect()
	for id in changed { cx.emit(AcpThreadEvent{ kind: .submission_updated, submission_id: id }) }
	if changed.len > 0 { cx.notify() }
	if was_observable {
		cx.emit(AcpThreadEvent{ kind: .connection_lost })
		cx.notify()
	}
}

// Source rationale (acp_thread.rs:4781-4782):
// Prompt receipts may follow successful close. Pin only those already pending:
// a rejected close must not extend this retention to later submissions.
pub fn (mut t AcpThread) prepare_session_close(mut cx App) {
	t.cancel_generic_permission_requests(mut cx)
	t.pending_close_receipts = t.submissions.pending_receipt_ids()
	if t.pending_close_receipts.len == 0 { return }
	// Prompt receipts can follow successful close. Pin only already-pending
	// receipts: a rejected close must not extend retention to later submissions.
	cx.queue_task('retain.thread_until_pending_receipts_settle')
}

// Retention observer closure from prepare_session_close, polled on settlement.
pub fn (mut t AcpThread) settle_close_retention() bool {
	for id in t.pending_close_receipts {
		if record := t.submissions.get(id) {
			if record.state == .pending { return false }
		}
	}
	t.pending_close_receipts.clear()
	return true
}

// Source rationale (acp_thread.rs:4810-4810):
// Close confirms stopping without inventing an Idle snapshot or ending receipts.
pub fn (mut t AcpThread) handle_session_closed(mut cx App) {
	// Close confirms stopping without inventing Idle or ending receipts.
	t.activity.finish_close()
	t.invalidate_live_state(mut cx)
	t.cancel_generic_permission_requests(mut cx)
	t.cancel_outstanding_elicitations(mut cx)
	for id in t.subagent_order {
		mut child := t.subagents[id] or { continue }
		child.handle_session_closed(mut cx)
	}
	cx.notify()
}

fn (mut t AcpThread) invalidate_live_state(mut cx App) {
	if t.submissions.transport == .agent_owned {
		if mut association := t.subagent_association {
			association.can_cancel = false
			t.subagent_association = association
		}
	}
	if t.uses_reported_activity() && t.foreground_activity().is_active() {
		t.clear_session_state(mut cx) or { cx.log_error(err.msg()) }
	}
}

fn (mut t AcpThread) register_submission(content []AcpContentBlock, mut cx App) u64 {
	id := t.submissions.register(content)
	cx.emit(AcpThreadEvent{ kind: .submission_updated, submission_id: id })
	cx.notify()
	return id
}

fn (mut t AcpThread) observe_submission_echo(id string, mut cx App) {
	for changed in t.submissions.observe_echo(id) {
		cx.emit(AcpThreadEvent{ kind: .submission_updated, submission_id: changed })
	}
	cx.notify()
}

fn (mut t AcpThread) set_foreground_state(state AcpStateUpdate, mut cx App) {
	previous := t.activity.generation()
	t.activity.update(state, if t.entries.len > 0 { t.entries.len - 1 } else { 0 })
	if t.activity.generation() != previous {
		t.had_error = false
		t.local_execution_error = none
	}
	cx.notify()
}

pub fn (mut t AcpThread) sync_local_action_state(mut cx App) {
	if !t.foreground_activity().is_active() { return }
	desired := if t.has_pending_turn_action() {
		ForegroundActivity.requires_action
	} else {
		ForegroundActivity.running
	}
	if desired != t.foreground_activity() {
		t.set_foreground_state(AcpStateUpdate{ phase: desired }, mut cx)
		cx.emit(AcpThreadEvent{ kind: .status_changed })
	}
}

// Source rationale (acp_thread.rs:4982-4983):
// The agent can send the same state on the child's stream and on the
// parent's. A second copy is not another outcome.
pub fn (mut t AcpThread) update_v2_subagent_state(state AcpStateUpdate, mut cx App) ! {
	// A state arriving on both child and parent streams is one outcome.
	if current := t.activity.state_value {
		if current == state { return }
	}
	t.update_session_state(state, mut cx)!
}

// Source rationale (acp_thread.rs:5004-5004):
// Background updates can add entries between two snapshots of the same idle interval.
// Source rationale (acp_thread.rs:5065-5065):
// Only the agent knows which requests are still needed by background work.
pub fn (mut t AcpThread) update_session_state(state AcpStateUpdate, mut cx App) ! {
	if !t.uses_reported_activity() { return error('Session does not report foreground state') }
	previous := t.foreground_activity()
	was_in_progress := t.activity.in_progress()
	t.received_session_state = true
	if t.subagent_association != none && state.phase == .idle {
		count := t.entries.len
		last := t.subagent_outcomes.len - 1
		// Background entries can appear between snapshots of the same idle interval.
		if last >= 0 && (previous == .idle || t.subagent_outcomes[last].entry_count == count) {
			t.subagent_outcomes[last].state = state.clone()
		} else {
			t.subagent_outcomes << SubagentOutcome{ entry_count: count, state: state.clone() }
		}
	}
	t.set_foreground_state(state.clone(), mut cx)
	if state.phase == .idle {
		if usage := state.usage {
			reported := ReportedTokenUsage{ activity_generation: t.activity.generation(), input_tokens: usage.input_tokens, output_tokens: usage.output_tokens }
			changed := t.reported_usage != ?ReportedTokenUsage(reported)
			mut stored := t.token_usage or { TokenUsage{} }
			stored.input_tokens = usage.input_tokens
			stored.output_tokens = usage.output_tokens
			t.token_usage = stored
			t.reported_usage = reported
			if changed {
				cx.emit(AcpThreadEvent{ kind: .token_usage_updated, output_tokens: OutputTokensUpdate{ kind: .snapshot, activity_generation: reported.activity_generation, output_tokens: usage.output_tokens } })
			}
		}
		if was_in_progress {
			t.flush_streaming_text(mut cx)
			t.shrink_message_source_capacity(t.activity.first_entry_index())
			if t.parent_session_id == none { t.project.set_agent_location(none, mut cx) }
			t.had_error = if reason := state.stop_reason {
				reason in [.max_tokens, .refusal, .error]
			} else {
				false
			}
			// Reported refusal does not authorize deleting agent-owned history.
			cx.emit(AcpThreadEvent{ kind: .stopped, activity_generation: t.activity.generation(), activity_duration: t.activity.duration(), stop_reason: state.stop_reason, stop_error_message: if state.error_message.len > 0 {
				state.error_message.clone()
			} else {
				none
			}, stop_error_code: if code := state.error_code { code.clone() } else { none } })
		}
		if t.subagent_association != none && state.stop_reason == ?AcpStopReason(.cancelled) {
			if t.connection.answers_permission_requests_on_cancel {
				t.cancel_local_actions(RequestPermissionOutcome{ kind: .cancelled }, mut cx)
			} else if was_in_progress {
				t.mark_foreground_tool_calls_cancelled(mut cx)
			} // Only the agent knows what background requests remain needed.
		}
	}
	if previous != t.foreground_activity() { cx.emit(AcpThreadEvent{ kind: .status_changed }) }
	if !was_in_progress && previous in [.unconfirmed, .unknown] && t.foreground_activity() == .idle {
		cx.emit(AcpThreadEvent{ kind: .activity_confirmed_idle })
	}
}

// Forget a reported state without implying idle; ongoing work stays ongoing.
// Source rationale (acp_thread.rs:5085-5086):
// Forgets the reported foreground state without implying idle, as when an ACP
// subagent association clears its `state`. Work in progress stays in progress.
pub fn (mut t AcpThread) clear_session_state(mut cx App) ! {
	if !t.uses_reported_activity() { return error('Session does not report foreground state') }
	previous := t.foreground_activity()
	t.activity.mark_unconfirmed()
	if previous != t.foreground_activity() { cx.emit(AcpThreadEvent{ kind: .status_changed }) }
}

pub fn (t &AcpThread) cost() ?SessionCost {
	if cost := t.cost { return cost.clone() }
	return none
}

pub fn (t &AcpThread) has_pending_edit_tool_calls() bool { return t.pending_tool_calls(true) }

pub fn (t &AcpThread) has_in_progress_tool_calls() bool { return t.pending_tool_calls(false) }

fn (t &AcpThread) pending_tool_calls(edits_only bool) bool {
	for i := t.entries.len - 1; i >= 0; i-- {
		entry := &t.entries[i]
		if entry.kind == .user_message { return false }
		if entry.kind == .tool_call && entry.tool_call.status() in [.in_progress, .pending] && (!edits_only || entry.tool_call.diffs().len > 0) {
			return true
		}
	}
	return false
}

pub fn (t &AcpThread) used_tools_since_last_user_message() bool {
	for i := t.entries.len - 1; i >= 0; i-- {
		if t.entries[i].kind == .user_message { return false }
		if t.entries[i].kind == .tool_call { return true }
	}
	return false
}
