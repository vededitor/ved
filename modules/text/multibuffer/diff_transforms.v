// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

fn transforms_summary(items &[]DiffTransform, index int) DiffTransformSummary {
	mut summary := DiffTransformSummary{}
	for i in 0 .. clamp_int(index, 0, items.len) { summary.add_summary(items[i].summary()) }
	return summary
}

fn hunk_info_equal(a ?DiffTransformHunkInfo, b ?DiffTransformHunkInfo) bool {
	if left := a {
		if right := b { return left.equals(right) }
		return false
	}
	return b == none
}

pub fn extend_last_buffer_content_transform(mut transforms []DiffTransform, hunk ?DiffTransformHunkInfo, summary MBTextSummary) bool {
	if transforms.len == 0 { return false }
	last := transforms.last()
	if last.kind != .buffer_content || !hunk_info_equal(last.inserted_hunk_info, hunk) {
		return false
	}
	transforms[transforms.len - 1].text_summary.add_assign(summary)
	return true
}

pub fn push_diff_transform(mut transforms []DiffTransform, transform DiffTransform) {
	if transform.kind == .buffer_content && extend_last_buffer_content_transform(mut transforms, transform.inserted_hunk_info, transform.text_summary) {
		return
	}
	transforms << transform
}

pub fn append_diff_transforms(mut transforms []DiffTransform, subtree []DiffTransform) {
	mut first := 0
	if subtree.len > 0 && subtree[0].kind == .buffer_content && extend_last_buffer_content_transform(mut transforms, subtree[0].inserted_hunk_info, subtree[0].text_summary) {
		first = 1
	}
	for i in first .. subtree.len { transforms << subtree[i] }
}

pub fn push_buffer_content_transform(snapshot &MultiBufferSnapshot, mut transforms []DiffTransform, end_offset int, current ?InsertedHunkEnd) {
	if inserted := current {
		end := int_min(end_offset, inserted.offset)
		start := transforms_summary(&transforms, transforms.len).input.len
		if end > start {
			summary := snapshot.text_summary_for_excerpt_offset_range(OffsetRange{ start: start, end: end })
			if !extend_last_buffer_content_transform(mut transforms, inserted.hunk, summary) {
				transforms << DiffTransform{ text_summary: summary, inserted_hunk_info: inserted.hunk }
			}
		}
	}
	start := transforms_summary(&transforms, transforms.len).input.len
	if end_offset > start {
		summary := snapshot.text_summary_for_excerpt_offset_range(OffsetRange{ start: start, end: end_offset })
		if !extend_last_buffer_content_transform(mut transforms, none, summary) {
			transforms << DiffTransform{ text_summary: summary }
		}
	}
}

