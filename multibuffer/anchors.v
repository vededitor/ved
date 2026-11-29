// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

pub fn anchor_min() Anchor { return Anchor{ kind: .min } }

pub fn anchor_max() Anchor { return Anchor{ kind: .max } }

pub fn anchor_in_buffer(path u64, text_anchor TextAnchor) Anchor {
	return Anchor{ path: path, text_anchor: text_anchor }
}

pub fn anchor_range_in_buffer(path u64, range TextAnchorRange) AnchorRange {
	return AnchorRange{ start: anchor_in_buffer(path, range.start), end: anchor_in_buffer(path, range.end) }
}

pub fn (anchor Anchor) bias() Bias {
	return if anchor.kind == .min {
		.left
	} else if anchor.kind == .max {
		.right
	} else {
		anchor.text_anchor.bias
	}
}

pub fn (anchor Anchor) to_offset(snapshot &MultiBufferSnapshot) int {
	return snapshot.summary_for_anchor(anchor).len
}

pub fn (anchor Anchor) to_point(snapshot &MultiBufferSnapshot) Point {
	return snapshot.summary_for_anchor(anchor).lines
}

pub fn (anchor Anchor) to_offset_utf16(snapshot &MultiBufferSnapshot) int {
	return snapshot.summary_for_anchor(anchor).len_utf16
}

pub fn (anchor Anchor) to_point_utf16(snapshot &MultiBufferSnapshot) PointUtf16 {
	return snapshot.summary_for_anchor(anchor).lines_utf16()
}

pub fn (anchor Anchor) cmp(other Anchor, snapshot &MultiBufferSnapshot) int {
	if anchor.kind == other.kind && anchor.kind != .normal { return 0 }
	if anchor.kind == .min || other.kind == .max { return -1 }
	if anchor.kind == .max || other.kind == .min { return 1 }
	assert int(anchor.path) < snapshot.path_keys.len && int(other.path) < snapshot.path_keys.len
	path_cmp := snapshot.path_keys[int(anchor.path)].cmp(snapshot.path_keys[int(other.path)])
	if path_cmp != 0 { return path_cmp }
	buffer_cmp := compare_u64(anchor.text_anchor.buffer_id, other.text_anchor.buffer_id)
	if buffer_cmp != 0 { return buffer_cmp }
	state := snapshot.buffers.snapshots[anchor.text_anchor.buffer_id] or { return 0 }
	if state.path_key != snapshot.path_keys[int(anchor.path)] { return 0 }
	text_cmp := anchor.text_anchor.cmp(other.text_anchor, &state.buffer_snapshot)
	if text_cmp != 0 { return text_cmp }
	if index := find_diff_state(snapshot.diffs, anchor.text_anchor.buffer_id) {
		base := &snapshot.diffs[index].diff.base_text
		if left := anchor.diff_base_anchor {
			if right := other.diff_base_anchor {
				if left.is_valid(base) && right.is_valid(base) { return left.cmp(right, base) }
				return compare_u64(left.buffer_id, right.buffer_id)
			}
			return if other.bias() == .left { 1 } else { -1 }
		}
		if other.diff_base_anchor != none { return if anchor.bias() == .left { -1 } else { 1 } }
	}
	return 0
}

pub fn (range AnchorRange) to_offset(snapshot &MultiBufferSnapshot) OffsetRange {
	return OffsetRange{ start: range.start.to_offset(snapshot), end: range.end.to_offset(snapshot) }
}

pub fn (range AnchorRange) to_point(snapshot &MultiBufferSnapshot) PointRange {
	return PointRange{ start: range.start.to_point(snapshot), end: range.end.to_point(snapshot) }
}

pub fn (anchor Anchor) text_anchor_in(buffer &BufferSnapshot) TextAnchor {
	return match anchor.kind {
		.min { TextAnchor{ buffer_id: buffer.id, kind: .min } }
		.max { TextAnchor{ buffer_id: buffer.id, kind: .max, bias: .right } }
		.normal { anchor.text_anchor }
	}
}

