// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import textbuffer as tb

pub fn (mut d Document) toggle_bookmark() bool {
	row := d.position(d.cursor).row
	mut removed := false
	// Edits can bring several marks onto one line. Toggle must clear them all.
	for index := d.bookmarks.len - 1; index >= 0; index-- {
		if d.bookmark_row(&d.bookmarks[index]) == row {
			d.bookmarks.delete(index)
			removed = true
		}
	}
	if removed { return false }
	d.bookmarks << d.buffer.snapshot_value.anchor_after(d.line_start(row))
	return true
}

fn (d &Document) bookmark_row(anchor &tb.Anchor) int {
	return d.position(d.buffer.snapshot_value.offset_for_anchor(anchor)).row
}

pub fn (d &Document) bookmark_rows() []int {
	mut rows := []int{cap: d.bookmarks.len}
	for anchor in d.bookmarks { rows << d.bookmark_row(&anchor) }
	rows.sort()
	return rows
}

pub fn (d &Document) adjacent_bookmark(backward bool) ?int {
	rows := d.bookmark_rows()
	defer { drop_owned(rows) }
	if rows.len == 0 { return none }
	current := d.position(d.cursor).row
	if backward {
		for index := rows.len - 1; index >= 0; index-- {
			if rows[index] < current { return rows[index] }
		}
		return rows.last()
	}
	for row in rows {
		if row > current { return row }
	}
	return rows[0]
}
