// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform

fn status_location_label(cursor editorapp.Position) string {
	return 'Ln ${cursor.row + 1}, Col ${cursor.column + 1}'
}

fn zed_cursor_label(cursor editorapp.Position) string {
	return '${cursor.row + 1}:${cursor.column + 1}'
}

// cursor_position_label is the status bar's position, with Zed's selection
// stats when text is selected.
pub fn (editor &Editor) cursor_position_label() string {
	document := editor.document()
	return editor.zed_position_label(document.position(document.cursor))
}

// zed_position_label is the cursor position followed, as in Zed's
// CursorPosition, by the selection's lines and characters.
fn (editor &Editor) zed_position_label(cursor editorapp.Position) string {
	$if macos {
		if editor.search_view_active() { return editor.search_view_position_label() }
	}
	label := zed_cursor_label(cursor)
	document := editor.document()
	// Zed sums the lines and characters of every selection.
	mut lines := 0
	mut characters := 0
	all := document.selections()
	for selection in all {
		range := selection.range()
		if range.start == range.end { continue }
		start := document.position(range.start)
		end := document.position(range.end)
		lines += end.row - start.row
		if end.column != 0 { lines++ }
		text := document.text_range(range.start, range.end)
		characters += text.runes().len
		drop_owned(text)
	}
	mut parts := []string{}
	if all.len > 1 { parts << '${all.len} selections' }
	if lines > 1 { parts << '${lines} lines' }
	if characters > 0 { parts << if characters > 1 { '${characters} characters' } else { '1 character' } }
	if parts.len == 0 { return label }
	return '${label} (${parts.join(', ')})'
}

fn (mut editor Editor) status_location_control(label &string, ending editorplatform.Rect) !editorplatform.Rect {
	metrics := editor.window.measure_ui_text(label, 12)!
	width := fmin(metrics.width + 20, ending.x / 2)
	return editorplatform.Rect{ x: ending.x - width, y: ending.y, width: width, height: ending.height }
}

fn (mut editor Editor) draw_status_bar(cursor editorapp.Position) ! {
	$if macos {
		editor.draw_zed_status_bar(cursor)!
		return
	}
	ending := editor.line_ending_control()
	label := status_location_label(cursor)
	defer { drop_owned(label) }
	location := editor.status_location_control(&label, ending)!
	editor.window.fill_rect(editorplatform.Rect{ x: 0, y: ending.y, width: editor.width, height: ending.height }, editor.theme.status_background)!
	document := &editor.tabs[editor.active_tab].document
	disk_status := document.disk_status()
	status := if editor.status.len > 0 && editor.project_name_feedback_bounds == none {
		editor.status.clone()
	} else if disk_status != .current {
		disk_status_message(disk_status)
	} else if document.read_only {
		'UTF-8    Read-only'.to_owned()
	} else {
		'UTF-8'.to_owned()
	}
	defer { drop_owned(status) }
	progress := editor.project_duplicate_progress()
	defer { drop_owned(progress) }
	mut status_width := location.x
	if progress.len > 0 && location.x > 0 {
		metrics := editor.window.measure_ui_text(&progress, 12)!
		width := fmin(metrics.width + 20, location.x)
		status_width -= width
		editor.window.push_clip(editorplatform.Rect{ x: status_width, y: ending.y, width: width, height: ending.height })!
		editor.window.draw_ui_text(&progress, status_width + 10, ending.y + 8, 12, editor.theme.muted)!
		editor.window.pop_clip()!
	}
	if status_width > 0 {
		editor.window.push_clip(editorplatform.Rect{ x: 0, y: ending.y, width: status_width, height: ending.height })!
		editor.window.draw_ui_text(&status, 16, ending.y + 8, 12, editor.theme.muted)!
		editor.window.pop_clip()!
	}
	if location.width > 0 {
		editor.window.push_clip(location)!
		editor.window.fill_rect(editorplatform.Rect{ x: location.x, y: location.y + 4, width: 1, height: location.height - 8 }, editor.theme.border)!
		editor.window.draw_ui_text(&label, location.x + fmin(10, location.width / 4), location.y + 8, 12, editor.theme.foreground)!
		editor.window.pop_clip()!
	}
	editor.draw_line_ending_control(ending)!
}

fn (mut editor Editor) press_status_bar(x f64, y f64) !bool {
	$if macos {
		return editor.press_zed_status_bar(x, y)
	}
	ending := editor.line_ending_control()
	if y < ending.y || y >= ending.y + ending.height { return false }
	if contains_point(ending, x, y) {
		editor.open_line_ending_menu()
		return true
	}
	document := &editor.tabs[editor.active_tab].document
	label := status_location_label(document.position(document.cursor))
	defer { drop_owned(label) }
	location := editor.status_location_control(&label, ending)!
	if !contains_point(location, x, y) { return false }
	editor.run_command(.go_to_line)!
	return true
}

// status_position_x is the window x of the middle of the cursor position in
// the status bar, which opens Go to Line, for tests.
pub fn (mut editor Editor) status_position_x() !f64 {
	document := &editor.tabs[editor.active_tab].document
	cursor := document.position(document.cursor)
	$if macos {
		bounds, _ := editor.zed_status_labels(cursor)!
		return bounds.x + bounds.width / 2
	}
	label := status_location_label(cursor)
	defer { drop_owned(label) }
	bounds := editor.status_location_control(&label, editor.line_ending_control())!
	return bounds.x + bounds.width / 2
}
