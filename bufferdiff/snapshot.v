// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub struct Snapshots implements Owned, IClone {
pub mut:
	values []DiffSnapshot
}

pub fn snapshot_debug(snapshot &DiffSnapshot) string {
	secondary := snapshot_secondary_diff(snapshot)
	secondary_debug := if secondary.values.len == 0 {
		'None'
	} else {
		'Some(${snapshot_debug(&secondary.values[0])})'
	}
	return 'BufferDiffSnapshot { hunks: ${snapshot.hunks}, remote_id: ${snapshot.base_text.buffer_id}, secondary_diff: ${secondary_debug} }'
}

pub fn update_set_base_text_snapshot(mut update DiffUpdate, base TextSnapshot, exists bool) {
	update.base_text = base
	update.base_text_exists = exists
}

pub fn internal_hunk_summary(hunk &InternalHunk, buffer &TextSnapshot) HunkSummary {
	range := anchor_range_points(buffer, hunk.buffer_range)
	return HunkSummary{ buffer_range: hunk.buffer_range, diff_base_byte_range: hunk.diff_base_byte_range, added_rows: u32(sat_sub(range.end.row, range.start.row)), removed_rows: u32(sat_sub(hunk.diff_base_point_range.end.row, hunk.diff_base_point_range.start.row)) }
}

pub fn pending_hunk_summary(hunk &PendingHunk) HunkSummary {
	return HunkSummary{ buffer_range: hunk.buffer_range, diff_base_byte_range: hunk.diff_base_byte_range }
}

pub fn summary_zero(buffer &TextSnapshot) HunkSummary {
	return HunkSummary{ buffer_range: AnchorRange{ start: min_anchor(buffer.buffer_id), end: min_anchor(buffer.buffer_id) } }
}

pub fn summary_add(mut summary HunkSummary, other HunkSummary, buffer &TextSnapshot) {
	summary.buffer_range.start = anchor_min(buffer, summary.buffer_range.start, other.buffer_range.start)
	summary.buffer_range.end = anchor_max(buffer, summary.buffer_range.end, other.buffer_range.end)
	summary.diff_base_byte_range.start = min_u64(summary.diff_base_byte_range.start, other.diff_base_byte_range.start)
	summary.diff_base_byte_range.end = max_u64(summary.diff_base_byte_range.end, other.diff_base_byte_range.end)
	summary.added_rows += other.added_rows
	summary.removed_rows += other.removed_rows
}

pub fn anchor_summary_cmp(target Anchor, summary HunkSummary, buffer &TextSnapshot) int {
	if anchor_cmp(buffer, target, summary.buffer_range.start) < 0 { return -1 }
	if anchor_cmp(buffer, target, summary.buffer_range.end) > 0 { return 1 }
	return 0
}

pub fn offset_summary_cmp(target u64, summary HunkSummary) int {
	if target < summary.diff_base_byte_range.start { return -1 }
	if target > summary.diff_base_byte_range.end { return 1 }
	return 0
}

pub fn snapshot_buffer_id(snapshot &DiffSnapshot) u64 { return snapshot.buffer_snapshot.buffer_id }

pub fn snapshot_buffer_snapshot(snapshot &DiffSnapshot) TextSnapshot {
	return snapshot.buffer_snapshot.clone()
}

pub fn snapshot_is_empty(snapshot &DiffSnapshot) bool { return snapshot.hunks.len == 0 }

pub fn snapshot_base_text_exists(snapshot &DiffSnapshot) bool { return snapshot.base_text_exists }

pub fn snapshot_buffer_version(snapshot &DiffSnapshot) Version {
	return snapshot.buffer_snapshot.version.clone()
}

pub fn snapshot_original_buffer_snapshot(snapshot &DiffSnapshot) TextSnapshot {
	return snapshot.buffer_snapshot.clone()
}

pub fn snapshot_base_text(snapshot &DiffSnapshot) TextSnapshot { return snapshot.base_text.clone() }

