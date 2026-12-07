// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import textbuffer as tb

struct LineRows implements Copy {
	first int
	last  int
}

// A selection ending at column zero leaves that final line untouched.
fn (d &Document) selected_rows() LineRows {
	range := d.selection_range()
	first := d.position(range.start).row
	mut last := d.position(range.end).row
	if last > first && range.end == d.line_start(last) { last-- }
	return LineRows{ first: first, last: last }
}

pub fn (mut d Document) duplicate_lines(down bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	block := d.buffer.snapshot_value.visible_text[start..end]
	if down {
		d.apply_line_edit(end, end, '\n' + block, end - start + 1)
	} else {
		d.apply_line_edit(start, start, block + '\n', 0)
	}
}

pub fn (mut d Document) move_lines(down bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	mut last_movable := d.line_count() - 1
	// A final newline creates an empty row at EOF. Keep it as the document
	// terminator when swapping the preceding lines.
	if last_movable > 0 && d.line_start(last_movable) == d.len() { last_movable-- }
	if rows.last > last_movable || (down && rows.last == last_movable)
		|| (!down && rows.first == 0) {
		return
	}
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	block := d.buffer.snapshot_value.visible_text[start..end]
	if down {
		next := rows.last + 1
		line := d.line(next)
		shift := line.len + 1
		d.apply_line_edit(start, d.line_end(next), line + '\n' + block, shift)
	} else {
		previous := rows.first - 1
		destination := d.line_start(previous)
		line := d.line(previous)
		d.apply_line_edit(destination, end, block + '\n' + line, destination - start)
	}
}

fn (mut d Document) apply_line_edit(start int, end int, text string, shift int) {
	length := d.len() - (end - start) + text.len
	// Moving a selection to an unterminated last line can remove the final
	// separator from the selection. Clamp its endpoint to the new EOF.
	selection := SelectionState{
		anchor: imin(length, d.anchor + shift)
		cursor: imin(length, d.cursor + shift)
	}
	if d.buffer.snapshot_value.visible_text[start..end] == text {
		d.select_range(selection.anchor, selection.cursor)
		return
	}
	d.break_undo_group()
	d.apply_edits([tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: text }], selection)
	d.break_undo_group()
}
