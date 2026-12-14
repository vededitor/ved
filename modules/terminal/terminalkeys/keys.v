module terminalkeys

// Typed adapters for GPUI Keystroke and the terminal APP_CURSOR mode.
pub struct Modifiers implements Copy {
pub:
	alt bool
	control bool
	shift bool
	platform bool
}

pub struct Keystroke implements IClone {
pub:
	key string
	modifiers Modifiers
}

pub struct Modes implements Copy {
pub:
	app_cursor bool
}

pub enum TerminalModifiers { none_ alt ctrl shift ctrl_shift other }

pub fn new_modifiers(stroke &Keystroke) TerminalModifiers {
	flags := stroke.modifiers
	if !flags.alt && !flags.control && !flags.shift && !flags.platform { return .none_ }
	if flags.alt && !flags.control && !flags.shift && !flags.platform { return .alt }
	if !flags.alt && flags.control && !flags.shift && !flags.platform { return .ctrl }
	if !flags.alt && !flags.control && flags.shift && !flags.platform { return .shift }
	if !flags.alt && flags.control && flags.shift && !flags.platform { return .ctrl_shift }
	return .other
}

pub fn (modifiers TerminalModifiers) any() bool { return modifiers != .none_ }

// The source Cow's static/owned distinction is explicit. Static branches hold
// V literals; formatted branches own their string allocation under -ownership.
pub struct EscSequence implements Owned {
pub:
	value string
	is_borrowed bool
}

fn static_sequence(value string) EscSequence { return EscSequence{value: value, is_borrowed: true} }
fn owned_sequence(value string) EscSequence { return EscSequence{value: value} }

pub fn (sequence &EscSequence) clone() EscSequence {
	return EscSequence{value: sequence.value.clone(), is_borrowed: sequence.is_borrowed}
}

