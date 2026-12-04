// SPDX-License-Identifier: GPL-3.0-or-later
module ropechunk

import encoding.utf8

// Explicit destruction also makes every borrowed view retain its chunk owner.
pub fn (mut chunk Chunk) drop() {
	drop_owned(chunk.text)
}

pub fn (chunk &'a Chunk) text['a]() &'a string {
	return &chunk.text
}

pub fn new_chunk(text &string) Chunk {
	assert text.len <= max_base, 'a rope chunk exceeds its 128-byte capacity'
	assert utf8.validate_str(*text), 'a rope chunk requires valid UTF-8'
	mut chars_bytes := [16]u8{}
	mut newlines_bytes := [16]u8{}
	mut tabs_bytes := [16]u8{}
	mut utf16_bytes := [16]u8{}
	mut chunk_index := 0
	mut offset := 0
	for offset < text.len {
		length := int_min(text.len - offset, 8)
		mut chars := u8(0)
		mut newlines := u8(0)
		mut tabs := u8(0)
		mut units := u8(0)
		for i in 0 .. length {
			byte := (*text)[offset + i]
			if utf8_boundary_byte(byte) { chars |= u8(1) << i }
			if byte == `\n` { newlines |= u8(1) << i }
			if byte == `\t` { tabs |= u8(1) << i }
			// A four-byte UTF-8 scalar needs a second UTF-16 code unit.
			if byte >= 240 { units |= u8(1) << i }
		}
		chars_bytes[chunk_index] = chars
		newlines_bytes[chunk_index] = newlines
		tabs_bytes[chunk_index] = tabs
		utf16_bytes[chunk_index] = units
		chunk_index++
		offset += length
	}
	chars := bitmap_from_bytes(chars_bytes)
	return Chunk{
		text:         text.clone()
		char_bits:    chars
		utf16_bits:   bitmap_from_bytes(utf16_bytes).shl(1).or_bits(chars)
		newline_bits: bitmap_from_bytes(newlines_bytes)
		tab_bits:     bitmap_from_bytes(tabs_bytes)
	}
}

pub fn (mut chunk Chunk) push_str(text &string) {
	additional := new_chunk(text)
	chunk.append(additional.as_slice())
}

pub fn (mut chunk Chunk) prepend_str(text &string) {
	additional := new_chunk(text)
	chunk.prepend(additional.as_slice())
}

pub fn (mut chunk Chunk) append['a](slice ChunkSlice['a]) {
	if slice.is_empty() { return }
	base := u32(chunk.text.len)
	chunk.char_bits = chunk.char_bits.or_bits(slice.char_bits.shl(base))
	chunk.utf16_bits = chunk.utf16_bits.or_bits(slice.utf16_bits.shl(base))
	chunk.newline_bits = chunk.newline_bits.or_bits(slice.newline_bits.shl(base))
	chunk.tab_bits = chunk.tab_bits.or_bits(slice.tab_bits.shl(base))
	assert chunk.text.len + slice.text.len <= max_base
	chunk.text += *slice.text
}

pub fn (mut chunk Chunk) prepend['a](slice ChunkSlice['a]) {
	if slice.is_empty() { return }
	if chunk.text.len == 0 {
		chunk = new_chunk(slice.text)
		return
	}
	shift := u32(slice.text.len)
	chunk.char_bits = slice.char_bits.or_bits(chunk.char_bits.shl(shift))
	chunk.utf16_bits = slice.utf16_bits.or_bits(chunk.utf16_bits.shl(shift))
	chunk.newline_bits = slice.newline_bits.or_bits(chunk.newline_bits.shl(shift))
	chunk.tab_bits = slice.tab_bits.or_bits(chunk.tab_bits.shl(shift))
	assert chunk.text.len + slice.text.len <= max_base
	chunk.text = *slice.text + chunk.text
}

pub fn (chunk &'a Chunk) as_slice['a]() ChunkSlice['a] {
	return ChunkSlice['a]{
		owner:        chunk
		char_bits:    chunk.char_bits
		utf16_bits:   chunk.utf16_bits
		newline_bits: chunk.newline_bits
		tab_bits:     chunk.tab_bits
		text:         &chunk.text
	}
}

pub fn (chunk &'a Chunk) slice['a](range ByteRange) ChunkSlice['a] {
	selected := chunk.as_slice().slice(range)
	// Retain the root loan explicitly across the chained view transformation.
	return ChunkSlice['a]{
		owner:        chunk
		text:         selected.text
		char_bits:    selected.char_bits
		utf16_bits:   selected.utf16_bits
		newline_bits: selected.newline_bits
		tab_bits:     selected.tab_bits
	}
}

pub fn (chunk &Chunk) chars() Bitmap { return chunk.char_bits }

pub fn (chunk &Chunk) tabs() Bitmap { return chunk.tab_bits }

pub fn (chunk &Chunk) newlines() Bitmap { return chunk.newline_bits }

pub fn (chunk &Chunk) is_char_boundary(offset int) bool {
	return chunk.char_bits.bit(offset) || offset == chunk.text.len
}

pub fn (chunk &Chunk) floor_char_boundary(index int) int {
	return floor_boundary(&chunk.text, index)
}

pub fn (chunk &Chunk) assert_char_boundary(offset int, always_panic bool) bool {
	if chunk.is_char_boundary(offset) { return true }
	if always_panic { panic_char_boundary(&chunk.text, offset) }
	$if prod {
		log_err_char_boundary(&chunk.text, offset)
		return false
	} $else {
		panic_char_boundary(&chunk.text, offset)
	}
}
