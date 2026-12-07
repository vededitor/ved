// vtest vflags: -ownership
module platformkeystroke

fn test_parsing_modifiers_ascii_and_named_keys() {
	input := 'ALT-ctrl-X'.to_owned()
	stroke := parse(&input) or { panic(err) }
	assert stroke.key == 'x'
	assert stroke.modifiers.control && stroke.modifiers.alt && stroke.modifiers.shift
	assert input == 'ALT-ctrl-X'
	assert stroke.unparse(.mac) == 'ctrl-alt-shift-x'
	key := 'TAB'
	tab := parse(&key) or { panic(err) }
	assert tab.key == 'tab' && !tab.modifiers.shift
}

fn test_parser_secondary_aliases_modifier_keys_and_error() {
	source := 'secondary-s'
	mac := parse_with_os(&source, .mac) or { panic(err) }
	linux := parse_with_os(&source, .linux) or { panic(err) }
	assert mac.modifiers.platform && linux.modifiers.control
	if _ := parse(&source) {
		assert false
	} else {
		assert err.msg().contains('Invalid keystroke')
	}
	for name in ['shift', 'ctrl', 'alt', 'cmd', 'fn'] {
		stroke := parse(&name) or { panic(err) }
		assert stroke.is_modifier_key() && !stroke.modifiers.modified()
	}
	bad := 'a-b'
	if _ := parse(&bad) {
		assert false
	} else {
		assert err.msg().contains(keystroke_parse_expected_message)
	}
}

fn test_minus_and_ime_suffix_preserve_parser_behavior() {
	minus := 'ctrl--'
	stroke := parse(&minus) or { panic(err) }
	assert stroke.key == '-' && stroke.modifiers.control
	suffix := 'alt-s->ß'
	ime := parse(&suffix) or { panic(err) }
	assert (ime.key_char or { '' }) == 'ß'
	assert ime.modifiers.alt
}

fn test_ime_matching_and_simulation() {
	stroke := Keystroke{ key: 's'.to_owned(), key_char: 'ß'.to_owned(), modifiers: Modifiers{ alt: true } }
	binding := from_keystroke(Keystroke{ key: 'ß'.to_owned() })
	assert stroke.should_match_on_os(&binding, .mac)
	assert stroke.should_match_on_os(&binding, .windows)
	plain := Keystroke{ key: 'space'.to_owned() }
	assert plain.is_ime_in_progress()
	simulated := plain.with_simulated_ime()
	assert (simulated.key_char or { '' }) == ' '
	upper := Keystroke{ key: 'ßﬃ'.to_owned(), modifiers: Modifiers{ shift: true } }.with_simulated_ime()
	assert (upper.key_char or { '' }) == 'SSFFI'
	fkey := 'f35'
	assert !is_printable_key(&fkey)
}

fn test_display_borrows_and_modifier_spellings() {
	stroke := Keystroke{ key: 'left'.to_owned(), modifiers: Modifiers{ platform: true, shift: true } }
	view := stroke.display(.mac)
	assert view.str() == '⌘⇧←'
	assert stroke.unparse(.windows) == 'win-shift-left'
	assert stroke.unparse(.free_bsd) == 'super-shift-left'
	assert stroke.display(.linux).str() == '❖shift-left'
}

fn test_modifier_algebra_and_secondary() {
	a := modifiers_control_shift()
	b := modifiers_alt()
	combined := a.bitor(b)
	assert combined.number_of_modifiers() == 3
	assert a.is_subset_of(&combined)
	assert combined.bitxor(a) == b
	assert combined.bitand(a) == a
	assert modifiers_secondary_key(&App{ os: .mac }).platform
	assert modifiers_secondary_key(&App{ os: .windows }).control
	assert a.secondary(&App{ os: .linux })
}

fn test_binding_owns_event_and_mutation() {
	mut binding := from_keystroke(Keystroke{ key: 'x'.to_owned(), key_char: 'x'.to_owned() })
	binding.set_key('z'.to_owned())
	binding.set_modifiers(modifiers_command())
	binding.remove_key_char()
	assert binding.inner().key == 'z'
	assert binding.inner().key_char == none
	assert binding.unparse(.mac) == 'cmd-z'
	assert binding.as_keystroke().key == 'z'
}
