// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn BufferGitState.new() BufferGitState {
	return BufferGitState{ pending_index_edits: []IndexEdit{} }
}

fn diff_alive(id ?u64, cx &GitContext) ?u64 {
	if value := id {
		if diff := cx.diff.native_diff(value) {
			if diff.alive { return value }
		}
	}
	return none
}

fn buffer_alive(id ?u64, cx &GitContext) ?u64 {
	if value := id {
		if buffer := cx.buffers[value] {
			if buffer.alive { return value }
		}
	}
	return none
}

pub fn (state &BufferGitState) unstaged_diff(cx &GitContext) ?u64 {
	return diff_alive(state.unstaged_diff_id, cx)
}

pub fn (state &BufferGitState) staged_diff(cx &GitContext) ?u64 {
	return diff_alive(state.staged_diff_id, cx)
}

pub fn (state &BufferGitState) uncommitted_diff(cx &GitContext) ?u64 {
	return diff_alive(state.uncommitted_diff_id, cx)
}

pub fn (state &BufferGitState) oid_diff(oid ?string, cx &GitContext) ?u64 {
	key := oid or { '<empty>' }
	if id := state.oid_diffs[key] { return diff_alive(id, cx) }
	return none
}

pub fn (state &BufferGitState) index_text_buffer(cx &GitContext) ?u64 {
	return buffer_alive(state.index_text_buffer_id, cx)
}

pub fn (state &BufferGitState) staged_diff_and_index_text_buffer(cx &GitContext) ?OpenedDiff {
	id := state.staged_diff(cx) or { return none }
	buffer := buffer_alive(state.staged_index_buffer_id, cx) or { return none }
	return OpenedDiff{ diff_id: id, index_buffer_id: buffer }
}

pub fn (mut state BufferGitState) get_or_create_head_text_buffer(mut cx GitContext) u64 {
	if id := buffer_alive((&state).head_text_buffer_id, cx) { return id }
	id := cx.allocate_id()
	buffer := BufferSnapshot{ id: id, text: (&state).head_text or { '' }, read_only: true }
	cx.buffers[id] = buffer.clone()
	cx.emit(HostEffect{
		kind:      'buffer.local_read_only'
		buffer_id: id
		payload:   json2.encode(buffer,
			escape_unicode: true
			time_as_unix:   true
		)
	})
	state.head_text_buffer_id = id
	return id
}

pub fn (mut state BufferGitState) get_or_create_index_text_buffer(file ?IndexTextFile, mut cx GitContext) u64 {
	if id := state.index_text_buffer(cx) {
		if value := file { set_index_text_file(id, value, mut cx) }
		return id
	}
	id := cx.allocate_id()
	buffer := BufferSnapshot{ id: id, text: (&state).index_text or { '' }, read_only: true }
	cx.buffers[id] = buffer.clone()
	cx.emit(HostEffect{
		kind:      'buffer.local_read_only'
		buffer_id: id
		payload:   json2.encode(buffer,
			escape_unicode: true
			time_as_unix:   true
		)
	})
	if value := file { set_index_text_file(id, value, mut cx) }
	state.index_text_buffer_id = id
	return id
}

