// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

struct CompareState implements Copy {
mut:
	start_set              bool
	start                  Anchor
	end_set                bool
	end                    Anchor
	base_start_set         bool
	base_start             Anchor
	base_end_set           bool
	base_end               Anchor
	last_unchanged         ?Anchor
	has_changes            bool
	extended_end_candidate ?Anchor
}

fn compare_set_start(mut state CompareState, start Anchor, base_start Anchor) {
	if !state.start_set {
		state.start_set = true
		state.start = start
	}
	if !state.base_start_set {
		state.base_start_set = true
		state.base_start = base_start
	}
}

fn compare_extend_base_end(mut state CompareState, end Anchor, base &TextSnapshot) {
	if !state.base_end_set || anchor_cmp(base, end, state.base_end) > 0 {
		state.base_end_set = true
		state.base_end = end
	}
}

fn hunk_equal(a &InternalHunk, b &InternalHunk) bool {
	return a.buffer_range == b.buffer_range && a.diff_base_byte_range == b.diff_base_byte_range && a.diff_base_point_range == b.diff_base_point_range && a.buffer_word_diffs == b.buffer_word_diffs && a.base_word_diffs == b.base_word_diffs
}

pub fn compare_hunks(new_hunks &InternalHunks, old_hunks &InternalHunks, old_snapshot &TextSnapshot, new_snapshot &TextSnapshot, old_base &TextSnapshot, new_base &TextSnapshot) DiffChanged {
	mut state := CompareState{}
	mut ni := 0
	mut oi := 0
	base_changed := old_base.buffer_id != new_base.buffer_id || version_changed_since(&new_base.version, &old_base.version)
	for ni < new_hunks.values.len || oi < old_hunks.values.len {
		if ni < new_hunks.values.len && oi < old_hunks.values.len {
			new_hunk := &new_hunks.values[ni]
			old_hunk := &old_hunks.values[oi]
			order := anchor_cmp(new_snapshot, new_hunk.buffer_range.start, old_hunk.buffer_range.start)
			if order < 0 {
				state.has_changes = true
				state.extended_end_candidate = none
				compare_set_start(mut state, new_hunk.buffer_range.start, anchor_before(new_base, new_hunk.diff_base_byte_range.start))
				state.end_set = true
				state.end = copy_anchor(new_hunk.buffer_range.end)
				compare_extend_base_end(mut state, anchor_after(new_base, new_hunk.diff_base_byte_range.end), new_base)
				ni++
			} else if order == 0 {
				base_differs := base_changed && text_slice(old_base, old_hunk.diff_base_byte_range) != text_slice(new_base, new_hunk.diff_base_byte_range)
				if !hunk_equal(new_hunk, old_hunk) || base_differs {
					state.has_changes = true
					state.extended_end_candidate = none
					compare_set_start(mut state, new_hunk.buffer_range.start, anchor_before(new_base, new_hunk.diff_base_byte_range.start))
					state.end_set = true
					state.end = anchor_max(new_snapshot, old_hunk.buffer_range.end, new_hunk.buffer_range.end)
					state.base_end_set = true
					state.base_end = anchor_max(new_base, anchor_after(old_base, old_hunk.diff_base_byte_range.end), anchor_after(new_base, new_hunk.diff_base_byte_range.end))
				} else if !state.has_changes {
					state.last_unchanged = copy_anchor(new_hunk.buffer_range.end)
				} else if state.extended_end_candidate == none {
					state.extended_end_candidate = copy_anchor(new_hunk.buffer_range.start)
				}
				ni++
				oi++
			} else {
				state.has_changes = true
				state.extended_end_candidate = none
				compare_set_start(mut state, old_hunk.buffer_range.start, anchor_after(old_base, old_hunk.diff_base_byte_range.start))
				state.end_set = true
				state.end = copy_anchor(old_hunk.buffer_range.end)
				compare_extend_base_end(mut state, anchor_after(old_base, old_hunk.diff_base_byte_range.end), new_base)
				oi++
			}
			continue
		}
		if ni < new_hunks.values.len {
			new_only := &new_hunks.values[ni]
			state.has_changes = true
			state.extended_end_candidate = none
			compare_set_start(mut state, new_only.buffer_range.start, anchor_after(new_base, new_only.diff_base_byte_range.start))
			if !state.end_set || anchor_cmp(new_snapshot, state.end, new_only.buffer_range.end) <= 0 {
				state.end_set = true
				state.end = copy_anchor(new_only.buffer_range.end)
			}
			compare_extend_base_end(mut state, anchor_after(new_base, new_only.diff_base_byte_range.end), new_base)
			ni++
		} else {
			old_only := &old_hunks.values[oi]
			state.has_changes = true
			state.extended_end_candidate = none
			compare_set_start(mut state, old_only.buffer_range.start, anchor_after(old_base, old_only.diff_base_byte_range.start))
			if !state.end_set || anchor_cmp(new_snapshot, state.end, old_only.buffer_range.end) <= 0 {
				state.end_set = true
				state.end = copy_anchor(old_only.buffer_range.end)
			}
			compare_extend_base_end(mut state, anchor_after(old_base, old_only.diff_base_byte_range.end), new_base)
			oi++
		}
	}
	if !state.has_changes { return DiffChanged{} }
	assert state.start_set && state.end_set && state.base_start_set && state.base_end_set
	changed := AnchorRange{ start: state.start, end: state.end }
	lower := anchor_min(new_snapshot, state.last_unchanged or { min_anchor(new_snapshot.buffer_id) }, changed.start)
	upper := anchor_max(new_snapshot, state.extended_end_candidate or { max_anchor(new_snapshot.buffer_id) }, changed.end)
	before_edits := new_snapshot.api.anchored_edits(new_snapshot, &old_snapshot.version, AnchorRange{ start: lower, end: changed.start })
	after_edits := new_snapshot.api.anchored_edits(new_snapshot, &old_snapshot.version, AnchorRange{ start: changed.end, end: upper })
	mut extended_start := changed.start
	mut extended_end := changed.end
	for i, range in before_edits.ranges {
		if i == 0 || anchor_cmp(new_snapshot, range.start, extended_start) < 0 {
			extended_start = range.start
		}
	}
	for i, range in after_edits.ranges {
		if i == 0 || anchor_cmp(new_snapshot, range.end, extended_end) > 0 {
			extended_end = range.end
		}
	}
	return DiffChanged{ changed_range: changed, base_text_changed_range: ByteRange{ start: anchor_offset(new_base, state.base_start), end: anchor_offset(new_base, state.base_end) }, extended_range: AnchorRange{ start: extended_start, end: extended_end } }
}

fn union_anchor_range(existing ?AnchorRange, additional AnchorRange, buffer &TextSnapshot) AnchorRange {
	if value := existing {
		return AnchorRange{ start: anchor_min(buffer, value.start, additional.start), end: anchor_max(buffer, value.end, additional.end) }
	}
	return additional
}

fn union_byte_range(existing ?ByteRange, additional ByteRange) ByteRange {
	if value := existing {
		return ByteRange{ start: min_u64(value.start, additional.start), end: max_u64(value.end, additional.end) }
	}
	return additional
}

fn extend_change(mut change DiffChanged, buffer_range AnchorRange, base_range ByteRange, buffer &TextSnapshot) {
	change.changed_range = union_anchor_range(change.changed_range, buffer_range, buffer)
	change.extended_range = union_anchor_range(change.extended_range, buffer_range, buffer)
	change.base_text_changed_range = union_byte_range(change.base_text_changed_range, base_range)
}
