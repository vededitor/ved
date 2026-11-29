// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

fn add_buffer_edit(mut by_buffer map[u64][]BufferEdit, id u64, edit BufferEdit) {
	mut values := clone_buffer_edits(&by_buffer, id)
	values << edit.clone()
	by_buffer[id] = values
}

fn clone_buffer_edits(by_buffer &map[u64][]BufferEdit, id u64) []BufferEdit {
	if values := by_buffer[id] { return values.clone() }
	return []BufferEdit{}
}

fn clone_buffer_selections(by_buffer &map[u64][]BufferSelection, id u64) []BufferSelection {
	if values := by_buffer[id] { return values.clone() }
	return []BufferSelection{}
}

pub fn convert_edits_to_buffer_edits(edits []EditInput, snapshot &MultiBufferSnapshot, indent_columns []?int) map[u64][]BufferEdit {
	mut result := map[u64][]BufferEdit{}
	mut cursor := snapshot.cursor()
	for index, edit in edits {
		column := if index < indent_columns.len { indent_columns[index] } else { ?int(none) }
		cursor.seek(edit.range.start)
		mut start := cursor.region() or { panic('start offset out of bounds') }
		if !start.is_main_buffer {
			cursor.next()
			start = cursor.region() or { continue }
		}
		if edit.range.end < start.range.start { continue }
		if edit.range.end > start.range.end { cursor.seek_forward(edit.range.end) }
		mut end := cursor.region() or { panic('end offset out of bounds') }
		if !end.is_main_buffer {
			cursor.prev()
			end = cursor.region() or { continue }
		}
		if edit.range.start > end.range.end { continue }
		buffer_start := int_min(start.buffer_range.start + sat_sub(edit.range.start, start.range.start), start.buffer_range.end)
		buffer_end := int_min(end.buffer_range.start + sat_sub(edit.range.end, end.range.start), end.buffer_range.end)
		start_buffer := snapshot.region_buffer(start)
		end_buffer := snapshot.region_buffer(end)
		if snapshot.excerpts[start.excerpt_index].equals(snapshot.excerpts[end.excerpt_index]) {
			if start_buffer.capability == .read_write && start.is_main_buffer {
				add_buffer_edit(mut result, start_buffer.id, BufferEdit{ range: OffsetRange{ start: buffer_start, end: buffer_end }, new_text: edit.new_text.clone(), is_insertion: true, original_indent_column: column })
			}
		} else {
			if start_buffer.capability == .read_write && start.is_main_buffer {
				add_buffer_edit(mut result, start_buffer.id, BufferEdit{ range: OffsetRange{ start: buffer_start, end: start.buffer_range.end }, new_text: edit.new_text.clone(), is_insertion: true, original_indent_column: column })
			}
			if end_buffer.capability == .read_write && end.is_main_buffer {
				add_buffer_edit(mut result, end_buffer.id, BufferEdit{ range: OffsetRange{ start: end.buffer_range.start, end: buffer_end }, new_text: edit.new_text.clone(), original_indent_column: column })
			}
			cursor.seek(edit.range.start)
			cursor.next_excerpt()
			for {
				region := cursor.region() or { break }
				if snapshot.excerpts[region.excerpt_index].equals(snapshot.excerpts[end.excerpt_index]) {
					break
				}
				native := snapshot.region_buffer(region)
				if native.capability == .read_write && region.is_main_buffer {
					add_buffer_edit(mut result, native.id, BufferEdit{ range: region.buffer_range, new_text: edit.new_text.clone(), original_indent_column: column })
				}
				cursor.next_excerpt()
			}
		}
	}
	return result
}

pub fn (mut buffer MultiBuffer) edit(edits []EditInput, mode AutoindentMode, mut cx Runtime) ! {
	buffer.edit_internal(edits, mode, true, .preceding_line, mut cx)!
}

pub fn (mut buffer MultiBuffer) edit_before(edits []EditInput, mode AutoindentMode, mut cx Runtime) ! {
	buffer.edit_internal(edits, mode, true, .following_line, mut cx)!
}

pub fn (mut buffer MultiBuffer) edit_non_coalesce(edits []EditInput, mode AutoindentMode, mut cx Runtime) ! {
	buffer.edit_internal(edits, mode, false, .preceding_line, mut cx)!
}

