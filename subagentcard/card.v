// SPDX-License-Identifier: GPL-3.0-or-later
module subagentcard

import sync.arc

/// Native subagent tool calls report a user cancellation as output with this text.
pub const user_canceled_output = 'User canceled'

/// The transcript entry a subagent card stands for. It keys the card's expansion state
/// and element IDs, since the same subagent can have more than one card.
pub enum CardKind {
	/// A native `spawn_agent` tool call.
	tool_call
	/// An ACP parent's outgoing session message to the subagent.
	session_message
}

pub struct SubagentCardId implements IClone {
pub:
	kind CardKind
	id string
}

pub fn (id &SubagentCardId) str() string {
	return match id.kind {
		.tool_call { 'tool-call-${id.id}' }
		.session_message { 'session-message-${id.id}' }
	}
}

// Typed snapshots of the sibling ACP transcript API. These values are captured
// by the host on its UI thread; shared entities use actual reference counting.
pub enum EntryKind { session_message user_message other }
pub struct SessionMessage implements IClone {
pub:
	id ?string
	sender ?string
	recipient ?string
}
pub struct Entry implements IClone {
pub:
	kind EntryKind
	message SessionMessage
}
pub enum ReportedKind { running requires_action idle unknown }
pub enum StopReason { none end_turn cancelled error max_tokens max_turn_requests refusal other }
pub struct ReportedState implements IClone {
pub:
	kind ReportedKind
	stop_reason StopReason
	error_message ?string
}
pub struct Outcome implements IClone {
pub:
	entry_count int
	state ReportedState
}
pub struct Thread implements IClone {
pub:
	session_id string
	entries []Entry
	label string
	has_association bool
	can_cancel bool
	foreground_active bool
	foreground_state ?ReportedState
	// The host supplies linked_session_message(message, parent) results keyed
	// by message identity, and the state updates from the sibling thread API.
	linked_messages map[string]int
	outcomes []Outcome
}

fn (transcript &Thread) outcome_between(start int, end int) ?ReportedState {
	for ix := transcript.outcomes.len - 1; ix >= 0; ix-- {
		outcome := &transcript.outcomes[ix]
		if outcome.entry_count > start && outcome.entry_count <= end + 1 {
			return outcome.state.clone()
		}
	}
	return none
}

fn (transcript &Thread) outcome_after(start int) ?ReportedState {
	for ix in 0 .. transcript.outcomes.len {
		outcome := &transcript.outcomes[ix]
		if outcome.entry_count > start { return outcome.state.clone() }
	}
	return none
}

/// A session message that an ACP parent sent to one of its own subagents, drawn as a
/// subagent card in place of its message row.
pub struct AcpSubagentCard {
pub:
	id SubagentCardId
	subagent arc.Arc[Thread]
	/// The subagent entries for this message; `None` covers the whole subagent.
	entries ?SubagentEntries
}

/// The subagent card that a session message in `thread` is drawn as, if any.
///
/// A message linked to the subagent's view of it gets a card for its part of the
/// subagent's transcript: from that view up to the next message from `thread`. Without a
/// link, only the first message to a subagent gets a card, which covers the whole subagent,
/// and later ones stay message rows.
pub fn acp_subagent_card(transcript &Thread, entry_ix int, message &SessionMessage,
	lookup fn (&string) ?arc.Arc[Thread]) ?AcpSubagentCard {
	sender := message.sender or { return none }
	if sender != transcript.session_id { return none }
	recipient := message.recipient or { return none }
	subagent := lookup(&recipient) or { return none }
	message_id := message.id or { return none }
	id := SubagentCardId{.session_message, message_id.clone()}
	snapshot := subagent.get()
	if start := snapshot.linked_messages[message_id] {
		mut end := ?int(none)
		for ix := start + 1; ix < snapshot.entries.len; ix++ {
			entry := &snapshot.entries[ix]
			if entry.kind != .session_message { continue }
			later_sender := entry.message.sender or { continue }
			later_recipient := entry.message.recipient or { continue }
			if later_sender == transcript.session_id && later_recipient == recipient {
				end = ix - 1
				break
			}
		}
		return AcpSubagentCard{id, subagent, SubagentEntries{start, end}}
	}
	if entry_ix < 0 || entry_ix > transcript.entries.len { return none }
	for ix in 0 .. entry_ix {
		entry := &transcript.entries[ix]
		if entry.kind != .session_message { continue }
		earlier_sender := entry.message.sender or { continue }
		earlier_recipient := entry.message.recipient or { continue }
		if earlier_sender == transcript.session_id && earlier_recipient == recipient { return none }
	}
	return AcpSubagentCard{id, subagent, none}
}

