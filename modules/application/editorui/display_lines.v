// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

// Zed 1.31.0: a 31-point tab bar and a 44-point toolbar, each with a border.
const toolbar_height = 45.0
const base_text_view_top = f64(tab_bar_height) + toolbar_height

// text_view_top is where the text starts, below the toolbar, which grows
// by the search bar's row while it is open.
fn (editor &Editor) text_view_top() f64 {
	extent := $if macos { editor.search_view_extent() } $else { 0.0 }
	return base_text_view_top + editor.search_bar_extent() + extent
}
const status_bar_height = 31

// Display fragments use byte columns relative to a document line. Splitting a
// line on screen never changes the document offsets used for editing or saving.
struct DisplayLine implements Copy {
	row      int
	start    int
	end      int
	line_end int
}

struct WrapCache implements Owned {
mut:
	width     f64
	font_size f64
	revision  u32
	starts    map[int][]i32
}

fn (line DisplayLine) precedes(other DisplayLine) bool {
	return line.row < other.row || (line.row == other.row && line.start < other.start)
}

// Zed 1.31.0's gutter (Editor::gutter_dimensions) with default settings:
// runnables, breakpoints and bookmarks reserve three zero-glyph widths before
// the line numbers, folds reserve four after them, and the text starts one
// font descent later. Line numbers take at least four digits.
const gutter_min_line_number_digits = 4

fn (editor &Editor) line_numbers_right() f64 {
	$if !macos {
		// Linux draws a different font; it keeps the previous fixed gutter.
		return f64(editor.editor_left()) + 48
	}
	if editor.tabs[editor.active_tab].hide_line_numbers {
		return f64(editor.editor_left()) + 3 * editor.digits.width
	}
	lines := editor.tabs[editor.active_tab].document.line_count()
	digits := imax(gutter_min_line_number_digits, lines.str().len)
	return f64(editor.editor_left()) + 3 * editor.digits.width + f64(digits) * editor.digits.advance
}

// text_left is the x of the first text column, for tests and pointer helpers.
pub fn (editor &Editor) text_left() f64 { return editor.text_view_left() }

fn (editor &Editor) text_view_left() f64 {
	$if !macos {
		inset := if editor.tabs[editor.active_tab].hide_line_numbers { 12 } else { 64 }
		return f64(editor.editor_left() + inset)
	}
	folds := if editor.tabs[editor.active_tab].hide_line_numbers { 3.0 } else { 4.0 }
	return editor.line_numbers_right() + folds * editor.digits.width + editor.digits.descent
}

// wrap_width leaves two points for the caret at a soft-wrap edge.
pub fn (editor &Editor) wrap_width() f64 {
	return fmax(1, editor.text_view_width() - 2)
}

fn (editor &Editor) text_view_width() f64 {
	return fmax(1, f64(editor.editor_right()) - editor.text_view_left() - document_scrollbar_width)
}

// A 7-point track for the horizontal scrollbar stays above the status bar.
// Zed's horizontal scrollbar on macOS overlays the text instead.
const horizontal_scrollbar_height = $if macos { 0 } $else { 7 }

fn (editor &Editor) text_view_height() f64 {
	return fmax(1, f64(editor.height) - editor.text_view_top() - status_bar_height - horizontal_scrollbar_height)
}

fn (editor &Editor) line_break_selection_width() f64 { return editor.font_size * 0.6 }

fn (mut editor Editor) display_line(row int, column int) !DisplayLine {
	active := editor.active_tab
	line_end := editor.tabs[active].document.line_end(row) - editor.tabs[active].document.line_start(row)
	if !editor.tabs[active].soft_wrap || line_end == 0 {
		return DisplayLine{ row: row, end: line_end, line_end: line_end }
	}
	width := editor.wrap_width()
	revision := editor.tabs[active].document.revision()
	if editor.tabs[active].wrap.width != width || editor.tabs[active].wrap.font_size != editor.font_size
		|| editor.tabs[active].wrap.revision != revision {
		editor.tabs[active].wrap = WrapCache{ width: width, font_size: editor.font_size, revision: revision }
	}
	if row !in editor.tabs[active].wrap.starts {
		// Long scrolls should keep a bounded cache. Jumping to a line only lays
		// out that line and its neighbors, even in a large document.
		if editor.tabs[active].wrap.starts.len >= 512 { editor.tabs[active].wrap.starts.clear() }
		text := editor.tabs[active].document.line(row)
		defer { drop_owned(text) }
		editor.tabs[active].wrap.starts[row] = editor.window.wrap_starts(&text, editor.font_size, width)!
	}
	cache := &editor.tabs[active].wrap
	count := cache.starts[row].len
	mut first := 0
	mut last := count
	for first + 1 < last {
		middle := (first + last) / 2
		if cache.starts[row][middle] <= column { first = middle } else { last = middle }
	}
	end := if first + 1 < count { int(cache.starts[row][first + 1]) } else { line_end }
	return DisplayLine{ row: row, start: int(cache.starts[row][first]), end: end, line_end: line_end }
}

