// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

import math

pub fn hover(mut editor Editor) { show_hover(mut editor, editor.selection_head, true) }

// A mouse hover with no anchor hides or restarts the sticky grace timer.
pub fn hover_at(mut editor Editor, anchor ?Anchor, mouse_position ?PixelPoint) {
	editor.hover_state.hint_hover_task.clear()
	if !editor.settings.hover_popover_enabled { return }
	if debugger_menu_open(&editor.hover_state, &editor.host) {
		editor.hover_state.hiding_delay_task.clear()
		return
	}
	if show_keyboard_hover(mut editor) { return }
	if point := anchor {
		editor.hover_state.hiding_delay_task.clear()
		editor.hover_state.closest_mouse_distance = none
		show_hover(mut editor, point, false)
	} else if !visible(&editor.hover_state) {
		editor.hover_state.info_task.clear()
	} else {
		if !editor.settings.hover_popover_sticky {
			hide_hover(mut editor)
			return
		}
		mut getting_closer := false
		if mouse := mouse_position {
			getting_closer = is_mouse_getting_closer(mut editor.hover_state, mouse)
		}
		// Moving away leaves the existing timer counting down.
		if !getting_closer && editor.hover_state.hiding_delay_task.len > 0 { return }
		// Moving closer, or having no timer, starts a fresh countdown.
		token := next_token(mut editor)
		request := TimerRequest{ token: token, kind: .hover_hide, delay_ms: editor.settings.hover_popover_hiding_delay, editor_id: editor.owner.id }
		task := editor.host.schedule(&request) or {
			editor.errors << err.msg()
			return
		}
		editor.hover_state.hiding_delay_task = [DelayTask{ token: token, target: downgrade_handle(&editor.owner), task: task }]
	}
}

pub fn finish_hiding_delay(mut editor Editor, token u64) bool {
	if editor.hover_state.hiding_delay_task.len == 0 || editor.hover_state.hiding_delay_task[0].token != token {
		return false
	}
	task := editor.hover_state.hiding_delay_task.pop()
	if !weak_alive(&task.target) { return false }
	if !debugger_menu_open(&editor.hover_state, &editor.host) { hide_popovers(mut editor) }
	return true
}

pub fn show_keyboard_hover(mut editor Editor) bool {
	mut anchor := ?Anchor(none)
	for i in 0 .. editor.hover_state.info_popovers.len {
		popover := &editor.hover_state.info_popovers[i]
		if keyboard_grace(&popover.cells) {
			if point := popover.anchor {
				anchor = point
				break
			}
		}
	}
	if point := anchor {
		show_hover(mut editor, point, false)
		return true
	}
	if editor.hover_state.diagnostic_popover.len > 0 && keyboard_grace(&editor.hover_state.diagnostic_popover[0].cells) {
		point := editor.hover_state.diagnostic_popover[0].anchor
		show_hover(mut editor, point, false)
		return true
	}
	return false
}

pub fn hover_at_inlay(mut editor Editor, inlay InlayHover) ?u64 {
	if !editor.settings.hover_popover_enabled || editor.pending_rename || editor.project.len == 0 {
		return none
	}
	range := SymbolRange{ kind: .inlay, inlay: inlay.range }
	for i in 0 .. editor.hover_state.info_popovers.len {
		if editor.hover_state.info_popovers[i].symbol_range == range {
			editor.hover_state.hiding_delay_task.clear()
			return u64(0) // Task::ready(())
		}
	}
	editor.hover_state.info_task.clear()
	editor.hover_state.hiding_delay_task.clear()
	editor.hover_state.closest_mouse_distance = none
	token := next_token(mut editor)
	request := TimerRequest{ token: token, kind: .inlay, delay_ms: editor.settings.hover_popover_delay, editor_id: editor.owner.id }
	task := editor.host.schedule(&request) or {
		editor.errors << err.msg()
		return none
	}
	editor.hover_state.hint_hover_task = [PendingInlay{ token: token, target: downgrade_handle(&editor.owner), task: task, project: clone_handle(&editor.project[0]), range: inlay.range, tooltip: inlay.tooltip.clone() }]
	return token
}