pub fn (mut buffer MultiBuffer) edit_internal(edits []EditInput, mode AutoindentMode, coalesce bool, exclusion AutoIndentExclusion, mut cx Runtime) ! {
	if buffer.read_only() || buffer.buffers.len == 0 { return }
	buffer.sync(mut cx)
	mut normalized := []EditInput{}
	for edit in edits {
		assert edit.range.start >= 0 && edit.range.end >= 0 && edit.range.start <= buffer.snapshot_state.len() && edit.range.end <= buffer.snapshot_state.len()
		normalized << EditInput{ range: OffsetRange{ start: int_min(edit.range.start, edit.range.end), end: int_max(edit.range.start, edit.range.end) }, new_text: edit.new_text.clone() }
	}
	buffer.edit_internal_concrete(normalized, mode, coalesce, exclusion, mut cx)!
}

pub fn (mut buffer MultiBuffer) edit_internal_concrete(edits []EditInput, mode AutoindentMode, coalesce bool, exclusion AutoIndentExclusion, mut cx Runtime) ! {
	columns := if mode.kind == .block { mode.original_indent_columns.clone() } else { []?int{} }
	by_buffer := convert_edits_to_buffer_edits(edits, &buffer.snapshot_state, columns)
	mut ids := []u64{}
	for id, values in by_buffer {
		ids << id
		mut sorted := values.clone()
		sorted.sort_with_compare(fn (a &BufferEdit, b &BufferEdit) int {
			return compare_int(a.range.start, b.range.start)
		})
		native := cx.buffer_snapshot(id) or { return error('missing buffer ${id}') }
		mut insertions := []AnchoredEdit{}
		mut deletions := []AnchoredEdit{}
		mut insertion_columns := []?int{}
		mut index := 0
		for index < sorted.len {
			mut edit := sorted[index].clone()
			index++
			for index < sorted.len {
				next := sorted[index].clone()
				overlap := if coalesce {
					edit.range.end >= next.range.start
				} else {
					edit.range.end > next.range.start
				}
				if !overlap { break }
				edit.range.end = int_max(next.range.end, edit.range.end)
				edit.is_insertion = edit.is_insertion || next.is_insertion
				edit.new_text += next.new_text
				index++
			}
			range := TextAnchorRange{ start: native.anchor_before(edit.range.start), end: native.anchor_before(edit.range.end) }
			if edit.is_insertion {
				insertion_columns << edit.original_indent_column
				insertions << AnchoredEdit{ range: range, text: edit.new_text.clone() }
			} else if !edit.range.is_empty() {
				deletions << AnchoredEdit{ range: range }
			}
		}
		deletion_mode := AutoindentMode{
			kind:                    mode.kind
			original_indent_columns: if mode.kind == .block {
				[]?int{}
			} else {
				mode.original_indent_columns.clone()
			}
		}
		insertion_mode := AutoindentMode{
			kind:                    mode.kind
			original_indent_columns: if mode.kind == .block {
				insertion_columns.clone()
			} else {
				mode.original_indent_columns.clone()
			}
		}
		operation := if !coalesce {
			NativeOperation.edit_non_coalesce
		} else if exclusion == .following_line {
			NativeOperation.edit_before
		} else {
			NativeOperation.edit
		}
		cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: operation, buffer_id: id, edits: deletions.clone(), autoindent_mode: deletion_mode })!
		cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: operation, buffer_id: id, edits: insertions.clone(), autoindent_mode: insertion_mode })!
		buffer.record_buffer_change(id)
	}
	cx.emit(Event{ kind: .buffers_edited, buffer_ids: ids })
}

pub fn (mut buffer MultiBuffer) autoindent_ranges(ranges []OffsetRange, mut cx Runtime) ! {
	if buffer.read_only() || buffer.buffers.len == 0 { return }
	buffer.sync(mut cx)
	mut edits := []EditInput{}
	for range in ranges {
		edits << EditInput{ range: OffsetRange{ start: int_min(range.start, range.end), end: int_max(range.start, range.end) } }
	}
	buffer.autoindent_ranges_internal(edits, mut cx)!
}