// next_visible_row skips the rows that a fold starting at `row` hides.
fn next_visible_row(row int, last int, folds &[]editorapp.FoldRange) int {
	mut next := row + 1
	for fold in *folds {
		if fold.first == row { next = fold.last + 1 }
	}
	return if next <= last { next } else { -1 }
}

// previous_visible_row moves from a hidden row to its fold's first row.
fn previous_visible_row(row int, folds &[]editorapp.FoldRange) int {
	mut previous := row - 1
	for fold in *folds {
		if previous > fold.first && previous <= fold.last { previous = fold.first }
	}
	return previous
}

fn (mut editor Editor) offset_display_line(origin DisplayLine, rows int) !DisplayLine {
	active := editor.active_tab
	last := editor.tabs[active].document.line_count() - 1
	folds := editor.tabs[active].document.fold_ranges()
	defer { drop_owned(folds) }
	if !editor.tabs[active].soft_wrap && folds.len == 0 {
		return editor.display_line(imax(0, imin(last, origin.row + rows)), 0)
	}
	mut line := origin
	for _ in 0 .. imax(rows, -rows) {
		if rows > 0 {
			if line.end < line.line_end {
				line = editor.display_line(line.row, line.end)!
			} else {
				next := next_visible_row(line.row, last, &folds)
				if next < 0 { break }
				line = editor.display_line(next, 0)!
			}
		} else {
			if line.start > 0 {
				line = editor.display_line(line.row, line.start - 1)!
			} else if line.row > 0 {
				previous := previous_visible_row(line.row, &folds)
				if previous < 0 { break }
				length := editor.tabs[active].document.line_end(previous) - editor.tabs[active].document.line_start(previous)
				line = editor.display_line(previous, length)!
			} else { break }
		}
	}
	return line
}

fn (mut editor Editor) first_display_line() !DisplayLine {
	active := editor.active_tab
	row := imin(editor.tabs[active].scroll_row, editor.tabs[active].document.line_count() - 1)
	// A fold that hides the top row starts the view at its first row.
	folds := editor.tabs[active].document.fold_ranges()
	defer { drop_owned(folds) }
	for fold in folds {
		if row > fold.first && row <= fold.last { return editor.display_line(fold.first, 0) }
	}
	return editor.display_line(row, editor.tabs[active].scroll_column)
}

fn (mut editor Editor) display_line_at_y(y f64) !DisplayLine {
	top := editor.first_display_line()!
	return editor.offset_display_line(top, int(fmax(0, y - editor.text_view_top()) / editor.line_height))
}

fn (mut editor Editor) set_display_top(line DisplayLine) {
	if editor.tabs[editor.active_tab].drawn && (editor.tabs[editor.active_tab].scroll_row != line.row
		|| editor.tabs[editor.active_tab].scroll_column != line.start) {
		editor.show_scrollbars()
	}
	editor.tabs[editor.active_tab].scroll_row = line.row
	editor.tabs[editor.active_tab].scroll_column = line.start
}

fn (mut editor Editor) last_page_top() !DisplayLine {
	document := &editor.tabs[editor.active_tab].document
	last_row := document.line_count() - 1
	end := document.line_end(last_row) - document.line_start(last_row)
	last := editor.display_line(last_row, end)!
	return editor.offset_display_line(last, 1 - editor.visible_rows())
}

fn (mut editor Editor) navigation_top(target DisplayLine, range_end ?int) !DisplayLine {
	rows := editor.visible_rows()
	centered := editor.offset_display_line(target, -(rows / 2))!
	// Zed's Center autoscroll may scroll past the last page: with its default
	// one_page scroll_beyond_last_line, only the last row bounds the top.
	last_top := editor.last_page_top()!
	top := if $if macos { false } $else { last_top.precedes(centered) } { last_top } else { centered }
	if row := range_end {
		document := &editor.tabs[editor.active_tab].document
		end := document.line_end(row) - document.line_start(row)
		last := editor.display_line(row, end)!
		fit_top := editor.offset_display_line(last, 1 - rows)!
		if top.precedes(fit_top) {
			// An oversized range begins at the top of the viewport.
			return if target.precedes(fit_top) { target } else { fit_top }
		}
	}
	return top
}

