// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform
import math
import os

// Zed's indent guides (MultiBufferSnapshot::indent_guides_in_range): a
// one-pixel line for every tab size of a line's indentation. A blank line
// takes the depth of the next non-blank line. The guide of the block around
// the caret, found as Zed's enclosing_indent does, uses the active color.
// Zed's default indentation per language. Other languages use 4.
const two_column_extensions = ['.json', '.jsonc', '.js', '.mjs', '.cjs', '.jsx', '.ts', '.mts', '.cts', '.tsx',
	'.yaml', '.yml', '.md', '.markdown', '.mdx']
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
	extension := os.file_ext(editor.document().path).to_lower()
	defer { drop_owned(extension) }
	return if extension in two_column_extensions { 2 } else { 4 }
}

fn (editor &Editor) indent_columns(row int) int {
	line := editor.document().line(row)
	defer { drop_owned(line) }
	return line_indent_columns(&line, editor.indent_tab_size())
}

// indent_guides_at is the number of indent guides drawn on a row.
pub fn (editor &Editor) indent_guides_at(row int) int {
	count := editor.document().line_count()
	for other := row; other < count && other <= row + indent_guide_search_rows; other++ {
		columns := editor.indent_columns(other)
		if columns >= 0 { return columns / editor.indent_tab_size() }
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
	count := editor.document().line_count()
	last_row := count - 1
	if cursor_row >= last_row { return none }
	mut target := cursor_row
	mut indent := editor.indent_columns(target)
	if indent >= 0 {
		next := editor.indent_columns(target + 1)
		if next >= 0 && indent < next {
			indent = next
			target++
		}
	} else {
		mut above := -1
		for row := target - 1; row >= 0; row-- {
			above = editor.indent_columns(row)
			if above >= 0 { break }
		}
		mut below := -1
		for row := target + 1; row < count; row++ {
			below = editor.indent_columns(row)
			if below >= 0 { break }
		}
		if above < 0 && below < 0 { return none }
		indent = if above >= below { above } else { below }
	}
	mut first := -1
	mut first_indent := 0
	for row := target; row >= 0; row-- {
		columns := editor.indent_columns(row)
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
		columns := editor.indent_columns(row)
		if columns >= 0 && columns < indent {
			last = row - 1
			boundary = imax(first_indent, columns)
			break
		}
	}
	return ActiveIndent{ depth: boundary / editor.indent_tab_size(), first: first, last: last }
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
	pixel := if scale > 0 { 1 / scale } else { 1.0 }
	for index, line in *lines {
		level := levels[line.row - first]
		y := viewport.y + f64(index) * editor.line_height
		for guide in 0 .. level {
			x := editor.text_view_left() + f64(guide * tab_size) * advance - scroll_x
			if x < viewport.x || x >= viewport.x + viewport.width { continue }
			snapped := if scale > 0 { math.round(x * scale) / scale } else { x }
			is_active := guide == active_depth && line.row >= active_first && line.row <= active_last
			editor.window.fill_rect(editorplatform.Rect{ x: snapped, y: y, width: pixel, height: editor.line_height },
				if is_active { editor.theme.project_guide_active } else { editor.theme.project_guide })!
		}
	}
}
