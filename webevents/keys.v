// SPDX-License-Identifier: GPL-3.0-or-later
module webevents

import math

pub fn (mut state ClickState) register_click(position Point, time f64) int {
	distance := math.sqrt(math.pow(f64(position.x - state.last_position.x), 2) + math.pow(f64(position.y - state.last_position.y), 2))
	if time - state.last_time < 400 && distance < 5 {
		state.current_count++
	} else {
		state.current_count = 1
	}
	state.last_position = position
	state.last_time = time
	return state.current_count
}

pub fn dom_key_to_gpui_key(event &DomEvent) string {
	key := event.key
	keys := {
		'Enter':      'enter'
		'Backspace':  'backspace'
		'Tab':        'tab'
		'Escape':     'escape'
		'Delete':     'delete'
		' ':          'space'
		'ArrowLeft':  'left'
		'ArrowRight': 'right'
		'ArrowUp':    'up'
		'ArrowDown':  'down'
		'Home':       'home'
		'End':        'end'
		'PageUp':     'pageup'
		'PageDown':   'pagedown'
		'Insert':     'insert'
		'Control':    'control'
		'Alt':        'alt'
		'Shift':      'shift'
		'Meta':       'platform'
		'CapsLock':   'capslock'
	}
	if mapped := keys[key] { return mapped.clone() }
	if key.starts_with('F') && key.len > 1 {
		rest := key[1..]
		if rest.bytes().all(it >= `0` && it <= `9`) {
			number := rest.int()
			if number >= 1 && number <= 35 { return 'f${number}' }
		}
	}
	return key.to_lower()
}

pub fn dom_mouse_button_to_gpui(button int) MouseButton {
	return match button {
		1 { .middle }
		2 { .right }
		3 { .back }
		4 { .forward }
		else { .left }
	}
}

pub fn modifiers_from_keyboard_event(event &DomEvent, _ bool) Modifiers { return event.modifiers }

pub fn modifiers_from_mouse_event(event &DomEvent, _ bool) Modifiers { return event.modifiers }

pub fn modifiers_from_wheel_event(event &DomEvent, _ bool) Modifiers { return event.modifiers }

pub fn capslock_from_keyboard_event(event &DomEvent) bool { return event.capslock }

pub enum OperatingSystem {
	android
	ios
	mac
	windows
	free_bsd
	linux
	unknown
}

pub struct PlatformInfo {
pub:
	os     OperatingSystem
	target string = 'web'
}

pub fn platform_info(snapshot &Snapshot) PlatformInfo {
	user := snapshot.user_agent
	platform := snapshot.platform
	os := if user.contains('Android') {
		OperatingSystem.android
	} else if user.contains('iPhone') || user.contains('iPad') || user.contains('iPod') || (platform.contains('Mac') && snapshot.max_touch_points > 1) {
		OperatingSystem.ios
	} else if platform.contains('Mac') || user.contains('Mac') {
		OperatingSystem.mac
	} else if platform.contains('Win') || user.contains('Windows') {
		OperatingSystem.windows
	} else if platform.contains('FreeBSD') || user.contains('FreeBSD') {
		OperatingSystem.free_bsd
	} else if platform.contains('Linux') || user.contains('Linux') || user.contains('CrOS') {
		OperatingSystem.linux
	} else {
		OperatingSystem.unknown
	}
	return PlatformInfo{ os: os }
}

pub fn is_mac_platform(snapshot &Snapshot) bool {
	return platform_info(snapshot).os in [.mac, .ios]
}

pub fn keystroke_modifiers(key &string, modifiers Modifiers) Modifiers {
	mut value := modifiers
	if value.shift && key.runes().len == 1 && key.to_lower() == key.to_upper() {
		value.shift = false
	}
	return value
}

pub fn is_modifier_only_key(key &string) bool {
	return *key in ['control', 'alt', 'shift', 'platform', 'capslock', 'compose', 'process']
}

pub fn keystroke_inserts_text(modifiers &Modifiers, mac bool) bool {
	if mac { return !modifiers.platform && !modifiers.control }
	return (!modifiers.platform && !modifiers.control && !modifiers.alt && !modifiers.function) || (modifiers.control && modifiers.alt)
}

pub fn compute_key_char(event &DomEvent, key &string, modifiers &Modifiers) ?string {
	if (modifiers.platform || modifiers.control) && !(modifiers.control && modifiers.alt) {
		return none
	}
	if is_modifier_only_key(key) { return none }
	if *key == 'space' { return ' '.to_owned() }
	if event.key.len == 1 { return event.key.clone() }
	return none
}

pub fn mouse_position_in_element(event &DomEvent) Point { return event.position }

pub fn pointer_position_in_element(event &DomEvent) Point {
	return mouse_position_in_element(event)
}

pub fn predicted_pointer_position(event &DomEvent, position Point) ?Point {
	mut best := -1
	mut distance := f64(0)
	for i, p in event.predictions {
		lead := p.time - event.time
		if lead <= 0 { continue }
		d := math.abs(lead - 10)
		if best < 0 || d < distance {
			best = i
			distance = d
		}
	}
	if best < 0 { return none }
	predicted := event.predictions[best]
	lead := predicted.time - event.time
	scale := f32(math.min(10 / lead, 1))
	return Point{position.x + f32(predicted.client_x - event.client_x) * scale, position.y + f32(predicted.client_y - event.client_y) * scale}
}
