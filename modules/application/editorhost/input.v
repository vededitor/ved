// SPDX-License-Identifier: GPL-3.0-or-later
// UI2 delivers Sokol keyboard and pointer events. These conversions keep the
// key identities and text semantics of the editor's previous AppKit and X11 hosts.
module editorhost

import modules.platform.native.editorplatform

const sapp_shift = u32(1)
const sapp_control = u32(2)
const sapp_alt = u32(4)
const sapp_super = u32(8)

// Convert Sokol modifier bits to the editor's X11-style mask.
fn editor_modifiers(modifiers u32) u32 {
	mut result := u32(0)
	if modifiers & sapp_shift != 0 { result |= editorplatform.mod_shift }
	if modifiers & sapp_control != 0 { result |= editorplatform.mod_control }
	if modifiers & sapp_alt != 0 { result |= editorplatform.mod_alt }
	if modifiers & sapp_super != 0 { result |= editorplatform.mod_super }
	return result
}

// Sokol key codes follow GLFW: printable keys are their unshifted US ASCII
// values. Function and navigation keys map to the X11 keysyms the editor uses.
fn editor_key(code int) u64 {
	return match code {
		32, 39, 44, 45, 46, 47, 59, 61, 91, 92, 93, 96 { u64(code) }
		48...57 { u64(code) }
		65...90 { u64(code + 32) }
		256 { editorplatform.key_escape }
		257, 335 { editorplatform.key_enter }
		258 { editorplatform.key_tab }
		259 { editorplatform.key_backspace }
		261 { editorplatform.key_delete }
		262 { editorplatform.key_right }
		263 { editorplatform.key_left }
		264 { editorplatform.key_down }
		265 { editorplatform.key_up }
		266 { editorplatform.key_page_up }
		267 { editorplatform.key_page_down }
		268 { editorplatform.key_home }
		269 { editorplatform.key_end }
		// F1 through F25 are consecutive in both encodings.
		290...314 { u64(0xffbe + code - 290) }
		348 { editorplatform.key_menu }
		else { 0 }
	}
}

// Shift, Control, Alt and Super presses only change the modifier state.
fn is_modifier_key(code int) bool {
	return code >= 340 && code <= 347
}

fn is_text_code(code u32) bool {
	return code >= 0x20 && code != 0x7f && (code < 0xd800 || code > 0xdfff) && code <= 0x10ffff
}

// AppKit numbers the left, right and other buttons 0, 1 and 2. The editor uses X11 numbering.
fn editor_button(button int) int {
	return match button {
		0 { 1 }
		1 { 3 }
		2 { 2 }
		else { 0 }
	}
}

// AppKit reports wheel deltas in lines and trackpad deltas in points. The editor
// consumes steps of three rows and keeps partial trackpad movement.
struct WheelAccumulator {
mut:
	pending_rows f64
}

fn (mut wheel WheelAccumulator) rows(delta_y f64, precise bool) f64 {
	pixels_per_step := 32.0
	wheel.pending_rows -= delta_y * (if precise { 3.0 / pixels_per_step } else { 3.0 })
	rows := if wheel.pending_rows < 0 { -f64(i64(-wheel.pending_rows)) } else { f64(i64(wheel.pending_rows)) }
	wheel.pending_rows -= rows
	return rows
}

fn wheel_columns(delta_x f64, precise bool) f64 {
	return -delta_x / (if precise { 32.0 } else { 1.0 })
}

// X11 counts left presses within 400 ms and five pixels, up to triple-click.
struct ClickCounter {
mut:
	count int
	x     f64
	y     f64
	time  i64
}

fn (mut counter ClickCounter) press(button int, x f64, y f64, now_ms i64) int {
	if button != 1 {
		counter.count = 0
		return 1
	}
	if counter.count > 0 && now_ms - counter.time <= 400 && counter.near(x, y) {
		if counter.count < 3 { counter.count++ }
	} else {
		counter.count = 1
	}
	counter.x = x
	counter.y = y
	counter.time = now_ms
	return counter.count
}

fn (mut counter ClickCounter) moved(x f64, y f64) {
	if counter.count > 0 && !counter.near(x, y) { counter.count = 0 }
}

fn (counter &ClickCounter) near(x f64, y f64) bool {
	return (x - counter.x) <= 5 && (counter.x - x) <= 5 && (y - counter.y) <= 5 && (counter.y - y) <= 5
}

// Sokol reports a key press, then the layout's text as UTF-16 character events.
// AppKit sent shortcut and function keys without text, and committed text as
// key events that own their UTF-8.
struct TextInput {
mut:
	direct    bool
	modifiers u32
	suppress  bool
	surrogate u32
}

fn (mut input TextInput) key_down(code int, sokol_modifiers u32) ?editorplatform.Event {
	input.surrogate = 0
	if is_modifier_key(code) { return none }
	modifiers := editor_modifiers(sokol_modifiers)
	key := editor_key(code)
	// Shortcuts and function keys never insert their characters.
	if modifiers & (editorplatform.mod_control | editorplatform.mod_super) != 0 || key >= 0xff00 {
		input.suppress = true
		input.direct = false
		if key == 0 { return none }
		return editorplatform.Event{ kind: .key_down, key: key, modifiers: modifiers }
	}
	input.suppress = false
	input.direct = true
	input.modifiers = modifiers
	return none
}

fn (mut input TextInput) character(char_code u32) ?editorplatform.Event {
	if input.suppress { return none }
	mut code := char_code
	if code >= 0xd800 && code <= 0xdbff {
		input.surrogate = code
		return none
	}
	if code >= 0xdc00 && code <= 0xdfff {
		if input.surrogate == 0 { return none }
		code = 0x10000 + ((input.surrogate - 0xd800) << 10) + (code - 0xdc00)
	}
	input.surrogate = 0
	if !is_text_code(code) { return none }
	text := rune(code).str()
	// ASCII letters also identify the editor's single-key prompt choices.
	key := if text.len == 1 { u64(text[0]) } else { u64(0) }
	direct := input.direct && key != 0
	// Space is a sidebar shortcut when pressed without modifiers.
	modifiers := if direct && key == ` ` { input.modifiers } else { u32(0) }
	input.direct = false
	return editorplatform.Event{ kind: .key_down, key: key, modifiers: modifiers, direct_text: direct, text: text }
}