pub enum SubagentStatus {
	running
	completed
	failed
	canceled
	/// Foreground work has stopped, but the agent hasn't reported a known outcome.
	idle
	/// An ACP subagent that has reported no state yet, or reported that its state is unknown.
	unknown
}

pub struct StatusResult {
pub:
	status SubagentStatus
	error ?string
}

/// An ACP subagent's status from the state it last reported, with the error to show for a
/// failure. Only an explicit successful stop reason warrants a success indicator.
pub fn from_reported_state(state ?ReportedState) StatusResult {
	reported := state or { return StatusResult{.unknown, none} }
	match reported.kind {
		.running, .requires_action { return StatusResult{.running, none} }
		.unknown { return StatusResult{.unknown, none} }
		.idle {
			match reported.stop_reason {
				.end_turn { return StatusResult{.completed, none} }
				.cancelled { return StatusResult{.canceled, none} }
				.error {
					if message := reported.error_message {
						trimmed := message.trim_space()
						if trimmed.len > 0 { return StatusResult{.failed, trimmed.clone()} }
					}
					return StatusResult{.failed, none}
				}
				.max_tokens { return StatusResult{.failed, 'The subagent reached its token limit.'} }
				.max_turn_requests { return StatusResult{.failed, 'The subagent reached its limit of model requests.'} }
				.refusal { return StatusResult{.failed, "The subagent's model refused to continue."} }
				else { return StatusResult{.idle, none} }
			}
		}
	}
}

pub enum ToolCallStatus { pending in_progress paused waiting_for_confirmation canceled failed rejected completed }
pub struct ToolCall implements IClone {
pub:
	status ToolCallStatus
	label string
	content []string
	entries ?SubagentEntries
}

pub fn status_from_tool_call(tool_call &ToolCall) SubagentStatus {
	match tool_call.status {
		.pending, .in_progress, .paused, .waiting_for_confirmation { return .running }
		else {}
	}
	if has_user_canceled_output(tool_call) { return .canceled }
	return match tool_call.status {
		.canceled { .canceled }
		.failed, .rejected { .failed }
		.completed { .completed }
		else { .running }
	}
}

pub fn (status SubagentStatus) is_failed_or_canceled() bool { return status in [.failed, .canceled] }

/// What a subagent card shows, independent of the source it was built from.
pub struct SubagentCardState implements IClone {
pub:
	/// The parent's label for the subagent. A native card prefers the subagent thread's own
	/// title; see `label_wins`.
	label ?string
	/// An ACP parent's own label for the subagent describes it in the parent's view, so it
	/// wins over the subagent's title for itself.
	label_wins bool
	status SubagentStatus
	error ?string
	can_stop bool
	/// The subagent entries this card covers; `None` covers all of them.
	entries ?SubagentEntries
}

pub struct SubagentEntries {
pub:
	start int
	/// Inclusive; `None` extends through the latest entry.
	end ?int
}

/// Builds the card for a native `spawn_agent` tool call. Each call covers the
/// subagent entries produced for that one message.
pub fn from_tool_call(tool_call &ToolCall) SubagentCardState {
	status := status_from_tool_call(tool_call)
	return SubagentCardState{
		label: if tool_call.label.len > 0 { ?string(tool_call.label.clone()) } else { none }
		status: status
		error: tool_call_error(tool_call)
		can_stop: status == .running
		entries: tool_call.entries
	}
}

