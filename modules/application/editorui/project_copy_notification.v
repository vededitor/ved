// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

const project_copy_notice_margin = 12
const project_copy_notice_padding = 12
const project_copy_notice_close_width = 24

pub fn (editor &Editor) project_copy_failure() string {
	return editor.project_copy_error.clone()
}

fn (mut editor Editor) show_project_copy_error(message string) {
	editor.project_copy_error = message
	editor.project_copy_error_bounds = none
	editor.needs_redraw = true
}

fn project_copy_error_close(bounds editorplatform.Rect) editorplatform.Rect {
	return editorplatform.Rect{
		x: bounds.x + bounds.width - project_copy_notice_close_width - 4
		y: bounds.y + 4
		width: project_copy_notice_close_width
		height: project_copy_notice_close_width
	}
}

fn (mut editor Editor) press_project_copy_error(event &editorplatform.Event) bool {
	bounds := editor.project_copy_error_bounds or { return false }
	if !contains_point(bounds, event.x, event.y) { return false }
	if event.button == 1 && !is_secondary_click(event)
		&& contains_point(project_copy_error_close(bounds), event.x, event.y) {
		editor.project_copy_error = ''
		editor.project_copy_error_bounds = none
		editor.needs_redraw = true
	}
	return true
}

fn (mut editor Editor) draw_project_copy_error() ! {
	editor.project_copy_error_bounds = none
	if editor.project_copy_error.len == 0 { return }
	margin := project_copy_notice_margin
	padding := project_copy_notice_padding
	width := imin(448, editor.width - 2 * margin)
	body_width := width - 2 * padding - project_copy_notice_close_width
	line_height := 17
	room := editor.height - status_bar_height - 2 * margin
	max_lines := (room - 2 * padding) / line_height
	if body_width <= 0 || max_lines <= 0 { return }

	message := editor.project_copy_failure()
	defer { drop_owned(message) }
	font_size := 13.0
	starts := editor.window.wrap_ui_starts(&message, font_size, body_width)!
	defer { drop_owned(starts) }
	lines := imin(starts.len, max_lines)
	if lines == 0 { return }
	height := lines * line_height + 2 * padding
	x := editor.width - width - margin
	y := editor.height - status_bar_height - margin - height
	bounds := editorplatform.Rect{ x: x, y: y, width: width, height: height }
	editor.project_copy_error_bounds = bounds

	editor.window.fill_rect(bounds, editor.theme.border)!
	editor.window.fill_rect(editorplatform.Rect{ x: x + 1, y: y + 1, width: width - 2, height: height - 2 },
		editor.theme.panel)!
	editor.window.fill_rect(editorplatform.Rect{ x: x + 1, y: y + 1, width: 2, height: height - 2 },
		editor.theme.error_color)!
	for index in 0 .. lines {
		end := if index + 1 < starts.len { int(starts[index + 1]) } else { message.len }
		line := message[int(starts[index])..end]
		defer { drop_owned(line) }
		editor.window.draw_ui_text(&line, x + padding, y + padding + index * line_height, font_size,
			editor.theme.foreground)!
	}
	close := project_copy_error_close(bounds)
	mark := '×'
	editor.window.draw_ui_text(&mark, close.x + 7, close.y + 2, 16, editor.theme.muted)!
}
