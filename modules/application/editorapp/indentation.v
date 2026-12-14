// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os
import modules.text.textbuffer as tb

// Zed's default tab size: two columns for these languages, four otherwise.
const two_column_extensions = ['.json', '.jsonc', '.js', '.mjs', '.cjs', '.jsx', '.ts', '.mts', '.cts', '.tsx',
	'.yaml', '.yml', '.md', '.markdown', '.mdx']

// indent_width is the indentation step for the document's language.
pub fn (d &Document) indent_width() int {
	extension := os.file_ext(d.path).to_lower()
	defer { drop_owned(extension) }
	return if extension in two_column_extensions { 2 } else { 4 }
}

struct LineIndentation implements Copy {
	end        int
	first_stop int
	tabs       bool
}

fn (d &Document) line_indentation(row int) LineIndentation {
	return indentation_at(&d.buffer.snapshot_value.visible_text, d.line_start(row), d.line_end(row), d.indent_width())
}

fn indentation_at(text &string, start int, limit int, width int) LineIndentation {
	mut end := start
	mut first_stop := start
	for offset in start .. limit {
		byte := (*text)[offset]
		if byte != ` ` && byte != `\t` { break }
		end = offset + 1
		if first_stop == start && (byte == `\t` || end - start == width) {
			first_stop = end
		}
	}
	return LineIndentation{
		end: end
		first_stop: if first_stop == start { end } else { first_stop }
		tabs: end > start && (*text)[start] == `\t`
	}
}

pub fn (d &Document) indentation_end(row int) int {
	return d.line_indentation(row).end
}

pub fn (mut d Document) insert_newline() ! {
	mut highlights := SyntaxHighlights{}
	defer { drop_owned(highlights) }
	d.insert_newline_with_highlights(mut highlights)!
}

pub fn (mut d Document) insert_newline_with_highlights(mut highlights SyntaxHighlights) ! {
	if d.read_only { return error('The document is read-only.') }
	selection := d.selection_range()
	start := selection.start
	row := d.position(start).row
	line_start := d.line_start(row)
	indentation := d.line_indentation(row)
	// Keep the suffix of the indentation on the new line if Enter splits it.
	indent_end := imin(start, indentation.end)
	indent := d.buffer.snapshot_value.visible_text[line_start..indent_end]
	if pair := d.bracket_whitespace_range(row, selection) {
		if highlights.bracket_is_code(d, row, pair.start - line_start - 1) {
			use_tabs := indentation.tabs || (indent_end == line_start && d.prefers_tabs())
			inner := '\n' + indent + indent_level(use_tabs, d.indent_width())
			cursor := pair.start + inner.len
			text := inner + '\n' + indent
			edits := [tb.TextEdit{ range: tb.Range[int]{ pair.start, pair.end }, text: text }]
			d.apply_separate_edits(edits, SelectionState{ cursor: cursor, anchor: cursor })
			return
		}
	}
	// Splitting a line keeps its indentation; ending one that opens a block
	// indents the next a level further.
	rest := d.buffer.snapshot_value.visible_text[selection.end..d.line_end(d.position(selection.end).row)]
	extra := if rest.trim_space().len == 0 && d.opens_block(mut highlights, row, start) {
		indent_level(indentation.tabs || (indent_end == line_start && d.prefers_tabs()), d.indent_width())
	} else {
		''
	}
	d.insert('\n' + indent + extra)!
}

// opens_block reports whether the text of `row` before `offset` ends with
// an opening bracket in code, after which Zed's auto-indent indents the next
// line a level further.
fn (d &Document) opens_block(mut highlights SyntaxHighlights, row int, offset int) bool {
	line_start := d.line_start(row)
	before := d.buffer.snapshot_value.visible_text[line_start..offset].trim_right(' \t')
	if before.len == 0 || before[before.len - 1] !in [`{`, `(`, `[`] { return false }
	return highlights.bracket_is_code(d, row, before.len - 1)
}

pub fn (mut d Document) insert_adjacent_line(below bool) ! {
	mut highlights := SyntaxHighlights{}
	defer { drop_owned(highlights) }
	d.insert_adjacent_line_with_highlights(below, mut highlights)!
}

// insert_adjacent_line_with_highlights is Zed's Newline Below and Above:
// a line with the current one's indentation, a level further below a line
// that opens a block.
pub fn (mut d Document) insert_adjacent_line_with_highlights(below bool, mut highlights SyntaxHighlights) ! {
	if d.read_only { return error('The document is read-only.') }
	row := d.position(d.cursor).row
	line_start := d.line_start(row)
	indentation := d.line_indentation(row)
	indent_end := indentation.end
	base := d.buffer.snapshot_value.visible_text[line_start..indent_end]
	extra := if below && d.opens_block(mut highlights, row, d.line_end(row)) {
		indent_level(indentation.tabs || (indent_end == line_start && d.prefers_tabs()), d.indent_width())
	} else {
		''
	}
	indent := base + extra
	offset := if below { d.line_end(row) } else { line_start }
	text := if below { '\n' + indent } else { indent + '\n' }
	cursor := offset + indent.len + if below { 1 } else { 0 }
	edits := [tb.TextEdit{ range: tb.Range[int]{ start: offset, end: offset }, text: text }]
	d.apply_separate_edits(edits, SelectionState{ cursor: cursor, anchor: cursor })
}

