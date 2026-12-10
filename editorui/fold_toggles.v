// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

// Zed shows a disclosure chevron in the gutter for a line that starts an
// indented block, on the caret's line or while the pointer is in the gutter
// (DisplaySnapshot::render_crease_toggle). Every row of a selection counts as
// the caret's.
const fold_toggle_left = 8.5
const fold_toggle_top = 4.0
const fold_toggle_size = 16.0
// Zed's crease toggle is a Disclosure with a Small icon, centered in the fold
// area.
const fold_toggle_icon_rems = 14.0 / 16.0

// starts_indent follows Zed: the next non-blank line is indented further.
fn (editor &Editor) starts_indent(row int) bool {
	indent := editor.indent_columns(row)
	if indent < 0 { return false }
	count := editor.document().line_count()
	for next := row + 1; next < count; next++ {
		columns := editor.indent_columns(next)
		if columns >= 0 { return columns > indent }
	}
	return false
}

// indent_block_last is the last row of the indented block that `row` starts,
// or -1. Trailing blank rows stay outside the fold.
fn (editor &Editor) indent_block_last(row int) int {
	indent := editor.indent_columns(row)
	if indent < 0 { return -1 }
	mut last := -1
	count := editor.document().line_count()
	for next := row + 1; next < count; next++ {
		columns := editor.indent_columns(next)
		if columns < 0 { continue }
		if columns <= indent { break }
		last = next
	}
	return last
}

// is_folded reports whether a fold starts on `row`.
pub fn (editor &Editor) is_folded(row int) bool {
	folds := editor.document().fold_ranges()
	defer { drop_owned(folds) }
	for fold in folds {
		if fold.first == row { return true }
	}
	return false
}

// fold_toggle_row reports whether a row shows Zed's fold chevron, for tests.
// Folded rows always show it.
pub fn (editor &Editor) fold_toggle_row(row int) bool {
	if editor.is_folded(row) { return true }
	cursor := editor.document().position(editor.document().cursor).row
	return (editor.is_active_row(row, cursor) || editor.gutter_hovered) && editor.starts_indent(row)
}

// fold_row folds the indented block that `row` starts.
fn (mut editor Editor) fold_row(row int) bool {
	last := editor.indent_block_last(row)
	if last <= row { return false }
	editor.tabs[editor.active_tab].document.fold_rows(row, last)
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) toggle_fold_row(row int) {
	if editor.is_folded(row) {
		editor.tabs[editor.active_tab].document.unfold_rows(row, row)
		editor.needs_redraw = true
	} else {
		editor.fold_row(row)
	}
}

// fold_at_caret folds the innermost indented block around the caret, as
// Zed's Fold action does, or the block that the caret's line starts.
pub fn (mut editor Editor) fold_at_caret() {
	document := editor.document()
	row := document.position(document.cursor).row
	for candidate := row; candidate >= 0; candidate-- {
		if candidate < row && editor.indent_block_last(candidate) < row { continue }
		if editor.fold_row(candidate) {
			editor.tabs[editor.active_tab].document.set_cursor(document.line_start(candidate), false)
			return
		}
	}
	editor.report('Nothing to fold here.')
}

pub fn (mut editor Editor) unfold_at_caret() {
	row := editor.document().position(editor.document().cursor).row
	if !editor.tabs[editor.active_tab].document.unfold_rows(row, row) {
		editor.report('Nothing is folded here.')
	}
	editor.needs_redraw = true
}

pub fn (mut editor Editor) toggle_fold_at_caret() {
	row := editor.document().position(editor.document().cursor).row
	if editor.is_folded(row) { editor.unfold_at_caret() } else { editor.fold_at_caret() }
}

// reveal_folded_caret unfolds a fold that hides the caret or the selection's
// other end, which navigation can move into.
fn (mut editor Editor) reveal_folded_caret() {
	document := editor.document()
	cursor := document.position(document.cursor).row
	anchor := document.position(document.anchor).row
	mut revealed := editor.tabs[editor.active_tab].document.reveal_row(cursor)
	if editor.tabs[editor.active_tab].document.reveal_row(anchor) { revealed = true }
	if revealed { editor.needs_redraw = true }
}

const fold_placeholder = '⋯'