fn manual_escape(stroke &Keystroke, modifiers TerminalModifiers, mode Modes) ?EscSequence {
	if stroke.key == 'tab' && modifiers == .none_ { return static_sequence('\t') }
	if stroke.key == 'escape' && modifiers == .none_ { return static_sequence('\x1b') }
	if stroke.key == 'enter' && modifiers == .none_ { return static_sequence('\r') }
	if stroke.key == 'enter' && modifiers == .shift { return static_sequence('\n') }
	if stroke.key == 'enter' && modifiers == .alt { return static_sequence('\x1b\r') }
	if stroke.key == 'backspace' && modifiers == .none_ { return static_sequence('\x7f') }
	if stroke.key == 'tab' && modifiers == .shift { return static_sequence('\x1b[Z') }
	if stroke.key == 'backspace' && modifiers == .ctrl { return static_sequence('\x08') }
	if stroke.key == 'backspace' && modifiers == .alt { return static_sequence('\x1b\x7f') }
	if stroke.key == 'backspace' && modifiers == .shift { return static_sequence('\x7f') }
	if stroke.key == 'space' && modifiers == .ctrl { return static_sequence('\x00') }
	if stroke.key == 'home' && modifiers == .none_ && mode.app_cursor { return static_sequence('\x1bOH') }
	if stroke.key == 'home' && modifiers == .none_ && !mode.app_cursor { return static_sequence('\x1b[H') }
	if stroke.key == 'end' && modifiers == .none_ && mode.app_cursor { return static_sequence('\x1bOF') }
	if stroke.key == 'end' && modifiers == .none_ && !mode.app_cursor { return static_sequence('\x1b[F') }
	if stroke.key == 'up' && modifiers == .none_ && mode.app_cursor { return static_sequence('\x1bOA') }
	if stroke.key == 'up' && modifiers == .none_ && !mode.app_cursor { return static_sequence('\x1b[A') }
	if stroke.key == 'down' && modifiers == .none_ && mode.app_cursor { return static_sequence('\x1bOB') }
	if stroke.key == 'down' && modifiers == .none_ && !mode.app_cursor { return static_sequence('\x1b[B') }
	if stroke.key == 'right' && modifiers == .none_ && mode.app_cursor { return static_sequence('\x1bOC') }
	if stroke.key == 'right' && modifiers == .none_ && !mode.app_cursor { return static_sequence('\x1b[C') }
	if stroke.key == 'left' && modifiers == .none_ && mode.app_cursor { return static_sequence('\x1bOD') }
	if stroke.key == 'left' && modifiers == .none_ && !mode.app_cursor { return static_sequence('\x1b[D') }
	if stroke.key == 'back' && modifiers == .none_ { return static_sequence('\x7f') }
	if stroke.key == 'insert' && modifiers == .none_ { return static_sequence('\x1b[2~') }
	if stroke.key == 'delete' && modifiers == .none_ { return static_sequence('\x1b[3~') }
	if stroke.key == 'pageup' && modifiers == .none_ { return static_sequence('\x1b[5~') }
	if stroke.key == 'pagedown' && modifiers == .none_ { return static_sequence('\x1b[6~') }
	if stroke.key == 'f1' && modifiers == .none_ { return static_sequence('\x1bOP') }
	if stroke.key == 'f2' && modifiers == .none_ { return static_sequence('\x1bOQ') }
	if stroke.key == 'f3' && modifiers == .none_ { return static_sequence('\x1bOR') }
	if stroke.key == 'f4' && modifiers == .none_ { return static_sequence('\x1bOS') }
	if stroke.key == 'f5' && modifiers == .none_ { return static_sequence('\x1b[15~') }
	if stroke.key == 'f6' && modifiers == .none_ { return static_sequence('\x1b[17~') }
	if stroke.key == 'f7' && modifiers == .none_ { return static_sequence('\x1b[18~') }
	if stroke.key == 'f8' && modifiers == .none_ { return static_sequence('\x1b[19~') }
	if stroke.key == 'f9' && modifiers == .none_ { return static_sequence('\x1b[20~') }
	if stroke.key == 'f10' && modifiers == .none_ { return static_sequence('\x1b[21~') }
	if stroke.key == 'f11' && modifiers == .none_ { return static_sequence('\x1b[23~') }
	if stroke.key == 'f12' && modifiers == .none_ { return static_sequence('\x1b[24~') }
	if stroke.key == 'f13' && modifiers == .none_ { return static_sequence('\x1b[25~') }
	if stroke.key == 'f14' && modifiers == .none_ { return static_sequence('\x1b[26~') }
	if stroke.key == 'f15' && modifiers == .none_ { return static_sequence('\x1b[28~') }
	if stroke.key == 'f16' && modifiers == .none_ { return static_sequence('\x1b[29~') }
	if stroke.key == 'f17' && modifiers == .none_ { return static_sequence('\x1b[31~') }
	if stroke.key == 'f18' && modifiers == .none_ { return static_sequence('\x1b[32~') }
	if stroke.key == 'f19' && modifiers == .none_ { return static_sequence('\x1b[33~') }
	if stroke.key == 'f20' && modifiers == .none_ { return static_sequence('\x1b[34~') }
	if stroke.key == 'a' && modifiers == .ctrl { return static_sequence('\x01') }
	if stroke.key == 'A' && modifiers == .ctrl_shift { return static_sequence('\x01') }
	if stroke.key == 'b' && modifiers == .ctrl { return static_sequence('\x02') }
	if stroke.key == 'B' && modifiers == .ctrl_shift { return static_sequence('\x02') }
	if stroke.key == 'c' && modifiers == .ctrl { return static_sequence('\x03') }
	if stroke.key == 'C' && modifiers == .ctrl_shift { return static_sequence('\x03') }
	if stroke.key == 'd' && modifiers == .ctrl { return static_sequence('\x04') }
	if stroke.key == 'D' && modifiers == .ctrl_shift { return static_sequence('\x04') }
	if stroke.key == 'e' && modifiers == .ctrl { return static_sequence('\x05') }
	if stroke.key == 'E' && modifiers == .ctrl_shift { return static_sequence('\x05') }
	if stroke.key == 'f' && modifiers == .ctrl { return static_sequence('\x06') }
	if stroke.key == 'F' && modifiers == .ctrl_shift { return static_sequence('\x06') }
	if stroke.key == 'g' && modifiers == .ctrl { return static_sequence('\x07') }
	if stroke.key == 'G' && modifiers == .ctrl_shift { return static_sequence('\x07') }
	if stroke.key == 'h' && modifiers == .ctrl { return static_sequence('\x08') }
	if stroke.key == 'H' && modifiers == .ctrl_shift { return static_sequence('\x08') }
	if stroke.key == 'i' && modifiers == .ctrl { return static_sequence('\t') }
	if stroke.key == 'I' && modifiers == .ctrl_shift { return static_sequence('\t') }
	if stroke.key == 'j' && modifiers == .ctrl { return static_sequence('\n') }
	if stroke.key == 'J' && modifiers == .ctrl_shift { return static_sequence('\n') }
	if stroke.key == 'k' && modifiers == .ctrl { return static_sequence('\x0b') }
	if stroke.key == 'K' && modifiers == .ctrl_shift { return static_sequence('\x0b') }
	if stroke.key == 'l' && modifiers == .ctrl { return static_sequence('\x0c') }
	if stroke.key == 'L' && modifiers == .ctrl_shift { return static_sequence('\x0c') }
	if stroke.key == 'm' && modifiers == .ctrl { return static_sequence('\r') }
	if stroke.key == 'M' && modifiers == .ctrl_shift { return static_sequence('\r') }
	if stroke.key == 'n' && modifiers == .ctrl { return static_sequence('\x0e') }
	if stroke.key == 'N' && modifiers == .ctrl_shift { return static_sequence('\x0e') }
	if stroke.key == 'o' && modifiers == .ctrl { return static_sequence('\x0f') }
	if stroke.key == 'O' && modifiers == .ctrl_shift { return static_sequence('\x0f') }
	if stroke.key == 'p' && modifiers == .ctrl { return static_sequence('\x10') }
	if stroke.key == 'P' && modifiers == .ctrl_shift { return static_sequence('\x10') }
	if stroke.key == 'q' && modifiers == .ctrl { return static_sequence('\x11') }
	if stroke.key == 'Q' && modifiers == .ctrl_shift { return static_sequence('\x11') }
	if stroke.key == 'r' && modifiers == .ctrl { return static_sequence('\x12') }
	if stroke.key == 'R' && modifiers == .ctrl_shift { return static_sequence('\x12') }
	if stroke.key == 's' && modifiers == .ctrl { return static_sequence('\x13') }
	if stroke.key == 'S' && modifiers == .ctrl_shift { return static_sequence('\x13') }
	if stroke.key == 't' && modifiers == .ctrl { return static_sequence('\x14') }
	if stroke.key == 'T' && modifiers == .ctrl_shift { return static_sequence('\x14') }
	if stroke.key == 'u' && modifiers == .ctrl { return static_sequence('\x15') }
	if stroke.key == 'U' && modifiers == .ctrl_shift { return static_sequence('\x15') }
	if stroke.key == 'v' && modifiers == .ctrl { return static_sequence('\x16') }
	if stroke.key == 'V' && modifiers == .ctrl_shift { return static_sequence('\x16') }
	if stroke.key == 'w' && modifiers == .ctrl { return static_sequence('\x17') }
	if stroke.key == 'W' && modifiers == .ctrl_shift { return static_sequence('\x17') }
	if stroke.key == 'x' && modifiers == .ctrl { return static_sequence('\x18') }
	if stroke.key == 'X' && modifiers == .ctrl_shift { return static_sequence('\x18') }
	if stroke.key == 'y' && modifiers == .ctrl { return static_sequence('\x19') }
	if stroke.key == 'Y' && modifiers == .ctrl_shift { return static_sequence('\x19') }
	if stroke.key == 'z' && modifiers == .ctrl { return static_sequence('\x1a') }
	if stroke.key == 'Z' && modifiers == .ctrl_shift { return static_sequence('\x1a') }
	if stroke.key == '@' && modifiers == .ctrl { return static_sequence('\x00') }
	if stroke.key == '[' && modifiers == .ctrl { return static_sequence('\x1b') }
	if stroke.key == '\\' && modifiers == .ctrl { return static_sequence('\x1c') }
	if stroke.key == ']' && modifiers == .ctrl { return static_sequence('\x1d') }
	if stroke.key == '^' && modifiers == .ctrl { return static_sequence('\x1e') }
	if stroke.key == '_' && modifiers == .ctrl { return static_sequence('\x1f') }
	if stroke.key == '?' && modifiers == .ctrl { return static_sequence('\x7f') }
	return none
}

