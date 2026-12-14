// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math

// Zed's indent guides (MultiBufferSnapshot::indent_guides_in_range): a
// one-point line for every tab size of a line's indentation. A blank line
// takes the depth of the next non-blank line. The guide of the block around
// the caret, found as Zed's enclosing_indent does, uses the active color.
// Blank lines look this far ahead for the next indented line, as in Zed.
const indent_guide_search_rows = 25

// line_indent_columns is the width of a line's indentation, or -1 for a
// blank line.
fn line_indent_columns(line &string, tab_size int) int {
	mut columns := 0
	for ch in *line {
		if ch == ` ` {
			columns++
		} else if ch == `\t` {
			columns += tab_size - columns % tab_size
		} else if ch == `\r` || ch == `\n` {
			break
		} else {
			return columns
		}
	}
	return -1
}

// indent_tab_size is Zed's tab size for the active file's language.
fn (editor &Editor) indent_tab_size() int {
	return editor.document().indent_width()
}

fn (editor &Editor) indent_columns(row int) int {
	return document_indent_columns(editor.document(), row)
}

// V frees the line itself here: it comes from a parameter.
fn document_indent_columns(document &editorapp.Document, row int) int {
	line := document.line(row)
	return line_indent_columns(&line, document.indent_width())
}

// indent_guides_at is the number of indent guides drawn on a row.
pub fn (editor &Editor) indent_guides_at(row int) int {
	return document_indent_guides(editor.document(), row)
}

fn document_indent_guides(document &editorapp.Document, row int) int {
	count := document.line_count()
	for other := row; other < count && other <= row + indent_guide_search_rows; other++ {
		columns := document_indent_columns(document, other)
		if columns >= 0 { return columns / document.indent_width() }
	}
	return 0
}

struct ActiveIndent implements Copy {
	depth int
	first int
	last  int
}

// active_indent follows Zed's enclosing_indent: the block that contains the
// caret, or the block that the caret's line opens.
fn (editor &Editor) active_indent(cursor_row int) ?ActiveIndent {
	return document_active_indent(editor.document(), cursor_row)
}

fn document_active_indent(document &editorapp.Document, cursor_row int) ?ActiveIndent {
	count := document.line_count()
	last_row := count - 1
	if cursor_row >= last_row { return none }
	mut target := cursor_row
	mut indent := document_indent_columns(document, target)
	if indent >= 0 {
		next := document_indent_columns(document, target + 1)
		if next >= 0 && indent < next {
			indent = next
			target++
		}
	} else {
		mut above := -1
		for row := target - 1; row >= 0; row-- {
			above = document_indent_columns(document, row)
			if above >= 0 { break }
		}
		mut below := -1
		for row := target + 1; row < count; row++ {
			below = document_indent_columns(document, row)
			if below >= 0 { break }
		}
		if above < 0 && below < 0 { return none }
		indent = if above >= below { above } else { below }
	}
	mut first := -1
	mut first_indent := 0
	for row := target; row >= 0; row-- {
		columns := document_indent_columns(document, row)
		if columns >= 0 && columns < indent {
			first = row
			first_indent = columns
			break
		}
	}
	if first < 0 { return none }
	mut last := count
	mut boundary := first_indent
	for row := target; row < count; row++ {
		columns := document_indent_columns(document, row)
		if columns >= 0 && columns < indent {
			last = row - 1
			boundary = imax(first_indent, columns)
			break
		}
	}
	return ActiveIndent{ depth: boundary / document.indent_width(), first: first, last: last }
}

fn (mut editor Editor) draw_indent_guides(lines &[]DisplayLine, viewport editorplatform.Rect, scroll_x f64, cursor_row int, scale f64) ! {
	if lines.len == 0 { return }
	first := (*lines)[0].row
	last := (*lines)[lines.len - 1].row
	mut levels := []int{len: last - first + 1}
	for row in first .. last + 1 { levels[row - first] = editor.indent_guides_at(row) }
	// Zed activates the guide at the block's depth that overlaps its rows.
	mut active_first := 0
	mut active_last := -1
	mut active_depth := -1
	if cursor_row != 0 { editor.tabs[editor.active_tab].active_guide_ready = true }
	if !editor.tabs[editor.active_tab].active_guide_ready {
		// Nothing is active yet.
	} else if active := editor.active_indent(cursor_row) {
		active_depth = active.depth
		for row in first .. last + 1 {
			if levels[row - first] <= active_depth { continue }
			mut run_last := row
			for run_last < last && levels[run_last + 1 - first] > active_depth { run_last++ }
			mut run_first := row
			for run_first > first && levels[run_first - 1 - first] > active_depth { run_first-- }
			if run_first <= active.last && active.first <= run_last {
				active_first = run_first
				active_last = run_last
				break
			}
		}
	}
	advance := editor.digits.advance
	tab_size := editor.indent_tab_size()
	// Zed's guides are one logical pixel wide, on device pixels.
	line_width := 1.0
	for index, line in *lines {
		level := levels[line.row - first]
		y := viewport.y + f64(index) * editor.line_height
		for guide in 0 .. level {
			x := editor.text_view_left() + f64(guide * tab_size) * advance - scroll_x
			if x < viewport.x || x >= viewport.x + viewport.width { continue }
			snapped := if scale > 0 { math.round(x * scale) / scale } else { x }
			is_active := guide == active_depth && line.row >= active_first && line.row <= active_last
			editor.window.fill_rect(editorplatform.Rect{ x: snapped, y: y, width: line_width, height: editor.line_height },
				if is_active { editor.theme.project_guide_active } else { editor.theme.project_guide })!
		}
	}
}