// fold_placeholder_rect is the clickable placeholder after a folded row,
// in Zed's buffer font, or none when the row is not folded.
fn (mut editor Editor) fold_placeholder_rect(line DisplayLine, y f64, scroll_x f64) ?editorplatform.Rect {
	if line.end != line.line_end || !editor.is_folded(line.row) { return none }
	text := editor.display_text(line)
	defer { drop_owned(text) }
	x := editor.display_caret_x(&text, text.len, scroll_x) or { return none }
	placeholder := fold_placeholder
	width := (editor.window.measure_text(&placeholder, editor.font_size) or { return none }).width
	return editorplatform.Rect{ x: x, y: y, width: width, height: editor.line_height }
}

fn (mut editor Editor) draw_fold_placeholder(line DisplayLine, y f64, scroll_x f64) ! {
	rect := editor.fold_placeholder_rect(line, y, scroll_x) or { return }
	$if macos {
		if contains_point(rect, editor.pointer_x, editor.pointer_y) {
			starts := [rect.x]
			ends := [rect.x + rect.width]
			editor.window.fill_selection(rect.y, rect.height, 1, &starts, &ends, editor.theme.project_hover)!
		}
	}
	placeholder := fold_placeholder
	top := $if macos { editor.text_baseline_padding(editor.window.scale()) } $else { editor.text_top_padding }
	editor.window.draw_text(&placeholder, rect.x, y + top, editor.font_size, editor.theme.text_placeholder)!
}

// press_fold_placeholder unfolds a row when its placeholder is clicked.
fn (mut editor Editor) press_fold_placeholder(x f64, y f64) bool {
	if y < editor.text_view_top() { return false }
	lines := editor.visible_display_lines() or { return false }
	defer { drop_owned(lines) }
	index := int((y - editor.text_view_top()) / editor.line_height)
	if index < 0 || index >= lines.len { return false }
	line := lines[index]
	scroll_x := editor.tabs[editor.active_tab].scroll_x
	rect := editor.fold_placeholder_rect(line, editor.text_view_top() + f64(index) * editor.line_height, scroll_x) or { return false }
	if !contains_point(rect, x, y) { return false }
	editor.tabs[editor.active_tab].document.unfold_rows(line.row, line.row)
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) track_gutter_hover(x f64, y f64) {
	hovered := !editor.tabs[editor.active_tab].hide_line_numbers && x >= editor.editor_left()
		&& x < editor.text_view_left() && y >= editor.text_view_top() && y < editor.text_view_top() + editor.text_view_height()
	if hovered != editor.gutter_hovered {
		editor.gutter_hovered = hovered
		editor.needs_redraw = true
	}
}

fn (mut editor Editor) draw_fold_toggles(lines &[]DisplayLine, viewport editorplatform.Rect) ! {
	// The icon is macOS-only.
	$if macos {
		if editor.tabs[editor.active_tab].hide_line_numbers { return }
		x := editor.line_numbers_right() + fold_toggle_left
		for index, line in *lines {
			if line.start > 0 || !editor.fold_toggle_row(line.row) { continue }
			y := viewport.y + f64(index) * editor.line_height
			icon := if editor.is_folded(line.row) { editorplatform.UiIcon.chevron_right } else { editorplatform.UiIcon.chevron_down }
			size := fold_toggle_icon_rems * editor.gutter_rem()
			inset := (fold_toggle_size - size) / 2
			editor.window.draw_ui_icon(icon, x + inset, y + fold_toggle_top + inset, size, editor.theme.muted)!
		}
	}
}

// press_fold_toggle folds or unfolds the row of a clicked chevron.
fn (mut editor Editor) press_fold_toggle(x f64, y f64) bool {
	$if macos {
		left := editor.line_numbers_right() + fold_toggle_left
		if x < left || x >= left + fold_toggle_size || y < editor.text_view_top() { return false }
		lines := editor.visible_display_lines() or { return false }
		defer { drop_owned(lines) }
		index := int((y - editor.text_view_top()) / editor.line_height)
		if index < 0 || index >= lines.len || lines[index].start > 0 || !editor.fold_toggle_row(lines[index].row) {
			return false
		}
		editor.toggle_fold_row(lines[index].row)
		return true
	}
	return false
}
