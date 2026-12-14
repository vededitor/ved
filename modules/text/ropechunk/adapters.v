// SPDX-License-Identifier: GPL-3.0-or-later
module ropechunk

import encoding.utf8

pub type GraphemeBoundary = fn (&string, int) bool

fn utf8_boundary_byte(byte u8) bool { return byte & 0xc0 != 0x80 }

fn is_boundary(text &string, index int) bool {
	return index >= 0 && index <= text.len && (index == text.len || utf8_boundary_byte((*text)[index]))
}

fn floor_boundary(text &string, index int) int {
	mut offset := int_min(index, text.len)
	assert offset >= 0
	for offset > 0 && !is_boundary(text, offset) { offset-- }
	return offset
}

fn ceil_boundary(text &string, index int) int {
	mut offset := int_min(index, text.len)
	assert offset >= 0
	for offset < text.len && !is_boundary(text, offset) { offset++ }
	return offset
}

// Executable external adapter; applications can supply the Rust dependency's
// Unicode version via clip_point_with_boundary. Upstream V supplies Unicode 13.
fn v_grapheme_boundary(text &string, index int) bool {
	if index == 0 || index == text.len { return true }
	mut offset := 0
	for cluster in text.graphemes() {
		offset += cluster.len
		if offset >= index { return offset == index }
	}
	return false
}

fn debug_text(text &string) string {
	mut result := '"'.to_owned()
	for character in text.runes() {
		result += match character {
			`\0` { '\\0' }
			`\t` { '\\t' }
			`\n` { '\\n' }
			`\r` { '\\r' }
			`"` { '\\"' }
			`\\` { '\\\\' }
			else {
				if character < 32 || character == 127 {
					'\\u{${u32(character).hex()}}'
				} else {
					character.str()
				}
			}
		}
	}
	return result + '"'
}

@[noreturn]
fn panic_char_boundary(text &string, offset int) {
	if offset > text.len || offset < 0 {
		panic('byte index ${offset} is out of bounds of `${debug_text(text)}` (length: ${text.len})')
	}
	start := floor_boundary(text, offset)
	character := utf8.get_rune(*text, start)
	end := start + character.str().len
	panic("byte index ${offset} is not a char boundary; it is inside '${character}' (bytes ${start}..${end})")
}

fn log_err_char_boundary(text &string, offset int) {
	if offset >= text.len || offset < 0 {
		eprintln('byte index ${offset} is out of bounds of `${debug_text(text)}` (length: ${text.len})')
		return
	}
	start := floor_boundary(text, offset)
	character := utf8.get_rune(*text, start)
	end := start + character.str().len
	eprintln("byte index ${offset} is not a char boundary; it is inside '${character}' (bytes ${start}..${end})")
}

fn debug_coordinate_error(message string) {
	$if prod {
		eprintln(message)
	} $else {
		panic(message)
	}
}
