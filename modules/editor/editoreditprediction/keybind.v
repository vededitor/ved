// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

pub fn (editor &Editor) preview_edit_prediction_keystroke(host &Host) []Keystroke {
	return preview_keystroke_impl(editor, host)
}

fn preview_keystroke_impl(editor &Editor, host &Host) []Keystroke {
	bindings := host.bindings(editor, .full)
	for index := bindings.len - 1; index >= 0; index-- {
		if bindings[index].keystrokes.len > 0 && bindings[index].keystrokes[0].modifiers.modified() {
			return [bindings[index].keystrokes[0].clone()]
		}
	}
	return []Keystroke{}
}

pub fn (editor &Editor) accept_edit_prediction_keystroke(granularity Granularity, host &Host) []Keystroke {
	return accept_keystroke_impl(editor, granularity, host)
}

fn accept_keystroke_impl(editor &Editor, granularity Granularity, host &Host) []Keystroke {
	bindings := host.bindings(editor, granularity)
	for index := bindings.len - 1; index >= 0; index-- {
		if bindings[index].keystrokes.len > 0 { return [bindings[index].keystrokes[0].clone()] }
	}
	return []Keystroke{}
}

pub fn (editor &Editor) edit_prediction_keybind_display(surface KeybindSurface, host &Host) KeybindDisplay {
	return keybind_display_impl(editor, surface, host)
}

fn keybind_display_impl(editor &Editor, surface KeybindSurface, host &Host) KeybindDisplay {
	accept := editor.accept_edit_prediction_keystroke(.full, host)
	preview := editor.preview_edit_prediction_keystroke(host)
	action := match surface {
		.inline, .cursor_popover_compact {
			if editor.edit_prediction_requires_modifier() {
				KeybindAction.preview
			} else {
				KeybindAction.accept
			}
		}
		.cursor_popover_expanded {
			if editor.active.len > 0 && editor.edit_prediction_cursor_popover_prefers_preview(&editor.active[0], host) {
				KeybindAction.preview
			} else {
				KeybindAction.accept
			}
		}
	}
	mut displayed := []Keystroke{}
	if action == .accept {
		displayed = accept.clone()
	} else if surface == .inline || preview.len > 0 {
		displayed = preview.clone()
	} else {
		displayed = accept.clone()
	}
	missing := displayed.len == 0
	return KeybindDisplay{
		displayed_keystroke:      displayed
		action:                   action
		missing_accept_keystroke: missing
		show_hold_label:          surface == .cursor_popover_compact && editor.preview.released_too_fast()
	}
}

pub fn (editor &Editor) edit_prediction_preview_modifiers_held(modifiers &Modifiers, host &Host) bool {
	return modifiers_held_impl(editor, modifiers, host)
}

fn modifiers_held_impl(editor &Editor, modifiers &Modifiers, host &Host) bool {
	can_supersede := editor.menu_kind == .none || !editor.menu_visible || editor.menu_kind == .completions
	if !can_supersede { return false }
	for action in [Granularity.full, .word, .line] {
		bindings := host.bindings(editor, action)
		for index := bindings.len - 1; index >= 0; index-- {
			if bindings[index].keystrokes.len > 0 {
				current := bindings[index].keystrokes[0].modifiers
				if current.modified() && current == *modifiers { return true }
			}
		}
	}
	return false
}

pub fn (editor &Editor) edit_prediction_cursor_popover_prefers_preview(completion &PredictionState, host &Host) bool {
	return cursor_prefers_preview_impl(editor, completion, host)
}

fn cursor_prefers_preview_impl(editor &Editor, completion &PredictionState, host &Host) bool {
	snapshot := host.snapshot(editor)
	if completion.completion.kind != .edit { return false }
	mut has_bounds := false
	mut start_row := 0
	mut end_row := 0
	for edit in completion.completion.edits {
		range := host.map_range_to_buffer(&snapshot, edit.range) or { continue }
		edit_start := host.buffer_anchor_point(&completion.completion.snapshot, range.start).row
		old_end := host.buffer_anchor_point(&completion.completion.snapshot, range.end).row
		inserted_newlines := edit.text.get().count('\n')
		deleted_newlines := old_end - edit_start
		preview_end := edit_start + inserted_newlines
		start_row = if has_bounds { int_min(start_row, edit_start) } else { edit_start }
		end_row = if has_bounds { int_max(end_row, preview_end) } else { preview_end }
		has_bounds = true
		if deleted_newlines > 1 { end_row = int_max(end_row, old_end) }
	}
	return has_bounds && end_row > start_row
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