// Use the compilation target for the public source-compatible entry point.
pub fn to_esc_str(stroke &Keystroke, mode Modes, option_as_meta bool) ?EscSequence {
	$if macos { return to_esc_str_for_platform(stroke, mode, option_as_meta, true) }
	return to_esc_str_for_platform(stroke, mode, option_as_meta, false)
}

pub fn to_esc_str_for_platform(stroke &Keystroke, mode Modes, option_as_meta bool, is_macos bool) ?EscSequence {
	modifiers := new_modifiers(stroke)
	// Manual Bindings including modifiers
	if sequence := manual_escape(stroke, modifiers, mode) { return sequence }
	// Automated bindings applying modifiers
	if modifiers.any() {
		code := modifier_code(stroke)
		if stroke.key == 'up' { return owned_sequence('\x1b[1;${code}A') }
		if stroke.key == 'down' { return owned_sequence('\x1b[1;${code}B') }
		if stroke.key == 'right' { return owned_sequence('\x1b[1;${code}C') }
		if stroke.key == 'left' { return owned_sequence('\x1b[1;${code}D') }
		if stroke.key == 'f1' { return owned_sequence('\x1b[1;${code}P') }
		if stroke.key == 'f2' { return owned_sequence('\x1b[1;${code}Q') }
		if stroke.key == 'f3' { return owned_sequence('\x1b[1;${code}R') }
		if stroke.key == 'f4' { return owned_sequence('\x1b[1;${code}S') }
		if stroke.key == 'f5' { return owned_sequence('\x1b[15;${code}~') }
		if stroke.key == 'f6' { return owned_sequence('\x1b[17;${code}~') }
		if stroke.key == 'f7' { return owned_sequence('\x1b[18;${code}~') }
		if stroke.key == 'f8' { return owned_sequence('\x1b[19;${code}~') }
		if stroke.key == 'f9' { return owned_sequence('\x1b[20;${code}~') }
		if stroke.key == 'f10' { return owned_sequence('\x1b[21;${code}~') }
		if stroke.key == 'f11' { return owned_sequence('\x1b[23;${code}~') }
		if stroke.key == 'f12' { return owned_sequence('\x1b[24;${code}~') }
		if stroke.key == 'f13' { return owned_sequence('\x1b[25;${code}~') }
		if stroke.key == 'f14' { return owned_sequence('\x1b[26;${code}~') }
		if stroke.key == 'f15' { return owned_sequence('\x1b[28;${code}~') }
		if stroke.key == 'f16' { return owned_sequence('\x1b[29;${code}~') }
		if stroke.key == 'f17' { return owned_sequence('\x1b[31;${code}~') }
		if stroke.key == 'f18' { return owned_sequence('\x1b[32;${code}~') }
		if stroke.key == 'f19' { return owned_sequence('\x1b[33;${code}~') }
		if stroke.key == 'f20' { return owned_sequence('\x1b[34;${code}~') }
		if stroke.key == 'insert' { return owned_sequence('\x1b[2;${code}~') }
		if stroke.key == 'pageup' { return owned_sequence('\x1b[5;${code}~') }
		if stroke.key == 'pagedown' { return owned_sequence('\x1b[6;${code}~') }
		if stroke.key == 'end' { return owned_sequence('\x1b[1;${code}F') }
		if stroke.key == 'home' { return owned_sequence('\x1b[1;${code}H') }

	}
	// Handling alt keys. These work for single ASCII characters.
	if (!is_macos || option_as_meta) && stroke.modifiers.alt && stroke.key.len == 1 && stroke.key[0] < 128 {
		key := stroke.key[0]
		if modifiers == .alt { return owned_sequence('\x1b' + key.ascii_str()) }
		if stroke.modifiers.shift {
			upper := if key >= `a` && key <= `z` { key - u8(32) } else { key }
			return owned_sequence('\x1b' + upper.ascii_str())
		}
		if stroke.modifiers.control && key >= `a` && key <= `z` {
			return owned_sequence('\x1b' + (key - u8(`a`) + 1).ascii_str())
		}
	}
	return none
}

pub fn modifier_code(stroke &Keystroke) u32 {
	mut code := u32(0)
	if stroke.modifiers.shift { code |= 1 }
	if stroke.modifiers.alt { code |= 1 << 1 }
	if stroke.modifiers.control { code |= 1 << 2 }
	return code + 1
}

pub fn consume_sequence(sequence EscSequence) int { return sequence.value.len }
pub fn consume_keystroke(stroke Keystroke) int { return stroke.key.len }
