// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import textbuffer as tb

const indent_width = 4

struct LineIndentation implements Copy {
	end        int
	first_stop int
	tabs       bool
}

fn (d &Document) line_indentation(row int) LineIndentation {
	start := d.line_start(row)
	mut end := start
	mut first_stop := start
	for offset in start .. d.line_end(row) {
		byte := d.buffer.snapshot_value.visible_text[offset]
		if byte != ` ` && byte != `\t` { break }
		end = offset + 1
		if first_stop == start && (byte == `\t` || end - start == indent_width) {
			first_stop = end
		}
	}
	return LineIndentation{
		end: end
		first_stop: if first_stop == start { end } else { first_stop }
		tabs: end > start && d.buffer.snapshot_value.visible_text[start] == `\t`
	}
}

// Reuse the exact whitespace before the insertion point. When Enter splits
// the existing indentation, its untouched suffix remains on the new line.
pub fn (mut d Document) insert_newline() ! {
	start := d.selection_range().start
	row := d.position(start).row
	indent_end := imin(start, d.line_indentation(row).end)
	indent := d.buffer.snapshot_value.visible_text[d.line_start(row)..indent_end]
	d.insert('\n' + indent)!
}

pub fn (mut d Document) insert_tab() ! {
	if d.has_selection() {
		d.adjust_indentation(false)!
	} else {
		d.insert('\t'.to_owned())!
	}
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
	range := d.selection_range()
	first := d.position(range.start).row
	mut last := d.position(range.end).row
	if last > first && range.end == d.line_start(last) { last-- }
	default_tabs := !outdent && d.prefers_tabs()
	mut edits := []tb.TextEdit{cap: last + 1 - first}
	for row in first .. last + 1 {
		start := d.line_start(row)
		indent := d.line_indentation(row)
		if outdent {
			if indent.first_stop > start {
				edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: indent.first_stop } }
			}
		} else {
			use_tabs := indent.tabs || (indent.end == start && default_tabs)
			text := if use_tabs { '\t'.to_owned() } else { ' '.repeat(indent_width) }
			edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: start }, text: text }
		}
	}
	if edits.len == 0 { return }
	selection := SelectionState{
		cursor: offset_after_edits(d.cursor, &edits)
		anchor: offset_after_edits(d.anchor, &edits)
	}
	d.break_undo_group()
	d.apply_edits(edits, selection)
	d.break_undo_group()
}

fn offset_after_edits(offset int, edits &[]tb.TextEdit) int {
	mut adjusted := offset
	for edit in edits {
		if offset < edit.range.start { break }
		adjusted += edit.text.len - (imin(offset, edit.range.end) - edit.range.start)
	}
	return adjusted
}
