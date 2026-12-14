// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb

struct Bookmark implements Owned {
	anchor tb.Anchor
mut:
	label string
}

pub fn (mut d Document) toggle_bookmark() bool {
	row := d.position(d.cursor).row
	mut removed := false
	// Edits can bring several marks onto one line. Toggle must clear them all.
	for index := d.bookmarks.len - 1; index >= 0; index-- {
		if d.bookmark_row(&d.bookmarks[index].anchor) == row {
			d.bookmarks.delete(index)
			removed = true
		}
	}
	if removed { return false }
	d.bookmarks << Bookmark{ anchor: d.buffer.snapshot_value.anchor_after(d.line_start(row)) }
	return true
}

fn (d &Document) bookmark_row(anchor &tb.Anchor) int {
	return d.position(d.buffer.snapshot_value.offset_for_anchor(anchor)).row
}

fn (d &Document) bookmark_index(row int) ?int {
	for index in 0 .. d.bookmarks.len {
		if d.bookmark_row(&d.bookmarks[index].anchor) == row { return index }
	}
	return none
}

pub fn (d &Document) bookmark_label_at_caret() ?string {
	row := d.position(d.cursor).row
	index := d.bookmark_index(row)?
	return d.bookmarks[index].label.clone()
}

// Returns true when this also creates a bookmark.
pub fn (mut d Document) set_bookmark_label(label string) bool {
	row := d.position(d.cursor).row
	index := d.bookmark_index(row) or {
		d.bookmarks << Bookmark{
			anchor: d.buffer.snapshot_value.anchor_after(d.line_start(row))
			label: label
		}
		return true
	}
	d.bookmarks[index].label = label
	return false
}

pub fn (d &Document) bookmark_labels() map[int]string {
	mut labels := map[int]string{}
	for index in 0 .. d.bookmarks.len {
		row := d.bookmark_row(&d.bookmarks[index].anchor)
		if row !in labels { labels[row] = d.bookmarks[index].label.clone() }
	}
	return labels
}

// Restore logical rows as anchors in the current buffer.
pub fn (mut d Document) restore_bookmarks(labels &map[int]string) {
	d.bookmarks.clear()
	for row, label in labels {
		if row < 0 || row >= d.line_count() { continue }
		d.bookmarks << Bookmark{
			anchor: d.buffer.snapshot_value.anchor_after(d.line_start(row))
			label: label.clone()
		}
	}
}

pub fn (d &Document) bookmark_rows() []int {
	mut rows := []int{cap: d.bookmarks.len}
	for index in 0 .. d.bookmarks.len { rows << d.bookmark_row(&d.bookmarks[index].anchor) }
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
