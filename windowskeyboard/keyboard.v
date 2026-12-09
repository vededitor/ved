// SPDX-License-Identifier: Apache-2.0
module windowskeyboard

import unicode

pub struct WindowsKeyboardLayout implements Drop {
	layout_id string
	layout_name string
mut:
	dropped bool
}

fn (mut layout WindowsKeyboardLayout) drop() {
	if layout.dropped { return }
	layout.dropped = true
	unsafe { layout.layout_id.free(); layout.layout_name.free() }
}

pub struct VirtualKey {
pub:
	code u16
	shifted bool
}

pub struct WindowsKeyboardMapper {
pub:
	key_to_vkey map[string]VirtualKey
	vkey_to_key map[u16]string
	vkey_to_shifted map[u16]string
}

pub struct Modifiers implements Copy {
pub mut:
	control bool
	shift bool
	alt bool
	platform bool
	function bool
}

pub struct Keystroke implements IClone {
pub mut:
	key string
	key_char ?string
	modifiers Modifiers
}

pub struct KeybindingKeystroke {
pub:
	inner Keystroke
	modifiers Modifiers
	key string
}

fn from_keystroke(stroke Keystroke) KeybindingKeystroke {
	return KeybindingKeystroke{key: stroke.key.clone(), modifiers: stroke.modifiers, inner: stroke}
}

pub enum MapKind { to_char to_scan_code }
pub enum LogLevel { warning error }
pub struct UnicodeResult {
pub:
	length int
	buffer [8]u16
}

// Typed Win32/registry/logging boundary. Missing operations fail explicitly.
pub struct NativeKeyboardApi {
pub:
	layout_name fn () ![9]u16 = missing_layout_name
	registry_string fn (path &string, name &string) !string = missing_registry_string
	map_virtual_key fn (key u32, kind MapKind) u32 = missing_map_virtual_key
	to_unicode fn (key u32, scan_code u32, state &[]u8, flags u32) UnicodeResult = missing_to_unicode
	log fn (level LogLevel, message string) = default_log
}
fn missing_layout_name() ![9]u16 { return error('GetKeyboardLayoutNameW adapter is not installed') }
fn missing_registry_string(path &string, name &string) !string { return error('Windows registry adapter is not installed') }
fn missing_map_virtual_key(key u32, kind MapKind) u32 { panic('MapVirtualKeyW adapter is not installed') }
fn missing_to_unicode(key u32, scan_code u32, state &[]u8, flags u32) UnicodeResult { panic('ToUnicode adapter is not installed') }
fn default_log(level LogLevel, message string) { eprintln(message) }

pub fn (layout &'a WindowsKeyboardLayout) id['a]() &'a string { return &layout.layout_id }
pub fn (layout &'a WindowsKeyboardLayout) name['a]() &'a string { return &layout.layout_name }

pub fn new_layout(api &NativeKeyboardApi) !WindowsKeyboardLayout {
	// KL_NAMELENGTH includes the null terminator
	buffer := api.layout_name()!
	// Remove the null terminator
	id := decode_utf16(buffer[..8], true) or { panic('lossy UTF-16 decoding cannot fail') }
	path := 'System\\CurrentControlSet\\Control\\Keyboard Layouts\\${id}'
	property := 'Layout Text'
	name := api.registry_string(&path, &property)!
	return WindowsKeyboardLayout{layout_id: id, layout_name: name}
}

pub fn unknown_layout() WindowsKeyboardLayout {
	return WindowsKeyboardLayout{layout_id: 'unknown'.to_owned(), layout_name: 'unknown'.to_owned()}
}

pub fn new_mapper(api &NativeKeyboardApi) WindowsKeyboardMapper {
	mut key_to_vkey := map[string]VirtualKey{}
	mut vkey_to_key := map[u16]string{}
	mut vkey_to_shifted := map[u16]string{}
	for vkey in candidate_vkeys {
		if key := get_key_from_vkey(vkey, api) {
			key_to_vkey[key.clone()] = VirtualKey{vkey, false}
			vkey_to_key[vkey] = key
		}
		scan_code := api.map_virtual_key(u32(vkey), .to_scan_code)
		if scan_code == 0 { continue }
		if shifted_key := get_shifted_key(vkey, scan_code, api) {
			key_to_vkey[shifted_key.clone()] = VirtualKey{vkey, true}
			vkey_to_shifted[vkey] = shifted_key
		}
	}
	return WindowsKeyboardMapper{key_to_vkey: key_to_vkey, vkey_to_key: vkey_to_key, vkey_to_shifted: vkey_to_shifted}
}

