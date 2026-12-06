// SPDX-License-Identifier: GPL-3.0-or-later
module webevents

import math

pub fn (window &Window) pointer_down(event &DomEvent, mut state WindowState, mut services Services) {
	prevent(mut services)
	position := pointer_position_in_element(event)
	snapshot := services.query()
	state.gesture_height = visual_viewport_height(&snapshot)
	services.perform(Action{ kind: .capture_pointer, pointer_id: event.pointer_id })
	if event.pointer_type == 'touch' {
		if window.keyboard_likely_dismissed(&snapshot) {
			set_virtual_keyboard_enabled(false, mut services)
		}
		id := state.touches.start(event.pointer_id) or {
			services.perform(Action{ kind: .log_error, text: 'exhausted touch identifiers' })
			return
		}
		state.mouse_position = position
		if state.tap == none { state.tap = Tap{event.pointer_id, position} }
		services.dispatch(Input{ kind: 'touch', touch_id: id, phase: .started, position: position })
		return
	}
	button := dom_mouse_button_to_gpui(event.button)
	modifiers := modifiers_from_mouse_event(event, window.is_mac)
	state.pressed_button = button
	count := state.clicks.register_click(position, event.time)
	state.mouse_position = position
	state.modifiers = modifiers
	services.dispatch(Input{ kind: 'mouse_down', button: button, position: position, modifiers: modifiers, click_count: count })
	services.perform(Action{ kind: .mirror_focus })
}

pub fn (window &Window) pointer_up(event &DomEvent, mut state WindowState, mut services Services) {
	prevent(mut services)
	position := pointer_position_in_element(event)
	if event.pointer_type == 'touch' {
		id := state.touches.end(event.pointer_id) or { return }
		state.mouse_position = position
		mut tap := false
		if candidate := state.tap {
			if candidate.pointer_id == event.pointer_id {
				state.tap = none
				tap = true
			}
		}
		result := services.dispatch(Input{ kind: 'touch', touch_id: id, phase: .ended, position: position })
		snapshot := services.query()
		stable := state.gesture_height == visual_viewport_height(&snapshot)
		if tap && stable {
			if dispatched := result {
				if !dispatched.default_prevented && pointer_targets_text_input(position, &snapshot) {
					window.show_virtual_keyboard(mut state, mut services)
				}
			}
		}
		schedule_ime_mirror_sync(mut services)
		return
	}
	button := dom_mouse_button_to_gpui(event.button)
	modifiers := modifiers_from_mouse_event(event, window.is_mac)
	state.pressed_button = none
	state.mouse_position = position
	state.modifiers = modifiers
	services.dispatch(Input{ kind: 'mouse_up', button: button, position: position, modifiers: modifiers, click_count: state.clicks.current_count })
	schedule_ime_mirror_sync(mut services)
}

pub fn pointer_cancel(event &DomEvent, mut state WindowState, mut services Services) {
	if event.pointer_type == 'touch' {
		id := state.touches.end(event.pointer_id) or { return }
		if candidate := state.tap {
			if candidate.pointer_id == event.pointer_id { state.tap = none }
		}
		services.dispatch(Input{ kind: 'touch', touch_id: id, phase: .cancelled, position: pointer_position_in_element(event) })
	} else {
		state.pressed_button = none
	}
}

pub fn (window &Window) pointer_move(event &DomEvent, mut state WindowState, mut services Services) {
	prevent(mut services)
	position := pointer_position_in_element(event)
	if event.pointer_type == 'touch' {
		id := state.touches.active(event.pointer_id) or { return }
		state.mouse_position = position
		if tap := state.tap {
			snapshot := services.query()
			if tap.pointer_id == event.pointer_id && math.sqrt(math.pow(f64(position.x - tap.position.x), 2) + math.pow(f64(position.y - tap.position.y), 2)) > snapshot.touch_slop {
				state.tap = none
			}
		}
		services.dispatch(Input{ kind: 'touch', touch_id: id, phase: .moved, position: position, predicted_position: predicted_pointer_position(event, position) })
		return
	}
	modifiers := modifiers_from_mouse_event(event, window.is_mac)
	state.mouse_position = position
	state.modifiers = modifiers
	services.dispatch(Input{ kind: 'mouse_move', position: position, pressed_button: state.pressed_button, modifiers: modifiers })
}

pub fn (window &Window) pointer_leave(event &DomEvent, mut state WindowState, mut services Services) {
	position := pointer_position_in_element(event)
	modifiers := modifiers_from_mouse_event(event, window.is_mac)
	state.mouse_position = position
	state.modifiers = modifiers
	state.hovered = false
	services.dispatch(Input{ kind: 'mouse_exited', position: position, pressed_button: state.pressed_button, modifiers: modifiers })
	services.perform(Action{ kind: .hover_changed, enabled: false })
}

pub fn (window &Window) wheel(event &DomEvent, mut state WindowState, mut services Services) {
	prevent(mut services)
	modifiers := modifiers_from_wheel_event(event, window.is_mac)
	state.modifiers = modifiers
	services.dispatch(Input{ kind: 'scroll', position: mouse_position_in_element(event), delta: Point{f32(-event.delta_x), f32(-event.delta_y)}, delta_lines: event.delta_mode == 1, modifiers: modifiers, phase: .moved })
}

pub fn (window &Window) key_down(event &DomEvent, mut state WindowState, mut services Services) {
	modifiers := modifiers_from_keyboard_event(event, window.is_mac)
	capslock := capslock_from_keyboard_event(event)
	if state.update_modifiers(modifiers, capslock) {
		services.dispatch(Input{ kind: 'modifiers_changed', modifiers: modifiers, capslock: capslock })
	}
	key := dom_key_to_gpui_key(event)
	if is_modifier_only_key(&key) { return }
	key_char := compute_key_char(event, &key, &modifiers)
	snapshot := services.query()
	if window.touch_input && snapshot.mirror_enabled && snapshot.input_handler && !modifiers.platform && !modifiers.control && !modifiers.alt && (key_char != none || key in [
		'backspace',
		'delete',
		'enter',
	]) {
		return
	}
	result := services.dispatch(Input{ kind: 'key_down', key: key.clone(), key_char: compute_key_char(event, &key, &modifiers), modifiers: keystroke_modifiers(&key, modifiers), is_held: event.repeat })
	if dispatched := result {
		if !dispatched.propagate {
			prevent(mut services)
			schedule_ime_mirror_sync(mut services)
			return
		}
	}
	if state.composing || event.composing {
		prevent(mut services)
		return
	}
	if keystroke_inserts_text(&modifiers, window.is_mac) {
		if value := key_char {
			services.perform(Action{ kind: .replace_text, text: value })
			prevent(mut services)
		}
	}
	schedule_ime_mirror_sync(mut services)
}

pub fn (window &Window) key_up(event &DomEvent, mut state WindowState, mut services Services) {
	modifiers := modifiers_from_keyboard_event(event, window.is_mac)
	capslock := capslock_from_keyboard_event(event)
	if state.update_modifiers(modifiers, capslock) {
		services.dispatch(Input{ kind: 'modifiers_changed', modifiers: modifiers, capslock: capslock })
	}
	key := dom_key_to_gpui_key(event)
	if is_modifier_only_key(&key) { return }
	result := services.dispatch(Input{ kind: 'key_up', key: key.clone(), key_char: compute_key_char(event, &key, &modifiers), modifiers: keystroke_modifiers(&key, modifiers) })
	if dispatched := result {
		if !dispatched.propagate { prevent(mut services) }
	}
}
