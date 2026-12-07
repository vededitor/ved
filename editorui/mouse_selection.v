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
	mode        MouseSelectionMode
	origin      editorapp.SelectionRange
	from_gutter bool
}

struct MouseHit implements Copy {
	range       editorapp.SelectionRange
	at_wrap_end bool
}

fn (mut editor Editor) begin_mouse_selection(event &editorplatform.Event) ! {
	active := editor.active_tab
	extend := event.modifiers & editorplatform.mod_shift != 0
	gutter_x := editor.project_width()
	from_gutter := !extend && event.x >= gutter_x && event.x < gutter_x + editor_gutter_width
	mode := if from_gutter || (!extend && event.click_count >= 3) {
		MouseSelectionMode.line
	} else if !extend && event.click_count == 2 {
		MouseSelectionMode.word
	} else {
		MouseSelectionMode.character
	}
	hit := editor.mouse_hit(event.x, event.y, mode)!
	range := hit.range
	if mode == .character {
		editor.tabs[active].document.set_cursor(range.start, extend)
	} else {
		editor.tabs[active].document.select_range(range.start, range.end)
	}
	editor.mouse_selection = MouseSelection{ mode: mode, origin: range, from_gutter: from_gutter }
	editor.tabs[active].preferred_x = -1
	editor.tabs[active].caret_at_wrap_end = hit.at_wrap_end
	editor.changed()
	// Selecting a wrapped line can put the caret below the visible rows.
	if from_gutter { editor.follow_cursor = false }
}

fn (mut editor Editor) update_mouse_selection(event &editorplatform.Event) ! {
	editor.cancel_paste()
	active := editor.active_tab
	if event.y < 48 { editor.scroll_display(-1)! }
	if event.y >= editor.height - 28 { editor.scroll_display(1)! }
	gesture := editor.mouse_selection
	hit := editor.mouse_hit(event.x, event.y, gesture.mode)!
	target := hit.range
	if gesture.mode == .character {
		editor.tabs[active].document.set_cursor(target.start, true)
	} else if target.start < gesture.origin.start {
		editor.tabs[active].document.select_range(gesture.origin.end, target.start)
	} else {
		editor.tabs[active].document.select_range(gesture.origin.start, imax(gesture.origin.end, target.end))
	}
	editor.tabs[active].caret_at_wrap_end = hit.at_wrap_end
	editor.changed()
	if gesture.from_gutter { editor.follow_cursor = false }
}

fn (mut editor Editor) mouse_hit(x f64, y f64, mode MouseSelectionMode) !MouseHit {
	active := editor.active_tab
	top := editor.first_display_line()!
	line := editor.offset_display_line(top, int(fmax(0, y - 48) / editor.line_height))!
	start := editor.tabs[active].document.line_start(line.row)
	if mode == .line {
		return MouseHit{ range: editorapp.SelectionRange{ start: start, end: editor.tabs[active].document.line_start(line.row + 1) } }
	}
	text := editor.display_text(line)
	defer { drop_owned(text) }
	local_x := fmax(0, x - editor.project_width() - editor_gutter_width + editor.tabs[active].scroll_x)
	mut index := editor.window.hit_test(&text, editor.font_size, local_x)!
	if mode == .word {
		// A click on the trailing half of a grapheme can resolve to the next
		// insertion point. Find the glyph hit in the displayed fragment.
		if index > 0 {
			previous := editor.window.cluster_boundary(&text, index, -1)!
			left := editor.window.caret_x(&text, editor.font_size, previous)!
			right := editor.window.caret_x(&text, editor.font_size, index)!
			if local_x >= fmin(left, right) && local_x < fmax(left, right) { index = previous }
		}
		if index < text.len {
			logical := editor.tabs[active].document.line(line.row)
			defer { drop_owned(logical) }
			range := editor.mouse_word(&logical, line.start + index)!
			return MouseHit{ range: editorapp.SelectionRange{ start: start + range.start, end: start + range.end } }
		}
	}
	offset := start + line.start + index
	return MouseHit{
		range: editorapp.SelectionRange{ start: offset, end: offset }
		at_wrap_end: index == text.len && line.end < line.line_end
	}
}

fn (mut editor Editor) mouse_word(line &string, offset int) !editorapp.SelectionRange {
	stops := editor.window.grapheme_boundaries(line)!
	defer { drop_owned(stops) }
	last := stops.len - 1
	mut index := 0
	for index < last && int(stops[index + 1]) <= offset { index++ }
	if index == last { return editorapp.SelectionRange{ start: line.len, end: line.len } }
	mut first := index
	mut end := index + 1
	kind := word_kind(line, int(stops[index]))
	for first > 0 && word_kind(line, int(stops[first - 1])) == kind { first-- }
	for end < last && word_kind(line, int(stops[end])) == kind { end++ }
	return editorapp.SelectionRange{ start: int(stops[first]), end: int(stops[end]) }
}
