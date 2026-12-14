// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub enum SubagentStatus {
	running
	completed
	failed
	canceled
	idle
	unknown
}

pub struct SubagentEntries implements IClone {
pub mut:
	start int
	end   ?int
}

pub struct SubagentCardState implements IClone {
pub mut:
	label      ?string
	label_wins bool
	status     SubagentStatus = .unknown
	error      ?string
	can_stop   bool
	entries    ?SubagentEntries
}

pub struct AcpSubagentCard {
pub mut:
	id       string
	subagent &acpthread.AcpThread = &acpthread.AcpThread{}
	entries  ?SubagentEntries
}

pub fn (status SubagentStatus) is_failed_or_canceled() bool {
	return status in [.failed, .canceled]
}

pub fn SubagentStatus.from_tool_call(call &acpthread.ToolCall, cx &ViewContext) SubagentStatus {
	status := call.status()
	if status in [.pending, .in_progress, .paused, .waiting_for_confirmation] { return .running }
	for content in call.content() {
		if value := content.text_content(&cx.acp) {
			if value == 'User canceled' { return .canceled }
		}
	}
	return match status {
		.canceled { .canceled }
		.failed, .rejected { .failed }
		.completed { .completed }
		else { .unknown }
	}
}

fn te_subagent_reported(state ?acpthread.AcpStateUpdate) (SubagentStatus, ?string) {
	value := state or { return SubagentStatus.unknown, none }
	if value.phase in [.running, .requires_action] { return SubagentStatus.running, none }
	if value.phase != .idle { return SubagentStatus.unknown, none }
	reason := value.stop_reason or { return SubagentStatus.idle, none }
	match reason {
		.end_turn { return SubagentStatus.completed, ?string(none) }
		.cancelled { return SubagentStatus.canceled, ?string(none) }
		.error {
			message := value.error_message.trim_space()
			return SubagentStatus.failed, if message == '' {
				?string(none)
			} else {
				?string(message)
			}
		}
		.max_tokens {
			return SubagentStatus.failed, ?string('The subagent reached its token limit.')
		}
		.max_turn_requests {
			return SubagentStatus.failed, ?string('The subagent reached its limit of model requests.')
		}
		.refusal {
			return SubagentStatus.failed, ?string("The subagent's model refused to continue.")
		}
		else { return SubagentStatus.idle, ?string(none) }
	}
}

pub fn SubagentCardState.from_acp_subagent(session &acpthread.AcpThread, entries ?SubagentEntries) SubagentCardState {
	mut prior := ?acpthread.AcpStateUpdate(none)
	if range := entries {
		if range.end != none { prior = session.subagent_outcome_after(range.start) }
	}
	state := if previous := prior {
		?acpthread.AcpStateUpdate(previous)
	} else {
		session.foreground_state()
	}
	status, failure := te_subagent_reported(state)
	can_cancel := if association := session.subagent_association() {
		association.can_cancel
	} else {
		false
	}
	return SubagentCardState{ label: subagent_label(session), label_wins: true, status: status, error: failure, can_stop: status == .running && can_cancel, entries: entries }
}

pub fn SubagentCardState.for_subagent_tool_call(call &acpthread.ToolCall, subagent ?&acpthread.AcpThread, cx &ViewContext) SubagentCardState {
	label := call.label.source()
	status := SubagentStatus.from_tool_call(call, cx)
	mut failure := ?string(none)
	if call.status() == .failed {
		for content in call.content() {
			if text := content.text_content(&cx.acp) {
				if text != '' && text != 'User canceled' {
					failure = text
					break
				}
			}
		}
	}
	mut card := SubagentCardState{ label: if label != '' { ?string(label) } else { none }, status: status, error: failure, can_stop: status == .running }
	if info := call.subagent_session_info {
		card.entries = SubagentEntries{ start: info.message_start_index, end: info.message_end_index }
	}
	range := card.entries or { return card }
	end := range.end or { return card }
	session := subagent or { return card }
	association := session.subagent_association() or { return card }
	mut next := ?int(none)
	for index := end + 1; index < session.entries.len; index++ {
		if session.entries[index].kind == .user_message {
			next = index
			break
		}
	}
	new_end := te_max(end, te_max(0, (next or { session.entries.len }) - 1))
	mut outcome := ?acpthread.AcpStateUpdate(none)
	if next == none && session.foreground_activity().is_active() {
		outcome = session.foreground_state()
	}
	if outcome == none { outcome = session.subagent_outcome_between(range.start, new_end) }
	if value := outcome {
		new_status, new_failure := te_subagent_reported(value)
		card.status = new_status
		card.error = new_failure
		card.can_stop = new_status == .running && association.can_cancel
		card.entries = SubagentEntries{ start: range.start, end: new_end }
	}
	return card
}

pub fn (state &SubagentCardState) title(thread_title ?string) string {
	if state.label_wins {
		if label := state.label { return label.clone() }
	}
	if title := thread_title { return title.clone() }
	if label := state.label { return label.clone() }
	return match state.status {
		.canceled { 'Subagent Canceled' }
		.failed { 'Subagent Failed' }
		else { 'Spawning Agent…' }
	}
}

pub fn (state &SubagentCardState) fullscreen_entry() ?int {
	if state.status == .running { return none }
	return if range := state.entries { range.start } else { 0 }
}

pub fn (state &SubagentCardState) preview_range(total_entries int, max_entries int) EntryIndexRange {
	mut start := 0
	mut end := total_entries
	if range := state.entries {
		start = range.start
		if last := range.end { end = te_min(total_entries, last + 1) }
	}
	return EntryIndexRange{ start: te_max(start, te_max(0, end - max_entries)), end: end }
}

fn te_acp_subagent_card(session &acpthread.AcpThread, entry_ix int, message &acpthread.SessionMessage) ?AcpSubagentCard {
	side := message.side(session.session_id())
	if side.kind != .outgoing { return none }
	recipient := side.participant or { return none }
	subagent := session.subagent(recipient.clone()) or { return none }
	if message.identity.kind != .keyed { return none }
	id := message.identity.id or { return none }
	if start := subagent.linked_session_message(message, session.session_id()) {
		mut end := ?int(none)
		for index := start + 1; index < subagent.entries.len; index++ {
			entry := &subagent.entries[index]
			if entry.kind == .session_message {
				later := entry.session.side(recipient.clone())
				if later.kind == .incoming && later.participant == ?string(session.session_id()) {
					end = index - 1
					break
				}
			}
		}
		return AcpSubagentCard{ id: 'session-message-' + id, subagent: subagent, entries: SubagentEntries{ start: start, end: end } }
	}
	if entry_ix < 0 || entry_ix > session.entries.len { return none }
	for entry in session.entries[..entry_ix] {
		if entry.kind == .session_message {
			earlier := entry.session.side(session.session_id())
			if earlier.kind == .outgoing && earlier.participant == ?string(recipient) {
				return none
			}
		}
	}
	return AcpSubagentCard{ id: 'session-message-' + id, subagent: subagent }
}