pub fn (snapshot &MultiBufferSnapshot) anchor_seek_index(anchor Anchor) int {
	if snapshot.excerpts.len == 0 { return 0 }
	if anchor.kind == .min { return 0 }
	if anchor.kind == .max { return snapshot.excerpts.len - 1 }
	assert int(anchor.path) < snapshot.path_keys.len
	path := &snapshot.path_keys[int(anchor.path)]
	for i, excerpt in snapshot.excerpts {
		comparison := path.cmp(excerpt.path_key)
		if comparison < 0 { return i }
		if comparison > 0 { continue }
		if anchor.path == excerpt.path_key_index && anchor.text_anchor.buffer_id == excerpt.buffer_id {
			if anchor.text_anchor.cmp(excerpt.range.context.end, excerpt.buffer_snapshot(snapshot)) <= 0 {
				return i
			}
		} else if anchor.text_anchor.buffer_id < excerpt.buffer_id {
			return i
		}
	}
	return snapshot.excerpts.len
}

pub fn (snapshot &MultiBufferSnapshot) summary_for_anchor(anchor Anchor) MBTextSummary {
	if anchor.kind == .min { return MBTextSummary{} }
	if anchor.kind == .max { return snapshot.text_summary() }
	index := snapshot.anchor_seek_index(anchor)
	start := snapshot.excerpt_prefix(index).len
	if index >= snapshot.excerpts.len {
		return snapshot.text_summary_for_range(OffsetRange{ end: snapshot.summary_for_excerpt_position_without_hunks(.right, start) })
	}
	excerpt := &snapshot.excerpts[index]
	if !excerpt.contains(anchor, snapshot) {
		return snapshot.text_summary_for_range(OffsetRange{ end: snapshot.summary_for_excerpt_position_without_hunks(.left, start) })
	}
	buffer := excerpt.buffer_snapshot(snapshot)
	buffer_start := excerpt.range.context.start.to_offset(buffer)
	buffer_end := excerpt.range.context.end.to_offset(buffer)
	position := start + sat_sub(int_min(buffer_end, anchor.text_anchor.to_offset(buffer)), buffer_start)
	if snapshot.diff_transforms.len == 0 {
		return snapshot.text_summary_for_excerpt_offset_range(OffsetRange{ end: position })
	}
	output := snapshot.summary_for_anchor_with_excerpt_position(anchor, position, buffer)
	return snapshot.text_summary_for_range(OffsetRange{ end: output })
}

pub fn (snapshot &MultiBufferSnapshot) summary_for_anchor_with_excerpt_position(anchor Anchor, position int, buffer &BufferSnapshot) int {
	mut index := snapshot.transform_seek(DimensionValue{ offset: position }, .left, true)
	for {
		start := snapshot.transform_prefix(index)
		end := snapshot.transform_prefix(index + 1)
		at_end := end.input.len == position && index < snapshot.diff_transforms.len
		if anchor.text_anchor.bias == .right && at_end {
			index++
			continue
		}
		mut output := start.output.len
		if index < snapshot.diff_transforms.len && snapshot.diff_transforms[index].kind == .deleted_hunk {
			t := snapshot.diff_transforms[index]
			if diff_index := find_diff_state(snapshot.diffs, t.buffer_id) {
				base := &snapshot.diffs[diff_index].diff.base_text
				mut resolved := false
				if base_anchor := anchor.diff_base_anchor {
					if base_anchor.is_valid(base) {
						resolved = true
						offset := base_anchor.to_offset(base)
						if offset >= t.base_text_byte_range.start && offset <= t.base_text_byte_range.end {
							output += offset - t.base_text_byte_range.start
						} else if at_end && offset > t.base_text_byte_range.end {
							index++
							continue
						}
					}
				}
				if !resolved {
					departed := if old := anchor.diff_base_anchor {
						old.buffer_id > base.id
					} else {
						false
					}
					if at_end && (departed || anchor.text_anchor.cmp(t.deleted_hunk_info.hunk_start_anchor, buffer) > 0) {
						index++
						continue
					}
				}
			}
		} else {
			next_deleted := index + 1 < snapshot.diff_transforms.len && snapshot.diff_transforms[index + 1].kind == .deleted_hunk && snapshot.diff_transforms[index + 1].buffer_id == anchor.text_anchor.buffer_id
			if at_end && (anchor.diff_base_anchor != none || next_deleted) {
				index++
				continue
			}
			output += position - start.input.len
		}
		return output
	}
	return 0
}

