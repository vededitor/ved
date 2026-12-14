// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

pub struct DiffEvent {
pub:
	base_text_changed       bool
	changed_range           ?TextAnchorRange
	extended_range          ?TextAnchorRange
	base_text_changed_range ?OffsetRange
}

pub fn (state &DiffState) snapshot(id u64, cx &Runtime) DiffStateSnapshot {
	diff := cx.diff_snapshot(state.diff.id) or { panic('missing native diff snapshot') }
	mut main := ?BufferSnapshot(none)
	if handle := state.main_buffer {
		if buffer := cx.buffer_snapshot(handle.id) { main = buffer.clone() }
	}
	return DiffStateSnapshot{ buffer_id: id, diff: diff.clone(), main_buffer: main }
}

pub fn new_diff_state(id u64, owner WeakHandle, main_buffer ?u64, mut cx Runtime) DiffState {
	handle := cx.retain(id, .diff)
	mut main := ?StrongHandle(none)
	mut weak := ?WeakHandle(none)
	if buffer_id := main_buffer {
		retained := cx.retain(buffer_id, .buffer)
		weak = retained.downgrade()
		main = retained
	}
	subscription := cx.observe(&owner, &handle, true, main_buffer != none, weak)
	return DiffState{ diff: handle, main_buffer: main, subscription: subscription }
}

pub fn (mut buffer MultiBuffer) observe_diff_event(subscription_id u64, event DiffEvent, mut cx Runtime) {
	if subscription_id !in cx.observers { return }
	observer := cx.observers[subscription_id].clone()
	if !observer.diff || observer.owner.id != buffer.id || !cx.owner_alive(&observer.owner) || event.base_text_changed {
		return
	}
	if observer.inverted {
		if weak := observer.main_buffer {
			main := cx.upgrade(&weak) or { return }
			buffer.inverted_buffer_diff_changed(observer.target.id, main.id, event.base_text_changed_range, mut cx)
			cx.release(main)
		} else {
			return
		}
	} else {
		range := if buffer.snapshot_state.use_extended_diff_range {
			event.extended_range
		} else {
			event.changed_range
		}
		buffer.buffer_diff_changed(observer.target.id, range, mut cx)
	}
	cx.emit(Event{ kind: .buffer_diff_changed })
}

pub fn (mut buffer MultiBuffer) buffer_diff_changed(diff_id u64, range ?TextAnchorRange, mut cx Runtime) {
	native := cx.diff_snapshot(diff_id) or { return }
	diff := native.clone()
	id := diff.buffer_id
	if id !in buffer.buffers { return }
	buffer.sync(mut cx)
	path := buffer.snapshot_state.path_for_buffer(id) or { return }
	mut base_changed := true
	if index := find_diff_state(buffer.snapshot_state.diffs, id) {
		old := &buffer.snapshot_state.diffs[index].diff.base_text
		base_changed = old.id != diff.base_text.id || old.version != diff.base_text.version
	}
	insert_diff_state(mut buffer.snapshot_state.diffs, DiffStateSnapshot{ buffer_id: id, diff: diff.clone() })
	changed := range or { return }
	snapshot := cx.buffer_snapshot(id) or { return }
	excerpt_edits := buffer.snapshot_state.excerpt_edits_for_diff_change(path.clone(), changed.to_offset(snapshot))
	edits := sync_diff_transforms(mut buffer.snapshot_state, excerpt_edits, DiffChangeKind{ kind: .diff_updated, base_changed: base_changed })
	buffer.publish(edits, mut cx)
	cx.emit(Event{ kind: .edited, source: .user })
}