fn set_index_text_file(id u64, file IndexTextFile, mut cx GitContext) {
	cx.diff.index_files[id] = file.clone()
	if mut buffer := cx.buffers[id] {
		buffer.file = file.buffer_file()
		cx.buffers[id] = buffer.clone()
	}
	cx.emit(HostEffect{
		kind:      'buffer.file_updated'
		buffer_id: id
		payload:   json2.encode(file.to_proto(),
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

pub fn (mut state BufferGitState) buffer_language_changed(buffer BufferSnapshot, mut cx GitContext) {
	state.language = (&buffer).language
	state.language_changed = true
	state.recalculate_diffs(buffer, mut cx)
}

pub fn (mut state BufferGitState) reparse_conflict_markers(buffer BufferSnapshot, mut cx GitContext) u64 {
	waiter := cx.allocate_id()
	state.conflict_failure = none
	conflict_id := (&state).conflict_set or {
		cx.complete(waiter, HostReply{ cancelled: true })
		return waiter
	}
	conflict := cx.diff.conflict_snapshot(conflict_id) or {
		cx.complete(waiter, HostReply{ cancelled: true })
		return waiter
	}
	if !conflict.alive || !conflict.has_conflict {
		cx.complete(waiter, HostReply{ cancelled: true })
		return waiter
	}
	state.conflict_waiters << waiter
	if old := (&state).conflict_request { cx.emit(HostEffect{ kind: 'task.cancel', id: old }) }
	state.conflict_generation++
	state.conflict_request = cx.request(HostRequest{
		kind:      'conflict_set.parse_and_compare'
		buffer_id: buffer.id
		payload:   json2.encode(ConflictParseInput{ buffer: buffer, old_snapshot: conflict.snapshot_payload.clone() },
			escape_unicode: true
			time_as_unix:   true
		)
	})
	return waiter
}

pub struct ConflictParseInput implements IClone {
pub mut:
	buffer       BufferSnapshot
	old_snapshot string
}

pub fn (mut state BufferGitState) advance_conflict_parse(mut cx GitContext) !bool {
	return state.advance_conflict_parse_inner(mut cx) or {
		message := err.msg()
		state.conflict_failure = message.clone()
		state.conflict_request = none
		for waiter in state.conflict_waiters {
			cx.complete(waiter, HostReply{ failure: message.clone() })
		}
		state.conflict_waiters.clear()
		return error(message)
	}
}

fn (mut state BufferGitState) advance_conflict_parse_inner(mut cx GitContext) !bool {
	id := (&state).conflict_request or { return true }
	reply := cx.take_reply(id) or { return false }
	if failure := (&reply).failure { return error(failure) }
	if reply.cancelled { return error('native conflict parsing canceled') }
	if !reply.cancelled {
		update := json2.decode[NativeConflictUpdate](reply.payload)!
		if conflict_id := (&state).conflict_set {
			if mut conflict := cx.diff.conflict_snapshot(conflict_id) {
				if conflict.alive {
					conflict.snapshot_payload = update.snapshot_payload.clone()
					conflict.changed_range = update.changed_range
					cx.diff.conflicts[conflict_id] = conflict.clone()
					cx.emit(HostEffect{
						kind:      'conflict_set.set_snapshot'
						buffer_id: conflict.buffer_id
						payload:   json2.encode(update,
							escape_unicode: true
							time_as_unix:   true
						)
					})
					cx.emit(HostEffect{ kind: 'git_store.conflicts_updated', buffer_id: conflict.buffer_id })
				}
			}
		}
	}
	waiters := state.conflict_waiters.clone()
	state.conflict_waiters.clear()
	state.conflict_request = none
	for waiter in waiters { cx.complete(waiter, HostReply{ payload: '{}' }) }
	return true
}

pub fn (state &BufferGitState) index_matches_head() bool {
	if state.head_text == none && state.index_text == none { return true }
	return state.head_text != none && state.index_text != none && state.head_text_identity == state.index_text_identity
}

// Touching endpoints overlap here too, matching the source's inclusive
// footprint test. All edits are relative to the unchanged I0 index snapshot.
pub fn (mut state BufferGitState) remove_overlapping_pending_index_edits(ranges []ByteRange) {
	if edits := (&state).pending_index_edits {
		mut kept := []IndexEdit{}
		for edit in edits {
			mut retain := true
			for range in ranges {
				if !(edit.range.end < range.start || range.end < edit.range.start) {
					retain = false
					break
				}
			}
			if retain { kept << edit.clone() }
		}
		state.pending_index_edits = kept
	}
}

pub fn (mut state BufferGitState) insert_pending_index_edits(input ?[]IndexEdit) {
	if new_edits := input {
		mut edits := ((&state).pending_index_edits or { []IndexEdit{} }).clone()
		for item in new_edits {
			edits = edits.filter(it.range.end < item.range.start || item.range.end < it.range.start)
			mut position := 0
			for position < edits.len && edits[position].range.start < item.range.start {
				position++
			}
			edits.insert(position, item.clone())
		}
		state.pending_index_edits = edits
	} else {
		state.pending_index_edits = none
	}
}

pub fn (state &BufferGitState) pending_index_text(cx &GitContext) ?string {
	id := state.index_text_buffer(cx) or { return none }
	edits := state.pending_index_edits or { return none }
	buffer := cx.buffer(id) or { return none }
	mut text := buffer.text.clone()
	for i in 1 .. edits.len {
		assert edits[i - 1].range.end <= edits[i].range.start
	}
	for i := edits.len - 1; i >= 0; i-- {
		edit := edits[i]
		assert edit.range.start >= 0 && edit.range.end >= edit.range.start && edit.range.end <= text.len
		text = text[..edit.range.start] + edit.replacement + text[edit.range.end..]
	}
	return text
}

pub fn (mut state BufferGitState) clear_pending_index_edits() {
	state.pending_index_edits = []IndexEdit{}
}

pub fn (mut state BufferGitState) clear_pending_hunks(mut cx GitContext) {
	for id in [state.uncommitted_diff(cx), state.unstaged_diff(cx), state.staged_diff(cx)] {
		if value := id {
			if mut diff := cx.diff.native_diff(value) {
				diff.pending_hunks.clear()
				cx.diff.diffs[value] = diff.clone()
			}
			cx.emit(HostEffect{ kind: 'buffer_diff.clear_pending_hunks', payload: value.str() })
		}
	}
}

pub fn (mut state BufferGitState) mark_whole_file_stage_or_unstage_pending(stage bool, buffer BufferSnapshot, mut cx GitContext) {
	if diff := state.uncommitted_diff(cx) {
		cx.emit(HostEffect{
			kind:      'buffer_diff.mark_all_hunks_pending'
			buffer_id: buffer.id
			payload:   json2.encode(WholeFilePending{ diff_id: diff, stage: stage, buffer: buffer.clone() },
				escape_unicode: true
				time_as_unix:   true
			)
		})
	}
	if stage {
		if diff := state.unstaged_diff(cx) {
			cx.emit(HostEffect{
				kind:      'buffer_diff.suppress_all_hunks_pending'
				buffer_id: buffer.id
				payload:   json2.encode(WholeFilePending{ diff_id: diff, stage: stage, buffer: buffer.clone() },
					escape_unicode: true
					time_as_unix:   true
				)
			})
		}
	} else if diff := state.staged_diff(cx) {
		if id := state.index_text_buffer(cx) {
			if index := cx.buffer(id) {
				cx.emit(HostEffect{
					kind:      'buffer_diff.suppress_all_hunks_pending'
					buffer_id: id
					payload:   json2.encode(WholeFilePending{ diff_id: diff, buffer: index },
						escape_unicode: true
						time_as_unix:   true
					)
				})
			}
		}
	}
}

pub struct WholeFilePending implements IClone {
pub mut:
	diff_id u64
	stage   bool
	buffer  BufferSnapshot
}

pub fn (mut state BufferGitState) clear_pending_index_edits_and_hunks(mut cx GitContext) {
	state.clear_pending_index_edits()
	state.clear_pending_hunks(mut cx)
}

pub fn (mut state BufferGitState) handle_base_texts_updated(buffer BufferSnapshot, message UpdateDiffBases, mut cx GitContext) {
	change := match message.mode {
		'head_only' {
			?DiffBasesChange(DiffBasesChange{ kind: .set_head, head: message.committed_text })
		}
		'index_only' {
			?DiffBasesChange(DiffBasesChange{ kind: .set_index, index: message.staged_text })
		}
		'index_matches_head' {
			?DiffBasesChange(DiffBasesChange{ kind: .set_both, head: message.committed_text })
		}
		'index_and_head' {
			?DiffBasesChange(DiffBasesChange{ kind: .set_each, index: message.staged_text, head: message.committed_text })
		}
		'unchanged' { ?DiffBasesChange(none) }
		else { return }
	}
	state.diff_bases_changed(buffer, change, mut cx)
}

pub fn (state &BufferGitState) wait_for_recalculation() ?u64 {
	if state.recalculating { return state.recalculation_generation }
	return none
}

fn normalize_git_line_endings(text ?string) ?string {
	if value := text { return value.replace('\r\n', '\n').replace('\r', '\n') }
	return none
}

fn (mut state BufferGitState) next_identity(present bool) u64 {
	if !present { return 0 }
	id := state.next_text_identity
	state.next_text_identity++
	return id
}

pub fn (mut state BufferGitState) diff_bases_changed(buffer BufferSnapshot, input ?DiffBasesChange, mut cx GitContext) {
	if change := input {
		match change.kind {
			.set_index {
				state.index_text = normalize_git_line_endings(change.index)
				state.index_text_identity = state.next_identity(state.index_text != none)
				state.index_changed = true
			}
			.set_head {
				state.head_text = normalize_git_line_endings(change.head)
				state.head_text_identity = state.next_identity(state.head_text != none)
				state.head_changed = true
			}
			.set_each {
				state.index_text = normalize_git_line_endings(change.index)
				state.index_text_identity = state.next_identity(state.index_text != none)
				state.index_changed = true
				state.head_text = normalize_git_line_endings(change.head)
				state.head_text_identity = state.next_identity(state.head_text != none)
				state.head_changed = true
			}
			.set_both {
				state.head_text = normalize_git_line_endings(change.head)
				identity := state.next_identity(state.head_text != none)
				state.index_text = (&state).head_text
				state.head_text_identity = identity
				state.index_text_identity = identity
				state.head_changed = true
				state.index_changed = true
			}
		}
	}
	state.recalculate_diffs(buffer, mut cx)
}
