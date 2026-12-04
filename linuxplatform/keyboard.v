// SPDX-License-Identifier: Apache-2.0
module linuxplatform

pub struct XkbKey implements Owned, IClone, Drop {
pub:
	utf32  u32
	utf8   string
	symbol string
	name   string
	keypad bool
}

pub fn (key &XkbKey) clone() XkbKey {
	return XkbKey{ utf32: key.utf32, utf8: key.utf8.clone(), symbol: key.symbol.clone(), name: key.name.clone(), keypad: key.keypad }
}

@[markused]
pub fn (mut key XkbKey) drop() {
	unsafe {
		key.utf8.free()
		key.symbol.free()
		key.name.free()
	}
}

pub struct Keystroke implements Owned, IClone, Drop {
pub:
	modifiers Modifiers
	key       string
mut:
	characters []string
}

pub fn (key &Keystroke) clone() Keystroke {
	return Keystroke{ modifiers: key.modifiers, key: key.key.clone(), characters: key.characters.clone() }
}

pub fn (key &Keystroke) key_char_clone() ?string {
	if key.characters.len == 0 { return none }
	return key.characters[0].clone()
}

pub fn (key &'a Keystroke) key_view['a]() &'a string { return &key.key }

@[markused]
pub fn (mut key Keystroke) drop() {
	unsafe {
		key.key.free()
		key.characters.free()
	}
}

pub fn keystroke_from_xkb(state &Resource, host &Host, modifiers Modifiers, keycode u32) !Keystroke {
	mut reply := host.call(Call{ op: .xkb_key, subjects: [state.clone()], number: keycode })!
	defer { reply.drop() }
	return keystroke_from_key(&reply.key, modifiers, keycode)
}

pub fn keystroke_from_key(input &XkbKey, modifiers Modifiers, keycode u32) Keystroke {
	mut mods := modifiers
	key := match input.symbol {
		'Return' { 'enter'.to_owned() }
		'Prior' { 'pageup'.to_owned() }
		'Next' { 'pagedown'.to_owned() }
		'ISO_Left_Tab' { 'tab'.to_owned() }
		'KP_Prior' { 'pageup'.to_owned() }
		'KP_Next' { 'pagedown'.to_owned() }
		'XF86_Back' { 'back'.to_owned() }
		'XF86_Forward' { 'forward'.to_owned() }
		'XF86_Cut' { 'cut'.to_owned() }
		'XF86_Copy' { 'copy'.to_owned() }
		'XF86_Paste' { 'paste'.to_owned() }
		'XF86_New' { 'new'.to_owned() }
		'XF86_Open' { 'open'.to_owned() }
		'XF86_Save' { 'save'.to_owned() }
		'comma' { ','.to_owned() }
		'period' { '.'.to_owned() }
		'less' { '<'.to_owned() }
		'greater' { '>'.to_owned() }
		'slash' { '/'.to_owned() }
		'question' { '?'.to_owned() }
		'semicolon' { ';'.to_owned() }
		'colon' { ':'.to_owned() }
		'apostrophe' { "'".to_owned() }
		'quotedbl' { '"'.to_owned() }
		'bracketleft' { '['.to_owned() }
		'braceleft' { '{'.to_owned() }
		'bracketright' { ']'.to_owned() }
		'braceright' { '}'.to_owned() }
		'backslash' { '\\'.to_owned() }
		'bar' { '|'.to_owned() }
		'grave' { '`'.to_owned() }
		'asciitilde' { '~'.to_owned() }
		'exclam' { '!'.to_owned() }
		'at' { '@'.to_owned() }
		'numbersign' { '#'.to_owned() }
		'dollar' { '\$'.to_owned() }
		'percent' { '%'.to_owned() }
		'asciicircum' { '^'.to_owned() }
		'ampersand' { '&'.to_owned() }
		'asterisk' { '*'.to_owned() }
		'parenleft' { '('.to_owned() }
		'parenright' { ')'.to_owned() }
		'minus' { '-'.to_owned() }
		'underscore' { '_'.to_owned() }
		'equal' { '='.to_owned() }
		'plus' { '+'.to_owned() }
		'space' { 'space'.to_owned() }
		'BackSpace' { 'backspace'.to_owned() }
		'Tab' { 'tab'.to_owned() }
		'Delete' { 'delete'.to_owned() }
		'Escape' { 'escape'.to_owned() }
		'Left' { 'left'.to_owned() }
		'Right' { 'right'.to_owned() }
		'Up' { 'up'.to_owned() }
		'Down' { 'down'.to_owned() }
		'Home' { 'home'.to_owned() }
		'End' { 'end'.to_owned() }
		'Insert' { 'insert'.to_owned() }
		else {
			name := input.name.to_lower()
			if input.keypad {
				name.replace('kp_', '')
			} else if input.utf8.len == 1 && input.utf8[0] < 128 {
				if input.utf8[0] >= 33 && input.utf8[0] <= 126 {
					input.utf8.to_lower()
				} else if input.utf32 <= 0x1f && !(name.len > 0 && name[0] >= `0` && name[0] <= `9`) {
					rune(input.utf32 + 0x40).str().to_lower()
				} else {
					name.clone()
				}
			} else if guessed := guess_ascii(keycode, mods.shift) {
				guessed.str()
			} else {
				name.clone()
			}
		}
	}
	if mods.shift && key.runes().len == 1 && key.to_lower() == key.to_upper() { mods.shift = false }
	return Keystroke{
		modifiers:  mods
		key:        key
		characters: if input.utf32 >= 32 && input.utf32 != 127 && input.utf8.len != 0 {
			[input.utf8.clone()]
		} else {
			[]string{}
		}
	}
}

