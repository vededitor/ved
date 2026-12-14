// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import encoding.utf8
import os

enum ProjectNameFeedback {
	none
	warning
	error
}

fn (editor &Editor) is_inline_project_name() bool {
	return editor.project.creation_parent != none || editor.is_inline_project_rename()
}

fn (mut editor Editor) clear_project_name_feedback() {
	editor.project_name_feedback = .none
	editor.project_name_feedback_bounds = none
}

fn (mut editor Editor) report_project_name_error(message string) {
	if editor.is_inline_project_name() {
		editor.project_name_feedback = .error
		editor.project_name_feedback_bounds = none
	}
	editor.report(message)
}

fn project_name_spacing(text &string) ProjectNameFeedback {
	if text.len == 0 { return .error }
	characters := text.runes()
	defer { drop_owned(characters) }
	if characters.len == 0 || (!utf8.is_space(characters[0]) && !utf8.is_space(characters.last())) { return .none }
	for character in characters {
		if !utf8.is_space(character) { return .warning }
	}
	return .error
}

fn (mut editor Editor) update_project_name_feedback() {
	if !editor.is_inline_project_name() { return }
	editor.clear_project_name_feedback()
	editor.status = ''
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	if text.len == 0 { return }
	spacing := project_name_spacing(&text)
	if spacing == .error {
		editor.report_project_name_error('Enter a file or folder name.')
		return
	}
	if spacing == .warning {
		editor.project_name_feedback = .warning
		editor.report('The name has leading or trailing spaces.')
		return
	}
	mut occupied := false
	if editor.is_inline_project_rename() {
		move := editor.project.tree.entry_rename(editor.project.selected, &text) or {
			editor.report_project_name_error(err.msg())
			return
		}
		defer { drop_owned(move) }
		if move.source.path != move.destination.path && move.destination.exists() {
			// Changing only the spelling of an existing name is valid on a
			// case-insensitive volume. The rename still checks exclusivity.
			case_change := move.source.path.to_lower() == move.destination.path.to_lower()
			occupied = !case_change || !(os.same_file(move.source.path.clone(), move.destination.path.clone()) or { false })
		}
	} else {
		target := editor.project_creation_target(&text) or {
			editor.report_project_name_error(err.msg())
			return
		}
		defer { drop_owned(target) }
		occupied = target.exists()
	}
	if occupied { editor.report_project_name_error('A file or folder with this name already exists.') }
}

fn (editor &Editor) project_name_feedback_color() editorplatform.Color {
	return if editor.project_name_feedback == .warning { editor.theme.warning_color } else { editor.theme.error_color }
}

fn (mut editor Editor) draw_project_name_feedback(row_y f64) ! {
	font_size := 12.0
	line_height := 16
	padding := 5
	x := f64(editor.project_left() + 1)
	width := f64(editor.project_width() - 2)
	if width <= 2 * padding { return }
	message := editor.status.clone()
	defer { drop_owned(message) }
	starts := editor.window.wrap_ui_starts(&message, font_size, width - 2 * padding)!
	defer { drop_owned(starts) }
	below := editor.height - status_bar_height - (row_y + project_row_height)
	above := row_y - project_rows_top
	full_height := starts.len * line_height + 2 * padding
	place_below := below >= full_height || below >= above
	room := if place_below { below } else { above }
	lines := imin(starts.len, int(room - 2 * padding) / line_height)
	if lines <= 0 { return }
	height := lines * line_height + 2 * padding
	y := if place_below { row_y + project_row_height } else { row_y - height }
	color := editor.project_name_feedback_color()
	bounds := editorplatform.Rect{ x: x, y: y, width: width, height: height }
	editor.project_name_feedback_bounds = bounds
	editor.window.fill_rect(bounds, color)!
	editor.window.fill_rect(editorplatform.Rect{ x: x + 1, y: y + 1, width: width - 2, height: height - 2 }, editor.theme.background)!
	for index in 0 .. lines {
		end := if index + 1 < starts.len { int(starts[index + 1]) } else { message.len }
		line := message[int(starts[index])..end]
		defer { drop_owned(line) }
		editor.window.draw_ui_text(&line, x + padding, y + padding + index * line_height, font_size, color)!
	}
}
