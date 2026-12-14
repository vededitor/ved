// SPDX-License-Identifier: MIT
// Path formatting follows Rust's std/sys/os_str/{bytes,wtf8}.rs and
// core/{str/lossy,wtf8}.rs. Rust license: LICENSES/rust_unicode_LICENSE-MIT.txt.
module hostfilesystemlocation

import strings

enum PathEncoding {
	unix_bytes
	windows_wtf8
}

fn local_path_encoding() PathEncoding {
	$if windows {
		return .windows_wtf8
	} $else {
		return .unix_bytes
	}
}

struct PathCharacter {
	byte_len int
	valid    bool
	scalar   u32
}

// Consume one valid scalar or the invalid prefix consumed by Utf8Chunks::next.
// A rejected continuation stays in the input for the next chunk. A truncated
// prefix consumes only the accepted bytes, yielding a single replacement.
// Windows additionally admits WTF-8's three-byte unpaired surrogate encoding.
fn path_character(value &string, offset int, encoding PathEncoding) PathCharacter {
	first := (*value)[offset]
	if first < 0x80 {
		return PathCharacter{1, true, u32(first)}
	}
	width := if first >= 0xc2 && first <= 0xdf {
		2
	} else if first >= 0xe0 && first <= 0xef {
		3
	} else if first >= 0xf0 && first <= 0xf4 {
		4
	} else {
		return PathCharacter{1, false, 0}
	}
	remaining := value.len - offset
	if remaining == 1 {
		return PathCharacter{1, false, 0}
	}
	second := (*value)[offset + 1]
	minimum := if first == 0xe0 {
		u8(0xa0)
	} else if first == 0xf0 {
		u8(0x90)
	} else {
		u8(0x80)
	}
	maximum := if first == 0xed && encoding == .unix_bytes {
		u8(0x9f)
	} else if first == 0xf4 {
		u8(0x8f)
	} else {
		u8(0xbf)
	}
	if second < minimum || second > maximum {
		return PathCharacter{1, false, 0}
	}
	mask := if width == 2 {
		u8(0x1f)
	} else if width == 3 {
		u8(0x0f)
	} else {
		u8(0x07)
	}
	mut scalar := (u32(first & mask) << 6) | u32(second & 0x3f)
	mut consumed := 2
	for consumed < width {
		if consumed == remaining {
			return PathCharacter{consumed, false, 0}
		}
		next := (*value)[offset + consumed]
		if next & 0xc0 != 0x80 {
			return PathCharacter{consumed, false, 0}
		}
		scalar = (scalar << 6) | u32(next & 0x3f)
		consumed++
	}
	return PathCharacter{width, true, scalar}
}

fn rust_path_display(value &string) string {
	return path_display_with_encoding(value, local_path_encoding())
}

// Display is a lossy presentation only. The raw and canonical paths continue
// to hold the exact original bytes for identity use. Rust's Windows OsStr uses
// well-formed WTF-8, so malformed bytes there indicate an adapter violation.
fn path_display_with_encoding(value &string, encoding PathEncoding) string {
	mut text := strings.new_builder(value.len)
	defer { unsafe { text.free() } }
	mut offset := 0
	for offset < value.len {
		character := path_character(value, offset, encoding)
		if !character.valid && encoding == .windows_wtf8 {
			panic('Windows path presentation requires well-formed WTF-8')
		}
		if character.valid && !(character.scalar >= 0xd800 && character.scalar <= 0xdfff) {
			text.write_rune(rune(character.scalar))
		} else {
			text.write_rune(`�`)
		}
		offset += character.byte_len
	}
	return text.str()
}

const path_debug_hex_digits = '0123456789ABCDEF'
const path_unicode_hex_digits = '0123456789abcdef'

fn rust_path_debug(value &string) string {
	return path_debug_with_encoding(value, local_path_encoding())
}

// Path Debug quotes the path and uses Rust's Unicode-aware scalar escapes.
// Unix preserves each invalid byte as an uppercase hex escape. Windows formats
// an unpaired surrogate with a single lowercase Unicode escape instead.
fn path_debug_with_encoding(value &string, encoding PathEncoding) string {
	mut text := strings.new_builder(value.len)
	defer { unsafe { text.free() } }
	text.write_u8(`"`)
	mut offset := 0
	for offset < value.len {
		character := path_character(value, offset, encoding)
		if !character.valid && encoding == .windows_wtf8 {
			panic('Windows path presentation requires well-formed WTF-8')
		}
		if character.valid {
			match rune(character.scalar) {
				`\n` { text.write_string('\\n') }
				`\r` { text.write_string('\\r') }
				`\t` { text.write_string('\\t') }
				`\0` { text.write_string('\\0') }
				`\\` { text.write_string('\\\\') }
				`"` { text.write_string('\\"') }
				else {
					if (character.scalar >= 0xd800 && character.scalar <= 0xdfff)
						|| rust_debug_needs_escape(character.scalar) {
						text.write_string('\\u{')
						mut shift := 20
						for shift > 0 && character.scalar >> shift == 0 {
							shift -= 4
						}
						for shift >= 0 {
							digit := int((character.scalar >> shift) & 0x0f)
							text.write_u8(path_unicode_hex_digits[digit])
							shift -= 4
						}
						text.write_u8(`}`)
					} else {
						text.write_rune(rune(character.scalar))
					}
				}
			}
		} else {
			for index in offset .. offset + character.byte_len {
				byte := (*value)[index]
				text.write_string('\\x')
				text.write_u8(path_debug_hex_digits[int(byte >> 4)])
				text.write_u8(path_debug_hex_digits[int(byte & 0x0f)])
			}
		}
		offset += character.byte_len
	}
	text.write_u8(`"`)
	return text.str()
}