fn indent_level(use_tabs bool, width int) string {
	return if use_tabs { '\t'.to_owned() } else { ' '.repeat(width) }
}

pub fn (mut d Document) convert_indentation(use_tabs bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_or_all_rows()
	width := d.indent_width()
	mut edits := []tb.TextEdit{}
	for row in rows.first .. rows.last + 1 {
		start := d.line_start(row)
		end := d.line_indentation(row).end
		if start == end { continue }
		columns := indentation_columns(&d.buffer.snapshot_value.visible_text, start, end, width)
		text := if use_tabs {
			'\t'.repeat(columns / width) + ' '.repeat(columns % width)
		} else {
			' '.repeat(columns)
		}
		if d.buffer.snapshot_value.visible_text[start..end] == text {
			drop_owned(text)
			continue
		}
		edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: text }
	}
	if edits.len == 0 { return }
	selection := SelectionState{
		anchor: d.converted_indentation_offset(d.anchor, &edits, use_tabs)
		cursor: d.converted_indentation_offset(d.cursor, &edits, use_tabs)
	}
	d.apply_separate_edits(edits, selection)
}

fn indentation_columns(text &string, start int, end int, width int) int {
	mut columns := 0
	for offset in start .. end {
		columns = next_indentation_column(columns, (*text)[offset], width)
	}
	return columns
}

fn next_indentation_column(column int, byte u8, width int) int {
	return if byte == `\t` { column + width - column % width } else { column + 1 }
}

// The stop is a byte boundary in the leading whitespace of the logical line.
pub fn (d &Document) previous_indentation_stop() ?int {
	if d.has_selection() { return none }
	cursor := d.clip_offset(d.cursor)
	text := &d.buffer.snapshot_value.visible_text
	mut start := cursor
	for start > 0 && (*text)[start - 1] in [` `, `\t`] { start-- }
	if start == cursor || (start > 0 && (*text)[start - 1] != `\n`) { return none }

	width := d.indent_width()
	mut column := 0
	mut stop := start
	for offset in start .. cursor {
		if column % width == 0 { stop = offset }
		column = next_indentation_column(column, (*text)[offset], width)
	}
	return stop
}

fn (d &Document) converted_indentation_offset(offset int, edits &[]tb.TextEdit, use_tabs bool) int {
	mut adjusted := offset
	for edit in edits {
		start := edit.range.start
		end := edit.range.end
		if offset <= start { break }
		if offset < end {
			width := d.indent_width()
			columns := indentation_columns(&d.buffer.snapshot_value.visible_text, start, offset, width)
			if !use_tabs { return adjusted - (offset - start) + columns }
			total := indentation_columns(&d.buffer.snapshot_value.visible_text, start, end, width)
			tab_columns := total - total % width
			// A caret inside a newly formed tab moves to its leading edge.
			indent_offset := imin(columns, tab_columns) / width + imax(0, columns - tab_columns)
			return adjusted - (offset - start) + indent_offset
		}
		adjusted += edit.text.len - (end - start)
	}
	return adjusted
}

pub fn (mut d Document) insert_tab() ! {
	if d.has_selection() {
		d.indent()!
	} else {
		d.insert(d.tab_text_at(d.cursor))!
	}
}

// tab_text_at is what Tab inserts at a caret: a tab where the file indents
// with tabs, or else Zed's soft tab, spaces up to the next tab stop.
pub fn (d &Document) tab_text_at(offset int) string {
	if d.prefers_tabs() { return '\t'.to_owned() }
	width := d.indent_width()
	text := &d.buffer.snapshot_value.visible_text
	mut column := 0
	for at in d.line_start(d.position(offset).row) .. offset {
		ch := (*text)[at]
		if ch == `\t` {
			column += width - column % width
		} else if ch & 0xc0 != 0x80 {
			column++
		}
	}
	return ' '.repeat(width - column % width)
}

pub fn (mut d Document) indent() ! {
	d.adjust_indentation(false)!
}

pub fn (mut d Document) outdent() ! {
	d.adjust_indentation(true)!
}

fn (d &Document) prefers_tabs() bool {
	for row, start in d.line_starts {
		indent := d.line_indentation(row)
		if indent.end > start && indent.end < d.line_end(row) { return indent.tabs }
	}
	return true
}

fn (mut d Document) adjust_indentation(outdent bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	default_tabs := !outdent && d.prefers_tabs()
	mut edits := []tb.TextEdit{cap: rows.last + 1 - rows.first}
	for row in rows.first .. rows.last + 1 {
		start := d.line_start(row)
		indent := d.line_indentation(row)
		if outdent {
			if indent.first_stop > start {
				edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: indent.first_stop } }
			}
		} else {
			use_tabs := indent.tabs || (indent.end == start && default_tabs)
			text := indent_level(use_tabs, d.indent_width())
			edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: start }, text: text }
		}
	}
	d.apply_edits_preserving_selection(edits)
}
