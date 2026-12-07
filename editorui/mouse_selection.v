// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform

enum MouseSelectionMode {
	none
	character
	word
	line
}

struct MouseSelection implements Copy {
	mode   MouseSelectionMode
	origin editorapp.SelectionRange
}

fn (mut editor Editor) begin_mouse_selection(event &editorplatform.Event) ! {
	active := editor.active_tab
	extend := event.modifiers & editorplatform.mod_shift != 0
	mode := if extend || event.click_count < 2 {
		MouseSelectionMode.character
	} else if event.click_count == 2 {
		MouseSelectionMode.word
	} else {
		MouseSelectionMode.line
	}
	range := editor.mouse_range(event.x, event.y, mode)!
	if mode == .character {
		editor.tabs[active].document.set_cursor(range.start, extend)
	} else {
		editor.tabs[active].document.select_range(range.start, range.end)
	}
	editor.mouse_selection = MouseSelection{ mode: mode, origin: range }
	editor.tabs[active].preferred_x = -1
	editor.changed()
}

fn (mut editor Editor) update_mouse_selection(event &editorplatform.Event) ! {
	editor.cancel_paste()
	active := editor.active_tab
	if event.y < 48 { editor.tabs[active].scroll_row = imax(0, editor.tabs[active].scroll_row - 1) }
	if event.y >= editor.height - 28 {
		editor.tabs[active].scroll_row = imin(editor.tabs[active].document.line_count() - 1, editor.tabs[active].scroll_row + 1)
	}
	gesture := editor.mouse_selection
	target := editor.mouse_range(event.x, event.y, gesture.mode)!
	if gesture.mode == .character {
		editor.tabs[active].document.set_cursor(target.start, true)
	} else if target.start < gesture.origin.start {
		editor.tabs[active].document.select_range(gesture.origin.end, target.start)
	} else {
		editor.tabs[active].document.select_range(gesture.origin.start, imax(gesture.origin.end, target.end))
	}
	editor.changed()
}

fn (mut editor Editor) mouse_range(x f64, y f64, mode MouseSelectionMode) !editorapp.SelectionRange {
	active := editor.active_tab
	row := imax(0, imin(editor.tabs[active].document.line_count() - 1, editor.tabs[active].scroll_row + int(fmax(0, y - 48) / editor.line_height)))
	start := editor.tabs[active].document.line_start(row)
	if mode == .line {
		return editorapp.SelectionRange{ start: start, end: editor.tabs[active].document.line_start(row + 1) }
	}
	line := editor.tabs[active].document.line(row)
	defer { drop_owned(line) }
	local_x := fmax(0, x - editor.project_width() - 64 + editor.tabs[active].scroll_x)
	index := editor.window.hit_test(&line, editor.font_size, local_x)!
	if mode == .word && line.len > 0 {
		range := editor.mouse_word(&line, index, local_x)!
		return editorapp.SelectionRange{ start: start + range.start, end: start + range.end }
	}
	return editorapp.SelectionRange{ start: start + index, end: start + index }
}

fn (mut editor Editor) mouse_word(line &string, offset int, x f64) !editorapp.SelectionRange {
	stops := editor.window.grapheme_boundaries(line)!
	defer { drop_owned(stops) }
	last := stops.len - 1
	mut index := 0
	for index < last && int(stops[index + 1]) <= offset { index++ }
	// Hit testing returns an insertion point. A click on the trailing half
	// of the previous grapheme can resolve to that same point.
	if index > 0 {
		left := editor.window.caret_x(line, editor.font_size, int(stops[index - 1]))!
		right := editor.window.caret_x(line, editor.font_size, int(stops[index]))!
		if x >= fmin(left, right) && x < fmax(left, right) { index-- }
	}
	if index == last { return editorapp.SelectionRange{ start: line.len, end: line.len } }
	mut first := index
	mut end := index + 1
	kind := word_kind(line, int(stops[index]))
	for first > 0 && word_kind(line, int(stops[first - 1])) == kind { first-- }
	for end < last && word_kind(line, int(stops[end])) == kind { end++ }
	return editorapp.SelectionRange{ start: int(stops[first]), end: int(stops[end]) }
}