pub fn guess_ascii(code u32, shift bool) ?rune {
	if code >= 24 && code <= 33 { return rune('qwertyuiop'[code - 24]) }
	if code >= 38 && code <= 46 { return rune('asdfghjkl'[code - 38]) }
	if code >= 52 && code <= 58 { return rune('zxcvbnm'[code - 52]) }
	return match code {
		34 {
			if shift { `{` } else { `[` }
		}
		35 {
			if shift { `}` } else { `]` }
		}
		47 {
			if shift { `:` } else { `;` }
		}
		48 {
			if shift { `"` } else { rune(39) }
		}
		49 {
			if shift { `~` } else { rune(96) }
		}
		51 {
			if shift { `|` } else { rune(92) }
		}
		59 {
			if shift { `>` } else { `,` }
		}
		60 {
			if shift { `<` } else { `.` }
		}
		61 {
			if shift { `?` } else { `/` }
		}
		else { return none }
	}
}

pub fn keystroke_underlying_dead_key(symbol &string) ?string {
	return match *symbol {
		'dead_grave' { '`'.to_owned() }
		'dead_acute' { '´'.to_owned() }
		'dead_circumflex' { '^'.to_owned() }
		'dead_tilde' { '~'.to_owned() }
		'dead_macron' { '¯'.to_owned() }
		'dead_breve' { '˘'.to_owned() }
		'dead_abovedot' { '˙'.to_owned() }
		'dead_diaeresis' { '¨'.to_owned() }
		'dead_abovering' { '˚'.to_owned() }
		'dead_doubleacute' { '˝'.to_owned() }
		'dead_caron' { 'ˇ'.to_owned() }
		'dead_cedilla' { '¸'.to_owned() }
		'dead_ogonek' { '˛'.to_owned() }
		'dead_iota' { 'ͅ'.to_owned() }
		'dead_voiced_sound' { '゙'.to_owned() }
		'dead_semivoiced_sound' { '゚'.to_owned() }
		'dead_belowdot' { '̣̣'.to_owned() }
		'dead_hook' { '̡'.to_owned() }
		'dead_horn' { '̛'.to_owned() }
		'dead_stroke' { '̶̶'.to_owned() }
		'dead_abovecomma' { '̓̓'.to_owned() }
		'dead_abovereversedcomma' { 'ʽ'.to_owned() }
		'dead_doublegrave' { '̏'.to_owned() }
		'dead_belowring' { '˳'.to_owned() }
		'dead_belowmacron' { '̱'.to_owned() }
		'dead_belowcircumflex' { 'ꞈ'.to_owned() }
		'dead_belowtilde' { '̰'.to_owned() }
		'dead_belowbreve' { '̮'.to_owned() }
		'dead_belowdiaeresis' { '̤'.to_owned() }
		'dead_invertedbreve' { '̯'.to_owned() }
		'dead_belowcomma' { '̦'.to_owned() }
		'dead_small_schwa' { 'ə'.to_owned() }
		'dead_capital_schwa' { 'Ə'.to_owned() }
		else { return none }
	}
}