pub fn snapshot_changed_row_counts(snapshot &DiffSnapshot) ChangedRowCounts {
	mut added := u32(0)
	mut removed := u32(0)
	for hunk in snapshot.hunks {
		summary := internal_hunk_summary(&hunk, &snapshot.buffer_snapshot)
		added += summary.added_rows
		removed += summary.removed_rows
	}
	return ChangedRowCounts{ added: added, removed: removed }
}

pub fn snapshot_base_text_string(snapshot &DiffSnapshot) OptionalText {
	if snapshot.base_text_exists { return some_text(snapshot.base_text.text.clone()) }
	return OptionalText{}
}

pub fn snapshot_secondary_diff(snapshot &DiffSnapshot) Snapshots {
	assert snapshot.secondary_diff.len <= 1
	if snapshot.secondary_diff.len == 0 { return Snapshots{} }
	return Snapshots{ values: [shared_snapshot_copy(&snapshot.secondary_diff[0])] }
}

pub fn snapshot_base_texts_definitely_eq(snapshot &DiffSnapshot, other &DiffSnapshot) bool {
	return snapshot.base_text_exists == other.base_text_exists && ((snapshot.base_text.buffer_id == other.base_text.buffer_id && version_equal(&snapshot.base_text.version, &other.base_text.version)) || (snapshot.base_text.text.len == 0 && other.base_text.text.len == 0))
}

pub enum HunkFilterKind {
	buffer_offsets
	buffer_anchors
	base_offsets
}

pub struct HunkFilter {
pub:
	kind    HunkFilterKind
	offsets ByteRange
	anchors AnchorRange
}

fn hunk_matches(hunk &InternalHunk, filter HunkFilter, buffer &TextSnapshot) bool {
	return match filter.kind {
		.buffer_offsets {
			range := anchor_range_offsets(buffer, hunk.buffer_range)
			range.end >= filter.offsets.start && range.start <= filter.offsets.end
		}
		.buffer_anchors {
			anchor_cmp(buffer, hunk.buffer_range.end, filter.anchors.start) >= 0 && anchor_cmp(buffer, hunk.buffer_range.start, filter.anchors.end) <= 0
		}
		.base_offsets {
			hunk.diff_base_byte_range.end >= filter.offsets.start && hunk.diff_base_byte_range.start <= filter.offsets.end
		}
	}
}

pub fn snapshot_hunks_intersecting_offsets(snapshot &DiffSnapshot, range ByteRange, buffer &TextSnapshot) Hunks {
	secondary := snapshot_secondary_diff(snapshot)
	return snapshot_hunks_intersecting_range_impl(snapshot, HunkFilter{ kind: .buffer_offsets, offsets: range }, buffer, &secondary)
}

pub fn snapshot_raw_hunks_intersecting_offsets(snapshot &DiffSnapshot, range ByteRange, buffer &TextSnapshot) Hunks {
	mut result := Hunks{}
	for hunk in snapshot.hunks {
		if !hunk_matches(&hunk, HunkFilter{ kind: .buffer_offsets, offsets: range }, buffer) {
			continue
		}
		result.values << materialize_raw_hunk(&hunk, buffer)
	}
	return result
}

fn materialize_raw_hunk(hunk &InternalHunk, buffer &TextSnapshot) DiffHunk {
	return DiffHunk{ range: anchor_range_points(buffer, hunk.buffer_range), buffer_range: hunk.buffer_range, diff_base_byte_range: hunk.diff_base_byte_range, base_word_diffs: hunk.base_word_diffs.clone(), buffer_word_diffs: hunk.buffer_word_diffs.clone() }
}

pub fn snapshot_hunks_intersecting_range_rev(snapshot &DiffSnapshot, range AnchorRange, buffer &TextSnapshot) Hunks {
	return snapshot_hunks_intersecting_range_rev_impl(snapshot, HunkFilter{ kind: .buffer_anchors, anchors: range }, buffer)
}

