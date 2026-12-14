// SPDX-License-Identifier: GPL-3.0-or-later
module pullexamples

// String::from_utf8_lossy replaces each invalid sequence, retaining a valid
// prefix of a truncated sequence as one replacement rather than one per byte.
pub fn utf8_lossy(bytes &[]u8) string {
	mut output := []u8{cap: bytes.len}
	mut at := 0
	for at < bytes.len {
		first := (*bytes)[at]
		if first < 0x80 {
			output << first
			at++
			continue
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first <= 0xef && first >= 0xe0 {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			output << [u8(0xef), 0xbf, 0xbd]
			at++
			continue
		}
		mut consumed := 1
		mut valid := true
		for index in 1 .. width {
			if at + index >= bytes.len {
				valid = false
				break
			}
			next := (*bytes)[at + index]
			if next & 0xc0 != 0x80 {
				valid = false
				break
			}
			if index == 1 && ((first == 0xe0 && next < 0xa0) || (first == 0xed && next >= 0xa0) || (first == 0xf0 && next < 0x90) || (first == 0xf4 && next > 0x8f)) {
				valid = false
				break
			}
			consumed++
		}
		if valid {
			for index in 0 .. width { output << (*bytes)[at + index] }
			at += width
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
			at += consumed
		}
	}
	return output.bytestr()
}

fn lossy_text(text &string) string {
	bytes := text.bytes()
	return utf8_lossy(&bytes)
}
