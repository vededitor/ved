// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub struct BufferDiff implements Owned {
pub:
	buffer_id u64
mut:
	base_text_buffer NativeHandle
	diff_snapshot    []DiffSnapshot
	secondary_diff   NativeOwners
	buffer_snapshot  TextSnapshot
	operations       []SharedOperations
}

pub fn diff_debug(diff &BufferDiff) string {
	return 'BufferChangeSet { buffer_id: ${diff.buffer_id} }'
}

pub fn diff_new(buffer &TextSnapshot, config BaseConfig, api &NativeApi) !BufferDiff {
	empty := ''
	readonly := BaseConfig{ language: config.language.clone(), language_registry: config.language_registry.clone() }
	base := api.create_buffer(&empty, &readonly)!
	return diff_new_with_base_text_buffer(buffer, base)
}

pub fn diff_new_with_base_text_buffer(buffer &TextSnapshot, base NativeHandle) BufferDiff {
	assert base.kind == .buffer
	return BufferDiff{ buffer_id: buffer.buffer_id, base_text_buffer: base, buffer_snapshot: buffer.clone() }
}

pub fn diff_new_unchanged(buffer &TextSnapshot, config BaseConfig, api &NativeApi) !BufferDiff {
	readonly := BaseConfig{ language: config.language.clone(), language_registry: config.language_registry.clone() }
	base := api.create_buffer(&buffer.text, &readonly)!
	base_snapshot := api.read_buffer(&base)!
	return BufferDiff{ buffer_id: buffer.buffer_id, base_text_buffer: base, buffer_snapshot: buffer.clone(), diff_snapshot: [DiffSnapshot{ base_text: base_snapshot, base_text_exists: true, buffer_snapshot: buffer.clone() }] }
}

pub fn diff_set_secondary_diff(mut diff BufferDiff, secondary NativeHandle) {
	assert secondary.kind == .diff_entity
	diff.secondary_diff = NativeOwners{ values: [secondary] }
}

pub fn diff_set_operations(mut diff BufferDiff, operations SharedOperations) {
	diff.operations = [operations]
}

pub fn diff_operations(diff &BufferDiff) OperationsList {
	return OperationsList{ values: diff.operations.clone() }
}

pub fn diff_secondary_diff(diff &BufferDiff) NativeOwners { return diff.secondary_diff.clone() }

pub fn diff_base_text_buffer(diff &BufferDiff) NativeHandle { return diff.base_text_buffer.clone() }

pub fn diff_base_text(diff &BufferDiff, api &NativeApi) !TextSnapshot {
	return api.read_buffer(&diff.base_text_buffer)
}

pub fn diff_base_text_exists(diff &BufferDiff) bool {
	return diff.diff_snapshot.len == 1 && diff.diff_snapshot[0].base_text_exists
}

pub fn diff_base_text_string(diff &BufferDiff) OptionalText {
	if diff.diff_snapshot.len == 0 { return OptionalText{} }
	return snapshot_base_text_string(&diff.diff_snapshot[0])
}

pub fn diff_changed_row_counts(diff &BufferDiff) ChangedRowCounts {
	if diff.diff_snapshot.len == 0 { return ChangedRowCounts{} }
	return snapshot_changed_row_counts(&diff.diff_snapshot[0])
}

pub fn diff_snapshot(diff &BufferDiff, api &NativeApi) !DiffSnapshot {
	mut result := if diff.diff_snapshot.len == 1 {
		diff.diff_snapshot[0].clone()
	} else {
		DiffSnapshot{ base_text: api.read_buffer(&diff.base_text_buffer)!, buffer_snapshot: diff.buffer_snapshot.clone() }
	}
	result.secondary_diff = []SharedSnapshot{}
	assert diff.secondary_diff.values.len <= 1
	if diff.secondary_diff.values.len == 1 {
		secondary := api.secondary_snapshot(&diff.secondary_diff.values[0])!
		assert secondary.secondary_diff.len == 0
		result.secondary_diff << share_snapshot(secondary)
	}
	return result
}