pub fn (snapshot &MultiBufferSnapshot) summary_for_excerpt_position_without_hunks(bias Bias, position int) int {
	mut index := snapshot.transform_seek(DimensionValue{ offset: position }, .left, true)
	for {
		start := snapshot.transform_prefix(index)
		end := snapshot.transform_prefix(index + 1)
		at_end := end.input.len == position && index < snapshot.diff_transforms.len
		if bias == .right && at_end {
			index++
			continue
		}
		if index >= snapshot.diff_transforms.len || snapshot.diff_transforms[index].kind == .buffer_content {
			return start.output.len + position - start.input.len
		}
		return start.output.len
	}
	return 0
}

pub fn (snapshot &MultiBufferSnapshot) excerpt_offset_for_anchor(anchor Anchor) int {
	if anchor.kind == .min { return 0 }
	if anchor.kind == .max { return snapshot.excerpt_prefix(snapshot.excerpts.len).len }
	index := snapshot.anchor_seek_index(anchor)
	mut position := snapshot.excerpt_prefix(index).len
	if index < snapshot.excerpts.len {
		excerpt := &snapshot.excerpts[index]
		if excerpt.contains(anchor, snapshot) {
			buffer := excerpt.buffer_snapshot(snapshot)
			position += sat_sub(int_min(excerpt.range.context.end.to_offset(buffer), anchor.text_anchor.to_offset(buffer)), excerpt.range.context.start.to_offset(buffer))
		}
	}
	return position
}

pub fn (snapshot &MultiBufferSnapshot) summaries_for_anchors(anchors []Anchor) []MBTextSummary {
	mut result := []MBTextSummary{}
	for anchor in anchors { result << snapshot.summary_for_anchor(anchor) }
	return result
}

pub fn (snapshot &MultiBufferSnapshot) summaries_for_anchors_cb(anchors []Anchor, callback fn (MBTextSummary)) {
	for anchor in anchors { callback(snapshot.summary_for_anchor(anchor)) }
}