pub fn (mut buffer MultiBuffer) autoindent_ranges_internal(edits []EditInput, mut cx Runtime) ! {
	by_buffer := convert_edits_to_buffer_edits(edits, &buffer.snapshot_state, []?int{})
	mut ids := []u64{}
	for id, values in by_buffer {
		ids << id
		mut sorted := values.clone()
		sorted.sort_with_compare(fn (a &BufferEdit, b &BufferEdit) int {
			return compare_int(a.range.start, b.range.start)
		})
		mut ranges := []OffsetRange{}
		for edit in sorted {
			if ranges.len > 0 && edit.range.start <= ranges.last().end {
				ranges[ranges.len - 1].end = int_max(ranges.last().end, edit.range.end)
				continue
			}
			ranges << edit.range
		}
		cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: .autoindent_ranges, buffer_id: id, ranges: ranges })!
		buffer.record_buffer_change(id)
	}
	cx.emit(Event{ kind: .buffers_edited, buffer_ids: ids })
}

pub fn (buffer &MultiBuffer) set_active_selections(selections []Selection, line_mode bool, cursor_shape CursorShape, mut cx Runtime) ! {
	mut by_buffer := map[u64][]BufferSelection{}
	for selection in selections {
		offsets := AnchorRange{ start: selection.start, end: selection.end }.to_offset(&buffer.snapshot_state)
		for part in buffer.snapshot_state.range_to_buffer_ranges(offsets) {
			snapshot := buffer.snapshot_state.buffer_for_id(part.buffer_id) or { continue }
			mut values := clone_buffer_selections(&by_buffer, part.buffer_id)
			values << BufferSelection{ id: selection.id, start: snapshot.anchor_at(part.range.start, selection.start.bias()), end: snapshot.anchor_at(part.range.end, selection.end.bias()), reversed: selection.reversed, goal: selection.goal }
			by_buffer[part.buffer_id] = values
		}
	}
	for id, _ in buffer.buffers {
		if id !in by_buffer {
			cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: .remove_active_selections, buffer_id: id })!
		}
	}
	for id, values in by_buffer {
		cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: .set_active_selections, buffer_id: id, selections: values.clone(), line_mode: line_mode, cursor_shape: cursor_shape })!
	}
}

pub fn (buffer &MultiBuffer) remove_active_selections(mut cx Runtime) ! {
	for id, _ in buffer.buffers {
		cx.invoke(NativeRequest{ id: cx.alloc_id(), operation: .remove_active_selections, buffer_id: id })!
	}
}

pub fn (mut buffer MultiBuffer) clear(mut cx Runtime) {
	buffer.sync(mut cx)
	mut ids := buffer.buffers.keys()
	ids.sort()
	for id in buffer.buffers.keys() {
		state := borrow_buffer_state(&buffer.buffers, id) or { continue }
		for subscription in state.subscriptions { cx.observers.delete(subscription) }
	}
	for id in buffer.diffs.keys() {
		state := borrow_diff_state(&buffer.diffs, id) or { continue }
		cx.observers.delete(state.subscription)
	}
	buffer.buffers.clear()
	buffer.diffs.clear()
	old_len := buffer.snapshot_state.excerpt_prefix(buffer.snapshot_state.excerpts.len).len
	buffer.snapshot_state.excerpts = []Excerpt{}
	buffer.snapshot_state.buffers = BufferStateSnapshots{}
	buffer.snapshot_state.diffs = []DiffStateSnapshot{}
	buffer.snapshot_state.trailing_excerpt_update_count++
	buffer.snapshot_state.has_inverted_diff = false
	edits := sync_diff_transforms(mut buffer.snapshot_state, [TextEdit{ old: OffsetRange{ end: old_len }, new: OffsetRange{} }], DiffChangeKind{})
	buffer.publish(edits, mut cx)
	cx.emit(Event{ kind: .edited, source: .user })
	cx.emit(Event{ kind: .buffers_removed, buffer_ids: ids })
	cx.notify(buffer.id)
}

pub fn (buffer &MultiBuffer) language_at(offset int) ?Language {
	return buffer.snapshot_state.language_at(offset)
}

pub fn (buffer &MultiBuffer) language_settings(context MetadataContext) LanguageSettings {
	return buffer.snapshot_state.language_settings(context)
}

pub fn (buffer &MultiBuffer) language_settings_at(offset int, context MetadataContext) LanguageSettings {
	return buffer.snapshot_state.language_settings_at(offset, context)
}
