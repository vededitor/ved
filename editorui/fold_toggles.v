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

// fold_toggle_row reports whether a row shows Zed's fold chevron, for tests.
pub fn (editor &Editor) fold_toggle_row(row int) bool {
	cursor := editor.document().position(editor.document().cursor).row
	return (editor.is_active_row(row, cursor) || editor.gutter_hovered) && editor.starts_indent(row)
}

fn (mut editor Editor) track_gutter_hover(x f64, y f64) {
	hovered := !editor.tabs[editor.active_tab].hide_line_numbers && x >= editor.editor_left()
		&& x < editor.text_view_left() && y >= text_view_top && y < text_view_top + editor.text_view_height()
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
			editor.window.draw_ui_icon(.chevron_down, x, y + fold_toggle_top, fold_toggle_size, editor.theme.muted)!
		}
	}
}

// press_fold_toggle handles a click on a chevron. zed.v cannot fold code yet.
fn (mut editor Editor) press_fold_toggle(x f64, y f64) bool {
	$if macos {
		left := editor.line_numbers_right() + fold_toggle_left
		if x < left || x >= left + fold_toggle_size || y < text_view_top { return false }
		lines := editor.visible_display_lines() or { return false }
		defer { drop_owned(lines) }
		index := int((y - text_view_top) / editor.line_height)
		if index < 0 || index >= lines.len || lines[index].start > 0 || !editor.fold_toggle_row(lines[index].row) {
			return false
		}
		editor.report('Code folding is not available yet.')
		return true
	}
	return false
}
