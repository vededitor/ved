// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import modules.vim.vimmotion as unicode

pub fn is_word_character(ch rune) bool {
	return ch == `_` || unicode.rust_is_alphanumeric(ch)
}

fn validate_document_text(text &string) ! {
	if !utf8.validate_str(*text) {
		return error('The editor requires valid UTF-8 text.')
	}
	if text.contains('\x00') {
		return error('Binary text containing NUL is not supported.')
	}
}

fn floor_boundary(text &string, raw int) int {
	mut offset := imax(0, imin(raw, text.len))
	for offset > 0 && offset < text.len && ((*text)[offset] & 0xc0) == 0x80 {
		offset--
	}
	return offset
}

fn next_scalar(text &string, offset int) int {
	mut next := imin(text.len, offset + 1)
	for next < text.len && ((*text)[next] & 0xc0) == 0x80 {
		next++
	}
	return next
}

fn previous_scalar(text &string, offset int) int {
	return floor_boundary(text, imax(0, offset - 1))
}

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn imin(a int, b int) int { return if a < b { a } else { b } }

// Scalar-safe fallbacks for a headless document. The graphical controller uses
// actual Pango cursor stops for extended grapheme movement and deletion. UTF-8
// boundaries alone must not be advertised as a complete Unicode segmenter.
pub fn (d &Document) previous_cursor_boundary(raw int) int {
	return previous_scalar(&d.buffer.snapshot_value.visible_text, d.clip_offset(raw))
}

pub fn (d &Document) next_cursor_boundary(raw int) int {
	return next_scalar(&d.buffer.snapshot_value.visible_text, d.clip_offset(raw))
}

pub fn (d &Document) clip_offset(raw int) int {
	return floor_boundary(&d.buffer.snapshot_value.visible_text, raw)
}

pub fn (d &Document) position(raw int) Position {
	offset := d.clip_offset(raw)
	mut lower := 0
	mut upper := d.line_starts.len
	for lower + 1 < upper {
		middle := (lower + upper) / 2
		if d.line_starts[middle] <= offset {
			lower = middle
		} else {
			upper = middle
		}
	}
	mut at := d.line_starts[lower]
	mut column := 0
	for at < offset {
		at = next_scalar(&d.buffer.snapshot_value.visible_text, at)
		column++
	}
	return Position{ row: lower, column: column }
}

pub fn (d &Document) offset_at(raw_row int, raw_column int) int {
	row := imax(0, imin(raw_row, d.line_count() - 1))
	column := imax(0, raw_column)
	mut offset := d.line_start(row)
	end := d.line_end(row)
	mut current := 0
	for offset < end && current < column {
		offset = next_scalar(&d.buffer.snapshot_value.visible_text, offset)
		current++
	}
	return offset
}

pub fn (mut d Document) move_left(extend bool) {
	if !extend && d.has_selection() {
		d.set_cursor(d.selection_range().start, false)
		return
	}
	d.set_cursor(d.previous_cursor_boundary(d.cursor), extend)
}

pub fn (mut d Document) move_right(extend bool) {
	if !extend && d.has_selection() {
		d.set_cursor(d.selection_range().end, false)
		return
	}
	d.set_cursor(d.next_cursor_boundary(d.cursor), extend)
}

fn (mut d Document) move_rows(delta int, extend bool) {
	position := d.position(d.cursor)
	goal := if d.preferred_column >= 0 { d.preferred_column } else { position.column }
	target := d.offset_at(position.row + delta, goal)
	d.set_cursor(target, extend)
	d.preferred_column = goal
}

pub fn (mut d Document) move_up(extend bool) { d.move_rows(-1, extend) }

pub fn (mut d Document) move_down(extend bool) { d.move_rows(1, extend) }

pub fn (mut d Document) move_page(rows int, extend bool) { d.move_rows(rows, extend) }

pub fn (mut d Document) move_home(extend bool) {
	d.set_cursor(d.line_start(d.position(d.cursor).row), extend)
}

pub fn (mut d Document) move_end(extend bool) {
	d.set_cursor(d.line_end(d.position(d.cursor).row), extend)
}

pub fn (mut d Document) move_paragraph(forward bool, extend bool) {
	d.set_cursor(d.paragraph_boundary(forward), extend)
}

// `editormovement` treats a paragraph as a run of nonblank logical lines.
// From a separator, skip blank lines before crossing the next run.
fn (d &Document) paragraph_boundary(forward bool) int {
	direction := if forward { 1 } else { -1 }
	mut row := d.position(d.cursor).row
	mut found_text := false
	for row >= 0 && row < d.line_count() {
		blank := d.is_blank_line(row)
		if blank && found_text { return d.line_start(row) }
		found_text = found_text || !blank
		row += direction
	}
	return if forward { d.len() } else { 0 }
}

fn (d &Document) is_blank_line(row int) bool {
	text := &d.buffer.snapshot_value.visible_text
	end := d.line_end(row)
	mut offset := d.line_start(row)
	for offset < end {
		ch, size := utf8.decode_rune_at(*text, offset)
		if !unicode.unicode_whitespace(ch) { return false }
		offset += size
	}
	return true
}
