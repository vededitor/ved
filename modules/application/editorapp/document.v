// SPDX-License-Identifier: GPL-3.0-or-later
// The buffer algorithms and their Rust logic comments remain in textbuffer/,
// translated from crates/text/src/text.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. These functions attach that real
// implementation to the single-document native application.
module editorapp

import modules.text.textbuffer as tb

pub fn new_document(text string) !Document {
	$if !ownership ? {
		$compile_error('editorapp requires V -ownership')
	}
	validate_document_text(&text)!
	buffer := tb.Buffer.new(1, tb.BufferId.new(1)!, text)
	ending := buffer.snapshot_value.line_ending()
	mut document := Document{
		buffer: buffer
		saved_line_ending: ending
	}
	document.refresh_index()
	return document
}

pub fn new_untitled() Document {
	return new_document(''.to_owned()) or { panic(err) }
}

pub fn (d &Document) text() string { return d.buffer.snapshot_value.text() }

pub fn (d &Document) len() int { return d.buffer.snapshot_value.len() }

pub fn (d &Document) revision() u32 { return d.buffer.lamport_clock.value }

pub fn (d &Document) line_count() int { return d.line_starts.len }

pub fn (d &Document) caret_anchor() tb.Anchor { return d.navigation_anchor(d.cursor) }

pub fn (d &Document) navigation_anchor(offset int) tb.Anchor {
	return if offset == d.len() {
		d.buffer.snapshot_value.anchor_before(offset)
	} else {
		d.buffer.snapshot_value.anchor_after(offset)
	}
}

pub fn (d &Document) offset_for_anchor(anchor &tb.Anchor) int {
	return d.buffer.snapshot_value.offset_for_anchor(anchor)
}

pub fn (d &Document) line_start(row int) int {
	if row <= 0 { return 0 }
	if row >= d.line_starts.len { return d.len() }
	return d.line_starts[row]
}

pub fn (d &Document) line_end(row int) int {
	if row < 0 { return 0 }
	if row + 1 >= d.line_starts.len { return d.len() }
	return d.line_starts[row + 1] - 1
}

pub fn (d &Document) line(row int) string {
	if row < 0 || row >= d.line_count() { return ''.to_owned() }
	return d.text_range(d.line_start(row), d.line_end(row))
}

pub fn (d &Document) text_range(start int, end int) string {
	first := d.clip_offset(start)
	last := imax(first, d.clip_offset(end))
	return d.buffer.snapshot_value.visible_text[first..last].clone()
}

pub fn (d &Document) selection_range() SelectionRange {
	return SelectionRange{ start: imin(d.anchor, d.cursor), end: imax(d.anchor, d.cursor) }
}

pub fn (d &Document) has_selection() bool { return d.cursor != d.anchor }

pub fn (d &Document) selected_text() string {
	range := d.selection_range()
	return d.buffer.snapshot_value.visible_text[range.start..range.end].clone()
}

// Dirty state is a comparison with the saved content, not a historical flag.
// Saving, undoing, and redoing therefore cannot accidentally restore a stale
// "clean" bit when the document no longer matches the last successful save.
pub fn (d &Document) is_dirty() bool {
	return d.buffer.snapshot_value.visible_text != d.saved_text
		|| (d.line_count() > 1 && d.line_ending() != d.saved_line_ending)
}

// A path assigned to a new document is only a proposed destination. Reading
// or successfully saving a file establishes the disk baseline used by Save.
pub fn (d &Document) has_saved_file() bool { return d.has_disk_snapshot }

pub fn (d &Document) line_ending() tb.LineEnding { return d.buffer.snapshot_value.line_ending() }

pub fn (d &Document) line_ending_label() string { return d.line_ending().label() }

// A closed tab owns its view settings. Project Search retains the
// document's text and edit transactions independently of that tab.
pub fn (mut d Document) clear_closed_tab_state() {
	d.read_only = false
	d.bookmarks.clear()
	d.unfold_all()
	d.change_navigation_index = none
	d.update_selection(0, 0, false)
	d.select_next = SelectNextState{}
	d.selection_undo.clear()
	d.selection_redo.clear()
}

pub fn (mut d Document) set_cursor(offset int, extend bool) {
	d.select_range(if extend { d.anchor } else { offset }, offset)
}

pub fn (mut d Document) select_range(start int, end int) {
	d.update_selection(start, end, true)
}

// A mouse drag records its first change and previews subsequent positions.
pub fn (mut d Document) update_selection(anchor int, cursor int, record_history bool) bool {
	next_anchor := d.clip_offset(anchor)
	next_cursor := d.clip_offset(cursor)
	changed := next_anchor != d.anchor || next_cursor != d.cursor || d.has_other_selections()
	if changed && record_history { d.remember_selection() }
	d.break_undo_group()
	d.others.clear()
	d.anchor = next_anchor
	d.cursor = next_cursor
	d.preferred_column = -1
	d.prune_bracket_pairs()
	return changed
}

pub fn (mut d Document) select_all() {
	d.select_range(0, d.len())
}