pub fn modifiers_from_xkb(state &Resource, host &Host) !Modifiers {
	return Modifiers{ shift: host.call_bool(Call{ op: .xkb_modifier, subjects: [state.clone()], text: 'Shift', flag: true })!, alt: host.call_bool(Call{ op: .xkb_modifier, subjects: [state.clone()], text: 'Mod1', flag: true })!, control: host.call_bool(Call{ op: .xkb_modifier, subjects: [state.clone()], text: 'Control', flag: true })!, platform: host.call_bool(Call{ op: .xkb_modifier, subjects: [state.clone()], text: 'Mod4', flag: true })!, function: false }
}

pub fn capslock_from_xkb(state &Resource, host &Host) !Capslock {
	return Capslock{ on: host.call_bool(Call{ op: .xkb_modifier, subjects: [state.clone()], text: 'Lock', flag: true })! }
}

pub fn new_xkb_context(host &Host) !Resource {
	return validate_xkb_context(host.call_resource(Call{ op: .xkb_context, flag: true })!)
}

pub fn validate_xkb_context(context Resource) !Resource {
	mut owned := context
	if owned.is_empty() {
		owned.drop()
		return error('libxkbcommon failed to create an XKB context')
	}
	return owned
}

pub fn get_xkb_compose_state(context &Resource, host &Host) ![]Resource {
	mut locale := host.call(Call{ op: .environment_os, text: 'LC_CTYPE' })!
	defer { locale.drop() }
	mut locales := locale.paths.clone()
	locales << os_text('C')
	defer {
		locales.clear()
		unsafe { locales.free() }
	}
	for path in &locales {
		mut table := host.call_resource(Call{ op: .xkb_compose_table, subjects: [context.clone()], path: path.clone(), number: 0 }) or { continue }
		defer { table.drop() }
		state := host.call_resource(Call{ op: .xkb_compose_state, subjects: [table.clone()], number: 0 })!
		return [state]
	}
	return []Resource{}
}

pub enum CursorStyle {
	arrow
	ibeam
	crosshair
	closed_hand
	open_hand
	pointing_hand
	resize_left
	resize_right
	resize_left_right
	resize_up
	resize_down
	resize_up_down
	resize_up_left_down_right
	resize_up_right_down_left
	resize_column
	resize_row
	ibeam_cursor_for_vertical_layout
	operation_not_allowed
	drag_link
	drag_copy
	contextual_menu
}

pub fn cursor_style_to_icon_names(style CursorStyle) []string {
	return match style {
		.arrow { [default_cursor_icon_name] }
		.ibeam { ['text', 'xterm'] }
		.crosshair { ['crosshair', 'cross'] }
		.closed_hand { ['closedhand', 'grabbing', 'hand2'] }
		.open_hand { ['openhand', 'grab', 'hand1'] }
		.pointing_hand { ['pointer', 'hand', 'hand2'] }
		.resize_left { ['w-resize', 'left_side'] }
		.resize_right { ['e-resize', 'right_side'] }
		.resize_left_right { ['ew-resize', 'sb_h_double_arrow'] }
		.resize_up { ['n-resize', 'top_side'] }
		.resize_down { ['s-resize', 'bottom_side'] }
		.resize_up_down { ['sb_v_double_arrow', 'ns-resize'] }
		.resize_up_left_down_right { ['size_fdiag', 'bd_double_arrow', 'nwse-resize'] }
		.resize_up_right_down_left { ['size_bdiag', 'nesw-resize', 'fd_double_arrow'] }
		.resize_column { ['col-resize', 'sb_h_double_arrow'] }
		.resize_row { ['row-resize', 'sb_v_double_arrow'] }
		.ibeam_cursor_for_vertical_layout { ['vertical-text'] }
		.operation_not_allowed { ['not-allowed', 'crossed_circle'] }
		.drag_link { ['alias'] }
		.drag_copy { ['copy'] }
		.contextual_menu { ['context-menu'] }
	}
}

pub fn log_cursor_icon_warning(host &Host, message string) {
	mut path := host.call(Call{ op: .environment_utf8, text: 'XCURSOR_PATH' }) or {
		host.log(.warning, message)
		return
	}
	defer { path.drop() }
	if path.status == .success {
		host.log(.warning, "${message}\ncursor icon loading may be failing if XCURSOR_PATH environment variable is invalid. XCURSOR_PATH overrides the default icon search. Its current value is '${path.text}'")
	} else {
		host.log(.warning, message)
	}
}