pub fn diff_clear_pending_hunks(mut diff BufferDiff, mut events EventQueue) {
	if diff.diff_snapshot.len == 0 || diff.diff_snapshot[0].pending_hunks.len == 0 { return }
	last := diff.diff_snapshot[0].pending_hunks.len - 1
	changed := AnchorRange{ start: diff.diff_snapshot[0].pending_hunks[0].buffer_range.start, end: diff.diff_snapshot[0].pending_hunks[last].buffer_range.end }
	base := ByteRange{ start: diff.diff_snapshot[0].pending_hunks[0].diff_base_byte_range.start, end: diff.diff_snapshot[0].pending_hunks[last].diff_base_byte_range.end }
	diff.diff_snapshot[0].pending_hunks = []PendingHunk{}
	events.events << DiffEvent{ kind: .diff_changed, change: DiffChanged{ changed_range: changed, base_text_changed_range: base, extended_range: changed } }
}

pub fn diff_set_pending_hunks(mut diff BufferDiff, hunks &PendingHunks, buffer &TextSnapshot, mut events EventQueue) {
	if hunks.values.len == 0 || diff.diff_snapshot.len == 0 { return }
	old := PendingHunks{ values: diff.diff_snapshot[0].pending_hunks.clone() }
	mut next := []PendingHunk{}
	mut old_index := 0
	mut change := DiffChanged{}
	for hunk in hunks.values {
		for old_index < old.values.len && anchor_cmp(buffer, old.values[old_index].buffer_range.end, hunk.buffer_range.start) < 0 {
			next << old.values[old_index].clone()
			old_index++
		}
		for old_index < old.values.len && anchor_cmp(buffer, old.values[old_index].buffer_range.start, hunk.buffer_range.end) <= 0 {
			extend_change(mut change, old.values[old_index].buffer_range, old.values[old_index].diff_base_byte_range, buffer)
			old_index++
		}
		extend_change(mut change, hunk.buffer_range, hunk.diff_base_byte_range, buffer)
		next << hunk.clone()
	}
	for old_index < old.values.len {
		next << old.values[old_index].clone()
		old_index++
	}
	diff.diff_snapshot[0].pending_hunks = next
	if change.changed_range != none {
		events.events << DiffEvent{ kind: .diff_changed, change: change }
	}
}

pub fn diff_mark_all_hunks_pending(mut diff BufferDiff, stage bool, buffer &TextSnapshot, api &NativeApi, mut events EventQueue) ! {
	snapshot := diff_snapshot(&diff, api)!
	hunks := snapshot_hunks(&snapshot, buffer)
	mut pending := PendingHunks{}
	for hunk in hunks.values {
		if (stage && hunk.secondary_status == .no_secondary_hunk) || (!stage && hunk.secondary_status == .has_secondary_hunk) {
			continue
		}
		pending.values << pending_hunk_new(hunk.buffer_range, hunk.diff_base_byte_range, buffer.version.clone(), .set_secondary_status, stage)
	}
	diff_set_pending_hunks(mut diff, &pending, buffer, mut events)
}

pub fn diff_suppress_all_hunks_pending(mut diff BufferDiff, buffer &TextSnapshot, api &NativeApi, mut events EventQueue) ! {
	snapshot := diff_snapshot(&diff, api)!
	hunks := snapshot_raw_hunks_intersecting_range(&snapshot, AnchorRange{ start: min_anchor(buffer.buffer_id), end: max_anchor(buffer.buffer_id) }, buffer)
	mut pending := PendingHunks{}
	for hunk in hunks.values {
		pending.values << pending_hunk_new(hunk.buffer_range, hunk.diff_base_byte_range, buffer.version.clone(), .suppress, false)
	}
	diff_set_pending_hunks(mut diff, &pending, buffer, mut events)
}