// Keep the normal centering whenever possible. The last destination sets
// the earliest usable top and the first destination sets the latest.
fn (mut editor Editor) fit_caret_rows(top DisplayLine, first int, last int) !DisplayLine {
	if first == last { return top }
	upper := editor.navigation_display_top(first)!
	lower := editor.navigation_display_top(last)!
	earliest := editor.offset_display_line(lower, 1 - editor.visible_rows())!
	if upper.precedes(earliest) { return top }
	if top.precedes(earliest) { return earliest }
	if upper.precedes(top) { return upper }
	return top
}

fn (mut editor Editor) scroll_display(rows int) !bool {
	if rows == 0 { return false }
	top := editor.first_display_line()!
	mut next := editor.offset_display_line(top, rows)!
	if rows > 0 {
		last_top := editor.last_page_top()!
		if last_top.precedes(next) {
			// A caret placement command can position the viewport past the last
			// page. Only upward scrolling should move it from there.
			next = if top.precedes(last_top) { last_top } else { top }
		}
	}
	if next == top { return false }
	editor.set_display_top(next)
	return true
}

fn (mut editor Editor) scroll_caret_to_viewport_row(row int) ! {
	caret := editor.caret_display_line()!
	editor.set_display_top(editor.offset_display_line(caret, -row)!)
}

fn (mut editor Editor) visible_display_lines() ![]DisplayLine {
	line := editor.first_display_line()!
	editor.set_display_top(line)
	return editor.display_lines_from(line)
}

fn (mut editor Editor) display_lines_from(first DisplayLine) ![]DisplayLine {
	mut line := first
	mut lines := [line]
	for _ in 0 .. editor.visible_rows() {
		next := editor.offset_display_line(line, 1) or {
			drop_owned(lines)
			return err
		}
		if next == line { break }
		lines << next
		line = next
	}
	return lines
}

fn (editor &Editor) display_text(line DisplayLine) string {
	document := &editor.tabs[editor.active_tab].document
	start := document.line_start(line.row)
	return document.text_range(start + line.start, start + line.end)
}

fn (mut editor Editor) caret_is_at_wrap_boundary() bool {
	active := editor.active_tab
	if !editor.tabs[active].soft_wrap { return false }
	document := &editor.tabs[active].document
	row := document.position(document.cursor).row
	column := document.cursor - document.line_start(row)
	if column == 0 { return false }
	line := editor.display_line(row, column) or { return false }
	return line.start == column
}

fn (mut editor Editor) caret_display_line() !DisplayLine {
	active := editor.active_tab
	offset := editor.tabs[active].document.cursor
	row := editor.tabs[active].document.position(offset).row
	column := offset - editor.tabs[active].document.line_start(row)
	line := editor.display_line(row, column)!
	// A wrap boundary represents both the end of one display row and the
	// start of the next. Keep the row the user reached by mouse, End or arrows.
	if editor.tabs[active].caret_at_wrap_end && line.start == column && column > 0 {
		return editor.display_line(row, column - 1)
	}
	return line
}

fn (mut editor Editor) display_caret_x(text &string, offset int, scroll_x f64) !f64 {
	measured := editor.window.caret_x(text, editor.font_size, offset)!
	tab := &editor.tabs[editor.active_tab]
	x := if tab.soft_wrap { fmin(measured, fmax(0, editor.text_view_width() - 2)) } else { measured - scroll_x }
	return f64(editor.text_view_left()) + x
}

fn (mut editor Editor) set_display_caret(line DisplayLine, column int, extend bool) {
	active := editor.active_tab
	editor.tabs[active].document.set_cursor(editor.tabs[active].document.line_start(line.row) + column, extend)
	editor.tabs[active].caret_at_wrap_end = column == line.end && line.end < line.line_end
}

fn (editor &Editor) display_home_column(line DisplayLine) int {
	if line.start > 0 { return line.start }
	document := &editor.tabs[editor.active_tab].document
	start := document.line_start(line.row)
	indent := document.indentation_end(line.row) - start
	if indent >= line.end { return line.start }
	column := document.cursor - start
	return if column == line.start || column > indent { indent } else { line.start }
}

fn (mut editor Editor) toggle_soft_wrap() {
	active := editor.active_tab
	editor.tabs[active].soft_wrap = !editor.tabs[active].soft_wrap
	editor.tabs[active].caret_at_wrap_end = false
	editor.tabs[active].preferred_x = -1
	editor.tabs[active].scroll_x = 0
	if !editor.tabs[active].soft_wrap {
		editor.tabs[active].wrap = WrapCache{}
		editor.tabs[active].scroll_column = 0
	}
	editor.focus_document()
	editor.redraw_with_caret()
	editor.report(if editor.tabs[active].soft_wrap { 'Soft wrap on' } else { 'Soft wrap off' })
}