pub fn (mut buffer MultiBuffer) inverted_buffer_diff_changed(diff_id u64, main_buffer_id u64, range ?OffsetRange, mut cx Runtime) {
	buffer.sync(mut cx)
	native := cx.diff_snapshot(diff_id) or { return }
	diff := native.clone()
	id := diff.base_text.id
	path := buffer.snapshot_state.path_for_buffer(id) or { return }
	main := cx.buffer_snapshot(main_buffer_id) or { return }
	insert_diff_state(mut buffer.snapshot_state.diffs, DiffStateSnapshot{ buffer_id: id, diff: diff.clone(), main_buffer: main.clone() })
	changed := range or { return }
	excerpt_edits := buffer.snapshot_state.excerpt_edits_for_diff_change(path.clone(), changed)
	edits := sync_diff_transforms(mut buffer.snapshot_state, excerpt_edits, DiffChangeKind{ kind: .diff_updated })
	buffer.publish(edits, mut cx)
	cx.emit(Event{ kind: .edited, source: .user })
}

fn (mut buffer MultiBuffer) replace_diff(id u64, state DiffState, mut cx Runtime) {
	if old := borrow_diff_state(&buffer.diffs, id) {
		cx.observers.delete(old.subscription)
	}
	buffer.diffs[id] = state
}

pub fn (mut buffer MultiBuffer) add_diff(diff_id u64, mut cx Runtime) {
	diff := cx.diff_snapshot(diff_id) or { panic('missing diff snapshot') }
	id := diff.buffer_id
	if existing := borrow_diff_state(&buffer.diffs, id) {
		if existing.diff.id == diff_id { return }
	}
	buffer.buffer_diff_changed(diff_id, TextAnchorRange{ start: TextAnchor{ buffer_id: id, kind: .min }, end: TextAnchor{ buffer_id: id, kind: .max, bias: .right } }, mut cx)
	state := new_diff_state(diff_id, buffer.weak(&cx), none, mut cx)
	buffer.replace_diff(id, state, mut cx)
}

pub fn (mut buffer MultiBuffer) add_inverted_diff(diff_id u64, main_buffer_id u64, mut cx Runtime) {
	diff := cx.diff_snapshot(diff_id) or { panic('missing diff snapshot') }
	id := diff.base_text.id
	range := OffsetRange{ end: diff.base_text.len() }
	buffer.snapshot_state.has_inverted_diff = true
	buffer.inverted_buffer_diff_changed(diff_id, main_buffer_id, range, mut cx)
	state := new_diff_state(diff_id, buffer.weak(&cx), main_buffer_id, mut cx)
	buffer.replace_diff(id, state, mut cx)
}

pub fn (buffer &MultiBuffer) diff_for(id u64, mut cx Runtime) ?StrongHandle {
	state := borrow_diff_state(&buffer.diffs, id) or { return none }
	return cx.retain(state.diff.id, .diff)
}

pub fn (snapshot &MultiBufferSnapshot) has_diff_hunks() bool {
	for diff in snapshot.diffs { if diff.diff.hunks.len > 0 { return true } }
	return false
}

struct HunkPayload implements IClone {
	hunk     DiffHunk
	inverted bool
}

pub fn (snapshot &MultiBufferSnapshot) diff_hunks() []MultiBufferDiffHunk {
	return snapshot.diff_hunks_in_range(OffsetRange{ end: snapshot.len() })
}

