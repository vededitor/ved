module platformkeystroke

// Translation of crates/gpui/src/platform/keystroke.rs at the pinned Zed revision.
// Owned key strings move into events and bindings; display values explicitly borrow
// their source. Original production comments are retained in source_comments.v.

pub enum OperatingSystem {
	mac
	windows
	linux
	free_bsd
	ios
	android
	unknown
}

// Typed boundary for the platform/App module.
pub struct App {
pub:
	os OperatingSystem
}

pub interface PlatformKeyboardMapper {
	map_key_equivalent(inner Keystroke, use_key_equivalents bool) KeybindingKeystroke
}

pub interface AsKeystroke {
	as_keystroke() &Keystroke
}

pub struct Modifiers {
pub mut:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Capslock {
pub:
	on bool
}

pub struct Keystroke implements IClone {
pub mut:
	modifiers Modifiers
	key       string
	key_char  ?string
}

pub struct KeybindingKeystroke implements IClone {
mut:
	stroke            Keystroke
	display_modifiers Modifiers
	display_key       string
}

pub struct InvalidKeystrokeError {
pub:
	keystroke string
}

pub const keystroke_parse_expected_message = 'Expected a sequence of modifiers (`ctrl`, `alt`, `shift`, `fn`, `cmd`, `super`, or `win`) followed by a key, separated by `-`.'

pub fn (e &InvalidKeystrokeError) msg() string {
	return 'Invalid keystroke "${e.keystroke}". ${keystroke_parse_expected_message}'
}

pub fn (e &InvalidKeystrokeError) code() int {
	return 0
}

fn host_os() OperatingSystem {
	$if macos {
		return .mac
	}
	$if windows {
		return .windows
	}
	$if linux {
		return .linux
	}
	$if freebsd {
		return .free_bsd
	}
	return .unknown
}

pub fn (s &Keystroke) should_match(target &KeybindingKeystroke) bool {
	return s.should_match_on_os(target, host_os())
}

// Runtime OS injection keeps both platform branches independently testable.
pub fn (s &Keystroke) should_match_on_os(target &KeybindingKeystroke, os OperatingSystem) bool {
	if key_char := s.key_char {
		if key_char != s.key {
			ime_modifiers := if os == .windows {
				Modifiers{}
			} else {
				Modifiers{ control: s.modifiers.control, platform: s.modifiers.platform }
			}
			if target.stroke.key == key_char && target.stroke.modifiers == ime_modifiers {
				return true
			}
		}
	}
	return target.stroke.modifiers == s.modifiers && target.stroke.key == s.key
}

pub fn parse(source &string) !Keystroke {
	return parse_internal(source, none)
}

pub fn parse_with_os(source &string, os OperatingSystem) !Keystroke {
	return parse_internal(source, os)
}

fn parse_internal(source &string, os ?OperatingSystem) !Keystroke {
	mut modifiers := Modifiers{}
	mut key := ?string(none)
	mut key_char := ?string(none)
	components := source.split('-')
	mut index := 0
	for index < components.len {
		component := components[index]
		index++
		match component.to_lower() {
			'ctrl' {
				modifiers.control = true
				continue
			}
			'alt' {
				modifiers.alt = true
				continue
			}
			'shift' {
				modifiers.shift = true
				continue
			}
			'fn' {
				modifiers.function = true
				continue
			}
			'secondary' {
				selected_os := os or { return InvalidKeystrokeError{ keystroke: source.clone() } }
				if selected_os == .mac {
					modifiers.platform = true
				} else {
					modifiers.control = true
				}
				continue
			}
			'cmd', 'super', 'win' {
				modifiers.platform = true
				continue
			}
			else {}
		}
		mut key_str := component.clone()
		if index < components.len {
			next := components[index]
			if next.len == 0 && source.ends_with('-') {
				key = '-'.to_owned()
				break
			} else if next.len > 1 && next.starts_with('>') {
				key = key_str
				key_char = next[1..]
				index++
			} else {
				return InvalidKeystrokeError{ keystroke: source.clone() }
			}
			continue
		}
		if component.len == 1 && component[0] >= `A` && component[0] <= `Z` {
			// Convert to shift + lowercase char
			modifiers.shift = true
		}
		// to_lower is ASCII-only in V, matching make_ascii_lowercase in Rust.
		key_str = key_str.to_lower()
		key = key_str
	}
	if key == none {
		if modifiers.shift {
			modifiers.shift = false
			key = 'shift'
		} else if modifiers.control {
			modifiers.control = false
			key = 'control'
		} else if modifiers.alt {
			modifiers.alt = false
			key = 'alt'
		} else if modifiers.platform {
			modifiers.platform = false
			key = 'platform'
		} else if modifiers.function {
			modifiers.function = false
			key = 'function'
		}
	}
	final_key := key or { return InvalidKeystrokeError{ keystroke: source.clone() } }
	return Keystroke{ modifiers: modifiers, key: final_key, key_char: key_char }
}

pub fn (s &Keystroke) unparse(os OperatingSystem) string {
	return unparse(&s.modifiers, &s.key, os)
}

pub struct KeystrokeDisplay['a] {
	modifiers &'a Modifiers
	key       &'a string
	os        OperatingSystem
}

pub fn (s &'a Keystroke) display['a](os OperatingSystem) KeystrokeDisplay['a] {
	return KeystrokeDisplay['a]{ modifiers: &s.modifiers, key: &s.key, os: os }
}

pub fn (s &Keystroke) is_ime_in_progress() bool {
	return s.key_char == none && (is_printable_key(&s.key) || s.key.len == 0)
		&& !(s.modifiers.platform || s.modifiers.control || s.modifiers.function || s.modifiers.alt)
}

// Rust consumes self here. V's owning by-value receiver does the same.
pub fn (s Keystroke) with_simulated_ime() Keystroke {
	mut result := s
	if result.key_char == none && !result.modifiers.platform && !result.modifiers.control
		&& !result.modifiers.function && !result.modifiers.alt {
		result.key_char = match result.key {
			'space' { ' '.to_owned() }
			'tab' { '\t'.to_owned() }
			'enter' { '\n'.to_owned() }
			else {
				if !is_printable_key(&result.key) || result.key.len == 0 {
					?string(none)
				} else if result.modifiers.shift {
					unicode_upper(&result.key)
				} else {
					result.key.clone()
				}
			}
		}
	}
	return result
}

fn unicode_upper(value &string) string {
	mut result := ''
	for ch in value.runes() {
		result += full_uppercase_expansion(ch) or { ch.to_upper().str() }
	}
	return result
}

pub fn (s &Keystroke) is_modifier_key() bool {
	return s.key in ['shift', 'control', 'alt', 'platform', 'function']
}

pub fn (s &'a KeybindingKeystroke) display['a](os OperatingSystem) KeystrokeDisplay['a] {
	return KeystrokeDisplay['a]{ modifiers: s.modifiers(), key: s.key(), os: os }
}

pub fn new_keybinding(inner Keystroke, display_modifiers Modifiers, display_key string) KeybindingKeystroke {
	return KeybindingKeystroke{ stroke: inner, display_modifiers: display_modifiers, display_key: display_key }
}

pub fn new_with_mapper(inner Keystroke, use_key_equivalents bool, keyboard_mapper &PlatformKeyboardMapper) KeybindingKeystroke {
	return keyboard_mapper.map_key_equivalent(inner, use_key_equivalents)
}

pub fn from_keystroke(keystroke Keystroke) KeybindingKeystroke {
	key := keystroke.key.clone()
	modifiers := keystroke.modifiers
	return KeybindingKeystroke{ stroke: keystroke, display_modifiers: modifiers, display_key: key }
}

pub fn (s &KeybindingKeystroke) inner() &Keystroke { return &s.stroke }

pub fn (s &KeybindingKeystroke) modifiers() &Modifiers {
	$if windows {
		return &s.display_modifiers
	}
	return &s.stroke.modifiers
}

pub fn (s &KeybindingKeystroke) key() &string {
	$if windows {
		return &s.display_key
	}
	return &s.stroke.key
}

pub fn (mut s KeybindingKeystroke) set_modifiers(modifiers Modifiers) {
	s.stroke.modifiers = modifiers
	$if windows {
		s.display_modifiers = modifiers
	}
}

pub fn (mut s KeybindingKeystroke) set_key(key string) {
	$if windows {
		s.display_key = key.clone()
	}
	s.stroke.key = key
}

pub fn (s &KeybindingKeystroke) unparse(os OperatingSystem) string {
	return unparse(s.modifiers(), s.key(), os)
}

pub fn (mut s KeybindingKeystroke) remove_key_char() { s.stroke.key_char = none }

pub fn is_printable_key(key &string) bool {
	if *key in ['backspace', 'delete', 'left', 'right', 'up', 'down', 'pageup', 'pagedown', 'insert',
		'home', 'end', 'back', 'forward', 'escape'] {
		return false
	}
	for n in 1 .. 36 {
		if *key == 'f${n}' { return false }
	}
	return true
}

pub fn (display &KeystrokeDisplay['a]) str['a]() string {
	return display_modifiers(display.modifiers, display.os) + display_key(display.key, display.os)
}

pub fn (m &Modifiers) modified() bool {
	return m.control || m.alt || m.shift || m.platform || m.function
}

pub fn (m &Modifiers) secondary(cx &App) bool {
	return if cx.os == .mac { m.platform } else { m.control }
}

pub fn (m &Modifiers) number_of_modifiers() u8 {
	return u8(m.control) + u8(m.alt) + u8(m.shift) + u8(m.platform) + u8(m.function)
}

pub fn modifiers_none() Modifiers { return Modifiers{} }

pub fn modifiers_command() Modifiers { return Modifiers{ platform: true } }

pub fn modifiers_secondary_key(cx &App) Modifiers {
	return if cx.os == .mac { modifiers_command() } else { modifiers_control() }
}

pub fn modifiers_windows() Modifiers { return modifiers_command() }

pub fn modifiers_super_key() Modifiers { return modifiers_command() }

pub fn modifiers_control() Modifiers { return Modifiers{ control: true } }

pub fn modifiers_alt() Modifiers { return Modifiers{ alt: true } }

pub fn modifiers_shift() Modifiers { return Modifiers{ shift: true } }

pub fn modifiers_function() Modifiers { return Modifiers{ function: true } }

pub fn modifiers_command_shift() Modifiers { return Modifiers{ platform: true, shift: true } }

pub fn modifiers_control_shift() Modifiers { return Modifiers{ control: true, shift: true } }

pub fn (m &Modifiers) is_subset_of(other &Modifiers) bool { return m.bitand(*other) == *m }

pub fn (m Modifiers) bitor(other Modifiers) Modifiers {
	mut result := m
	result.bitor_assign(other)
	return result
}

pub fn (mut m Modifiers) bitor_assign(other Modifiers) {
	m.control = m.control || other.control
	m.alt = m.alt || other.alt
	m.shift = m.shift || other.shift
	m.platform = m.platform || other.platform
	m.function = m.function || other.function
}

pub fn (m Modifiers) bitxor(other Modifiers) Modifiers {
	mut result := m
	result.bitxor_assign(other)
	return result
}

pub fn (mut m Modifiers) bitxor_assign(other Modifiers) {
	m.control = m.control != other.control
	m.alt = m.alt != other.alt
	m.shift = m.shift != other.shift
	m.platform = m.platform != other.platform
	m.function = m.function != other.function
}

pub fn (m Modifiers) bitand(other Modifiers) Modifiers {
	mut result := m
	result.bitand_assign(other)
	return result
}

pub fn (mut m Modifiers) bitand_assign(other Modifiers) {
	m.control = m.control && other.control
	m.alt = m.alt && other.alt
	m.shift = m.shift && other.shift
	m.platform = m.platform && other.platform
	m.function = m.function && other.function
}

pub fn (s &Keystroke) as_keystroke() &Keystroke { return s }

pub fn (s &KeybindingKeystroke) as_keystroke() &Keystroke { return &s.stroke }

pub fn as_keystroke_ref(value &AsKeystroke) &Keystroke { return value.as_keystroke() }

pub fn display_modifiers(modifiers &Modifiers, os OperatingSystem) string {
	mut result := ''
	if modifiers.control { result += if os == .mac { '^' } else { 'ctrl-' } }
	if modifiers.alt { result += if os == .mac { '⌥' } else { 'alt-' } }
	if modifiers.platform {
		result += match os {
			.mac { '⌘' }
			.windows { '⊞' }
			.linux, .free_bsd { '❖' }
			else { 'cmd-' }
		}
	}
	if modifiers.shift { result += if os == .mac { '⇧' } else { 'shift-' } }
	return result
}

pub fn display_key(key &string, os OperatingSystem) string {
	if os == .mac {
		label := match *key {
			'backspace' { '⌫' }
			'up' { '↑' }
			'down' { '↓' }
			'left' { '←' }
			'right' { '→' }
			'tab' { '⇥' }
			'escape' { '⎋' }
			'shift' { '⇧' }
			'control' { '⌃' }
			'alt' { '⌥' }
			'platform' { '⌘' }
			else { '' }
		}
		if label.len > 0 { return label.to_owned() }
	}
	if key.len == 1 { return key.to_upper() }
	return key.clone()
}

pub fn unparse(modifiers &Modifiers, key &string, os OperatingSystem) string {
	mut result := ''
	if modifiers.function { result += 'fn-' }
	if modifiers.control { result += 'ctrl-' }
	if modifiers.alt { result += 'alt-' }
	if modifiers.platform {
		result += match os {
			.windows { 'win-' }
			.mac, .ios { 'cmd-' }
			else { 'super-' }
		}
	}
	if modifiers.shift { result += 'shift-' }
	return result + *key
}
