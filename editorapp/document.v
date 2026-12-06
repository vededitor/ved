// SPDX-License-Identifier: GPL-3.0-or-later
// The buffer algorithms and their Rust logic comments remain in textbuffer/,
// translated from crates/text/src/text.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. These functions attach that real
// implementation to the single-document native application.
module editorapp

import textbuffer as tb

pub fn new_document(text string) !Document {
	$if !ownership ? {
		$compile_error('editorapp requires V -ownership')
	}
	validate_document_text(&text)!
	mut document := Document{
		buffer: tb.Buffer.new(1, tb.BufferId.new(1)!, text)
	}
	document.refresh_index()
	return document
}

pub fn new_untitled() Document {
	return new_document(''.to_owned()) or { panic(err) }
}

pub fn (d &Document) text() string { return d.buffer.snapshot_value.text() }

pub fn (d &Document) len() int { return d.buffer.snapshot_value.len() }

pub fn (d &Document) line_count() int { return d.line_starts.len }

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
	return d.buffer.snapshot_value.visible_text[d.line_start(row)..d.line_end(row)].clone()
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
}

// A path assigned to a new document is only a proposed destination. Reading
// or successfully saving a file establishes the disk baseline used by Save.
pub fn (d &Document) has_saved_file() bool { return d.has_disk_snapshot }

pub fn (d &Document) line_ending_label() string {
	return d.buffer.snapshot_value.line_ending().label()
}

pub fn (mut d Document) set_cursor(offset int, extend bool) {
	d.break_undo_group()
	d.cursor = d.clip_offset(offset)
	if !extend { d.anchor = d.cursor }
	d.preferred_column = -1
}

pub fn (mut d Document) select_range(start int, end int) {
	d.break_undo_group()
	d.anchor = d.clip_offset(start)
	d.cursor = d.clip_offset(end)
	d.preferred_column = -1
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
	d.preferred_column = -1
}

// Like Editor::insert in crates/editor/src/input.rs, insertion replaces the
// selected range. Language-specific autoindent, linked edits and snippets stay
// in their existing translated modules; a plain-text host does not invent
// successful completions for those optional services.
pub fn (mut d Document) insert(text string) ! {
	range := d.selection_range()
	d.replace_range(range.start, range.end, text)!
}

pub fn (mut d Document) replace_range(start int, end int, text string) ! {
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(&text)!
	if start < 0 || end < start || end > d.len()
		|| d.clip_offset(start) != start || d.clip_offset(end) != end {
		return error('The edit range is invalid or splits a UTF-8 character.')
	}
	normalized := tb.normalize_text(&text)
	if d.buffer.snapshot_value.visible_text[start..end] == normalized {
		d.cursor = start + normalized.len
		d.anchor = d.cursor
		return
	}
	before := SelectionState{ cursor: d.cursor, anchor: d.anchor }
	d.buffer.start_transaction()
	d.buffer.edit([tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: normalized.clone() }])
	d.cursor = start + normalized.len
	d.anchor = d.cursor
	completed := d.buffer.end_transaction() or { panic('Edited transaction was not recorded.') }
	d.record_selection(completed.id, before)
	d.refresh_index()
}

pub fn (mut d Document) backspace() ! {
	range := d.selection_range()
	start := if range.start == range.end {
		d.previous_cursor_boundary(range.start)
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

pub fn (mut d Document) insert_newline() ! { d.insert('\n'.to_owned())! }

pub fn (mut d Document) insert_tab() ! { d.insert('\t'.to_owned())! }