pub fn (snapshot &MultiBufferSnapshot) diff_hunks_in_range(query OffsetRange) []MultiBufferDiffHunk {
	metadata := snapshot.lift_buffer_metadata[HunkPayload](query, fn [snapshot] (buffer &BufferSnapshot, range OffsetRange) []Ranged[HunkPayload] {
		mut result := []Ranged[HunkPayload]{}
		index := find_diff_state(snapshot.diffs, buffer.id) or { return result }
		diff := &snapshot.diffs[index]
		inverted := diff.main_buffer != none
		for hunk in diff.hunks_intersecting_range(range, buffer, inverted) {
			if hunk.is_created_file() && !snapshot.all_diff_hunks_expanded { continue }
			hunk_range := if inverted {
				hunk.diff_base_byte_range
			} else {
				OffsetRange{ start: buffer.point_to_offset(hunk.range.start), end: buffer.point_to_offset(hunk.range.end) }
			}
			result << Ranged[HunkPayload]{ range: hunk_range, value: HunkPayload{ hunk: hunk.clone(), inverted: inverted } }
		}
		return result
	})
	mut result := []MultiBufferDiffHunk{}
	for item in metadata {
		hunk := &item.value.hunk
		inverted := item.value.inverted
		excerpt := &snapshot.excerpts[item.excerpt_index]
		buffer := excerpt.buffer_snapshot(snapshot)
		if item.range.start != item.range.end && item.range.end == query.start && !hunk.range.is_empty() {
			continue
		}
		start := snapshot.offset_to_point(item.range.start)
		end := snapshot.offset_to_point(item.range.end)
		end_row := end.row + int(end.column != 0)
		mut words := []OffsetRange{}
		if hunk.base_word_diffs.len > 0 || hunk.buffer_word_diffs.len > 0 {
			hunk_start := if inverted {
				anchor_in_buffer(excerpt.path_key_index, buffer.anchor_after(hunk.diff_base_byte_range.start)).to_offset(snapshot)
			} else {
				anchor_in_buffer(excerpt.path_key_index, hunk.buffer_range.start).to_offset(snapshot)
			}
			mut has_deleted := false
			if !inverted {
				index := snapshot.transform_seek(DimensionValue{ offset: hunk_start }, .right, false)
				if index < snapshot.diff_transforms.len {
					transform := snapshot.diff_transforms[index]
					has_deleted = transform.kind == .deleted_hunk && transform.buffer_id == buffer.id && transform.deleted_hunk_info.hunk_start_anchor == hunk.buffer_range.start
				}
			}
			if has_deleted || inverted {
				for word in hunk.base_word_diffs {
					words << OffsetRange{ start: hunk_start + word.start, end: hunk_start + word.end }
				}
			}
			if !inverted {
				for word in hunk.buffer_word_diffs {
					words << anchor_range_in_buffer(excerpt.path_key_index, word).to_offset(snapshot)
				}
			}
		}
		buffer_range := if inverted {
			TextAnchorRange{ start: buffer.anchor_after(hunk.diff_base_byte_range.start), end: buffer.anchor_before(hunk.diff_base_byte_range.end) }
		} else {
			hunk.buffer_range
		}
		kind := if hunk.buffer_range.start == hunk.buffer_range.end {
			DiffStatusKind.deleted
		} else if hunk.diff_base_byte_range.is_empty() {
			DiffStatusKind.added
		} else {
			DiffStatusKind.modified
		}
		result << MultiBufferDiffHunk{ row_range: OffsetRange{ start: start.row, end: end_row }, buffer_id: buffer.id, buffer_range: buffer_range, diff_base_byte_range: hunk.diff_base_byte_range, status: DiffHunkStatus{ kind: kind, secondary: hunk.secondary_status }, word_diffs: words, excerpt_range: excerpt.range, multi_buffer_range: anchor_range_in_buffer(excerpt.path_key_index, buffer_range) }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) diff_hunk_before(position int) ?int {
	mut cursor := snapshot.cursor()
	cursor.seek(position)
	cursor.seek_to_start_of_current_excerpt()
	first := cursor.excerpt()?
	buffer := first.buffer_snapshot(snapshot)
	current_anchor := snapshot.anchor_before(position)
	current := if current_anchor.kind == .min {
		0
	} else {
		current_anchor.text_anchor.to_offset(buffer)
	}
	mut first_excerpt := true
	for {
		excerpt := cursor.excerpt()?
		native := excerpt.buffer_snapshot(snapshot)
		if index := find_diff_state(snapshot.diffs, excerpt.buffer_id) {
			diff := &snapshot.diffs[index]
			range := excerpt.range.context.to_offset(native)
			inverted := diff.main_buffer != none
			mut hunks := diff.hunks_intersecting_range(range, native, inverted)
			hunks.reverse_in_place()
			for hunk in hunks {
				hunk_range := if inverted {
					hunk.diff_base_byte_range
				} else {
					hunk.buffer_range.to_offset(native)
				}
				if first_excerpt && hunk_range.end >= current { continue }
				anchor := if inverted {
					native.anchor_after(hunk.diff_base_byte_range.start)
				} else {
					hunk.buffer_range.start
				}
				return anchor_in_buffer(excerpt.path_key_index, anchor).to_point(snapshot).row
			}
		}
		first_excerpt = false
		cursor.prev_excerpt()
	}
	return none
}

pub fn (buffer &MultiBuffer) single_hunk_is_expanded(range AnchorRange) bool {
	offsets := range.to_offset(&buffer.snapshot_state)
	mut index := buffer.snapshot_state.transform_seek(DimensionValue{ offset: offsets.start }, .left, false)
	for index < buffer.snapshot_state.diff_transforms.len {
		start := buffer.snapshot_state.transform_prefix(index).output.len
		if start >= offsets.end && start > offsets.start { break }
		if buffer.snapshot_state.diff_transforms[index].hunk_info() != none { return true }
		index++
	}
	return false
}

pub fn (buffer &MultiBuffer) has_expanded_diff_hunks_in_ranges(ranges []AnchorRange) bool {
	for range in ranges {
		point := range.to_point(&buffer.snapshot_state)
		start := buffer.snapshot_state.point_to_offset(Point{ row: point.start.row })
		end := int_min(buffer.snapshot_state.point_to_offset(Point{ row: point.end.row + 1 }) + 1, buffer.snapshot_state.len())
		mut index := buffer.snapshot_state.transform_seek(DimensionValue{ offset: start }, .right, false)
		for index < buffer.snapshot_state.diff_transforms.len {
			if buffer.snapshot_state.transform_prefix(index).output.len >= end { break }
			if buffer.snapshot_state.diff_transforms[index].hunk_info() != none { return true }
			index++
		}
	}
	return false
}

pub fn (buffer &MultiBuffer) has_multiple_hunks() bool {
	return buffer.snapshot_state.diff_hunks().len > 1
}

pub fn (mut buffer MultiBuffer) expand_or_collapse_diff_hunks_inner(ranges []ExpandRange, expand bool, mut cx Runtime) []TextEdit {
	if buffer.snapshot_state.all_diff_hunks_expanded && !expand { return []TextEdit{} }
	buffer.sync(mut cx)
	mut edits := []TextEdit{}
	mut last_row := ?int(none)
	for range in ranges {
		query := OffsetRange{ start: buffer.snapshot_state.point_to_offset(range.range.start), end: buffer.snapshot_state.point_to_offset(range.range.end) }
		for hunk in buffer.snapshot_state.diff_hunks_in_range(query) {
			if end := range.end_anchor {
				if hunk_end := buffer.snapshot_state.anchor_in_excerpt(hunk.excerpt_range.context.end) {
					if hunk_end.cmp(end, &buffer.snapshot_state) > 0 { continue }
				}
			}
			if excerpt_start := buffer.snapshot_state.anchor_in_excerpt(hunk.excerpt_range.context.start) {
				if hunk.multi_buffer_range.start.to_point(&buffer.snapshot_state).lt(excerpt_start.to_point(&buffer.snapshot_state)) {
					continue
				}
			}
			if previous := last_row {
				if previous >= hunk.row_range.start { continue }
			}
			mut start := buffer.snapshot_state.excerpt_offset_for_anchor(hunk.multi_buffer_range.start)
			mut end := buffer.snapshot_state.excerpt_offset_for_anchor(hunk.multi_buffer_range.end)
			if excerpt_end := buffer.snapshot_state.anchor_in_excerpt(hunk.excerpt_range.context.end) {
				boundary := buffer.snapshot_state.excerpt_offset_for_anchor(excerpt_end)
				start = int_min(start, boundary)
				end = int_min(end, boundary)
			}
			last_row = hunk.row_range.start
			offsets := OffsetRange{ start: start, end: end }
			edits << TextEdit{ old: offsets, new: offsets }
		}
	}
	return sync_diff_transforms(mut buffer.snapshot_state, edits, DiffChangeKind{ kind: .expand_or_collapse_hunks, expand: expand })
}

pub fn (mut buffer MultiBuffer) expand_or_collapse_diff_hunks(ranges []AnchorRange, expand bool, mut cx Runtime) {
	snapshot := buffer.snapshot_state.clone()
	mut expanded := []ExpandRange{}
	for range in ranges {
		end_range := OffsetRange{ start: range.end.to_offset(&snapshot), end: range.end.to_offset(&snapshot) }
		mut end_anchor := ?Anchor(none)
		if excerpt := snapshot.excerpt_containing(end_range) {
			end_anchor = snapshot.anchor_in_excerpt(excerpt.range.context.end)
		}
		points := range.to_point(&snapshot)
		peek_end := if points.end.row < snapshot.max_row() {
			Point{ row: points.end.row + 1 }
		} else {
			points.end
		}
		expanded << ExpandRange{ range: PointRange{ start: points.start, end: peek_end }, end_anchor: end_anchor }
	}
	edits := buffer.expand_or_collapse_diff_hunks_inner(expanded, expand, mut cx)
	buffer.publish(edits, mut cx)
	cx.emit(Event{ kind: .diff_hunks_toggled })
	cx.emit(Event{ kind: .edited, source: .user })
}

pub fn (mut buffer MultiBuffer) expand_diff_hunks(ranges []AnchorRange, mut cx Runtime) {
	buffer.expand_or_collapse_diff_hunks(ranges, true, mut cx)
}

pub fn (mut buffer MultiBuffer) collapse_diff_hunks(ranges []AnchorRange, mut cx Runtime) {
	buffer.expand_or_collapse_diff_hunks(ranges, false, mut cx)
}

pub fn (mut buffer MultiBuffer) set_all_diff_hunks_expanded(mut cx Runtime) {
	buffer.snapshot_state.all_diff_hunks_expanded = true
	buffer.expand_or_collapse_diff_hunks([AnchorRange{ start: anchor_min(), end: anchor_max() }], true, mut cx)
}

pub fn (mut buffer MultiBuffer) set_all_diff_hunks_collapsed(mut cx Runtime) {
	buffer.snapshot_state.all_diff_hunks_expanded = false
	buffer.expand_or_collapse_diff_hunks([AnchorRange{ start: anchor_min(), end: anchor_max() }], false, mut cx)
}

pub fn (buffer &MultiBuffer) all_diff_hunks_expanded() bool {
	return buffer.snapshot_state.all_diff_hunks_expanded
}

pub fn (mut buffer MultiBuffer) set_show_deleted_hunks(show bool, mut cx Runtime) {
	buffer.snapshot_state.show_deleted_hunks = show
	buffer.sync(mut cx)
	old_len := buffer.snapshot_state.len()
	buffer.expand_or_collapse_diff_hunks_inner([ExpandRange{ range: PointRange{ end: point_max() } }], true, mut cx)
	new_len := buffer.snapshot_state.len()
	buffer.publish([TextEdit{ old: OffsetRange{ end: old_len }, new: OffsetRange{ end: new_len } }], mut cx)
	cx.emit(Event{ kind: .diff_hunks_toggled })
	cx.emit(Event{ kind: .edited, source: .user })
}

pub fn (mut buffer MultiBuffer) set_use_extended_diff_range(use_extended bool) {
	buffer.snapshot_state.use_extended_diff_range = use_extended
}

pub fn (mut buffer MultiBuffer) toggle_single_diff_hunk(range AnchorRange, mut cx Runtime) {
	buffer.sync(mut cx)
	mut end_anchor := ?Anchor(none)
	end := range.end.to_offset(&buffer.snapshot_state)
	if excerpt := buffer.snapshot_state.excerpt_containing(OffsetRange{ start: end, end: end }) {
		end_anchor = buffer.snapshot_state.anchor_in_excerpt(excerpt.range.context.end)
	}
	points := range.to_point(&buffer.snapshot_state)
	expand := !buffer.single_hunk_is_expanded(range)
	edits := buffer.expand_or_collapse_diff_hunks_inner([ExpandRange{ range: points, end_anchor: end_anchor }], expand, mut cx)
	buffer.publish(edits, mut cx)
	cx.emit(Event{ kind: .diff_hunks_toggled })
	cx.emit(Event{ kind: .edited, source: .user })
}
