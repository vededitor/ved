// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub fn snapshot_patch_for_buffer_range(snapshot &DiffSnapshot, range PointRange, buffer &TextSnapshot) PointPatch {
	if !snapshot.base_text_exists {
		return patch_new([PointEdit{ old: PointRange{ end: text_max_point(buffer) } }])
	}
	mut edits := buffer.api.edits_since(buffer, &snapshot.buffer_snapshot.version)
	patch_invert(mut edits)
	mut start := patch_old_to_new(&edits, range.start)
	if edits.edits.len > 0 { start = point_min(start, edits.edits[0].new.start) }
	original := &snapshot.buffer_snapshot
	mut index := snapshot_hunk_before_buffer_anchor(snapshot, anchor_before_point(original, start), original)
	if index < 0 { index = 0 }
	mut hunks := PointPatch{}
	if index > 0 {
		previous := &snapshot.hunks[index - 1]
		hunks.edits << PointEdit{ old: PointRange{ end: anchor_point(original, previous.buffer_range.end) }, new: PointRange{ end: offset_to_point(&snapshot.base_text, previous.diff_base_byte_range.end) } }
	}
	mut range_end := patch_old_to_new(&edits, range.end)
	if edits.edits.len > 0 { range_end = point_max(range_end, edits.edits.last().new.end) }
	end_anchor := anchor_before_point(original, range_end)
	for index < snapshot.hunks.len {
		hunk := &snapshot.hunks[index]
		if anchor_cmp(original, hunk.buffer_range.start, end_anchor) > 0 { break }
		hunks.edits << PointEdit{ old: anchor_range_points(original, hunk.buffer_range), new: PointRange{ start: offset_to_point(&snapshot.base_text, hunk.diff_base_byte_range.start), end: offset_to_point(&snapshot.base_text, hunk.diff_base_byte_range.end) } }
		index++
	}
	return patch_compose(&edits, &hunks)
}

pub fn snapshot_patch_for_base_text_range(snapshot &DiffSnapshot, range PointRange, buffer &TextSnapshot) PointPatch {
	if !snapshot.base_text_exists {
		return patch_new([PointEdit{ new: PointRange{ end: text_max_point(buffer) } }])
	}
	edits := buffer.api.edits_since(buffer, &snapshot.buffer_snapshot.version)
	original := &snapshot.buffer_snapshot
	mut index := snapshot_hunk_before_base_text_offset(snapshot, point_to_offset(&snapshot.base_text, range.start))
	if index >= 0 && edits.edits.len > 0 && point_cmp(anchor_point(original, snapshot.hunks[index].buffer_range.start), edits.edits[0].old.start) > 0 {
		index = snapshot_hunk_before_buffer_anchor(snapshot, anchor_before_point(original, edits.edits[0].old.start), original)
	}
	if index < 0 { index = 0 }
	mut hunks := PointPatch{}
	if index > 0 {
		previous := &snapshot.hunks[index - 1]
		hunks.edits << PointEdit{ old: PointRange{ end: offset_to_point(&snapshot.base_text, previous.diff_base_byte_range.end) }, new: PointRange{ end: anchor_point(original, previous.buffer_range.end) } }
	}
	end_offset := point_to_offset(&snapshot.base_text, range.end)
	for index < snapshot.hunks.len {
		hunk := &snapshot.hunks[index]
		if hunk.diff_base_byte_range.start > end_offset && !(edits.edits.len > 0 && point_cmp(anchor_point(original, hunk.buffer_range.start), edits.edits.last().old.end) <= 0) {
			break
		}
		hunks.edits << PointEdit{ old: PointRange{ start: offset_to_point(&snapshot.base_text, hunk.diff_base_byte_range.start), end: offset_to_point(&snapshot.base_text, hunk.diff_base_byte_range.end) }, new: anchor_range_points(original, hunk.buffer_range) }
		index++
	}
	return patch_compose(&hunks, &edits)
}

pub fn snapshot_buffer_point_to_base_text_range(snapshot &DiffSnapshot, point Point, buffer &TextSnapshot) PointRange {
	patch := snapshot_patch_for_buffer_range(snapshot, PointRange{ start: point, end: point }, buffer)
	return patch_edit_for_old_position(&patch, point).new
}

pub fn snapshot_buffer_point_to_base_text_point(snapshot &DiffSnapshot, point Point, buffer &TextSnapshot) Point {
	patch := snapshot_patch_for_buffer_range(snapshot, PointRange{ start: point, end: point }, buffer)
	edit := patch_edit_for_old_position(&patch, point)
	return if point == edit.old.end { edit.new.end } else { edit.new.start }
}

pub fn snapshot_base_text_point_to_buffer_point(snapshot &DiffSnapshot, point Point, buffer &TextSnapshot) Point {
	patch := snapshot_patch_for_base_text_range(snapshot, PointRange{ start: point, end: point }, buffer)
	edit := patch_edit_for_old_position(&patch, point)
	return if point == edit.old.end { edit.new.end } else { edit.new.start }
}
