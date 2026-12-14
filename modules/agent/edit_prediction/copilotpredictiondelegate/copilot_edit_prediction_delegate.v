// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/copilot/src/copilot_edit_prediction_delegate.rs.
module copilotpredictiondelegate

import sync.arc

pub struct CopilotEditPredictionDelegate {
mut:
	completion []ActiveCompletion
	pending_refresh []arc.Arc[NativeHandle]
	copilot arc.Arc[NativeHandle]
}

pub fn new_delegate(copilot arc.Arc[NativeHandle]) CopilotEditPredictionDelegate {
	return CopilotEditPredictionDelegate{copilot: copilot}
}

pub fn (delegate &'a CopilotEditPredictionDelegate) active_completion['a]() ?&'a ActiveCompletion {
	if delegate.completion.len == 0 { return none }
	return &delegate.completion[0]
}

pub fn name() string { return 'copilot' }

pub fn display_name() string { return 'Copilot' }

pub fn show_predictions_in_menu() bool { return true }

pub fn show_tab_accept_marker() bool { return true }

pub fn (delegate &CopilotEditPredictionDelegate) icons() IconSet {
	return IconSet{icon: 'Copilot', disabled: 'CopilotDisabled', error: 'CopilotError'}
}

pub fn (delegate &CopilotEditPredictionDelegate) is_refreshing() bool {
	return delegate.pending_refresh.len > 0 && delegate.completion.len == 0
}

pub fn (delegate &CopilotEditPredictionDelegate) is_enabled(mut host Host) bool {
	return host.is_authorized(delegate.copilot.get().id)
}

pub fn (mut delegate CopilotEditPredictionDelegate) refresh(owner &arc.Arc[NativeHandle], buffer arc.Arc[NativeHandle], cursor_position Anchor, debounce_millis u64, mut host Host) {
	job := RefreshJob{
		owner: owner.downgrade()
		copilot: delegate.copilot.clone()
		buffer: buffer
		cursor_position: cursor_position
		debounce_millis: debounce_millis
	}
	lease := host.spawn_refresh(job)
	delegate.pending_refresh = [lease]
}

// This is the body of cx.spawn's async move closure. Blocking/waiting happens
// inside the executor adapter; callers must schedule this owned job there.
pub fn (job RefreshJob) run(mut host Host) ! {
	defer { drop_owned(job) }
	if job.debounce_millis != 0 { host.wait_millis(job.debounce_millis)! }
	mut completions := host.completions(job.copilot.get().id, job.buffer.get().id, job.cursor_position)!
	if completions.len == 0 { return }
	mut completion := completions.pop_left()
	trimmed := trim_completion(&completion, mut host) or { return }
	preview := host.preview_edits(job.buffer.get().id, [Edit{range: trimmed.range, text: trimmed.text.clone()}])!
	completion.range = trimmed.range
	completion.text = trimmed.text.get().clone()
	completion.snapshot = trimmed.snapshot
	owner := job.owner.upgrade() or { return error('delegate was released') }
	host.complete_refresh(owner.get().id, ActiveCompletion{completion: completion, edit_preview: preview})!
}

// Host.complete_refresh calls this on the still-live native delegate entity.
pub fn (mut delegate CopilotEditPredictionDelegate) finish_refresh(owner_id u64, completion ActiveCompletion, mut host Host) {
	delegate.pending_refresh.clear()
	delegate.completion = [completion]
	host.notify(owner_id)
}

pub fn (delegate &CopilotEditPredictionDelegate) accept(mut host Host) {
	if active := delegate.active_completion() {
		host.accept_completion(delegate.copilot.get().id, &active.completion)
	}
}

pub fn (mut delegate CopilotEditPredictionDelegate) discard() {
	delegate.completion.clear()
}

pub fn (delegate &CopilotEditPredictionDelegate) suggest(buffer &arc.Arc[NativeHandle], mut host Host) ?EditPrediction {
	buffer_id := buffer.get().id
	active := delegate.active_completion() or { return none }
	completion := &active.completion
	if buffer_id != completion.buffer.get().id || !host.anchor_valid(buffer_id, completion.range.start) || !host.anchor_valid(buffer_id, completion.range.end) {
		return none
	}
	source_edits := [Edit{range: completion.range, text: arc.new(completion.text.clone())}]
	current := host.buffer_snapshot(buffer_id)
	edits := host.interpolate_edits(&completion.snapshot, &current, &source_edits) or { return none }
	if edits.len == 0 { return none }
	if host.server_authenticated(delegate.copilot.get().id) {
		match completion.source {
			.next_edit_suggestion {
				if completion.command != none {
					host.notify_inline_edit(delegate.copilot.get().id, &completion.command.arguments_json) or {}
				}
			}
			.inline_completion {
				mut command := ?Command(none)
				if completion.command != none { command = completion.command.clone() }
				host.notify_completion(delegate.copilot.get().id, InlineCompletionItem{
					insert_text: completion.text.clone()
					range: Utf16Range{
						start: host.to_point_utf16(completion.snapshot.lease.get().id, completion.range.start)
						end: host.to_point_utf16(completion.snapshot.lease.get().id, completion.range.end)
					}
					command: command
				}) or {}
			}
		}
	}
	return EditPrediction{edits: edits, edit_preview: active.edit_preview.clone()}
}

pub fn trim_completion(completion &CopilotEditPrediction, mut host Host) ?TrimmedCompletion {
	mut range := host.range_offsets(completion.buffer.get().id, completion.range)
	original := host.text_for_range(completion.buffer.get().id, range)
	prefix := common_prefix(&original, &completion.text)
	range = OffsetRange{start: range.start + prefix, end: range.end}
	remaining := host.text_for_range(completion.buffer.get().id, range)
	completion_remaining := completion.text[prefix..]
	suffix := common_suffix(&remaining, &completion_remaining)
	range = OffsetRange{start: range.start, end: if suffix > range.end { 0 } else { range.end - suffix }}
	text := completion.text[prefix..completion.text.len - suffix]
	if text.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000').len == 0 { return none }
	snapshot := host.buffer_snapshot(completion.buffer.get().id)
	anchor_range := AnchorRange{start: host.anchor_after(snapshot.lease.get().id, range.start), end: host.anchor_after(snapshot.lease.get().id, range.end)}
	return TrimmedCompletion{range: anchor_range, text: arc.new(text), snapshot: snapshot}
}

pub fn common_prefix(a &string, b &string) int {
	left := a.runes()
	right := b.runes()
	mut bytes := 0
	for i in 0 .. int_min(left.len, right.len) {
		if left[i] != right[i] { break }
		bytes += left[i].length_in_bytes()
	}
	return bytes
}

fn common_suffix(a &string, b &string) int {
	left := a.runes()
	right := b.runes()
	mut bytes := 0
	for i in 0 .. int_min(left.len, right.len) {
		if left[left.len - 1 - i] != right[right.len - 1 - i] { break }
		bytes += left[left.len - 1 - i].length_in_bytes()
	}
	return bytes
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }
