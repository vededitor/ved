module macosevents

#include "@VMODROOT/modules/platform/macos/macosevents/fixture.h"
fn C.macosevents_reset()
fn C.macosevents_release(u64)
fn C.macosevents_releases() int

fn keyboard_type() u32 { return 7 }
fn copy_keyboard() u64 { return 77 }
fn layout_data(owner u64) u64 { assert owner == 77; return 88 }
fn no_layout(_ u64) u64 { return 0 }
fn release_keyboard(owner u64) { assert owner == 77; C.macosevents_release(owner) }
fn regular_layout(layout u64, code u16, action u16, mods u32, kind u32, options u32, dead u32, capacity int) Translation {
	assert layout == 88 && action == 0 && kind == 7 && options == 0 && capacity == 4 && dead == 0
	if code == 7 { return Translation{units: [u16(if mods == shift_mod { `/` } else { `7` })]} }
	if code == 42 { return Translation{units: [u16(if mods & shift_mod != 0 { `S` } else { `s` })]} }
	return Translation{units: [u16(`a`)]}
}
fn armenian_layout(_ u64, code u16, _ u16, mods u32, _ u32, _ u32, _ u32, _ int) Translation {
	if mods & cmd_mod == 0 { return Translation{units: [u16(0x057d)]} }
	if code == 0 { return Translation{units: [u16(`a`)]} }
	return Translation{units: [u16(if mods & shift_mod != 0 { `S` } else { `s` })]}
}
fn dead_layout(_ u64, code u16, _ u16, _ u32, _ u32, _ u32, dead u32, _ int) Translation {
	if dead == 0 { return Translation{dead_key_state: 5} }
	assert code == 49 && dead == 5
	return Translation{units: [u16(0x00e9)]}
}
fn host() KeyboardHost {
	return KeyboardHost{keyboard_type: keyboard_type, copy_current: copy_keyboard, layout_data: layout_data, translate: regular_layout, release: release_keyboard}
}

fn test_menu_equivalents_and_borrowed_keys() {
	key := 'ordinary'.to_owned()
	value := key_to_menu_equivalent(&key)
	assert value.borrowed != none
	assert value.text() == 'ordinary' && key == 'ordinary'
	for name, code in {'backspace': u32(8), 'delete': u32(127), 'insert': u32(0xf746), 'up': u32(0xf700), 'pageup': u32(0xf72c)} {
		equivalent := key_to_menu_equivalent(&name)
		assert equivalent.owned != none
		assert equivalent.text() == rune(code).str()
	}
	for number in 1 .. 36 {
		name := 'f${number}'
		equivalent := key_to_menu_equivalent(&name)
		assert equivalent.text() == rune(0xf703 + number).str()
	}
}

fn test_special_keys_and_function_modifier() {
	keyboard := host()
	for code, expected in {u32(0x20): 'space', 9: 'tab', 0x19: 'tab', 0x0d: 'enter', 3: 'enter', 0x7f: 'backspace', 0x1b: 'escape', 0xf746: 'insert', 0xf728: 'delete', 0xf726: 'f35'} {
		event := NativeEvent{characters_ignoring_modifiers: rune(code).str(), modifier_flags: native_function | native_shift}
		key := parse_keystroke(&event, &keyboard)
		assert key.key == expected
		assert key.modifiers.function == !(code >= 0xf700 && code <= 0xf747)
		if code == 0x20 { assert key.key_char or { panic('missing space') } == ' ' }
		if code == 0x19 { assert key.key_char == none }
	}
}

fn test_keyboard_layout_shift_command_and_character_input() {
	keyboard := host()
	event := NativeEvent{key_code: 42, characters_ignoring_modifiers: 's', modifier_flags: native_shift}
	key := parse_keystroke(&event, &keyboard)
	assert key.key == 's' && key.modifiers.shift
	assert key.key_char or { panic('missing text') } == 'S'
	number_event := NativeEvent{key_code: 7, characters_ignoring_modifiers: '7', modifier_flags: native_command | native_shift}
	number_key := parse_keystroke(&number_event, &keyboard)
	assert number_key.key == '/' && !number_key.modifiers.shift && number_key.key_char == none
	armenian := KeyboardHost{keyboard_type: keyboard_type, copy_current: copy_keyboard, layout_data: layout_data, translate: armenian_layout, release: release_keyboard}
	assert always_use_command_layout(&armenian)
	armenian_event := NativeEvent{key_code: 42, characters_ignoring_modifiers: 'ս', modifier_flags: native_shift}
	armenian_key := parse_keystroke(&armenian_event, &armenian)
	assert armenian_key.key == 's' && armenian_key.modifiers.shift
	assert armenian_key.key_char or { panic('missing Armenian text') } == 'ս'
}

