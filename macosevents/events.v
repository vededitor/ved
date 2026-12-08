// SPDX-License-Identifier: GPL-3.0-or-later
module macosevents

pub const escape_key = u16(0x1b)
pub const no_mod = u32(0)
pub const cmd_mod = u32(1)
pub const shift_mod = u32(2)
pub const option_mod = u32(8)

pub const native_caps_lock = u64(1 << 16)
pub const native_shift = u64(1 << 17)
pub const native_control = u64(1 << 18)
pub const native_option = u64(1 << 19)
pub const native_command = u64(1 << 20)
pub const native_function = u64(1 << 23)

// Cow preserves the borrow for an ordinary menu key. Mapped special keys own
// their newly encoded Unicode string; neither case consumes the input string.
pub struct MenuEquivalent['a] {
pub:
	borrowed ?&'a string
	owned    ?string
}

pub fn (value &MenuEquivalent['a]) text['a]() string {
	if owned := value.owned { return owned.clone() }
	if borrowed := value.borrowed { return borrowed.clone() }
	return ''
}

pub fn key_to_menu_equivalent['a](key &'a string) MenuEquivalent['a] {
	code := match *key {
		'space' { u32(0x20) }
		'backspace' { u32(0x08) }
		'escape' { u32(escape_key) }
		'up' { u32(0xf700) }
		'down' { u32(0xf701) }
		'left' { u32(0xf702) }
		'right' { u32(0xf703) }
		'pageup' { u32(0xf72c) }
		'pagedown' { u32(0xf72d) }
		'home' { u32(0xf729) }
		'end' { u32(0xf72b) }
		'delete' { u32(0x7f) }
		'insert' { u32(0xf746) }
		else {
			mut function_code := u32(0)
			for number in 1 .. 36 {
				if *key == 'f${number}' { function_code = u32(0xf703 + number); break }
			}
			function_code
		}
	}
	if code == 0 { return MenuEquivalent['a]{borrowed: key} }
	return MenuEquivalent['a]{owned: rune(code).str()}
}

pub struct Modifiers {
pub:
	control bool
	alt bool
	shift bool
	platform bool
	function bool
}

// NativeEvent is an owned snapshot made at the NSEvent boundary. All decoding
// routines borrow it, just as the Rust routines borrow NSEvent.
pub struct NativeEvent implements Owned, IClone {
pub:
	event_type int
	modifier_flags u64
	characters_ignoring_modifiers string
	key_code u16
	is_repeat bool
	button_number int
	x f64
	y f64
	click_count u64
	stage int
	pressure f32
	phase u64
	delta_x f64
	magnification f64
	scrolling_delta_x f64
	scrolling_delta_y f64
	precise_scrolling bool
}

pub struct Point { pub: x f32 y f32 }
pub enum MouseButton { left right middle back forward }
pub enum PressureStage { zero normal force }
pub enum TouchPhase { started moved ended }
pub enum ScrollUnit { pixels lines }
pub enum ScrollSource { pointer }
pub struct Keystroke implements Owned, IClone {
pub:
	modifiers Modifiers
	key string
	key_char ?string
}
pub struct ModifiersChangedEvent { pub: modifiers Modifiers capslock bool }
pub struct KeyDownEvent { pub: keystroke Keystroke is_held bool prefer_character_input bool }
pub struct KeyUpEvent { pub: keystroke Keystroke }
pub struct MouseDownEvent { pub: button MouseButton position Point modifiers Modifiers click_count u64 first_mouse bool }
pub struct MouseUpEvent { pub: button MouseButton position Point modifiers Modifiers click_count u64 }
pub struct MousePressureEvent { pub: stage PressureStage pressure f32 modifiers Modifiers position Point }
pub struct MouseMoveEvent { pub: pressed_button ?MouseButton position Point modifiers Modifiers }
pub struct MouseExitEvent { pub: pressed_button ?MouseButton position Point modifiers Modifiers }
pub struct PinchEvent { pub: position Point delta f32 modifiers Modifiers phase TouchPhase }
pub struct ScrollEvent { pub: position Point delta Point unit ScrollUnit touch_phase TouchPhase modifiers Modifiers source ScrollSource }
pub type PlatformInput = ModifiersChangedEvent | KeyDownEvent | KeyUpEvent | MouseDownEvent | MouseUpEvent | MousePressureEvent | MouseMoveEvent | MouseExitEvent | PinchEvent | ScrollEvent

pub fn read_modifiers(native_event &NativeEvent) Modifiers {
	flags := native_event.modifier_flags
	return Modifiers{
		control: flags & native_control != 0
		alt: flags & native_option != 0
		shift: flags & native_shift != 0
		platform: flags & native_command != 0
		function: flags & native_function != 0
	}
}

fn mouse_button(number int) ?MouseButton {
	return match number { 0 { MouseButton.left } 1 { MouseButton.right } 2 { MouseButton.middle } 3 { MouseButton.back } 4 { MouseButton.forward } else { return none } }
}

fn touch_phase(phase u64) TouchPhase {
	return match phase { 32, 1 { TouchPhase.started } 8 { TouchPhase.ended } else { TouchPhase.moved } }
}

pub fn platform_input_from_native(native_event ?&NativeEvent, window_height ?f32, keyboard &KeyboardHost) ?PlatformInput {
	event := native_event or { return none }
	kind := event.event_type
	if kind in [0, 21, 32, 33, 35, 36, 37] { return none }
	mods := read_modifiers(event)
	match kind {
		12 { return PlatformInput(ModifiersChangedEvent{modifiers: mods, capslock: event.modifier_flags & native_caps_lock != 0}) }
		10 { return PlatformInput(KeyDownEvent{keystroke: parse_keystroke(event, keyboard), is_held: event.is_repeat}) }
		11 { return PlatformInput(KeyUpEvent{keystroke: parse_keystroke(event, keyboard)}) }
		else {}
	}
	height := window_height or { return none }
	position := Point{f32(event.x), height - f32(event.y)}
	match kind {
		1, 3, 25 {
			button := mouse_button(event.button_number) or { return none }
			return PlatformInput(MouseDownEvent{button: button, position: position, modifiers: mods, click_count: event.click_count})
		}
		2, 4, 26 {
			button := mouse_button(event.button_number) or { return none }
			return PlatformInput(MouseUpEvent{button: button, position: position, modifiers: mods, click_count: event.click_count})
		}
		34 {
			stage := match event.stage { 1 { PressureStage.normal } 2 { PressureStage.force } else { PressureStage.zero } }
			return PlatformInput(MousePressureEvent{stage: stage, pressure: event.pressure, modifiers: mods, position: position})
		}
		31 {
			if event.phase != 8 || event.delta_x == 0 { return none }
			button := if event.delta_x > 0 { MouseButton.back } else { MouseButton.forward }
			return PlatformInput(MouseDownEvent{button: button, position: position, modifiers: mods, click_count: 1})
		}
		30 { return PlatformInput(PinchEvent{position: position, delta: f32(event.magnification), modifiers: mods, phase: touch_phase(event.phase)}) }
		22 {
			return PlatformInput(ScrollEvent{position: position, delta: Point{f32(event.scrolling_delta_x), f32(event.scrolling_delta_y)}, unit: if event.precise_scrolling { ScrollUnit.pixels } else { ScrollUnit.lines }, touch_phase: touch_phase(event.phase), modifiers: mods, source: .pointer})
		}
		6, 7, 27 {
			button := mouse_button(event.button_number) or { return none }
			return PlatformInput(MouseMoveEvent{pressed_button: button, position: position, modifiers: mods})
		}
		5 { return PlatformInput(MouseMoveEvent{position: position, modifiers: mods}) }
		9 { return PlatformInput(MouseExitEvent{position: position, modifiers: mods}) }
		else { return none }
	}
}

fn named_key(code u32) string {
	if code >= 0xf704 && code <= 0xf726 { return 'f${code - 0xf703}' }
	return match code {
		0x20 { 'space' } 0x09, 0x19 { 'tab' } 0x0d, 0x03 { 'enter' }
		0x7f { 'backspace' } 0x1b { 'escape' }
		0xf700 { 'up' } 0xf701 { 'down' } 0xf702 { 'left' } 0xf703 { 'right' }
		0xf72c { 'pageup' } 0xf72d { 'pagedown' } 0xf729 { 'home' } 0xf72b { 'end' }
		0xf728 { 'delete' } 0xf746 { 'insert' } else { '' }
	}
}

fn ascii_upper(text &string) string {
	mut bytes := text.bytes()
	for mut byte in bytes { if byte >= `a` && byte <= `z` { byte -= 32 } }
	return bytes.bytestr()
}

fn ascii_lower_only(text &string) bool {
	for byte in text.bytes() { if byte < `a` || byte > `z` { return false } }
	return true
}

fn is_ascii(text &string) bool {
	for byte in text.bytes() { if byte >= 128 { return false } }
	return true
}

pub fn parse_keystroke(native_event &NativeEvent, keyboard &KeyboardHost) Keystroke {
	characters := native_event.characters_ignoring_modifiers.runes()
	first := if characters.len > 0 { u32(u16(characters[0])) } else { u32(0xffffffff) }
	flags := native_event.modifier_flags
	control := flags & native_control != 0
	alt := flags & native_option != 0
	mut shift := flags & native_shift != 0
	command := flags & native_command != 0
	function := flags & native_function != 0 && !(first >= 0xf700 && first <= 0xf747)
	mut key_char := ?string(none)
	mut key := named_key(first)
	match first {
		0x20 { key_char = ' '.to_owned() }
		0x09 { key_char = '\t'.to_owned() }
		0x0d, 0x03 { key_char = '\n'.to_owned() }
		else {}
	}
	if key.len == 0 {
		mut unmodified := chars_for_modified_key(native_event.key_code, no_mod, keyboard)
		mut shifted := chars_for_modified_key(native_event.key_code, shift_mod, keyboard)
		always_cmd := always_use_command_layout(keyboard)
		if command || always_cmd {
			cmd := chars_for_modified_key(native_event.key_code, cmd_mod, keyboard)
			both := chars_for_modified_key(native_event.key_code, cmd_mod | shift_mod, keyboard)
			if both != cmd { shifted = both } else {
				upper := ascii_upper(&cmd)
				if upper != cmd { shifted = upper }
			}
			unmodified = cmd
		}
		if !control && !command && !function {
			mut modifiers := no_mod
			if shift { modifiers |= shift_mod }
			if alt { modifiers |= option_mod }
			key_char = chars_for_modified_key(native_event.key_code, modifiers, keyboard)
		}
		if shift && ascii_lower_only(&unmodified) { key = unmodified }
		else if shift { shift = false; key = shifted }
		else { key = unmodified }
	}
	return Keystroke{modifiers: Modifiers{control: control, alt: alt, shift: shift, platform: command, function: function}, key: key, key_char: key_char}
}

pub fn always_use_command_layout(keyboard &KeyboardHost) bool {
	plain := chars_for_modified_key(0, no_mod, keyboard)
	if is_ascii(&plain) { return false }
	command := chars_for_modified_key(0, cmd_mod, keyboard)
	return is_ascii(&command)
}

// Typed placeholders for the Carbon/TIS and Objective-C calls in the Rust
// source. A platform attachment supplies these calls; the default has no
// current keyboard layout, the same observable case as a null TIS result.
pub struct KeyboardHost implements Owned {
pub:
	keyboard_type fn () u32 = missing_keyboard_type
	copy_current fn () u64 = missing_keyboard
	layout_data fn (u64) u64 = missing_layout
	translate fn (u64, u16, u16, u32, u32, u32, u32, int) Translation = missing_translate
	release fn (u64) = missing_release
}
pub struct Translation implements Owned {
pub:
	dead_key_state u32
	units []u16
}
fn missing_keyboard_type() u32 { return 0 }
fn missing_keyboard() u64 { return 0 }
fn missing_layout(_ u64) u64 { return 0 }
fn missing_translate(_ u64, _ u16, _ u16, _ u32, _ u32, _ u32, _ u32, _ int) Translation { return Translation{} }
fn missing_release(_ u64) {}

fn utf16_string(units &[]u16) string {
	mut text := []rune{}
	mut index := 0
	for index < units.len {
		first := u32(units[index])
		if first >= 0xd800 && first <= 0xdbff {
			if index + 1 >= units.len { return '' }
			second := u32(units[index + 1])
			if second < 0xdc00 || second > 0xdfff { return '' }
			text << rune(0x10000 + ((first - 0xd800) << 10) + second - 0xdc00)
			index += 2
		} else {
			if first >= 0xdc00 && first <= 0xdfff { return '' }
			text << rune(first)
			index++
		}
	}
	return text.string()
}

pub fn chars_for_modified_key(code u16, modifiers u32, keyboard &KeyboardHost) string {
	keyboard_kind := keyboard.keyboard_type()
	owner := keyboard.copy_current()
	if owner == 0 { return '' }
	defer { keyboard.release(owner) }
	layout := keyboard.layout_data(owner)
	if layout == 0 { return '' }
	mut translated := keyboard.translate(layout, code, 0, modifiers, keyboard_kind, 0, 0, 4)
	if translated.dead_key_state != 0 {
		translated = keyboard.translate(layout, 49, 0, modifiers, keyboard_kind, 0, translated.dead_key_state, 4)
	}
	if translated.units.len > 4 { return '' }
	return utf16_string(&translated.units)
}