pub fn finish_inlay_delay(mut editor Editor, token u64) bool {
	if editor.hover_state.hint_hover_task.len == 0 || editor.hover_state.hint_hover_task[0].token != token {
		return false
	}
	pending := editor.hover_state.hint_hover_task.pop()
	if !weak_alive(&pending.target) { return false }
	blocks := [pending.tooltip.clone()]
	registry := editor.host.project_languages(&pending.project) or {
		editor.errors << err.msg()
		return false
	}
	parsed := parse_blocks(&editor.host, &blocks, &registry, []string{})
	subscriptions := observe_content(mut editor, &parsed)
	editor.hover_state.diagnostic_popover.clear()
	editor.hover_state.stable_origin = none
	editor.hover_state.info_popovers = [InfoPopover{ symbol_range: SymbolRange{ kind: .inlay, inlay: pending.range }, parsed_content: parsed, cells: new_popover_cells(false), subscriptions: subscriptions }]
	notify_editor(mut editor)
	return true
}

pub fn hide_hover(mut editor Editor) bool {
	editor.hover_state.hint_hover_task.clear()
	return hide_popovers(mut editor)
}

pub fn hide_popovers(mut editor Editor) bool {
	did_hide := visible(&editor.hover_state)
	editor.hover_state.info_popovers.clear()
	editor.hover_state.diagnostic_popover.clear()
	editor.hover_state.info_task.clear()
	editor.hover_state.hiding_delay_task.clear()
	editor.hover_state.closest_mouse_distance = none
	editor.hover_state.stable_origin = none
	editor.highlights.clear()
	emit(mut editor, Effect{ kind: .clear_highlights })
	if did_hide { notify_editor(mut editor) }
	return did_hide
}

pub fn debugger_menu_open(state &HoverState, host &Host) bool {
	for i in 0 .. state.info_popovers.len {
		if state.info_popovers[i].debugger_hover.len > 0 {
			facts := host.debugger_facts(&state.info_popovers[i].debugger_hover[0]) or { continue }
			if facts.has_menu { return true }
		}
	}
	return false
}

pub fn visible(state &HoverState) bool {
	return state.info_popovers.len > 0 || state.diagnostic_popover.len > 0
}

pub fn is_single_debugger_hover(state &HoverState) bool {
	return state.info_popovers.len == 1 && state.diagnostic_popover.len == 0 && state.info_popovers[0].debugger_hover.len > 0
}

pub fn stable_debugger_hover_origin(state &HoverState) ?PixelPoint {
	if is_single_debugger_hover(state) { return state.stable_origin }
	return none
}

pub struct DebuggerLease implements Owned {
pub:
	handles []NativeHandle
}

pub fn keyboard_debugger_hover(state &HoverState) DebuggerLease {
	for i in 0 .. state.info_popovers.len {
		if keyboard_grace(&state.info_popovers[i].cells) && state.info_popovers[i].debugger_hover.len > 0 {
			return DebuggerLease{ handles: clone_handles(&state.info_popovers[i].debugger_hover) }
		}
	}
	return DebuggerLease{}
}

pub fn keyboard_debugger_hover_active(state &HoverState) bool {
	for i in 0 .. state.info_popovers.len {
		if keyboard_grace(&state.info_popovers[i].cells) && state.info_popovers[i].debugger_hover.len > 0 {
			return true
		}
	}
	return false
}

pub fn is_mouse_getting_closer(mut state HoverState, mouse PixelPoint) bool {
	if !visible(&state) { return false }
	mut bounds := []Bounds{}
	for i in 0 .. state.info_popovers.len {
		if value := last_bounds(&state.info_popovers[i].cells) { bounds << value }
	}
	if state.diagnostic_popover.len > 0 {
		if value := last_bounds(&state.diagnostic_popover[0].cells) { bounds << value }
	}
	if bounds.len == 0 { return false }
	mut distance := f32(3.402823466e38)
	for value in bounds {
		distance = float_min(distance, distance_from_point_to_bounds(mouse, value))
	}
	if closest := state.closest_mouse_distance {
		if distance > closest + 4 { return false }
		state.closest_mouse_distance = float_min(distance, closest)
	} else {
		state.closest_mouse_distance = distance
	}
	return true
}

pub fn distance_from_point_to_bounds(point PixelPoint, bounds Bounds) f32 {
	cx := bounds.origin.x + bounds.size.width / 2
	cy := bounds.origin.y + bounds.size.height / 2
	dx := float_max(f32(math.abs(point.x - cx)) - bounds.size.width / 2, 0)
	dy := float_max(f32(math.abs(point.y - cy)) - bounds.size.height / 2, 0)
	return f32(math.sqrt(f64(dx * dx + dy * dy)))
}