pub fn snapshot_hunks_intersecting_base_text_range(snapshot &DiffSnapshot, range ByteRange, buffer &TextSnapshot) Hunks {
	secondary := snapshot_secondary_diff(snapshot)
	return snapshot_hunks_intersecting_range_impl(snapshot, HunkFilter{ kind: .base_offsets, offsets: range }, buffer, &secondary)
}

pub fn snapshot_hunks_intersecting_base_text_range_rev(snapshot &DiffSnapshot, range ByteRange, buffer &TextSnapshot) Hunks {
	return snapshot_hunks_intersecting_range_rev_impl(snapshot, HunkFilter{ kind: .base_offsets, offsets: range }, buffer)
}

pub fn snapshot_hunks(snapshot &DiffSnapshot, buffer &TextSnapshot) Hunks {
	return snapshot_hunks_intersecting_range(snapshot, AnchorRange{ start: min_anchor(buffer.buffer_id), end: max_anchor(buffer.buffer_id) }, buffer)
}

pub fn snapshot_hunks_in_row_range(snapshot &DiffSnapshot, range RowRange, buffer &TextSnapshot) Hunks {
	return snapshot_hunks_intersecting_range(snapshot, AnchorRange{ start: anchor_before_point(buffer, Point{ row: range.start }), end: anchor_after_point(buffer, Point{ row: range.end }) }, buffer)
}

pub fn snapshot_range_to_hunk_range(snapshot &DiffSnapshot, range AnchorRange, buffer &TextSnapshot) HunkRange {
	forward := snapshot_hunks_intersecting_range(snapshot, range, buffer)
	reverse := snapshot_hunks_intersecting_range_rev(snapshot, range, buffer)
	if forward.values.len == 0 || reverse.values.len == 0 { return HunkRange{} }
	return HunkRange{ buffer: AnchorRange{ start: forward.values[0].buffer_range.start, end: reverse.values[0].buffer_range.end }, base: ByteRange{ start: forward.values[0].diff_base_byte_range.start, end: reverse.values[0].diff_base_byte_range.end } }
}

pub fn snapshot_base_text_range_for_buffer_range(snapshot &DiffSnapshot, range AnchorRange, buffer &TextSnapshot) ByteRange {
	points := anchor_range_points(buffer, range)
	patch := snapshot_patch_for_buffer_range(snapshot, points, buffer)
	start := point_to_offset(&snapshot.base_text, point_min(patch_edit_for_old_position(&patch, points.start).new.start, text_max_point(&snapshot.base_text)))
	end := point_to_offset(&snapshot.base_text, point_min(patch_edit_for_old_position(&patch, points.end).new.end, text_max_point(&snapshot.base_text)))
	return ByteRange{ start: min_u64(start, end), end: end }
}

pub fn snapshot_hunk_before_base_text_offset(snapshot &DiffSnapshot, target u64) int {
	mut index := 0
	for index < snapshot.hunks.len && snapshot.hunks[index].diff_base_byte_range.end < target {
		index++
	}
	if index == snapshot.hunks.len || target < snapshot.hunks[index].diff_base_byte_range.start {
		index--
	}
	if index >= 0 && target >= snapshot.hunks[index].diff_base_byte_range.start { return index }
	return -1
}

pub fn snapshot_hunk_before_buffer_anchor(snapshot &DiffSnapshot, target Anchor, buffer &TextSnapshot) int {
	mut index := 0
	for index < snapshot.hunks.len && anchor_cmp(buffer, snapshot.hunks[index].buffer_range.end, target) < 0 {
		index++
	}
	if index == snapshot.hunks.len || anchor_cmp(buffer, target, snapshot.hunks[index].buffer_range.start) < 0 {
		index--
	}
	if index >= 0 && anchor_cmp(buffer, target, snapshot.hunks[index].buffer_range.start) >= 0 {
		return index
	}
	return -1
}

