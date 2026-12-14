// SPDX-License-Identifier: GPL-3.0-or-later
module actionlog

// Rope positions are UTF-8 byte columns. These small adapters retain Rope's
// line/point operations without substituting a character index for a byte index.
pub fn max_point(text &string) Point {
	mut row := u32(0)
	mut column := u32(0)
	for byte in text.bytes() {
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn point_to_offset(text &string, point Point) int {
	mut row := u32(0)
	mut start := 0
	for i in 0 .. text.len {
		if row == point.row { return int_min(start + int(point.column), text.len) }
		if (*text)[i] == `\n` {
			row++
			start = i + 1
		}
	}
	if row == point.row { return int_min(start + int(point.column), text.len) }
	return text.len
}

pub fn offset_to_point(text &string, offset int) Point {
	end := int_min(int_max(offset, 0), text.len)
	mut result := Point{}
	for i in 0 .. end {
		if (*text)[i] == `\n` {
			result.row++
			result.column = 0
		} else {
			result.column++
		}
	}
	return result
}

fn line_len(text &string, row u32) u32 {
	start := point_to_offset(text, Point{ row: row })
	mut end := start
	for end < text.len && (*text)[end] != `\n` { end++ }
	return u32(end - start)
}

fn row_bytes(text &string, range RowRange) ByteRange {
	return ByteRange{ start: point_to_offset(text, Point{ row: range.start }), end: point_to_offset(text, Point{ row: range.end }) }
}

fn slice_rows(text &string, range RowRange) string {
	bytes := row_bytes(text, range)
	return (*text)[bytes.start..bytes.end]
}

fn replace_bytes(text &string, range ByteRange, replacement &string) string {
	assert range.start >= 0 && range.start <= range.end && range.end <= text.len
	return (*text)[..range.start] + *replacement + (*text)[range.end..]
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn points_equal(a Point, b Point) bool { return a.row == b.row && a.column == b.column }

fn min_point(a Point, b Point) Point {
	if a.row < b.row || (a.row == b.row && a.column < b.column) { return a }
	return b
}

fn row_overlap(a RowRange, b RowRange) bool { return a.start < b.end && b.start < a.end }

// Translate point edits to whole-row patches. A newline inserted at a nonfinal
// line end belongs to the following row; zero-column boundaries stay exclusive.
pub fn point_to_row_edit(edit PointEdit, old_text &string, new_text &string) RowEdit {
	start := point_to_offset(new_text, edit.new.start)
	if edit.old.start.column == line_len(old_text, edit.old.start.row)
		&& start < new_text.len && (*new_text)[start] == `\n`
		&& !points_equal(edit.old.start, max_point(old_text)) {
		return RowEdit{ old: RowRange{edit.old.start.row + 1, edit.old.end.row + 1}, new: RowRange{edit.new.start.row + 1, edit.new.end.row + 1} }
	}
	if edit.old.start.column == 0 && edit.old.end.column == 0 && edit.new.end.column == 0 {
		return RowEdit{ old: RowRange{edit.old.start.row, edit.old.end.row}, new: RowRange{edit.new.start.row, edit.new.end.row} }
	}
	return RowEdit{ old: RowRange{edit.old.start.row, edit.old.end.row + 1}, new: RowRange{edit.new.start.row, edit.new.end.row + 1} }
}

// Snapshot changes come from the CRDT's versioned edit history, not a textual
// approximation. Merge adjacent row ranges exactly as the source iterator does.
pub fn diff_snapshots(host &Host, old_snapshot &Snapshot, new_snapshot &Snapshot) ![]RowEdit {
	core := host.core.get()
	point_edits := core.api.edits_since(core.id, old_snapshot.data_ref(), new_snapshot.data_ref())!
	return merge_snapshot_edits(&point_edits, &old_snapshot.data_ref().text, &new_snapshot.data_ref().text)
}

pub fn merge_snapshot_edits(edits &[]PointEdit, old_text &string, new_text &string) []RowEdit {
	mut rows := []RowEdit{}
	mut index := 0
	for index < edits.len {
		mut edit := point_to_row_edit(edits[index], old_text, new_text)
		index++
		for index < edits.len {
			next := point_to_row_edit(edits[index], old_text, new_text)
			if edit.old.end < next.old.start { break }
			edit.old.end = next.old.end
			edit.new.end = next.new.end
			index++
		}
		rows << edit
	}
	return rows
}

// Rebase independent user edits into the agent's old text. A conflicting cluster
// consumes all intersecting edits without applying any part of that cluster.
pub fn apply_non_conflicting_edits(patch &[]RowEdit, edits []RowEdit, old_text string, new_text &string) EditApplication {
	mut text := old_text
	mut old_index := 0
	mut new_index := 0
	mut applied_delta := i64(0)
	mut rebased_delta := i64(0)
	mut changed := false
	for new_index < edits.len {
		mut new_edit := edits[new_index]
		new_index++
		mut conflict := false
		// BEGIN action_log source comments L1153-L1153
		// Advance old edits that precede or intersect the incoming user edit. Preserve
		// empty-range boundary conflicts and the original rebasing row deltas.
		// END action_log source comments
		// Advance old edits before or intersecting this new edit. Nonempty touching
		// ranges do not conflict; a zero-length deletion at that boundary does.
		for old_index < patch.len {
			old_edit := patch[old_index]
			if new_edit.old.end < old_edit.new.start
				|| (old_edit.new.start != old_edit.new.end && new_edit.old.end == old_edit.new.start) {
				break
			} else if new_edit.old.start > old_edit.new.end
				|| (old_edit.new.start != old_edit.new.end && new_edit.old.start == old_edit.new.end) {
				old_index++
				rebased_delta += i64(old_edit.new_len()) - i64(old_edit.old_len())
			} else {
				conflict = true
				if new_index < edits.len && row_overlap(edits[new_index].old, old_edit.new) {
					new_edit = edits[new_index]
					new_index++
				} else {
					old_index++
					rebased_delta += i64(old_edit.new_len()) - i64(old_edit.old_len())
				}
			}
		}
		if !conflict {
			// BEGIN action_log source comments L1179-L1179
			// An independent user edit can be applied to the old text after adjusting its
			// old row range for both previously applied and rebased deltas.
			// END action_log source comments
			// The edit does not intersect the old patch, so apply it to the rebased base.
			new_edit.old.start = u32(i64(new_edit.old.start) + applied_delta - rebased_delta)
			new_edit.old.end = u32(i64(new_edit.old.end) + applied_delta - rebased_delta)
			old_bytes := row_bytes(&text, new_edit.old)
			replacement := slice_rows(new_text, new_edit.new)
			text = replace_bytes(&text, old_bytes, &replacement)
			applied_delta += i64(new_edit.new_len()) - i64(new_edit.old_len())
			changed = true
		}
	}
	return EditApplication{ text: text, changed: changed }
}

fn push_patch(mut edits []RowEdit, edit RowEdit) {
	if edit.old.start == edit.old.end && edit.new.start == edit.new.end { return }
	if edits.len > 0 {
		last := edits[edits.len - 1]
		if last.old.end >= edit.old.start {
			edits[edits.len - 1].old.end = edit.old.end
			edits[edits.len - 1].new.end = edit.new.end
			return
		}
	}
	edits << edit
}

// Committed edits are accepted only when both old row ranges and replacement
// text exactly match an unreviewed edit. Equal buffer/git contents accept all.
pub fn keep_matching_committed_edits(agent_base &string, git_base &string, buffer_text &string, unreviewed &[]RowEdit, committed &[]RowEdit) string {
	if *buffer_text == *git_base { return git_base.clone() }
	mut new_base := agent_base.clone()
	mut index := 0
	mut row_delta := i64(0)
	for edit in committed {
		for index < unreviewed.len {
			pending := unreviewed[index]
			if edit.old.start == pending.old.start && edit.old.end == pending.old.end {
				candidate := slice_rows(buffer_text, pending.new)
				committed_new := slice_rows(git_base, edit.new)
				// BEGIN action_log source comments L417-L418
				// Accept a committed hunk only when its old row range and replacement text match
				// the pending agent edit; a matching range alone is insufficient.
				// END action_log source comments
				// Matching committed and unreviewed edits mean the user wants to keep it.
				if candidate == committed_new {
					range := RowRange{u32(i64(pending.old.start) + row_delta), u32(i64(pending.old.end) + row_delta)}
					new_base = replace_bytes(&new_base, row_bytes(&new_base, range), &candidate)
					row_delta += i64(pending.new_len()) - i64(pending.old_len())
				}
			} else if pending.old.start >= edit.old.end {
				break
			}
			index++
		}
	}
	return new_base
}
