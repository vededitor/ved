// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform

fn status_location_label(cursor editorapp.Position) string {
	return 'Ln ${cursor.row + 1}, Col ${cursor.column + 1}'
}

fn (mut editor Editor) status_location_control(label &string, ending editorplatform.Rect) !editorplatform.Rect {
	metrics := editor.window.measure_ui_text(label, 12)!
	width := fmin(metrics.width + 20, ending.x / 2)
	return editorplatform.Rect{ x: ending.x - width, y: ending.y, width: width, height: ending.height }
}

fn (mut editor Editor) draw_status_bar(cursor editorapp.Position) ! {
	ending := editor.line_ending_control()
	label := status_location_label(cursor)
	defer { drop_owned(label) }
	location := editor.status_location_control(&label, ending)!
	editor.window.fill_rect(editorplatform.Rect{ x: 0, y: ending.y, width: editor.width, height: ending.height }, editor.theme.status_background)!
	$if macos {
		editor.window.fill_rect(editorplatform.Rect{ y: ending.y, width: editor.width, height: 1 }, editor.theme.border)!
	}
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
		editor.window.draw_ui_text(&progress, status_width + 10, ending.y + 6, 12, editor.theme.muted)!
		editor.window.pop_clip()!
	}
	if status_width > 0 {
		editor.window.push_clip(editorplatform.Rect{ x: 0, y: ending.y, width: status_width, height: ending.height })!
		editor.window.draw_ui_text(&status, 16, ending.y + 6, 12, editor.theme.muted)!
		editor.window.pop_clip()!
	}
	if location.width > 0 {
		editor.window.push_clip(location)!
		editor.window.fill_rect(editorplatform.Rect{ x: location.x, y: location.y + 4, width: 1, height: location.height - 8 }, editor.theme.border)!
		editor.window.draw_ui_text(&label, location.x + fmin(10, location.width / 4), location.y + 6, 12, editor.theme.foreground)!
		editor.window.pop_clip()!
	}
	editor.draw_line_ending_control(ending)!
}

fn (mut editor Editor) press_status_bar(x f64, y f64) !bool {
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