pub fn snapshot_hunks_intersecting_range_impl(snapshot &DiffSnapshot, filter HunkFilter, buffer &TextSnapshot, secondary &Snapshots) Hunks {
	assert secondary.values.len <= 1
	mut result := Hunks{}
	mut pending_index := 0
	mut secondary_index := 0
	maximum := text_max_point(buffer)
	for hunk in snapshot.hunks {
		if !hunk_matches(&hunk, filter, buffer) { continue }
		start_anchor := hunk.buffer_range.start
		if !anchor_valid(buffer, start_anchor) { continue }
		start := anchor_point(buffer, start_anchor)
		mut end := anchor_point(buffer, hunk.buffer_range.end)
		mut end_anchor := hunk.buffer_range.end
		if end.column > 0 && point_cmp(end, maximum) < 0 {
			end.row++
			end.column = 0
			end_anchor = anchor_before_point(buffer, end)
		}
		mut status := SecondaryStatus.no_secondary_hunk
		mut has_pending := false
		for pending_index < snapshot.pending_hunks.len && anchor_cmp(buffer, snapshot.pending_hunks[pending_index].buffer_range.end, start_anchor) < 0 {
			pending_index++
		}
		if pending_index < snapshot.pending_hunks.len {
			pending := &snapshot.pending_hunks[pending_index]
			mut pending_range := anchor_range_points(buffer, pending.buffer_range)
			if pending_range.end.column > 0 {
				pending_range.end.row++
				pending_range.end.column = 0
			}
			if pending_range == PointRange{ start: start, end: end } && !buffer.api.has_edits_in_range(buffer, &pending.buffer_version, AnchorRange{ start: start_anchor, end: end_anchor }) {
				if pending.sense == .suppress { continue }
				has_pending = true
				status = if pending.stage {
					.secondary_hunk_removal_pending
				} else {
					.secondary_hunk_addition_pending
				}
			}
		}
		if secondary.values.len == 1 && !has_pending {
			other := &secondary.values[0]
			for secondary_index < other.hunks.len && anchor_cmp(buffer, other.hunks[secondary_index].buffer_range.end, start_anchor) < 0 {
				secondary_index++
			}
			if secondary_index < other.hunks.len {
				secondary_hunk := &other.hunks[secondary_index]
				mut secondary_range := anchor_range_points(buffer, secondary_hunk.buffer_range)
				if secondary_range.end.column > 0 {
					secondary_range.end.row++
					secondary_range.end.column = 0
				}
				if secondary_range.start == secondary_range.end && secondary_hunk.diff_base_byte_range.start == secondary_hunk.diff_base_byte_range.end {
					// ignore
				} else if secondary_range == PointRange{ start: start, end: end } {
					status = .has_secondary_hunk
				} else if point_cmp(secondary_range.start, end) <= 0 {
					status = .overlaps_with_secondary_hunk
				}
			}
		}
		result.values << DiffHunk{ range: PointRange{ start: start, end: end }, buffer_range: AnchorRange{ start: start_anchor, end: end_anchor }, diff_base_byte_range: hunk.diff_base_byte_range, secondary_status: status, buffer_word_diffs: hunk.buffer_word_diffs.clone(), base_word_diffs: hunk.base_word_diffs.clone() }
	}
	return result
}

pub fn snapshot_hunks_intersecting_range_rev_impl(snapshot &DiffSnapshot, filter HunkFilter, buffer &TextSnapshot) Hunks {
	mut result := Hunks{}
	for i := snapshot.hunks.len - 1; i >= 0; i-- {
		if hunk_matches(&snapshot.hunks[i], filter, buffer) {
			result.values << materialize_raw_hunk(&snapshot.hunks[i], buffer)
		}
	}
	return result
}

pub fn snapshot_hunks_intersecting_range(snapshot &DiffSnapshot, range AnchorRange, buffer &TextSnapshot) Hunks {
	return snapshot_hunks_intersecting_offsets(snapshot, anchor_range_offsets(buffer, range), buffer)
}

pub fn snapshot_raw_hunks_intersecting_range(snapshot &DiffSnapshot, range AnchorRange, buffer &TextSnapshot) Hunks {
	return snapshot_raw_hunks_intersecting_offsets(snapshot, anchor_range_offsets(buffer, range), buffer)
}
