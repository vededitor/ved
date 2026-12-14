// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform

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

// fold_closing_row is the row after an indented block that closes the
// bracket its first line opens, such as a function's `}`, or -1. Zed's
// fold covers the bracket's contents, so that line joins the fold's.
fn (editor &Editor) fold_closing_row(row int, last int) int {
	document := editor.document()
	if last + 1 >= document.line_count() { return -1 }
	header := document.line(row)
	defer { drop_owned(header) }
	trimmed := header.trim_right(' \t')
	if trimmed.len == 0 { return -1 }
	closer := match trimmed[trimmed.len - 1] {
		`{` { `}` }
		`(` { `)` }
		`[` { `]` }
		else { return -1 }
	}
	if editor.indent_columns(last + 1) != editor.indent_columns(row) { return -1 }
	closing := document.line(last + 1)
	defer { drop_owned(closing) }
	text := closing.trim_left(' \t')
	return if text.len > 0 && text[0] == closer { last + 1 } else { -1 }
}

// fold_row folds the indented block that `row` starts, with the line that
// closes its bracket.
fn (mut editor Editor) fold_row(row int) bool {
	block_last := editor.indent_block_last(row)
	if block_last <= row { return false }
	closing := editor.fold_closing_row(row, block_last)
	last := if closing > 0 { closing } else { block_last }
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
			// A caret on the fold's first line stays, as in Zed. One the fold
			// hides becomes a selection of the folded text, from the end of
			// the first line to the closing bracket or the block's end.
			if candidate < row {
				block_last := editor.indent_block_last(candidate)
				closing := editor.fold_closing_row(candidate, block_last)
				end := if closing > 0 {
					document.indentation_end(closing)
				} else {
					document.line_end(block_last)
				}
				editor.tabs[editor.active_tab].document.select_range(document.line_end(candidate), end)
				editor.changed()
			}
			return
		}
	}
	editor.report('Nothing to fold here.')
}

// crease_for_row is the fold that `row` starts: its indented block with
// the line closing its bracket, as Zed's crease_for_buffer_row gives an
// indent crease, or none.
fn (editor &Editor) crease_for_row(row int) ?editorapp.FoldRange {
	block_last := editor.indent_block_last(row)
	if block_last <= row { return none }
	closing := editor.fold_closing_row(row, block_last)
	return editorapp.FoldRange{ first: row, last: if closing > 0 { closing } else { block_last } }
}

// fold_all folds every block, nested ones too, as Zed's Fold All does. A
// caret the folds hide moves to the end of the outermost fold's first line,
// where Zed clips it.
pub fn (mut editor Editor) fold_all() {
	count := editor.document().line_count()
	mut creases := []editorapp.FoldRange{}
	for row in 0 .. count {
		if crease := editor.crease_for_row(row) { creases << crease }
	}
	if creases.len == 0 {
		editor.report('Nothing to fold here.')
		return
	}
	editor.tabs[editor.active_tab].document.add_folds(&creases)
	editor.clip_caret_out_of_folds()
	editor.needs_redraw = true
}

// fold_at_level folds the blocks nested `level` deep, as Zed's Fold at
// Level does, except those around a selection, and keeps the folds there.
pub fn (mut editor Editor) fold_at_level(level int) {
	document := editor.document()
	mut kept := [][]int{}
	for selection in document.selections() {
		range := selection.range()
		kept << [document.position(range.start).row, document.position(range.end).row]
	}
	mut creases := []editorapp.FoldRange{}
	mut stack := [[0, document.line_count() - 1, 1]]
	for stack.len > 0 {
		frame := stack.pop()
		mut start := frame[0]
		end := frame[1]
		current := frame[2]
		for start < end {
			crease := editor.crease_for_row(start) or {
				start++
				continue
			}
			nested_start := crease.first + 1
			nested_end := crease.last
			if current < level {
				stack << [nested_start, nested_end, current + 1]
			} else if current == level {
				// Fold unless a selection is inside the fold.
				if !kept.any(it[1] >= nested_start && it[0] <= nested_end) { creases << crease }
			}
			start = imax(start + 1, nested_end)
		}
	}
	editor.tabs[editor.active_tab].document.add_folds(&creases)
	editor.needs_redraw = true
}

// fold_recursive folds, for each selection, the blocks around it, as Zed's
// Fold Recursive does: the creases that start on a selection's rows when it
// spans several and any start there, and otherwise every crease from the
// selection's first row up that still reaches that row, stopping at the
// first that ends above it.
pub fn (mut editor Editor) fold_recursive() {
	document := editor.document()
	mut creases := []editorapp.FoldRange{}
	for selection in document.selections() {
		range := selection.range()
		first := document.position(range.start).row
		last := document.position(range.end).row
		if first != last {
			mut found := false
			for row in first .. last + 1 {
				if crease := editor.crease_for_row(row) {
					creases << crease
					found = true
				}
			}
			if found { continue }
		}
		for row := first; row >= 0; row-- {
			crease := editor.crease_for_row(row) or { continue }
			if crease.last < first { break }
			creases << crease
		}
	}
	if creases.len == 0 { return }
	editor.tabs[editor.active_tab].document.add_folds(&creases)
	editor.clip_caret_out_of_folds()
	editor.follow_cursor = true
	editor.needs_redraw = true
}

