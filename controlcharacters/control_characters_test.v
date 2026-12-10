// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module controlcharacters

fn test_borrowed_and_owned_replacements() {
	plain := text_owner('main.rs'.to_owned())
	borrowed := replace_control_characters(&plain)
	assert borrowed.is_borrowed()
	assert borrowed.str() == 'main.rs'
	assert borrowed.shares_input(&plain)
	special := text_owner('é\n\t\x00\x7f🚀'.to_owned())
	replaced := replace_control_characters(&special)
	assert !replaced.is_borrowed()
	assert replaced.str() == 'é⏎␉␀␡🚀'
	assert replaced.str().runes().len == 6
	assert !replaced.shares_input(&special)
	c1 := text_owner('a\u0085b'.to_owned())
	assert replace_control_characters(&c1).is_borrowed()
}

fn retained_result() Text {
	owner := text_owner('survives its input owner'.to_owned())
	return replace_control_characters(&owner)
}

fn test_shared_storage_survives_input_scope() {
	result := retained_result()
	assert result.str() == 'survives its input owner'
}

fn test_byte_offset_remapping_with_utf8_and_clamping() {
	text := 'é\t🚀\nb'.to_owned()
	mut offsets := [0, 2, 3, 7, 8, 9, 999]
	replaced := replace_control_characters_remapping_offsets(&text, mut offsets) or { panic('expected replacement') }
	assert replaced == 'é␉🚀⏎b'
	assert offsets == [0, 2, 5, 9, 12, 13, 13]
	plain := 'main.rs'.to_owned()
	mut unchanged := [0, 3, 100]
	assert replace_control_characters_remapping_offsets(&plain, mut unchanged) == none
	assert unchanged == [0, 3, 100]
	for code in 0 .. 32 {
		assert printable_substitute(rune(code)) != none
	}
	assert printable_substitute(rune(0x80)) == none
}
