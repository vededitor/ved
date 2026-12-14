// vtest vflags: -ownership
module windowskeyboard

fn test_us_mapping_and_fallback_preserve_stroke() {
	mapper := WindowsKeyboardMapper{key_to_vkey: {'$': VirtualKey{0x34,true}}, vkey_to_key: {u16(0x34): '4'}, vkey_to_shifted: {u16(0x34): '$'}}
	api := NativeKeyboardApi{log: fn (_ LogLevel, _ string) {}}
	mapped := mapper.map_key_equivalent(Keystroke{key: '$'.to_owned(), modifiers: Modifiers{control:true,shift:true}},true,&api)
	assert mapped.key == '4'
	assert mapped.modifiers.control && mapped.modifiers.shift
	assert mapped.inner.key == '$' && !mapped.inner.modifiers.shift
	fallback := mapper.map_key_equivalent(Keystroke{key:'a'.to_owned(),modifiers:Modifiers{shift:true}},true,&api)
	assert fallback.key == 'a' && fallback.inner.modifiers.shift
	assert mapper.get_key_equivalents() == none
	key := '~'
	assert (get_vkey_from_key_with_us_layout(&key) or { panic('missing tilde') }) == VirtualKey{0xc0,true}
}

fn test_unicode_flags_dead_keys_and_invalid_surrogates() {
	api := NativeKeyboardApi{to_unicode: fn (key u32, _ u32, state &[]u8, flags u32) UnicodeResult {
		assert flags == 5
		assert (*state)[0x11] == 0x80 && (*state)[0x10] == 0x80 && (*state)[0x12] == 0x80
		return match key {
			1 { UnicodeResult{length:2,buffer:[u16(0xd83d),0xde00,0,0,0,0,0,0]!} }
			2 { UnicodeResult{length:1,buffer:[u16(9),0,0,0,0,0,0,0]!} }
			3 { UnicodeResult{length:-1,buffer:[u16(9),0,0,0,0,0,0,0]!} }
			else { UnicodeResult{length:1,buffer:[u16(0xd800),0,0,0,0,0,0,0]!} }
		}
	}}
	assert (generate_key_char(1,0,true,true,true,&api) or { panic('missing emoji') }) == '😀'
	assert generate_key_char(2,0,true,true,true,&api) == none
	assert (generate_key_char(3,0,true,true,true,&api) or { panic('dead key missing') }) == '\t'
	assert generate_key_char(4,0,true,true,true,&api) == none
}

fn test_layout_and_map_virtual_key() {
	api := NativeKeyboardApi{
		layout_name: fn () ![9]u16 { return [u16(`0`),`0`,`0`,`0`,`0`,`4`,`0`,`9`,0]! }
		registry_string: fn (path &string, name &string) !string {
			assert path.ends_with('00000409') && *name == 'Layout Text'
			return 'English (United States)'.to_owned()
		}
		map_virtual_key: fn (key u32, kind MapKind) u32 { return if kind == .to_char { u32(0x80000041) } else { u32(0) } }
	}
	layout := new_layout(&api) or { panic(err) }
	assert *layout.id() == '00000409'
	assert *layout.name() == 'English (United States)'
	assert (get_key_from_vkey(65,&api) or { panic('missing a') }) == 'a'
	mapper := new_mapper(&api)
	assert mapper.vkey_to_key.len == candidate_vkeys.len
	assert mapper.vkey_to_shifted.len == 0
	unknown := unknown_layout()
	assert *unknown.id() == 'unknown'
}

fn test_shift_modifier_changes_only_after_success() {
	api := NativeKeyboardApi{to_unicode: fn (_ u32, scan u32, _ &[]u8, _ u32) UnicodeResult {
		return if scan == 1 { UnicodeResult{length:1,buffer:[u16(`$`),0,0,0,0,0,0,0]!} } else { UnicodeResult{} }
	}}
	mut modifiers := Modifiers{shift:true}
	assert get_keystroke_key(0x34,0,mut modifiers,&api) == none
	assert modifiers.shift
	assert (get_keystroke_key(0x34,1,mut modifiers,&api) or { panic('missing shifted key') }) == '$'
	assert !modifiers.shift
}