pub fn (mapper &WindowsKeyboardMapper) map_key_equivalent(input Keystroke, use_key_equivalents bool, api &NativeKeyboardApi) KeybindingKeystroke {
	mut stroke := input
	mapping := mapper.get_vkey_from_key(&stroke.key, use_key_equivalents) or { return from_keystroke(stroke) }
	if mapping.shifted && stroke.modifiers.shift {
		api.log(.warning, "Keystroke '${stroke.key}' has both shift and a shifted key, this is likely a bug")
	}
	shift := mapping.shifted || stroke.modifiers.shift
	stroke.modifiers.shift = false
	key := mapper.vkey_to_key[mapping.code] or {
		api.log(.error, "Failed to map key equivalent '${stroke.key}' to a valid key")
		return from_keystroke(stroke)
	}
	if shift {
		shifted_key := mapper.vkey_to_shifted[mapping.code] or {
			api.log(.error, "Failed to map keystroke ${stroke.key} with virtual key '${mapping.code}' to a shifted key")
			return from_keystroke(stroke)
		}
		stroke.key = shifted_key.clone()
	} else { stroke.key = key.clone() }
	modifiers := Modifiers{...stroke.modifiers, shift: shift}
	return KeybindingKeystroke{inner: stroke, modifiers: modifiers, key: key.clone()}
}

pub fn (mapper &WindowsKeyboardMapper) get_key_equivalents() ?map[rune]rune { return none }

pub fn (mapper &WindowsKeyboardMapper) get_vkey_from_key(key &string, use_key_equivalents bool) ?VirtualKey {
	if use_key_equivalents { return get_vkey_from_key_with_us_layout(key) }
	return mapper.key_to_vkey[*key] or { return none }
}

pub fn get_keystroke_key(vkey u16, scan_code u32, mut modifiers Modifiers, api &NativeKeyboardApi) ?string {
	if modifiers.shift && need_to_convert_to_shifted_key(vkey) {
		key := get_shifted_key(vkey, scan_code, api) or { return none }
		modifiers.shift = false
		return key
	}
	return get_key_from_vkey(vkey, api)
}

pub fn get_key_from_vkey(vkey u16, api &NativeKeyboardApi) ?string {
	data := api.map_virtual_key(u32(vkey), .to_char)
	if data == 0 { return none }
	// The high word contains dead key flag, the low word contains the character
	mut code := data & 0xffff
	if code >= 0xd800 && code <= 0xdfff { return none }
	if code >= u32(`A`) && code <= u32(`Z`) { code += 32 }
	return rune(code).str()
}

pub fn need_to_convert_to_shifted_key(vkey u16) bool { return vkey in candidate_vkeys }

pub fn get_shifted_key(vkey u16, scan_code u32, api &NativeKeyboardApi) ?string {
	return generate_key_char(vkey, scan_code, false, true, false, api)
}

pub fn generate_key_char(vkey u16, scan_code u32, control bool, shift bool, alt bool, api &NativeKeyboardApi) ?string {
	mut state := []u8{len: 256}
	if control { state[0x11] = 0x80 }
	if shift { state[0x10] = 0x80 }
	if alt { state[0x12] = 0x80 }
	result := api.to_unicode(u32(vkey), scan_code, &state, 0x5)
	if result.length == 0 { return none }
	length := if result.length < 0 { -result.length } else { result.length }
	if length > result.buffer.len { panic('ToUnicode returned an invalid buffer length') }
	candidate := decode_utf16(result.buffer[..length], false) or { return none }
	if result.length > 0 && (candidate.len == 0 || unicode.is_control(candidate.runes()[0])) { return none }
	return candidate
}

fn decode_utf16(units []u16, lossy bool) ?string {
	mut runes := []rune{}
	mut index := 0
	for index < units.len {
		first := u32(units[index])
		index++
		if first >= 0xd800 && first <= 0xdbff {
			if index < units.len && units[index] >= 0xdc00 && units[index] <= 0xdfff {
				runes << rune(0x10000 + ((first - 0xd800) << 10) + (u32(units[index]) - 0xdc00))
				index++
			} else if lossy { runes << rune(0xfffd) } else { return none }
		} else if first >= 0xdc00 && first <= 0xdfff {
			if lossy { runes << rune(0xfffd) } else { return none }
		} else { runes << rune(first) }
	}
	return runes.string()
}

pub fn get_vkey_from_key_with_us_layout(key &string) ?VirtualKey {
	// ` => VK_OEM_3
	unshifted := ['`', '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=', '[', ']', '\\', ';', "'", ',', '.', '/']
	shifted := ['~', '!', '@', '#', '$', '%', '^', '&', '*', '(', ')', '_', '+', '{', '}', '|', ':', '"', '<', '>', '?']
	keys := [u16(0xc0), 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x30, 0xbd, 0xbb, 0xdb, 0xdd, 0xdc, 0xba, 0xde, 0xbc, 0xbe, 0xbf]
	for i, value in unshifted { if value == *key { return VirtualKey{keys[i], false} } }
	for i, value in shifted { if value == *key { return VirtualKey{keys[i], true} } }
	return none
}

pub const candidate_vkeys = [u16(0xc0), 0xbd, 0xbb, 0xdb, 0xdc, 0xdd, 0xba, 0xde, 0xbc, 0xbe, 0xbf, 0xe2, 0xdf, 0xc1, 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39]
