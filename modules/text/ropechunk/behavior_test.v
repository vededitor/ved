// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module ropechunk

fn caller_backed_split['a](chunk &'a Chunk) ChunkSlice['a] {
	view := chunk.as_slice()
	split := view.split_at(1)
	return split.right()
}

fn test_split_result_preserves_caller_owned_storage() {
	text := 'aé😀'
	chunk := new_chunk(&text)
	view := caller_backed_split(&chunk)
	assert *view.text() == 'é😀'
	assert *chunk.text() == text
}

fn test_masks_and_select_across_both_limbs() {
	for count in [0, 1, 63, 64, 65, 127, 128, 255] {
		low := saturating_shl_mask(u32(count))
		high := saturating_shr_mask(u32(count))
		assert low.count_ones() == u32(int_min(count, 128))
		assert high.count_ones() == u32(int_min(count, 128))
		for bit in 0 .. 128 {
			assert low.bit(bit) == (bit < count)
			assert high.bit(bit) == (bit >= 128 - count)
		}
	}
	for modulus in [1, 2, 3, 7, 17, 64, 127] {
		mut mask := Bitmap{}
		mut positions := []int{}
		for i in 0 .. 128 {
			if i % modulus == 0 || i == 127 {
				mask = mask.or_bits(Bitmap{ low: 1 }.shl(u32(i)))
				positions << i
			}
		}
		for n, position in positions {
			assert nth_set_bit(mask, n + 1) == position
		}
	}
	assert Bitmap{}.leading_zeros() == 128 && Bitmap{}.trailing_zeros() == 128
}

fn test_utf8_masks_and_utf16_summary() {
	text := 'aé😀\nβ\tz\n'
	chunk := new_chunk(&text)
	view := chunk.as_slice()
	assert chunk.text == text
	for i in 0 .. text.len + 1 {
		assert chunk.is_char_boundary(i) == (i in [0, 1, 3, 7, 8, 10, 11, 12, 13])
		assert view.is_char_boundary(i) == chunk.is_char_boundary(i)
	}
	assert chunk.chars().count_ones() == 8
	assert chunk.newlines().count_ones() == 2
	assert chunk.tabs().bit(10)
	summary := view.text_summary()
	assert summary.len == 13 && summary.chars == 8 && summary.len_utf16.value == 9
	assert summary.lines == Point{ row: 2 }
	assert summary.first_line_chars == 3 && summary.last_line_chars == 0
	assert summary.last_line_len_utf16 == 0
	assert summary.longest_row == 0 && summary.longest_row_chars == 3
	assert chunk.floor_char_boundary(6) == 3 && view.floor_char_boundary(6) == 3
	assert chunk.assert_char_boundary(7, true) && view.assert_char_boundary(7, true)
}

fn test_append_prepend_and_empty_inputs() {
	empty := ''
	mut chunk := new_chunk(&empty)
	middle := 'é😀'
	chunk.prepend_str(&middle)
	last := '\tlast'
	first := 'first\n'
	chunk.push_str(&last)
	chunk.prepend_str(&first)
	chunk.push_str(&empty)
	chunk.prepend_str(&empty)
	expected_text := 'first\né😀\tlast'
	expected := new_chunk(&expected_text)
	assert chunk.text == expected.text
	assert chunk.char_bits == expected.char_bits && chunk.utf16_bits == expected.utf16_bits
	assert chunk.newline_bits == expected.newline_bits && chunk.tab_bits == expected.tab_bits
}

fn test_split_and_subslice_preserve_masks_and_borrows() {
	for text in ['', 'ascii', 'é😀\nβ\tz', 'a'.repeat(128)] {
		chunk := new_chunk(&text)
		view := chunk.as_slice()
		assert voidptr(view.text.str) == voidptr(chunk.text.str)
		for mid in 0 .. text.len + 1 {
			if !chunk.is_char_boundary(mid) { continue }
			split := view.split_at(mid)
			left := split.left()
			right := split.right()
			assert *left.text + *right.text == text
			left_owned := left.into_chunk()
			right_owned := right.into_chunk()
			left_expected := new_chunk(left.text)
			right_expected := new_chunk(right.text)
			assert left_owned.char_bits == left_expected.char_bits
			assert right_owned.utf16_bits == right_expected.utf16_bits
			assert right_owned.newline_bits == right_expected.newline_bits
			part := chunk.slice(ByteRange{ start: mid, end: text.len })
			assert *part.text == *right.text
		}
	}
}