pub fn (snapshot &MultiBufferSnapshot) dimensions_from_points(points []Point, kind DimensionKind) []DimensionValue {
	mut result := []DimensionValue{}
	for point in points {
		result << snapshot.convert_dimension(DimensionValue{ kind: .point, point: point }, kind)
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) excerpts_for_buffer(id u64) []ExcerptRange {
	state := snapshot.buffers.snapshots[id] or { return []ExcerptRange{} }
	return snapshot.excerpts_for_path(state.path_key)
}

pub fn (snapshot &MultiBufferSnapshot) excerpts_for_path(path PathKey) []ExcerptRange {
	mut result := []ExcerptRange{}
	for excerpt in snapshot.excerpts { if excerpt.path_key == path { result << excerpt.range } }
	return result
}

pub fn (snapshot &MultiBufferSnapshot) anchor_before(position int) Anchor {
	return snapshot.anchor_at(position, .left)
}

pub fn (snapshot &MultiBufferSnapshot) anchor_after(position int) Anchor {
	return snapshot.anchor_at(position, .right)
}

pub fn (snapshot &MultiBufferSnapshot) anchor_at(position int, requested_bias Bias) Anchor {
	assert position >= 0 && position <= snapshot.len()
	mut bias := requested_bias
	mut index := snapshot.transform_seek(DimensionValue{ offset: position }, .right, false)
	if position == snapshot.transform_prefix(index).output.len && bias == .left && index > 0 && snapshot.diff_transforms[index - 1].kind == .deleted_hunk {
		index--
	}
	start := snapshot.transform_prefix(index)
	overshoot := position - start.output.len
	mut excerpt_offset := start.input.len
	mut base_anchor := ?TextAnchor(none)
	if index < snapshot.diff_transforms.len && snapshot.diff_transforms[index].kind == .deleted_hunk {
		t := snapshot.diff_transforms[index]
		diff_index := find_diff_state(snapshot.diffs, t.buffer_id) or { panic('missing diff') }
		base := &snapshot.diffs[diff_index].diff.base_text
		if overshoot > t.base_text_byte_range.end - t.base_text_byte_range.start {
			assert t.has_trailing_newline
			bias = .right
		} else {
			base_anchor = base.anchor_at(t.base_text_byte_range.start + overshoot, bias)
			bias = .left
		}
	} else {
		excerpt_offset += overshoot
	}
	mut excerpt_index := snapshot.excerpt_seek(DimensionValue{ offset: excerpt_offset }, .right)
	if excerpt_index == snapshot.excerpts.len && excerpt_offset == snapshot.excerpt_prefix(excerpt_index).len && bias == .left {
		excerpt_index--
	}
	if excerpt_index >= 0 && excerpt_index < snapshot.excerpts.len {
		excerpt := &snapshot.excerpts[excerpt_index]
		buffer := excerpt.buffer_snapshot(snapshot)
		mut delta := sat_sub(excerpt_offset, snapshot.excerpt_prefix(excerpt_index).len)
		if excerpt.has_trailing_newline && excerpt_offset == snapshot.excerpt_prefix(excerpt_index + 1).len {
			delta--
			bias = .right
		}
		text_anchor := excerpt.clip_anchor(buffer.anchor_at(excerpt.range.context.start.to_offset(buffer) + delta, bias), snapshot)
		return Anchor{ path: excerpt.path_key_index, text_anchor: text_anchor, diff_base_anchor: base_anchor }
	}
	return if excerpt_offset == 0 && bias == .left { anchor_min() } else { anchor_max() }
}

pub fn (snapshot &MultiBufferSnapshot) anchor_in_buffer(anchor TextAnchor) ?Anchor {
	path := snapshot.path_key_index_for_buffer(anchor.buffer_id)?
	return anchor_in_buffer(path, anchor)
}

pub fn (snapshot &MultiBufferSnapshot) anchor_range_in_buffer(range TextAnchorRange) ?AnchorRange {
	if range.start.buffer_id != range.end.buffer_id { return none }
	path := snapshot.path_key_index_for_buffer(range.start.buffer_id)?
	return anchor_range_in_buffer(path, range)
}

pub fn (snapshot &MultiBufferSnapshot) anchor_in_excerpt(anchor TextAnchor) ?Anchor {
	state := snapshot.buffers.snapshots[anchor.buffer_id] or { return none }
	for excerpt in snapshot.excerpts {
		if excerpt.path_key == state.path_key && excerpt.range.contains(anchor, excerpt.buffer_snapshot(snapshot)) {
			return anchor_in_buffer(excerpt.path_key_index, anchor)
		}
	}
	return none
}

pub fn (snapshot &MultiBufferSnapshot) buffer_anchor_range_to_anchor_range(range TextAnchorRange) ?AnchorRange {
	if range.start.buffer_id != range.end.buffer_id { return none }
	if snapshot.singleton && snapshot.excerpts.len > 0 {
		excerpt := &snapshot.excerpts[0]
		buffer := excerpt.buffer_snapshot(snapshot)
		if excerpt.range.contains(range.start, buffer) && excerpt.range.contains(range.end, buffer) {
			return anchor_range_in_buffer(excerpt.path_key_index, range)
		}
	}
	state := snapshot.buffers.snapshots[range.start.buffer_id] or { return none }
	for excerpt in snapshot.excerpts {
		if excerpt.path_key != state.path_key { continue }
		buffer := excerpt.buffer_snapshot(snapshot)
		if excerpt.range.contains(range.start, buffer) && excerpt.range.contains(range.end, buffer) {
			return anchor_range_in_buffer(excerpt.path_key_index, range)
		}
	}
	return none
}

pub fn (snapshot &MultiBufferSnapshot) ordered_buffer_anchor_ranges_to_anchor_ranges(ranges []TextAnchorRange) []?AnchorRange {
	mut result := []?AnchorRange{}
	if ranges.len == 0 { return result }
	id := ranges[0].start.buffer_id
	mut ordered := true
	for range in ranges {
		if range.start.buffer_id != id || range.end.buffer_id != id {
			ordered = false
			break
		}
	}
	if !ordered {
		for range in ranges { result << snapshot.buffer_anchor_range_to_anchor_range(range) }
		return result
	}
	state := snapshot.buffers.snapshots[id] or { return []?AnchorRange{len: ranges.len, init: none} }
	for i in 1 .. ranges.len {
		if ranges[i - 1].start.cmp(ranges[i].start, &state.buffer_snapshot) > 0 {
			ordered = false
			break
		}
	}
	if !ordered {
		for range in ranges { result << snapshot.buffer_anchor_range_to_anchor_range(range) }
		return result
	}
	mut excerpts := []int{}
	for i, excerpt in snapshot.excerpts { if excerpt.path_key == state.path_key { excerpts << i } }
	mut first := 0
	for range in ranges {
		for first < excerpts.len {
			excerpt := &snapshot.excerpts[excerpts[first]]
			if excerpt.range.context.end.cmp(range.start, excerpt.buffer_snapshot(snapshot)) < 0 {
				first++
				continue
			}
			break
		}
		mut converted := ?AnchorRange(none)
		for i in first .. excerpts.len {
			excerpt := &snapshot.excerpts[excerpts[i]]
			buffer := excerpt.buffer_snapshot(snapshot)
			if excerpt.range.context.start.cmp(range.start, buffer) > 0 { break }
			if excerpt.range.contains(range.start, buffer) && excerpt.range.contains(range.end, buffer) {
				converted = anchor_range_in_buffer(excerpt.path_key_index, range)
				break
			}
		}
		result << converted
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) text_anchors_to_visible_anchors(anchors []TextAnchor) []?Anchor {
	mut result := []?Anchor{}
	mut excerpt_index := 0
	mut anchor_index := 0
	for anchor_index < anchors.len {
		id := anchors[anchor_index].buffer_id
		mut group_end := anchor_index + 1
		for group_end < anchors.len && anchors[group_end].buffer_id == id { group_end++ }
		if state := snapshot.buffers.snapshots[id] {
			for excerpt_index < snapshot.excerpts.len && snapshot.excerpts[excerpt_index].path_key.cmp(state.path_key) < 0 {
				excerpt_index++
			}
			for anchor_index < group_end {
				anchor := anchors[anchor_index]
				mut converted := ?Anchor(none)
				for excerpt_index < snapshot.excerpts.len && snapshot.excerpts[excerpt_index].path_key == state.path_key {
					excerpt := &snapshot.excerpts[excerpt_index]
					buffer := excerpt.buffer_snapshot(snapshot)
					if excerpt.range.context.start.cmp(anchor, buffer) > 0 { break }
					if excerpt.range.context.end.cmp(anchor, buffer) >= 0 {
						converted = anchor_in_buffer(excerpt.path_key_index, anchor)
						break
					}
					excerpt_index++
				}
				result << converted
				anchor_index++
			}
		} else {
			for anchor_index < group_end {
				result << none
				anchor_index++
			}
		}
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) anchor_to_buffer_anchor(anchor Anchor) ?BufferAnchor {
	if snapshot.excerpts.len == 0 { return none }
	if anchor.kind == .min {
		e := snapshot.excerpts[0]
		return BufferAnchor{ buffer_id: e.buffer_id, anchor: e.range.context.start }
	}
	if anchor.kind == .max {
		e := snapshot.excerpts.last()
		return BufferAnchor{ buffer_id: e.buffer_id, anchor: e.range.context.end }
	}
	if snapshot.buffer_for_id(anchor.text_anchor.buffer_id) == none { return none }
	return BufferAnchor{ buffer_id: anchor.text_anchor.buffer_id, anchor: anchor.text_anchor }
}

pub fn (snapshot &MultiBufferSnapshot) can_resolve(anchor Anchor) bool {
	if anchor.kind != .normal { return true }
	if int(anchor.path) >= snapshot.path_keys.len { return false }
	index := snapshot.anchor_seek_index(anchor)
	if index >= snapshot.excerpts.len { return false }
	return anchor.text_anchor.is_valid(snapshot.excerpts[index].buffer_snapshot(snapshot))
}

pub fn (snapshot &MultiBufferSnapshot) excerpts() []ExcerptRange {
	mut result := []ExcerptRange{}
	for excerpt in snapshot.excerpts { result << excerpt.range }
	return result
}

pub fn (snapshot &MultiBufferSnapshot) excerpt_before(anchor Anchor) ?ExcerptRange {
	if anchor.kind == .normal && int(anchor.path) >= snapshot.path_keys.len { return none }
	index := snapshot.anchor_seek_index(anchor)
	if index <= 0 { return none }
	return snapshot.excerpts[index - 1].range
}

pub struct ExcerptBounds {
pub:
	start         int
	end           ?int
	inclusive_end bool
	exclude_start bool
}

pub fn (snapshot &MultiBufferSnapshot) excerpt_boundaries_in_range(bounds ExcerptBounds) []ExcerptBoundary {
	assert !bounds.exclude_start
	mut result := []ExcerptBoundary{}
	if snapshot.singleton { return result }
	mut cursor := snapshot.cursor()
	cursor.seek(bounds.start)
	cursor.seek_to_start_of_current_excerpt()
	if region := cursor.fetch_excerpt_with_range() {
		if region.range.start >= bounds.start { cursor.prev_excerpt() }
	}
	mut previous := ?int(none)
	if cursor.excerpt_index >= 0 && cursor.excerpt_index < snapshot.excerpts.len {
		previous = cursor.excerpt_index
	}
	cursor.next_excerpt_forwards()
	for {
		region := cursor.fetch_excerpt_with_range() or { break }
		excerpt := &snapshot.excerpts[region.excerpt_index]
		cursor.next_excerpt_forwards()
		if region.range.start < bounds.start { break }
		if end := bounds.end {
			if region.range.start > end || (region.range.start == end && !bounds.inclusive_end) {
				break
			}
		}
		start_point := snapshot.offset_to_point(region.range.start)
		end_point := if next := cursor.fetch_excerpt_with_range() {
			snapshot.offset_to_point(next.range.start)
		} else {
			snapshot.max_point()
		}
		mut prev := ?ExcerptBoundaryInfo(none)
		if index := previous {
			old := &snapshot.excerpts[index]
			prev = ExcerptBoundaryInfo{ start_anchor: old.start_anchor(), range: old.range, end_row: start_point.row }
		}
		next := ExcerptBoundaryInfo{ start_anchor: excerpt.start_anchor(), range: excerpt.range, end_row: end_point.row - int(excerpt.has_trailing_newline) }
		result << ExcerptBoundary{ prev: prev, next: next, row: start_point.row }
		previous = region.excerpt_index
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) edit_count() int { return snapshot.edit_count }

pub fn (snapshot &MultiBufferSnapshot) non_text_state_update_count() int {
	return snapshot.non_text_state_update_count
}

pub fn (snapshot &MultiBufferSnapshot) anchor_range_to_buffer_anchor_range(range AnchorRange) ?BufferAnchorRange {
	start := snapshot.anchor_seek_index(range.start)
	end := snapshot.anchor_seek_index(range.end)
	if start != end || start >= snapshot.excerpts.len { return none }
	excerpt := &snapshot.excerpts[start]
	buffer := excerpt.buffer_snapshot(snapshot)
	for anchor in [range.start, range.end] {
		if anchor.kind == .normal && (anchor.path != excerpt.path_key_index || anchor.text_anchor.buffer_id != buffer.id) {
			return none
		}
	}
	return BufferAnchorRange{ buffer_id: buffer.id, range: TextAnchorRange{ start: range.start.text_anchor_in(buffer), end: range.end.text_anchor_in(buffer) } }
}

pub fn (snapshot &MultiBufferSnapshot) range_for_buffer(id u64) ?PointRange {
	path := snapshot.path_key_index_for_buffer(id)?
	start := anchor_in_buffer(path, TextAnchor{ buffer_id: id, kind: .min })
	end := anchor_in_buffer(path, TextAnchor{ buffer_id: id, kind: .max, bias: .right })
	return PointRange{ start: start.to_point(snapshot), end: end.to_point(snapshot) }
}
