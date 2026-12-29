// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module textcase

// Exercise both sides of the first group boundary and the final range.
fn test_unicode_property_groups() {
	assert editing_case_ignorable(rune(0xa4d))
	assert !editing_case_ignorable(rune(0xa4e))
	assert editing_case_ignorable(rune(0xa51))
	assert editing_case_ignorable(rune(0xe01ef))
	assert !editing_case_ignorable(rune(0xe01f0))

	assert is_upper(rune(0x17b))
	assert !is_upper(rune(0x17c))
	assert is_upper(rune(0x17d))
	assert is_upper(rune(0x1f189))
	assert !is_upper(rune(0x1f18a))

	assert is_lower(rune(0x175))
	assert !is_lower(rune(0x176))
	assert is_lower(rune(0x177))
	assert is_lower(rune(0x1e943))
	assert !is_lower(rune(0x1e944))

	assert editing_cased_property(rune(0x2115))
	assert !editing_cased_property(rune(0x2116))
	assert editing_cased_property(rune(0x2119))
	assert editing_cased_property(rune(0x1f189))
	assert !editing_cased_property(rune(0x1f18a))
}