/// Builds the card for a subagent tool call. Once the call has finished, a subagent that
/// recorded an outcome for the call's run (as native subagents do) shows that outcome.
/// Calls saved before outcomes were recorded, and subagents of agents that don't report
/// state, show the tool call's status.
///
/// Retrying the subagent from its own view continues the call's run past the end recorded
/// when the call finished, up to the next message sent to the subagent, so the card covers
/// the retry's entries and shows its state.
pub fn for_subagent_tool_call(tool_call &ToolCall, subagent &Thread) SubagentCardState {
	card := from_tool_call(tool_call)
	entries := card.entries or { return card }
	original_end := entries.end or { return card }
	if !subagent.has_association { return card }
	mut next_run_start := ?int(none)
	for ix := original_end + 1; ix < subagent.entries.len; ix++ {
		if subagent.entries[ix].kind == .user_message { next_run_start = ix; break }
	}
	end := int_max(int_max((next_run_start or { subagent.entries.len }) - 1, 0), original_end)
	mut outcome := subagent.outcome_between(entries.start, end)
	if next_run_start == none && subagent.foreground_active {
		if foreground := subagent.foreground_state { outcome = foreground.clone() }
	}
	state := outcome or { return card }
	result := from_reported_state(state)
	return SubagentCardState{
		label: card.label
		label_wins: card.label_wins
		status: result.status
		error: result.error
		can_stop: result.status == .running && subagent.can_cancel
		entries: SubagentEntries{entries.start, end}
	}
}

/// Builds the card for an ACP subagent, covering `entries` of its transcript or all of
/// it. The subagent reports one state for all its work, so a card for an earlier message
/// shows the first outcome the subagent reported after receiving it. Until then, that
/// work continues alongside the later message's, and the card shows the current state.
pub fn from_acp_subagent(transcript &Thread, entries ?SubagentEntries) SubagentCardState {
	mut state := ?ReportedState(none)
	if range := entries {
		if range.end != none { state = transcript.outcome_after(range.start) }
	}
	if state == none { if foreground := transcript.foreground_state { state = foreground.clone() } }
	result := from_reported_state(state)
	return SubagentCardState{
		label: transcript.label.clone()
		label_wins: true
		status: result.status
		error: result.error
		can_stop: result.status == .running && transcript.has_association && transcript.can_cancel
		entries: entries
	}
}

pub fn (card &SubagentCardState) title(thread_title ?string) string {
	if card.label_wins {
		if label := card.label { return label.clone() }
		if title := thread_title { return title }
	} else {
		if title := thread_title { return title }
		if label := card.label { return label.clone() }
	}
	return match card.status {
		.canceled { 'Subagent Canceled' }
		.failed { 'Subagent Failed' }
		else { 'Spawning Agent…' }
	}
}

/// The subagent entry that full screen should open at: the start of this card's part
/// once its work has stopped, or `None` while it runs, so the subagent's view keeps
/// following its latest entries.
pub fn (card &SubagentCardState) fullscreen_entry() ?int {
	if card.status == .running { return none }
	if entries := card.entries { return entries.start }
	return 0
}

pub struct EntryRange { pub: start int end int }
/// The last `max_entries` of the entries this card covers.
pub fn (card &SubagentCardState) preview_range(total_entries int, max_entries int) EntryRange {
	mut start := 0
	mut end := total_entries
	if entries := card.entries {
		start = entries.start
		if inclusive_end := entries.end { end = int_min(inclusive_end + 1, total_entries) }
	}
	start = int_max(int_max(end - max_entries, 0), start)
	return EntryRange{start, end}
}

pub fn has_user_canceled_output(tool_call &ToolCall) bool {
	for ix in 0 .. tool_call.content.len { if tool_call.content[ix] == user_canceled_output { return true } }
	return false
}

pub fn tool_call_error(tool_call &ToolCall) ?string {
	if tool_call.status != .failed { return none }
	for ix in 0 .. tool_call.content.len {
		text := &tool_call.content[ix]
		if text.len > 0 && *text != user_canceled_output { return text.clone() }
	}
	return none
}

fn int_max(a int, b int) int { return if a > b { a } else { b } }
fn int_min(a int, b int) int { return if a < b { a } else { b } }