// unfold_recursive removes every fold on the display rows of each
// selection, nested ones too, as Zed's Unfold Recursive does.
pub fn (mut editor Editor) unfold_recursive() {
	document := editor.document()
	folds := document.fold_ranges()
	defer { drop_owned(folds) }
	mut spans := [][]int{}
	for selection in document.selections() {
		range := selection.range()
		mut first := document.position(range.start).row
		mut last := document.position(range.end).row
		// A display row reaches through the fold whose placeholder it shows.
		for fold in folds {
			if fold.first < first && first <= fold.last { first = fold.first }
			if fold.first <= last && last < fold.last { last = fold.last }
		}
		spans << [first, last]
	}
	for span in spans {
		editor.tabs[editor.active_tab].document.unfold_rows(span[0], span[1])
	}
	editor.needs_redraw = true
}

// clip_caret_out_of_folds collapses a selection the folds hide to the end
// of the outermost hiding fold's first line.
fn (mut editor Editor) clip_caret_out_of_folds() {
	document := editor.document()
	row := document.position(document.cursor).row
	folds := document.fold_ranges()
	defer { drop_owned(folds) }
	for fold in folds {
		if fold.first < row && row <= fold.last {
			end := document.line_end(fold.first)
			editor.tabs[editor.active_tab].document.select_range(end, end)
			editor.changed()
			return
		}
	}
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
	mut revealed := !editor.at_fold_closing(document.cursor)
		&& editor.tabs[editor.active_tab].document.reveal_row(cursor)
	if !editor.at_fold_closing(document.anchor) && editor.tabs[editor.active_tab].document.reveal_row(anchor) {
		revealed = true
	}
	if revealed { editor.needs_redraw = true }
}

// at_fold_closing reports whether an offset lies in the indentation before
// a fold's closing bracket, which Zed shows on the fold's line, between the
// placeholder and the bracket.
fn (editor &Editor) at_fold_closing(offset int) bool {
	document := editor.document()
	row := document.position(offset).row
	folds := document.fold_ranges()
	defer { drop_owned(folds) }
	for fold in folds {
		if fold.last == row && editor.fold_closing_row(fold.first, fold.last - 1) == row {
			return offset <= document.indentation_end(row)
		}
	}
	return false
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
	// A fold that ends with its bracket's closing line shows the rest of
	// that line after the placeholder, as Zed's `{⋯}` does.
	folds := editor.document().fold_ranges()
	defer { drop_owned(folds) }
	for fold in folds {
		if fold.first != line.row { continue }
		if editor.fold_closing_row(fold.first, fold.last - 1) != fold.last { break }
		document := editor.document()
		closing_start := document.indentation_end(fold.last)
		// A selection across the fold covers its placeholder, and a caret
		// before the bracket sits after it.
		range := document.selection_range()
		if range.start <= document.line_end(fold.first) && range.end >= closing_start && range.start < range.end {
			$if macos {
				starts := [rect.x]
				ends := [rect.x + rect.width]
				editor.window.fill_selection(rect.y, rect.height, 1, &starts, &ends, editor.theme.text_selection)!
			} $else {
				editor.window.fill_rect(rect, editor.theme.text_selection)!
			}
			editor.window.draw_text(&placeholder, rect.x, y + top, editor.font_size, editor.theme.text_placeholder)!
		}
		closing := document.line(fold.last)
		defer { drop_owned(closing) }
		indent := closing_start - document.line_start(fold.last)
		text := closing[indent..]
		active := editor.active_tab
		spans := editor.tabs[active].highlights.visible_spans(fold.last, indent, closing.len)
		defer { drop_owned(spans) }
		colors := spans.map(editorplatform.TextColor{
			start: imax(indent, it.start) - indent
			end:   imin(closing.len, it.end) - indent
			rgb:   editor.theme.syntax_color(it.kind)
		})
		defer { drop_owned(colors) }
		editor.window.draw_colored_text(&text, rect.x + rect.width, y + top, editor.font_size, editor.theme.buffer_foreground,
			&colors)!
		if document.cursor == closing_start && editor.caret_visible {
			caret_height := $if macos { editor.line_height } $else { editor.line_height - 3 }
			editor.window.fill_rect(editorplatform.Rect{ x: rect.x + rect.width, y: y, width: 2, height: caret_height },
				editor.theme.accent)!
		}
		break
	}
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
			// Zed's Disclosure turns the accent color when folded.
			color := if icon == .chevron_right { editor.theme.accent } else { editor.theme.muted }
			editor.window.draw_ui_icon(icon, x + inset, y + fold_toggle_top + inset, size, color)!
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