pub fn diff_unstage_staged_hunks(diff &BufferDiff, hunks &Hunks, index_buffer &TextSnapshot) IndexEdits {
	if diff.diff_snapshot.len == 0 { return IndexEdits{ present: true } }
	if !diff.diff_snapshot[0].base_text_exists { return IndexEdits{} }
	mut result := IndexEdits{ present: true }
	for hunk in hunks.values {
		result.edits << ReplacementEdit{ range: anchor_range_offsets(index_buffer, hunk.buffer_range), text: shared_text(text_slice(&diff.diff_snapshot[0].base_text, hunk.diff_base_byte_range)) }
	}
	stable_sort_index_edits(mut result)
	return result
}

pub fn diff_set_snapshot_with_secondary(mut diff BufferDiff, update DiffUpdate, secondary_change ?AnchorRange, clear_pending bool, mut events EventQueue) ?AnchorRange {
	events.debug_messages << 'set snapshot with secondary ${secondary_change}'
	buffer := &update.buffer_snapshot
	old := if diff.diff_snapshot.len == 1 {
		diff.diff_snapshot[0].clone()
	} else {
		DiffSnapshot{ base_text: update.base_text.clone(), buffer_snapshot: update.buffer_snapshot.clone() }
	}
	mut next := DiffSnapshot{ hunks: update.hunks.clone(), base_text: update.base_text.clone(), base_text_exists: update.base_text_exists, buffer_snapshot: update.buffer_snapshot.clone(), pending_hunks: old.pending_hunks.clone() }
	base_changed := old.base_text_exists != update.base_text_exists || (update.base_text_exists && (old.base_text.buffer_id != update.base_text.buffer_id || version_changed_since(&update.base_text.version, &old.base_text.version)))
	mut change := DiffChanged{}
	if !old.base_text_exists && !update.base_text_exists && diff.diff_snapshot.len == 1 {
		change = DiffChanged{}
	} else if old.base_text_exists && update.base_text_exists {
		new_hunks := InternalHunks{ values: update.hunks.clone() }
		old_hunks := InternalHunks{ values: old.hunks.clone() }
		change = compare_hunks(&new_hunks, &old_hunks, &old.buffer_snapshot, buffer, &old.base_text, &update.base_text)
	} else {
		full := AnchorRange{ start: min_anchor(diff.buffer_id), end: max_anchor(diff.buffer_id) }
		change = DiffChanged{ changed_range: full, base_text_changed_range: ByteRange{ end: text_len(&update.base_text) }, extended_range: full }
	}
	if base_changed || clear_pending {
		if old.pending_hunks.len > 0 {
			last := old.pending_hunks.len - 1
			extend_change(mut change, AnchorRange{ start: old.pending_hunks[0].buffer_range.start, end: old.pending_hunks[last].buffer_range.end }, ByteRange{ start: old.pending_hunks[0].diff_base_byte_range.start, end: old.pending_hunks[last].diff_base_byte_range.end }, buffer)
		}
		next.pending_hunks = []PendingHunk{}
	}
	if secondary := secondary_change {
		covered := snapshot_range_to_hunk_range(&old, secondary, buffer)
		if covered_buffer := covered.buffer {
			if covered_base := covered.base {
				extend_change(mut change, covered_buffer, covered_base, buffer)
			}
		}
	}
	diff.diff_snapshot = [next]
	diff.buffer_snapshot = update.buffer_snapshot.clone()
	change.base_text_changed = base_changed
	if base_changed { events.events << DiffEvent{ kind: .base_text_changed } }
	events.events << DiffEvent{ kind: .diff_changed, change: change }
	if changed := change.changed_range { return copy_anchor_range(changed) }
	return none
}

pub fn diff_set_snapshot(mut diff BufferDiff, update DiffUpdate, mut events EventQueue) ?AnchorRange {
	return diff_set_snapshot_with_secondary(mut diff, update, none, false, mut events)
}