pub fn (diff &DiffStateSnapshot) hunks_intersecting_range(range OffsetRange, buffer &BufferSnapshot, inverted bool) []DiffHunk {
	mut result := []DiffHunk{}
	for hunk in diff.diff.hunks {
		hunk_range := if inverted {
			hunk.diff_base_byte_range
		} else {
			hunk.buffer_range.to_offset(buffer)
		}
		if hunk_range.end >= range.start && hunk_range.start <= range.end { result << hunk.clone() }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) trace(event TraceEvent) {
	if sink := snapshot.trace_sink { sink(event) }
}

pub fn recompute_diff_transforms_for_edit(edit TextEdit, mut positions RecomputePositions, old &[]DiffTransform, mut transforms []DiffTransform, mut current ?InsertedHunkEnd, mut expanded map[string]DiffTransformHunkInfo, snapshot &MultiBufferSnapshot, change DiffChangeKind) bool {
	snapshot.trace(TraceEvent{ kind: .recompute_diff_transform, source_line: 2902, message: 'recomputing diff transform for edit ${edit.old.start}..${edit.old.end} => ${edit.new.start}..${edit.new.end}', old_range: edit.old, new_range: edit.new })
	for positions.old_index < old.len {
		item := old[positions.old_index]
		if info := item.hunk_info() {
			start := transforms_summary(old, positions.old_index)
			snapshot.trace(TraceEvent{ kind: .previously_expanded_hunk, source_line: 2911, message: 'previously expanded hunk at (${start.input.len}, ${start.output.len})', input_offset: start.input.len, output_offset: start.output.len })
			expanded[info.hash_key()] = info
		}
		if transforms_summary(old, positions.old_index + 1).input.len > edit.old.end { break }
		positions.old_index++
	}
	all_expanded := snapshot.all_diff_hunks_expanded
	if expanded.len == 0 && change.kind == .buffer_edited && !all_expanded && !snapshot.has_inverted_diff {
		return false
	}
	mut did_expand := false
	for positions.excerpt_index >= 0 && positions.excerpt_index < snapshot.excerpts.len {
		excerpt := &snapshot.excerpts[positions.excerpt_index]
		if diff_index := find_diff_state(snapshot.diffs, excerpt.buffer_id) {
			diff := &snapshot.diffs[diff_index]
			buffer := excerpt.buffer_snapshot(snapshot)
			excerpt_start := snapshot.excerpt_prefix(positions.excerpt_index).len
			excerpt_end := excerpt_start + excerpt.text_summary.len
			buffer_start := excerpt.range.context.start.to_offset(buffer)
			buffer_end := buffer_start + excerpt.text_summary.len
			edit_start := buffer_start + sat_sub(edit.new.start, excerpt_start)
			edit_end := int_min(buffer_start + sat_sub(edit.new.end, excerpt_start), buffer_end)
			inverted := diff.main_buffer != none
			for hunk in diff.hunks_intersecting_range(OffsetRange{ start: edit_start, end: edit_end }, buffer, inverted) {
				if !inverted && hunk.is_created_file() && !all_expanded { continue }
				hunk_range := if inverted {
					hunk.diff_base_byte_range
				} else {
					hunk.buffer_range.to_offset(buffer)
				}
				if inverted { did_expand = true }
				if hunk_range.start < buffer_start {
					snapshot.trace(TraceEvent{
						kind:        .skip_hunk_before_excerpt
						source_line: if inverted {
							2959
						} else {
							2994
						}
						message:     'skipping hunk that starts before excerpt'
					})
					continue
				}
				hunk_start := excerpt_start + sat_sub(hunk_range.start, buffer_start)
				hunk_end := int_min(excerpt_end, excerpt_start + hunk_range.end - buffer_start)
				info := DiffTransformHunkInfo{ buffer_id: buffer.id, hunk_start_anchor: hunk.buffer_range.start, hunk_secondary_status: hunk.secondary_status, is_logically_deleted: inverted, excerpt_end: excerpt.end_anchor() }
				push_buffer_content_transform(snapshot, mut transforms, hunk_start, current)
				if inverted {
					if !hunk_range.is_empty() {
						current = InsertedHunkEnd{ offset: int_min(hunk_end, excerpt_end), hunk: info }
					}
					continue
				}
				was_expanded := info.hash_key() in expanded
				mut should_expand := was_expanded || all_expanded
				if change.kind == .expand_or_collapse_hunks {
					intersects := hunk_range.is_empty() || hunk_range.end > edit_start
					should_expand = if change.expand {
						intersects || was_expanded || all_expanded
					} else {
						!intersects && (was_expanded || all_expanded)
					}
				}
				if should_expand {
					did_expand = true
					snapshot.trace(TraceEvent{ kind: .expand_hunk, source_line: 3040, message: 'expanding hunk ${hunk_start}..${hunk_end}', hunk_range: OffsetRange{ start: hunk_start, end: hunk_end } })
					if !hunk.diff_base_byte_range.is_empty() && hunk_range.start >= edit_start && hunk_range.start <= buffer_end && snapshot.show_deleted_hunks {
						mut summary := diff.diff.base_text.text_summary_for_range(hunk.diff_base_byte_range)
						mut trailing := false
						if summary.last_line_chars > 0 {
							summary.add_assign(text_summary('\n'))
							trailing = true
						}
						transforms << DiffTransform{ kind: .deleted_hunk, text_summary: summary, buffer_id: buffer.id, deleted_hunk_info: info, base_text_byte_range: hunk.diff_base_byte_range, has_trailing_newline: trailing }
					}
					if !hunk_range.is_empty() {
						current = InsertedHunkEnd{ offset: int_min(hunk_end, excerpt_end), hunk: info }
					}
				}
			}
		}
		if snapshot.excerpt_prefix(positions.excerpt_index + 1).len <= edit.new.end {
			positions.excerpt_index++
		} else {
			break
		}
	}
	return did_expand || expanded.len > 0
}

pub fn sync_diff_transforms(mut snapshot MultiBufferSnapshot, edits []TextEdit, change DiffChangeKind) []TextEdit {
	if edits.len == 0 { return []TextEdit{} }
	old := snapshot.diff_transforms.clone()
	mut old_index := 0
	mut transforms := []DiffTransform{}
	mut expanded := map[string]DiffTransformHunkInfo{}
	mut result := []TextEdit{}
	mut delta := 0
	mut boundary := true
	mut current := ?InsertedHunkEnd(none)
	mut excerpt_index := 0
	for edit_index, edit in edits {
		excerpt_index = snapshot.excerpt_seek(DimensionValue{ offset: edit.new.start }, .right)
		if excerpt_index == snapshot.excerpts.len && snapshot.excerpt_prefix(excerpt_index).len == edit.new.start {
			excerpt_index--
		}
		if boundary {
			boundary = false
			mut before := []DiffTransform{}
			for old_index < old.len && transforms_summary(&old, old_index + 1).input.len < edit.old.start {
				before << old[old_index]
				old_index++
			}
			append_diff_transforms(mut transforms, before)
			if old_index < old.len && transforms_summary(&old, old_index + 1).input.len == edit.old.start && transforms_summary(&old, old_index).input.len < edit.old.start {
				push_diff_transform(mut transforms, old[old_index])
				old_index++
			}
		}
		old_start := transforms_summary(&old, old_index)
		edit_old_start := old_start.output.len + edit.old.start - old_start.input.len
		edit_new_start := edit_old_start + delta
		mut positions := RecomputePositions{ excerpt_index: excerpt_index, old_index: old_index }
		changed := recompute_diff_transforms_for_edit(edit, mut positions, &old, mut transforms, mut current, mut expanded, &snapshot, change)
		excerpt_index = positions.excerpt_index
		old_index = positions.old_index
		old_end := transforms_summary(&old, old_index)
		new_end := transforms_summary(&transforms, transforms.len)
		edit_old_end := old_end.output.len + edit.old.end - old_end.input.len
		edit_new_end := new_end.output.len + edit.new.end - new_end.input.len
		output := TextEdit{ old: OffsetRange{ start: edit_old_start, end: edit_old_end }, new: OffsetRange{ start: edit_new_start, end: edit_new_end } }
		delta += (output.new.end - output.new.start) - (output.old.end - output.old.start)
		if changed || change.kind == .buffer_edited { result << output }
		if edit_index + 1 >= edits.len || edits[edit_index + 1].old.start >= transforms_summary(&old, old_index + 1).input.len {
			mut keep := transforms_summary(&old, old_index).input.len >= edit.old.end
			if keep && old_index < old.len && old[old_index].kind == .buffer_content {
				if info := old[old_index].inserted_hunk_info {
					keep = false
					if excerpt_index >= 0 && excerpt_index < snapshot.excerpts.len {
						excerpt := &snapshot.excerpts[excerpt_index]
						mut inverted := false
						if index := find_diff_state(snapshot.diffs, excerpt.buffer_id) {
							inverted = snapshot.diffs[index].main_buffer != none
						}
						keep = inverted || info.hunk_start_anchor.is_valid(excerpt.buffer_snapshot(&snapshot))
					}
				}
			}
			mut offset := edit.new.end
			if !keep {
				offset += transforms_summary(&old, old_index + 1).input.len - edit.old.end
				old_index++
			}
			expanded.clear()
			push_buffer_content_transform(&snapshot, mut transforms, offset, current)
			boundary = true
		}
	}
	append_diff_transforms(mut transforms, old[clamp_int(old_index, 0, old.len)..].clone())
	if transforms.len == 0 { transforms << DiffTransform{} }
	snapshot.diff_transforms = transforms
	snapshot.edit_count++
	return result
}

fn missing_buffer_edits_since(_ &BufferSnapshot, _ u64, _ TextAnchorRange) []TextEdit {
	panic('native Buffer.edits_since_in_range adapter is required')
}

pub fn (buffer &BufferSnapshot) edits_since_in_range(version u64, range TextAnchorRange) []TextEdit {
	if buffer.version == version { return []TextEdit{} }
	return buffer.edits_since_provider(buffer, version, range)
}

pub fn (mut buffer MultiBuffer) sync(mut cx Runtime) {
	ids := buffer.changed_buffers.keys()
	if ids.len == 0 { return }
	buffer.changed_buffers.clear()
	edits := sync_from_buffer_changes(mut buffer.snapshot_state, &buffer.buffers, &buffer.diffs, ids, &cx)
	buffer.publish(edits, mut cx)
}

pub fn (mut buffer MultiBuffer) sync_mut(mut cx Runtime) &MultiBufferSnapshot {
	buffer.sync(mut cx)
	return &buffer.snapshot_state
}

pub fn sync_from_buffer_changes(mut snapshot MultiBufferSnapshot, buffers &map[u64]BufferState, diffs &map[u64]DiffState, changed []u64, cx &Runtime) []TextEdit {
	for id in changed {
		if state := borrow_diff_state(diffs, id) {
			mut refresh := false
			if index := find_diff_state(snapshot.diffs, id) {
				old := &snapshot.diffs[index]
				if old.main_buffer != none {
					if current := cx.diff_snapshot(state.diff.id) {
						refresh = current.base_text.id != old.diff.base_text.id || current.base_text.version > old.diff.base_text.version
					}
				}
			} else {
				refresh = true
			}
			if refresh { insert_diff_state(mut snapshot.diffs, state.snapshot(id, cx)) }
		}
	}
	mut paths := []ChangedPath{}
	mut edited := false
	mut non_text := false
	for id in changed {
		if id !in buffers { continue }
		current := cx.buffer_snapshot(id) or { continue }
		old := snapshot.buffers.snapshots[id] or { panic('each buffer should have a snapshot') }
		text_changed := current.version > old.buffer_snapshot.version
		state_changed := current.non_text_state_update_count > old.buffer_snapshot.non_text_state_update_count
		if text_changed || state_changed || current.status != old.status {
			paths << ChangedPath{
				path:             old.path_key.clone()
				path_index:       old.path_key_index
				buffer_id:        id
				previous_version: if text_changed {
					?u64(old.buffer_snapshot.version)
				} else {
					?u64(none)
				}
			}
		}
		edited = edited || text_changed
		non_text = non_text || state_changed
	}
	if edited { snapshot.edit_count++ }
	if non_text { snapshot.non_text_state_update_count++ }
	paths.sort_with_compare(fn (a &ChangedPath, b &ChangedPath) int { return a.path.cmp(b.path) })
	mut result := []TextEdit{}
	mut excerpts := []Excerpt{}
	mut old_index := 0
	mut old_start := 0
	mut new_start := 0
	for path in paths {
		for old_index < snapshot.excerpts.len && snapshot.excerpts[old_index].path_key.cmp(path.path) < 0 {
			excerpt := snapshot.excerpts[old_index].clone()
			excerpts << excerpt.clone()
			old_start += excerpt.summary().text.len
			new_start += excerpt.summary().text.len
			old_index++
		}
		buffer := cx.buffer_snapshot(path.buffer_id) or { continue }
		snapshot.buffers.insert(buffer.id, BufferStateSnapshot{ path_key: path.path.clone(), path_key_index: path.path_index, buffer_snapshot: buffer.clone(), status: buffer.status })
		for old_index < snapshot.excerpts.len && snapshot.excerpts[old_index].path_key == path.path {
			old := snapshot.excerpts[old_index].clone()
			if previous := path.previous_version {
				for edit in buffer.edits_since_in_range(previous, old.range.context) {
					result << TextEdit{ old: OffsetRange{ start: old_start + edit.old.start, end: old_start + edit.old.end }, new: OffsetRange{ start: new_start + edit.new.start, end: new_start + edit.new.end } }
				}
				excerpt := new_excerpt(old.path_key.clone(), old.path_key_index, buffer, old.range, old.has_trailing_newline)
				excerpts << excerpt.clone()
				new_start += excerpt.summary().text.len
			} else {
				excerpts << old.clone()
				new_start += old.summary().text.len
			}
			old_start += old.summary().text.len
			old_index++
		}
	}
	for old_index < snapshot.excerpts.len {
		excerpts << snapshot.excerpts[old_index].clone()
		old_index++
	}
	snapshot.excerpts = excerpts
	return sync_diff_transforms(mut snapshot, result, DiffChangeKind{})
}

struct ChangedPath implements IClone {
	path             PathKey
	path_index       u64
	buffer_id        u64
	previous_version ?u64
}

struct RecomputePositions {
mut:
	excerpt_index int
	old_index     int
}