fn (mut d Document) refresh_index() {
	d.line_starts = [0]
	for i, byte in d.buffer.snapshot_value.visible_text {
		if byte == `\n` { d.line_starts << i + 1 }
	}
	d.cursor = d.clip_offset(d.cursor)
	d.anchor = d.clip_offset(d.anchor)
	for index in 0 .. d.others.len {
		d.others[index] = SelectionState{ cursor: d.clip_offset(d.others[index].cursor), anchor: d.clip_offset(d.others[index].anchor) }
	}
	d.preferred_column = -1
}

// Like Editor::insert in crates/editor/src/input.rs, insertion replaces the
// selected range.
pub fn (mut d Document) insert(text string) ! {
	range := d.selection_range()
	d.replace_range(range.start, range.end, text)!
}

// The drop offset is measured in the original document. Keep the edits
// separate so anchors in the text between the source and drop remain intact.
pub fn (mut d Document) move_selected_text(offset int) !bool {
	range := d.selection_range()
	if range.start == range.end || (offset >= range.start && offset <= range.end) { return false }
	if d.read_only { return error('The document is read-only.') }
	d.validate_edit_range(offset, offset)!
	length := range.end - range.start
	backward := d.cursor < d.anchor
	start := if offset < range.start { offset } else { offset - length }
	selection := SelectionState{
		anchor: if backward { start + length } else { start }
		cursor: if backward { start } else { start + length }
	}
	mut edits := []tb.TextEdit{len: 2}
	insertion := if offset < range.start { 0 } else { 1 }
	edits[insertion] = tb.TextEdit{ range: tb.Range[int]{ start: offset, end: offset }, text: d.selected_text() }
	edits[1 - insertion] = tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: ''.to_owned() }
	d.apply_separate_edits(edits, selection)
	return true
}

pub fn (mut d Document) copy_selected_text(offset int) !bool {
	if !d.has_selection() { return false }
	if d.read_only { return error('The document is read-only.') }
	d.validate_edit_range(offset, offset)!
	shift := offset - d.selection_range().start
	d.apply_edit_shifting_selection(offset, offset, d.selected_text(), shift)
	return true
}

pub fn (mut d Document) replace_range(start int, end int, text string) ! {
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(&text)!
	d.validate_edit_range(start, end)!
	d.replace_normalized_range(start, end, tb.normalize_text(&text))
}

fn (mut d Document) replace_normalized_range(start int, end int, normalized string) {
	cursor := start + normalized.len
	if d.buffer.snapshot_value.visible_text[start..end] == normalized {
		if d.cursor != cursor || d.anchor != cursor { d.remember_selection() }
		d.others.clear()
		d.cursor = cursor
		d.anchor = cursor
		drop_owned(normalized)
		return
	}
	d.apply_edits([tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: normalized }],
		SelectionState{ cursor: cursor, anchor: cursor }, true)
}

fn (d &Document) validate_edit_range(start int, end int) ! {
	if end < start || d.clip_offset(start) != start || d.clip_offset(end) != end {
		return error('The edit range is invalid or splits a UTF-8 character.')
	}
}

pub fn (mut d Document) backspace() ! {
	range := d.selection_range()
	start := if range.start == range.end {
		d.previous_indentation_stop() or { d.previous_cursor_boundary(range.start) }
	} else {
		range.start
	}
	d.replace_range(start, range.end, ''.to_owned())!
}

pub fn (mut d Document) delete_forward() ! {
	range := d.selection_range()
	end := if range.start == range.end { d.next_cursor_boundary(range.end) } else { range.end }
	d.replace_range(range.start, end, ''.to_owned())!
}

// Copy and Trim handles each selection independently. As with Copy, a
// single caret includes its line ending, while multiple parts use one
// separator between them.
pub fn (d &Document) copy_and_trim_text() string {
	if !d.has_other_selections() {
		return d.trimmed_copy_range(d.selection_range(), true)
	}
	mut parts := []string{cap: d.selection_count()}
	for selection in d.selections() {
		parts << d.trimmed_copy_range(selection.range(), false)
	}
	return parts.join('\n')
}

// Remove the first line's indentation unless the selection starts past
// it or a nonblank line has less indentation.
fn (d &Document) trimmed_copy_range(range SelectionRange, include_line_ending bool) string {
	if range.start == range.end {
		row := d.position(range.start).row
		end := if include_line_ending { d.line_start(row + 1) } else { d.line_end(row) }
		return d.text_range(d.indentation_end(row), end)
	}
	plain := d.text_range(range.start, range.end)
	first_row := d.position(range.start).row
	last_row := d.position(range.end).row
	if last_row == first_row { return plain }
	first_start := d.line_start(first_row)
	indent := d.indentation_end(first_row) - first_start
	if indent == 0 || range.start - first_start > indent { return plain }
	mut lines := [d.text_range(first_start + indent, d.line_end(first_row))]
	for row in first_row + 1 .. last_row + 1 {
		start := d.line_start(row)
		end := if row == last_row { range.end } else { d.line_end(row) }
		if end == start {
			lines << ''
			continue
		}
		if d.indentation_end(row) - start < indent {
			drop_owned(lines)
			return plain
		}
		lines << d.text_range(imin(start + indent, end), end)
	}
	drop_owned(plain)
	return lines.join('\n')
}
