// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform

const text_drag_threshold = 6.0

fn text_drag_copy_modifier() u32 {
	return $if macos { editorplatform.mod_alt } $else { editorplatform.mod_control }
}

struct TextDrag implements Copy {
	active     bool
	activation u64
	revision   u32
	source     editorapp.SelectionRange
	origin     MouseHit
	x          f64
	y          f64
mut:
	moved  bool
	target ?MouseHit
}

fn (mut editor Editor) cancel_text_drag() {
	if !editor.text_drag.active { return }
	editor.text_drag = TextDrag{}
	editor.needs_redraw = true
}

fn (editor &Editor) text_drag_is_current(drag TextDrag) bool {
	tab := &editor.tabs[editor.active_tab]
	return drag.active && editor.prompt == .none && !tab.document.read_only && tab.last_activation == drag.activation
		&& tab.document.revision() == drag.revision && tab.document.selection_range() == drag.source
}

fn (editor &Editor) contains_text_drop(x f64, y f64) bool {
	return x >= editor.text_view_left() && x < editor.width && y >= 48 && y < editor.height - 28
}

fn (mut editor Editor) update_text_drag(x f64, y f64, modifiers u32) ! {
	drag := editor.text_drag
	if !editor.text_drag_is_current(drag) {
		editor.cancel_text_drag()
		return
	}
	dx := x - drag.x
	dy := y - drag.y
	if !drag.moved && dx * dx + dy * dy < text_drag_threshold * text_drag_threshold { return }
	editor.text_drag.moved = true
	editor.text_drag.target = none
	editor.follow_cursor = false
	editor.needs_redraw = true
	if y < 48 { editor.scroll_display(-1)! }
	if y >= editor.height - 28 { editor.scroll_display(1)! }
	if editor.contains_text_drop(x, y) {
		hit := editor.mouse_hit(x, y, .character, false)!
		if modifiers & text_drag_copy_modifier() != 0 || hit.range.start < drag.source.start || hit.range.start > drag.source.end {
			editor.text_drag.target = hit
		}
	}
}

fn (mut editor Editor) finish_text_drag(x f64, y f64, modifiers u32) ! {
	drag := editor.text_drag
	editor.cancel_text_drag()
	if !editor.text_drag_is_current(drag) { return }
	active := editor.active_tab
	if !drag.moved {
		editor.tabs[active].document.set_cursor(drag.origin.range.start, false)
		editor.tabs[active].caret_at_wrap_end = drag.origin.at_wrap_end
	} else {
		if !editor.contains_text_drop(x, y) { return }
		hit := editor.mouse_hit(x, y, .character, false)!
		applied := if modifiers & text_drag_copy_modifier() != 0 {
			editor.tabs[active].document.copy_selected_text(hit.range.start)
		} else {
			editor.tabs[active].document.move_selected_text(hit.range.start)
		} or {
			editor.report(err.msg())
			return
		}
		if !applied { return }
		editor.tabs[active].caret_at_wrap_end = false
	}
	editor.tabs[active].preferred_x = -1
	editor.changed()
}
