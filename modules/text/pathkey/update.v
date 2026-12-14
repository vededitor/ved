// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

import sync.arc

pub fn (mut model MultiBuffer) update_path_excerpts(path_key PathKey, buffer arc.Arc[BufferSnapshot],
	snapshot &BufferSnapshot, to_insert &[]ExcerptRange[TextAnchor]) bool {
	inserted := model.update_path_excerpts_borrowed(&path_key, &buffer, snapshot, to_insert)
	drop_owned(path_key)
	drop_owned(buffer)
	return inserted
}

fn (mut model MultiBuffer) update_path_excerpts_borrowed(path_key &PathKey, buffer &arc.Arc[BufferSnapshot],
	snapshot &BufferSnapshot, to_insert &[]ExcerptRange[TextAnchor]) bool {
	path_index := model.get_or_create_path_key_index(path_key)
	if state := model.buffers[snapshot.id] {
		if !state.path.equals(path_key) { model.remove_excerpts(state.path.clone()) }
	}
	if to_insert.len == 0 {
		model.remove_excerpts(path_key.clone())
		return false
	}
	assert model.transaction_depth == 0
	model.sync_mut()
	buffer_id := snapshot.id
	old := model.excerpts.clone()
	new_ranges := to_insert.clone()
	mut builder := ExcerptBuilder{}
	mut patch := []Edit{}
	mut inserted := false
	mut oi := 0
	mut ni := 0
	mut old_position := 0
	for oi < old.len && old[oi].path_key.compare(path_key) < 0 {
		builder.push(old[oi].clone())
		old_position += old[oi].len()
		oi++
	}
	// Handle a path key previously associated with another buffer by removing
	// its excerpts, live buffer state, snapshot state and both diff states.
	if oi < old.len && old[oi].path_key.equals(path_key) && old[oi].buffer_id != buffer_id {
		old_id := old[oi].buffer_id
		model.forget_buffer(old_id)
		before := old_position
		for oi < old.len && old[oi].path_key.equals(path_key) {
			old_position += old[oi].len()
			oi++
		}
		patch_push(mut patch, Edit{ old: Range[int]{ start: before, end: old_position }, new: Range[int]{ start: builder.size, end: builder.size } })
		model.events << Event{ kind: .buffers_removed, buffer_ids: [old_id] }
	}
	mut primary_ranges_changed := false
	for oi < old.len && old[oi].path_key.equals(path_key) {
		assert old[oi].buffer_id == buffer_id
		if ni >= to_insert.len { break }
		next_range := (*to_insert)[ni]
		anchors_match := old[oi].range.context == next_range.context
		if anchors_match || offset_range(snapshot, old[oi].range.context) == offset_range(snapshot, next_range.context) {
			before := builder.size
			if builder.ensure_separator() {
				patch_push(mut patch, Edit{ old: Range[int]{ start: old_position, end: old_position }, new: Range[int]{ start: before, end: before + 1 } })
			}
			primary_ranges_changed = primary_ranges_changed || (old[oi].range.primary != next_range.primary
				&& offset_range(snapshot, old[oi].range.primary) != offset_range(snapshot, next_range.primary))
			if anchors_match {
				mut reused := old[oi].clone()
				if reused.range.primary != next_range.primary {
					reused.range.primary = next_range.primary
				}
				builder.push(reused)
			} else {
				context := offset_range(snapshot, next_range.context)
				new_start := builder.size
				text_len := context.end - context.start
				first, last := boundary_char_lengths(snapshot, context.start, context.end)
				for range in [Range[int]{ end: first },
					Range[int]{ start: text_len - last, end: text_len }] {
					patch_push_maybe_empty(mut patch, Edit{
						old: Range[int]{ start: old_position + range.start, end: old_position + range.end }
						new: Range[int]{ start: new_start + range.start, end: new_start + range.end }
					})
				}
				builder.push(new_excerpt(path_key.clone(), path_index, snapshot, next_range, old[oi].has_trailing_newline))
			}
			ni++
			old_position += old[oi].len()
			oi++
			continue
		}
		if snapshot.compare_anchors(old[oi].range.context.start, next_range.context.start) <= 0 {
			// Remove old excerpt.
			before := old_position
			old_position += old[oi].len()
			oi++
			patch_push(mut patch, Edit{ old: Range[int]{ start: before, end: old_position }, new: Range[int]{ start: builder.size, end: builder.size } })
		} else {
			// Insert new excerpt.
			inserted = true
			before := builder.size
			builder.ensure_separator()
			builder.push(new_excerpt(path_key.clone(), path_index, snapshot, next_range, false))
			ni++
			patch_push_maybe_empty(mut patch, Edit{ old: Range[int]{ start: old_position, end: old_position }, new: Range[int]{ start: before, end: builder.size } })
		}
	}
	// Remove any further trailing excerpts.
	mut before := old_position
	for oi < old.len && old[oi].path_key.equals(path_key) {
		old_position += old[oi].len()
		oi++
	}
	// If the previous final excerpt was removed, strip the new final separator.
	if oi == old.len && ni == to_insert.len && builder.remove_separator() {
		assert before > 0
		before--
	}
	patch_push(mut patch, Edit{ old: Range[int]{ start: before, end: old_position }, new: Range[int]{ start: builder.size, end: builder.size } })
	for ni < to_insert.len {
		inserted = true
		start := builder.size
		builder.ensure_separator()
		builder.push(new_excerpt(path_key.clone(), path_index, snapshot, (*to_insert)[ni], false))
		ni++
		patch_push_maybe_empty(mut patch, Edit{ old: Range[int]{ start: old_position, end: old_position }, new: Range[int]{ start: start, end: builder.size } })
	}
	changed_trailing := oi == old.len
	if !changed_trailing {
		start := builder.size
		if builder.ensure_separator() {
			patch_push(mut patch, Edit{ old: Range[int]{ start: old_position, end: old_position }, new: Range[int]{ start: start, end: start + 1 } })
		}
	}
	for oi < old.len {
		builder.push(old[oi].clone())
		oi++
	}
	widened := include_preceding_separators(&old, &builder.items, patch)
	model.excerpts = builder.items
	is_new_buffer := buffer_id !in model.buffers
	model.buffers[buffer_id] = BufferState{ path: path_key.clone(), path_index: path_index, snapshot: buffer.clone(), status: snapshot.status }
	if is_new_buffer {
		model.changed_buffers[buffer_id] = true
		// Typed GPUI observer/subscription registration adapters.
		model.observed_buffers[buffer_id] = true
		model.subscribed_buffers[buffer_id] = true
	}
	if changed_trailing { model.trailing_excerpt_update_count++ }
	edits := model.diff_transform(widened)
	if edits.len > 0 {
		model.publish(edits)
		model.events << Event{ kind: .edited }
		model.events << Event{ kind: .buffer_ranges_updated, buffer_ids: [buffer_id], buffer_handles: [buffer.clone()], path: [path_key.clone()], ranges: new_ranges }
		model.notifications++
	} else if primary_ranges_changed {
		model.events << Event{ kind: .buffer_ranges_updated, buffer_ids: [buffer_id], buffer_handles: [buffer.clone()], path: [path_key.clone()], ranges: new_ranges }
		model.notifications++
		drop_owned(edits)
	} else {
		drop_owned(edits)
		drop_owned(new_ranges)
	}
	drop_owned(old)
	return inserted
}

fn include_preceding_separators(old_excerpts &[]Excerpt, new_excerpts &[]Excerpt, edits []Edit) []Edit {
	mut widened := []Edit{}
	for item in edits {
		mut edit := item
		if follows_separator(old_excerpts, edit.old.start) && follows_separator(new_excerpts, edit.new.start) {
			edit.old.start--
			edit.new.start--
		}
		patch_push_maybe_empty(mut widened, edit)
	}
	drop_owned(edits)
	return widened
}

fn follows_separator(excerpts &[]Excerpt, offset int) bool {
	mut end := 0
	for excerpt in excerpts {
		end += excerpt.len()
		if end >= offset { return end == offset && excerpt.has_trailing_newline }
	}
	return false
}
