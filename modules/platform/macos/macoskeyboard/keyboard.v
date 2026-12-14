// SPDX-License-Identifier: Apache-2.0
module macoskeyboard

pub struct MacKeyboardLayout implements Owned, Drop {
mut:
	layout_id   string
	layout_name string
}

pub fn (mut layout MacKeyboardLayout) drop() {
	layout.layout_id = ''
	layout.layout_name = ''
}

pub fn (layout &'a MacKeyboardLayout) id['a]() &'a string {
	return &layout.layout_id
}

pub fn (layout &'a MacKeyboardLayout) name['a]() &'a string {
	return &layout.layout_name
}

pub struct KeyEquivalents implements Owned {
pub:
	values map[rune]rune
}

pub struct MacKeyboardMapper implements Owned, Drop {
	has_equivalents bool
mut:
	equivalents     KeyEquivalents
}

pub fn (mut mapper MacKeyboardMapper) drop() {
	mapper.equivalents = KeyEquivalents{}
}

pub fn new_mapper(layout_id &string) MacKeyboardMapper {
	if equivalents := key_equivalents(layout_id) {
		return MacKeyboardMapper{ has_equivalents: true, equivalents: equivalents }
	}
	return MacKeyboardMapper{}
}

pub fn (mapper &'a MacKeyboardMapper) get_key_equivalents['a]() ?&'a map[rune]rune {
	if !mapper.has_equivalents { return none }
	return &mapper.equivalents.values
}

pub fn (mapper &MacKeyboardMapper) map_key_equivalent(keystroke Keystroke, use_key_equivalents bool) KeybindingKeystroke {
	mut mapped := keystroke
	if use_key_equivalents && mapper.has_equivalents {
		characters := mapped.key.runes()
		if characters.len == 1 {
			if equivalent := mapper.equivalents.values[characters[0]] {
				mapped.key = equivalent.str()
			}
		}
		drop_owned(characters)
	}
	return from_keystroke(mapped)
}

pub fn new_layout(mut api NativeKeyboardApi) MacKeyboardLayout {
	current := api.copy_current_layout()
	if current.token == 0 {
		drop_owned(current)
		return MacKeyboardLayout{}
	}
	id := api.read_string_property(&current, .input_source_id)
	name := api.read_string_property(&current, .localized_name)
	api.release(current)
	return MacKeyboardLayout{ layout_id: id, layout_name: name }
}
