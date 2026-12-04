module windowsevents

pub fn loword(value u64) u16 { return u16(value & 0xffff) }

pub fn hiword(value u64) u16 { return u16((value >> 16) & 0xffff) }

pub fn signed_loword(value i64) i16 { return i16(loword(u64(value))) }

pub fn signed_hiword(value i64) i16 { return i16(hiword(u64(value))) }

pub fn logical_point(x f32, y f32, scale f32) Point { return Point{ x: x / scale, y: y / scale } }

fn is_control(code rune) bool { return code <= 0x1f || (code >= 0x7f && code <= 0x9f) }

fn decode_utf16(units &[]u16, lossy bool) ?string {
	mut chars := []rune{cap: units.len}
	mut index := 0
	for index < units.len {
		unit := (*units)[index]
		if unit >= 0xd800 && unit <= 0xdbff {
			if index + 1 < units.len && (*units)[index + 1] >= 0xdc00 && (*units)[index + 1] <= 0xdfff {
				chars << rune(0x10000 + ((u32(unit) - 0xd800) << 10) + (u32((*units)[index + 1]) - 0xdc00))
				index += 2
				continue
			}
			if !lossy { return none }
			chars << rune(0xfffd)
		} else if unit >= 0xdc00 && unit <= 0xdfff {
			if !lossy { return none }
			chars << rune(0xfffd)
		} else {
			chars << rune(unit)
		}
		index++
	}
	return chars.string()
}

pub fn parse_immutable(vkey u16) ?string {
	if vkey >= vk_f1 && vkey <= vk_f24 { return 'f${int(vkey) - vk_f1 + 1}' }
	return match vkey {
		vk_space { 'space' }
		vk_back { 'backspace' }
		vk_return { 'enter' }
		vk_tab { 'tab' }
		vk_up { 'up' }
		vk_down { 'down' }
		vk_right { 'right' }
		vk_left { 'left' }
		vk_home { 'home' }
		vk_end { 'end' }
		vk_prior { 'pageup' }
		vk_next { 'pagedown' }
		vk_browser_back { 'back' }
		vk_browser_forward { 'forward' }
		vk_escape { 'escape' }
		vk_insert { 'insert' }
		vk_delete { 'delete' }
		vk_apps { 'menu' }
		else { return none }
	}
}

fn (window &Window) is_virtual_key_pressed(key u16) !bool {
	return window.call(NativeCall{ op: .get_key_state, key: key })!.integer < 0
}

pub fn (window &Window) current_modifiers() !Modifiers {
	return Modifiers{ control: window.is_virtual_key_pressed(vk_control)!, alt: window.is_virtual_key_pressed(vk_menu)!, shift: window.is_virtual_key_pressed(vk_shift)!, platform: window.is_virtual_key_pressed(vk_lwin)! || window.is_virtual_key_pressed(vk_rwin)!, function: false }
}

pub fn (window &Window) current_capslock() !Capslock {
	return Capslock{ on: window.call(NativeCall{ op: .get_key_state, key: vk_capital })!.integer & 1 > 0 }
}

fn (window &Window) process_key(key u16, scan_code u16) ProcessedKey {
	state := window.call(NativeCall{ op: .get_keyboard_state }) or { return ProcessedKey{} }
	if state.bytes.len != 256 { return ProcessedKey{} }
	result := window.call(NativeCall{ op: .to_unicode, key: key, scan_code: scan_code, bytes: state.bytes.clone(), flags: 4, count: 8 }) or { return ProcessedKey{} }
	if result.integer == 0 { return ProcessedKey{} }
	length := int(if result.integer < 0 { -result.integer } else { result.integer })
	if length > result.wide.len || length > 8 { return ProcessedKey{} }
	wide := result.wide[..length].clone()
	mut key_char := ?string(none)
	if decoded := decode_utf16(&wide, false) {
		if decoded.len > 0 && !is_control(decoded.runes()[0]) { key_char = decoded.clone() }
	}
	if result.integer < 0 {
		return ProcessedKey{ key_char: key_char, prefer_character_input: true }
	}
	if key_char == none { return ProcessedKey{} }
	has_modifiers := state.bytes[vk_control] & 0x80 != 0 || state.bytes[vk_menu] & 0x80 != 0 || state.bytes[vk_lwin] & 0x80 != 0 || state.bytes[vk_rwin] & 0x80 != 0
	if !has_modifiers { return ProcessedKey{ key_char: key_char } }
	mut unmodified := state.bytes.clone()
	for code in [vk_control, vk_lcontrol, vk_rcontrol, vk_menu, vk_lmenu, vk_rmenu, vk_lwin, vk_rwin] {
		unmodified[code] = 0
	}
	plain := window.call(NativeCall{ op: .to_unicode, key: key, scan_code: scan_code, bytes: unmodified, flags: 4, count: 8 }) or { return ProcessedKey{ key_char: key_char } }
	plain_length := int(if plain.integer < 0 { -plain.integer } else { plain.integer })
	if plain_length > plain.wide.len || plain_length > 8 {
		return ProcessedKey{ key_char: key_char }
	}
	return ProcessedKey{ key_char: key_char, prefer_character_input: result.integer != plain.integer || wide != plain.wide[..plain_length] }
}

