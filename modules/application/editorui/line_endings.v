// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import modules.text.textbuffer as tb

const line_ending_row_height = 29

fn (editor &Editor) line_ending_control() editorplatform.Rect {
	width := imin(66, editor.width)
	return editorplatform.Rect{ x: editor.width - width, y: editor.height - status_bar_height, width: width, height: status_bar_height }
}

fn contains_point(rect editorplatform.Rect, x f64, y f64) bool {
	return x >= rect.x && x < rect.x + rect.width && y >= rect.y && y < rect.y + rect.height
}

fn (mut editor Editor) draw_line_ending_control(control editorplatform.Rect) ! {
	editor.window.fill_rect(editorplatform.Rect{ x: control.x, y: control.y + 4, width: 1, height: control.height - 8 }, editor.theme.background)!
	label := editor.tabs[editor.active_tab].document.line_ending_label()
	metrics := editor.window.measure_ui_text(&label, 12)!
	editor.window.draw_ui_text(&label, control.x + (control.width - metrics.width) / 2, control.y + 8, 12, editor.theme.foreground)!
}

fn (mut editor Editor) open_line_ending_menu() {
	editor.focus_document()
	editor.begin_prompt(.line_ending, ''.to_owned())
}

fn (editor &Editor) line_ending_menu() editorplatform.Rect {
	control := editor.line_ending_control()
	width := fmin(218, fmax(1, f64(editor.width) - 16))
	height := 36 + 2 * line_ending_row_height
	return editorplatform.Rect{ x: fmax(0, editor.width - width - 8), y: fmax(0, control.y - height - 6), width: width, height: height }
}

fn line_ending_row(menu editorplatform.Rect, index int) editorplatform.Rect {
	return editorplatform.Rect{ x: menu.x + 4, y: menu.y + 31 + index * line_ending_row_height, width: fmax(1, menu.width - 8), height: line_ending_row_height }
}

fn (mut editor Editor) draw_line_ending_menu() ! {
	menu := editor.line_ending_menu()
	editor.window.fill_rect(editorplatform.Rect{ x: menu.x - 1, y: menu.y - 1, width: menu.width + 2, height: menu.height + 2 }, editor.theme.accent)!
	editor.window.fill_rect(menu, editor.theme.panel)!
	editor.window.push_clip(menu)!
	title := 'Line endings'
	editor.window.draw_ui_text(&title, menu.x + 12, menu.y + 8, 14, editor.theme.foreground)!
	current := editor.tabs[editor.active_tab].document.line_ending()
	for index, ending in [tb.LineEnding.unix, .windows] {
		row := line_ending_row(menu, index)
		if ending == current { editor.window.fill_rect(row, editor.theme.selection)! }
		label := if ending == .unix { 'LF (Unix)' } else { 'CRLF (Windows)' }
		key := if ending == .unix { 'L' } else { 'C' }
		editor.window.draw_ui_text(&label, row.x + 8, row.y + 6, 13, editor.theme.foreground)!
		editor.window.draw_ui_text(&key, row.x + row.width - 18, row.y + 6, 13, editor.theme.muted)!
	}
	editor.window.pop_clip()!
}

fn (mut editor Editor) click_line_ending_menu(x f64, y f64) {
	menu := editor.line_ending_menu()
	for index, ending in [tb.LineEnding.unix, .windows] {
		if contains_point(line_ending_row(menu, index), x, y) {
			editor.choose_line_ending(ending)
			return
		}
	}
	if !contains_point(menu, x, y) { editor.cancel_prompt() }
}

fn (mut editor Editor) line_ending_key(event &editorplatform.Event, key u64) {
	if event.modifiers & (editorplatform.mod_control | editorplatform.mod_super | editorplatform.mod_alt) != 0 { return }
	match key {
		`l` { editor.choose_line_ending(.unix) }
		`c` { editor.choose_line_ending(.windows) }
		else {}
	}
}

fn (mut editor Editor) choose_line_ending(ending tb.LineEnding) {
	editor.dismiss_prompt()
	editor.needs_redraw = true
	editor.tabs[editor.active_tab].document.change_line_ending(ending) or {
		editor.report(err.msg())
		return
	}
	editor.status = ''
}