fn test_native_keyboard_release_dead_keys_and_invalid_utf16() {
	C.macosevents_reset()
	keyboard := host()
	assert chars_for_modified_key(42, 0, &keyboard) == 's'
	assert C.macosevents_releases() == 1
	empty := KeyboardHost{copy_current: copy_keyboard, layout_data: no_layout, release: release_keyboard}
	assert chars_for_modified_key(42, 0, &empty) == ''
	assert C.macosevents_releases() == 2
	dead := KeyboardHost{copy_current: copy_keyboard, layout_data: layout_data, translate: dead_layout, release: release_keyboard}
	assert chars_for_modified_key(1, 0, &dead) == 'é'
	assert C.macosevents_releases() == 3
	valid := [u16(0xd83d), 0xde00]
	invalid := [u16(0xd83d)]
	assert utf16_string(&valid) == '😀'
	assert utf16_string(&invalid) == ''
}

fn test_mouse_navigation_drag_and_coordinate_conversion() {
	keyboard := host()
	for kind in [1, 2, 3, 4, 25, 26, 6, 7, 27] {
		event := NativeEvent{event_type: kind, button_number: 4, x: 3, y: 20, click_count: 2}
		input := platform_input_from_native(&event, f32(100), &keyboard) or { panic('event omitted') }
		match input {
			MouseDownEvent { assert input.button == .forward && input.position.y == 80 && input.click_count == 2 && !input.first_mouse }
			MouseUpEvent { assert input.button == .forward && input.position.y == 80 && input.click_count == 2 }
			MouseMoveEvent { assert input.pressed_button or { panic('no button') } == .forward && input.position.y == 80 }
			else { assert false }
		}
	}
	swipe := NativeEvent{event_type: 31, phase: 8, delta_x: -1}
	input := platform_input_from_native(&swipe, f32(100), &keyboard) or { panic('swipe omitted') }
	assert input is MouseDownEvent
	if input is MouseDownEvent { assert input.button == .forward && input.click_count == 1 }
}

fn test_pressure_scroll_pinch_filter_and_window_requirements() {
	keyboard := host()
	assert platform_input_from_native(none, none, &keyboard) == none
	for kind in [0, 21, 32, 33, 35, 36, 37, 99] {
		event := NativeEvent{event_type: kind}
		assert platform_input_from_native(&event, f32(100), &keyboard) == none
	}
	key_event := NativeEvent{event_type: 10, characters_ignoring_modifiers: ' ', is_repeat: true}
	key := platform_input_from_native(&key_event, none, &keyboard) or { panic('key needs no height') }
	if key is KeyDownEvent { assert key.is_held && !key.prefer_character_input } else { assert false }
	for kind in [34, 30, 22, 5, 9] {
		event := NativeEvent{event_type: kind, stage: 2, pressure: 0.8, phase: 32, magnification: 0.5, scrolling_delta_y: 3, precise_scrolling: true}
		assert platform_input_from_native(&event, none, &keyboard) == none
		input := platform_input_from_native(&event, f32(100), &keyboard) or { panic('event omitted') }
		match input {
			MousePressureEvent { assert input.stage == .force && input.pressure == f32(0.8) }
			PinchEvent { assert input.delta == f32(0.5) && input.phase == .started }
			ScrollEvent { assert input.unit == .pixels && input.delta.y == 3 && input.touch_phase == .started }
			MouseMoveEvent { assert input.pressed_button == none }
			MouseExitEvent { assert input.pressed_button == none }
			else { assert false }
		}
	}
}
