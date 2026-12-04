// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

pub struct PathGroup implements Owned, IClone {
pub mut:
	path PathKey
	span Range[int]
}

pub struct GroupedRanges implements Owned {
pub:
	groups []PathGroup
}

pub fn (model &MultiBuffer) ranges_grouped_by_excerpt_path(ranges &[]Range[Anchor]) GroupedRanges {
	for range in ranges {
		assert range.start.kind == .excerpt, 'ranges must start with excerpt anchors, Min/Max starts stall the grouping'
	}
	mut grouped := []PathGroup{}
	mut next := 0
	for excerpt in &model.excerpts {
		for next < ranges.len {
			anchor := (*ranges)[next].start
			if anchor.kind == .excerpt && anchor.path != excerpt.path_key_index && anchor.path >= 0
				&& anchor.path < model.path_keys.len && model.path_keys[anchor.path].compare(&excerpt.path_key) < 0 {
				next++
			} else {
				break
			}
		}
		same := grouped.len > 0 && grouped.last().path.equals(&excerpt.path_key)
		span_start := if same { grouped.last().span.start } else { next }
		for next < ranges.len && (*ranges)[next].start.kind == .excerpt && (*ranges)[next].start.path == excerpt.path_key_index {
			next++
		}
		if same {
			grouped[grouped.len - 1].span.end = next
		} else {
			grouped << PathGroup{ path: excerpt.path_key.clone(), span: Range[int]{ start: span_start, end: next } }
		}
	}
	return GroupedRanges{ groups: grouped }
}

pub fn (mut model MultiBuffer) remove_excerpts_for_buffer(buffer_id u64) {
	model.sync_mut()
	if state := model.buffers[buffer_id] { model.remove_excerpts(state.path.clone()) }
}

pub fn (mut model MultiBuffer) remove_excerpts_for_paths(paths []PathKey) {
	for i in 1 .. paths.len {
		assert paths[i - 1].compare(&paths[i]) <= 0, 'paths must be in ascending order'
	}
	assert model.transaction_depth == 0
	model.sync_mut()
	old := model.excerpts.clone()
	old_len := total_len(&old)
	mut builder := ExcerptBuilder{}
	mut edits := []Edit{}
	mut removed := []u64{}
	mut oi := 0
	mut old_position := 0
	for path in &paths {
		for oi < old.len && old[oi].path_key.compare(path) < 0 {
			builder.push(old[oi].clone())
			old_position += old[oi].len()
			oi++
		}
		if oi == old.len { break }
		if !old[oi].path_key.equals(path) { continue }
		removed << old[oi].buffer_id
		start := old_position
		for oi < old.len && old[oi].path_key.equals(path) {
			old_position += old[oi].len()
			oi++
		}
		if edits.len > 0 && edits.last().old.end == start {
			edits[edits.len - 1].old.end = old_position
		} else {
			edits << Edit{ old: Range[int]{ start: start, end: old_position }, new: Range[int]{ start: builder.size, end: builder.size } }
		}
	}
	changed_trailing := oi == old.len && edits.len > 0 && edits.last().old.end == old_len
	for oi < old.len {
		builder.push(old[oi].clone())
		oi++
	}
	if removed.len == 0 {
		drop_owned(old)
		drop_owned(paths)
		drop_owned(builder)
		drop_owned(edits)
		drop_owned(removed)
		return
	}
	for id in removed { model.forget_buffer(id) }
	model.events << Event{ kind: .buffers_removed, buffer_ids: removed }
	if changed_trailing {
		model.trailing_excerpt_update_count++
		if builder.remove_separator() && edits.len > 0 {
			last := edits.len - 1
			assert edits[last].old.start > 0 && edits[last].new.start > 0
			edits[last].old.start--
			edits[last].new.start--
			edits[last].new.end = edits[last].new.start
		}
	}
	widened := include_preceding_separators(&old, &builder.items, edits)
	model.excerpts = builder.items
	model.publish(model.diff_transform(widened))
	model.events << Event{ kind: .edited }
	model.notifications++
	drop_owned(old)
	drop_owned(paths)
}

pub fn (mut model MultiBuffer) remove_excerpts(path PathKey) {
	assert model.transaction_depth == 0
	model.sync_mut()
	old := model.excerpts.clone()
	mut builder := ExcerptBuilder{}
	mut oi := 0
	mut old_position := 0
	for oi < old.len && old[oi].path_key.compare(&path) < 0 {
		builder.push(old[oi].clone())
		old_position += old[oi].len()
		oi++
	}
	mut edit_start := old_position
	mut buffer_id := ?u64(none)
	if oi < old.len && old[oi].path_key.equals(&path) { buffer_id = old[oi].buffer_id }
	for oi < old.len && old[oi].path_key.equals(&path) {
		old_position += old[oi].len()
		oi++
	}
	edit_end := old_position
	changed_trailing := oi == old.len
	for oi < old.len {
		builder.push(old[oi].clone())
		oi++
	}
	if id := buffer_id {
		model.forget_buffer(id)
		model.events << Event{ kind: .buffers_removed, buffer_ids: [id] }
	}
	if changed_trailing {
		model.trailing_excerpt_update_count++
		if builder.remove_separator() {
			assert edit_start > 0
			edit_start--
		}
	}
	edits := [Edit{ old: Range[int]{ start: edit_start, end: edit_end }, new: Range[int]{ start: edit_start, end: edit_start } }]
	widened := include_preceding_separators(&old, &builder.items, edits)
	model.excerpts = builder.items
	model.publish(model.diff_transform(widened))
	model.events << Event{ kind: .edited }
	model.notifications++
	drop_owned(old)
	drop_owned(path)
}
