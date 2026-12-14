module terminalkeys

fn stroke(key string, alt bool, control bool, shift bool, platform bool) Keystroke {
	return Keystroke{key: key, modifiers: Modifiers{alt: alt, control: control, shift: shift, platform: platform}}
}
fn sequence(key string, modifiers Modifiers, app_cursor bool) EscSequence {
	value := Keystroke{key: key, modifiers: modifiers}
	return to_esc_str_for_platform(&value, Modes{app_cursor: app_cursor}, true, false) or { panic('missing key sequence') }
}

fn test_modifier_classes_and_all_numeric_codes() {
	for mask in 0 .. 16 {
		ks := stroke('up', mask & 2 != 0, mask & 4 != 0, mask & 1 != 0, mask & 8 != 0)
		assert modifier_code(&ks) == u32((mask & 7) + 1)
		kind := new_modifiers(&ks)
		assert kind.any() == (mask != 0)
		expected := match mask { 0 { TerminalModifiers.none_ } 1 { .shift } 2 { .alt } 4 { .ctrl } 5 { .ctrl_shift } else { .other } }
		assert kind == expected
	}
}

fn test_basic_manual_keys_and_modifiers_win_before_meta() {
	assert sequence('tab', Modifiers{}, false).value == '\x09'
	assert sequence('enter', Modifiers{}, false).value == '\x0d'
	assert sequence('enter', Modifiers{shift: true}, false).value == '\x0a'
	assert sequence('enter', Modifiers{alt: true}, false).value == '\x1b\x0d'
	assert sequence('backspace', Modifiers{control: true}, false).value == '\x08'
	assert sequence('backspace', Modifiers{shift: true}, false).value == '\x7f'
	assert sequence('backspace', Modifiers{alt: true}, false).value == '\x1b\x7f'
	assert sequence('space', Modifiers{control: true}, false).value.bytes() == [u8(0)]
	assert sequence('tab', Modifiers{shift: true}, false).value == '\x1b[Z'
	assert sequence('escape', Modifiers{}, false).is_borrowed
}

fn test_application_cursor_switches_only_unmodified_navigation() {
	keys := ['home','end','up','down','right','left']
	letters := ['H','F','A','B','C','D']
	for index in 0 .. keys.len {
		assert sequence(keys[index].clone(), Modifiers{}, false).value == '\x1b[' + letters[index]
		assert sequence(keys[index].clone(), Modifiers{}, true).value == '\x1bO' + letters[index]
		assert sequence(keys[index].clone(), Modifiers{control: true}, true).value == '\x1b[1;5' + letters[index]
	}
}

fn test_control_letter_and_punctuation_bytes_are_exact() {
	for offset in 0 .. 26 {
		lower := (u8(`a`) + u8(offset)).ascii_str()
		upper := (u8(`A`) + u8(offset)).ascii_str()
		assert sequence(lower, Modifiers{control: true}, false).value.bytes() == [u8(offset + 1)]
		assert sequence(upper, Modifiers{control: true, shift: true}, false).value.bytes() == [u8(offset + 1)]
	}
	keys := ['@','[','\\',']','^','_','?']
	codes := [u8(0),27,28,29,30,31,127]
	for index in 0 .. keys.len { assert sequence(keys[index].clone(), Modifiers{control: true}, false).value.bytes() == [codes[index]] }
	ks := stroke('a', false, true, true, false)
	assert to_esc_str_for_platform(&ks, Modes{}, true, false) == none
}

fn test_function_keys_and_modified_edit_navigation() {
	assert sequence('f1', Modifiers{}, false).value == '\x1bOP'
	assert sequence('f4', Modifiers{}, false).value == '\x1bOS'
	assert sequence('f5', Modifiers{}, false).value == '\x1b[15~'
	assert sequence('f12', Modifiers{}, false).value == '\x1b[24~'
	assert sequence('f20', Modifiers{}, false).value == '\x1b[34~'
	assert sequence('f1', Modifiers{shift: true, alt: true, control: true}, false).value == '\x1b[1;8P'
	assert sequence('f20', Modifiers{shift: true, alt: true}, false).value == '\x1b[34;4~'
	assert sequence('insert', Modifiers{alt: true}, false).value == '\x1b[2;3~'
	assert sequence('pageup', Modifiers{control: true}, false).value == '\x1b[5;5~'
	assert sequence('pagedown', Modifiers{shift: true}, false).value == '\x1b[6;2~'
	ks := stroke('delete', false, true, false, false)
	assert to_esc_str_for_platform(&ks, Modes{}, true, false) == none
	assert sequence('up', Modifiers{platform: true}, false).value == '\x1b[1;1A'
}

fn test_alt_ascii_shift_control_order_and_macos_gate() {
	alt := stroke('x', true, false, false, false)
	assert to_esc_str_for_platform(&alt, Modes{}, false, true) == none
	assert to_esc_str_for_platform(&alt, Modes{}, true, true) or { panic('missing mac meta') }.value == '\x1bx'
	assert to_esc_str_for_platform(&alt, Modes{}, false, false) or { panic('missing nonmac meta') }.value == '\x1bx'
	assert sequence('x', Modifiers{alt: true, control: true}, false).value == '\x1b\x18'
	assert sequence('x', Modifiers{alt: true, control: true, shift: true}, false).value == '\x1bX'
	assert sequence('!', Modifiers{alt: true, shift: true}, false).value == '\x1b!'
	for key in ['é','🙂','ab','unknown'] {
		ks := stroke(key.clone(), true, false, false, false)
		assert to_esc_str_for_platform(&ks, Modes{}, true, false) == none
	}
	upper := stroke('X', true, true, false, false)
	assert to_esc_str_for_platform(&upper, Modes{}, true, false) == none
}

fn owned_after_input_scope() EscSequence {
	ks := stroke('z'.to_owned(), true, false, false, false)
	return to_esc_str(&ks, Modes{}, true) or { panic('missing owned sequence') }
}

fn test_owned_and_static_results_survive_source_scope_and_clone() {
	owned := owned_after_input_scope()
	assert !owned.is_borrowed && owned.value == '\x1bz'
	copy := owned.clone()
	assert copy.value == owned.value
	literal := sequence('escape', Modifiers{}, false)
	assert literal.is_borrowed && literal.value == '\x1b'
	assert literal.clone().value == literal.value
}