fn test_utf16_positions_and_surrogate_clipping() {
	text := 'aé😀\nβ\tz\n'
	chunk := new_chunk(&text)
	view := chunk.as_slice()
	bytes := [0, 1, 3, 7, 8, 10, 11, 12, 13]
	units := [0, 1, 2, 4, 5, 6, 7, 8, 9]
	for i, offset in bytes {
		assert view.offset_to_offset_utf16(offset).value == units[i]
		assert view.offset_utf16_to_offset(OffsetUtf16{ value: units[i] }) == offset
		point := view.offset_to_point(offset)
		assert view.point_to_offset(point) == offset
		assert view.point_to_offset_utf16(point).value == units[i]
		point16 := view.offset_to_point_utf16(offset)
		assert view.point_to_point_utf16(point) == point16
		assert view.point_utf16_to_offset(point16, false) == offset
	}
	assert view.offset_utf16_to_offset(OffsetUtf16{ value: 3 }) == 4
	assert view.clip_offset_utf16(OffsetUtf16{ value: 3 }, .left).value == 2
	assert view.clip_offset_utf16(OffsetUtf16{ value: 3 }, .right).value == 4
	assert view.point_utf16_to_offset(PointUtf16{ column: 3 }, true) == 3
	assert view.unclipped_point_utf16_to_point(Unclipped[PointUtf16]{ value: PointUtf16{ column: 3 } }) == Point{ column: 3 }
	assert view.clip_point_utf16(Unclipped[PointUtf16]{ value: PointUtf16{ column: 3 } }, .right) == PointUtf16{ column: 4 }
	assert view.clip_point_utf16(Unclipped[PointUtf16]{ value: PointUtf16{ row: 99 } }, .left) == PointUtf16{ row: 2 }
	assert view.point_utf16_to_offset(PointUtf16{ column: 100 }, true) == 7
	assert view.point_utf16_to_offset(PointUtf16{ row: 100 }, true) == 13
	assert view.clip_offset_utf16(OffsetUtf16{ value: 100 }, .left).value == 9
}

fn test_grapheme_clipping_and_supplied_boundary_contract() {
	text := 'e\u0301👩\u200d💻x'
	chunk := new_chunk(&text)
	view := chunk.as_slice()
	assert view.clip_point(Point{ column: 1 }, .left) == Point{}
	assert view.clip_point(Point{ column: 1 }, .right) == Point{ column: 3 }
	assert view.clip_point(Point{ column: 7 }, .left) == Point{ column: 3 }
	assert view.clip_point(Point{ column: 7 }, .right) == Point{ column: 14 }
	assert view.clip_point(Point{ row: 3 }, .right) == Point{ column: 15 }
	assert view.clip_point_with_boundary(Point{ column: 1 }, .left,
		fn (value &string, index int) bool { return index == 0 || index == value.len || index == 1 }) == Point{ column: 1 }
	flags := '🇬🇧🇺🇸'
	flags_chunk := new_chunk(&flags)
	assert flags_chunk.as_slice().clip_point(Point{ column: 4 }, .right) == Point{ column: 8 }
}

fn test_tabs_report_byte_and_character_positions() {
	text := 'é\t😀\tend\t'
	chunk := new_chunk(&text)
	mut tabs := chunk.as_slice().tabs()
	assert tabs.next() or { panic('first tab') } == TabPosition{ byte_offset: 2, char_offset: 1 }
	assert tabs.next() or { panic('second tab') } == TabPosition{ byte_offset: 7, char_offset: 3 }
	assert tabs.next() or { panic('last tab') } == TabPosition{ byte_offset: 11, char_offset: 7 }
	assert tabs.next() == none
}

fn test_full_capacity_and_cross_limb_unicode() {
	text := 'a'.repeat(63) + '😀\t\n'
	chunk := new_chunk(&text)
	assert chunk.char_bits.bit(63) && !chunk.char_bits.bit(64)
	assert chunk.utf16_bits.bit(63) && chunk.utf16_bits.bit(64)
	assert chunk.tab_bits.bit(67) && chunk.newline_bits.bit(68)
	full := 'a'.repeat(127) + '\n'
	full_chunk := new_chunk(&full)
	view := full_chunk.as_slice()
	assert view.lines() == Point{ row: 1 }
	assert view.offset_utf16_to_offset(OffsetUtf16{ value: 128 }) == 128
	assert view.offset_to_point_utf16(128) == PointUtf16{ row: 1 }
	assert view.point_to_offset(Point{ row: 1 }) == 128
	assert view.text_summary().longest_row_chars == 127
	split := view.split_at(128)
	left := split.left()
	right := split.right()
	assert left.len() == 128 && right.is_empty()
	assert view.slice(ByteRange{ start: 128, end: 128 }).is_empty()
}

fn test_invalid_slice_boundaries_recover_inward() {
	text := 'é😀z'
	chunk := new_chunk(&text)
	view := chunk.as_slice()
	part := view.slice(ByteRange{ start: 1, end: 7 })
	assert *part.text == '😀z'
	assert view.slice(ByteRange{ start: 1, end: 4 }).is_empty()
	assert view.slice(ByteRange{ start: 128, end: 128 }).is_empty()
	assert view.floor_char_boundary(999) == text.len
}

fn copied_slice_after_owner_drop() Chunk {
	text := 'owned😀storage'
	owner := new_chunk(&text)
	view := owner.slice(ByteRange{ start: 5, end: 9 })
	return view.into_chunk()
}

fn test_copied_slice_owns_storage_after_source_leaves_scope() {
	mut retained := copied_slice_after_owner_drop()
	assert retained.text == '😀' && retained.as_slice().len_utf16().value == 2
	copy := retained.clone()
	suffix := '!'
	retained.push_str(&suffix)
	assert retained.text == '😀!' && copy.text == '😀'
}