fn (window &Window) parse_normal_key(key u16, lparam i64, modifiers Modifiers) !ParsedKey {
	processed := window.process_key(key, hiword(u64(lparam)))
	if immutable := parse_immutable(key) {
		return ParsedKey{ present: true, keystroke: Keystroke{ modifiers: modifiers, key: immutable, key_char: processed.key_char }, prefer_character_input: processed.prefer_character_input }
	}
	reply := window.call(NativeCall{ op: .get_keystroke_key, key: key, scan_code: hiword(u64(lparam)) & 0xff, modifiers: modifiers })!
	if !reply.found { return ParsedKey{} }
	return ParsedKey{ present: true, keystroke: Keystroke{ modifiers: reply.modifiers, key: reply.text.clone(), key_char: processed.key_char }, prefer_character_input: processed.prefer_character_input }
}

fn (window &Window) handle_key_event(wparam u64, lparam i64, down bool) !KeyEvent {
	key := loword(wparam)
	modifiers := window.current_modifiers()!
	if key in [u16(vk_shift), vk_control, vk_menu, vk_lmenu, vk_rmenu, vk_lwin, vk_rwin] {
		{
			mut guard := window.owner.get().borrow_mut()
			if previous := guard.data.value.last_reported_modifiers {
				if previous == modifiers {
					drop_owned(guard)
					return KeyEvent{}
				}
			}
			guard.data.value.last_reported_modifiers = modifiers
			drop_owned(guard)
		}
		return KeyEvent{ present: true, input: Input{ kind: .modifiers_changed, modifiers: modifiers, capslock: window.current_capslock()! } }
	}
	if key == vk_packet { return KeyEvent{} }
	if key == vk_capital {
		capslock := window.current_capslock()!
		{
			mut guard := window.owner.get().borrow_mut()
			if previous := guard.data.value.last_reported_capslock {
				if previous == capslock {
					drop_owned(guard)
					return KeyEvent{}
				}
			}
			guard.data.value.last_reported_capslock = capslock
			drop_owned(guard)
		}
		return KeyEvent{ present: true, input: Input{ kind: .modifiers_changed, modifiers: modifiers, capslock: capslock } }
	}
	parsed := window.parse_normal_key(key, lparam, modifiers)!
	if !parsed.present { return KeyEvent{} }
	return KeyEvent{ present: true, input: Input{ kind: if down { .key_down } else { .key_up }, keystroke: parsed.keystroke, is_held: down && lparam & (i64(1) << 30) > 0, prefer_character_input: down && parsed.prefer_character_input } }
}

pub fn (window &Window) handle_keydown_msg(wparam u64, lparam i64) !Handled {
	event := window.handle_key_event(wparam, lparam, true)!
	if !event.present { return done(1) }
	result := window.invoke_callback(.input, CallbackEvent{ input: event.input })!
	return done(if result.present && !result.propagate { 0 } else { 1 })
}

fn (window &Window) handle_keyup_msg(wparam u64, lparam i64) !Handled {
	event := window.handle_key_event(wparam, lparam, false)!
	if !event.present { return done(1) }
	result := window.invoke_callback(.input, CallbackEvent{ input: event.input })!
	return done(if result.present && !result.propagate { 0 } else { 1 })
}

fn (window &Window) handle_syskeyup_msg(wparam u64, lparam i64) !Handled {
	event := window.handle_key_event(wparam, lparam, false)!
	if !event.present { return unhandled() }
	result := window.invoke_callback(.input, CallbackEvent{ input: event.input })!
	return if result.present { done(0) } else { unhandled() }
}

pub fn (window &Window) parse_char_message(wparam u64) ?string {
	code := loword(wparam)
	if code >= 0xd800 && code <= 0xdbff {
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.pending_surrogate = code
		drop_owned(guard)
		return none
	}
	if code >= 0xdc00 && code <= 0xdfff {
		mut guard := window.owner.get().borrow_mut()
		high := guard.data.value.pending_surrogate
		guard.data.value.pending_surrogate = none
		drop_owned(guard)
		if value := high { return decode_utf16(&[value, code], false) }
		window.log(.warning, 'Received low surrogate without a preceding high surrogate: ${code:x}')
		return none
	}
	{
		mut guard := window.owner.get().borrow_mut()
		guard.data.value.pending_surrogate = none
		drop_owned(guard)
	}
	if is_control(rune(code)) { return none }
	return rune(code).str()
}

fn (window &Window) handle_char_msg(wparam u64) !Handled {
	text := window.parse_char_message(wparam) or { return unhandled() }
	_ := window.with_input_handler(InputRequest{ kind: .replace_text, text: text })!
	return done(0)
}
