// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

// Rust UTF-8 replacement grouping, shared with editorpersistence/gitblame.
fn lossy_utf8(raw &[]u8) string {
	mut bytes := []u8{}
	mut i := 0
	for i < raw.len {
		first := raw[i]
		if first < 0x80 {
			bytes << first
			i++
			continue
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			bytes << [u8(0xef), 0xbf, 0xbd]
			i++
			continue
		}
		mut valid := 1
		for valid < width && i + valid < raw.len {
			byte := raw[i + valid]
			minimum := if valid == 1 && first == 0xe0 {
				u8(0xa0)
			} else if valid == 1 && first == 0xf0 {
				u8(0x90)
			} else {
				u8(0x80)
			}
			maximum := if valid == 1 && first == 0xed {
				u8(0x9f)
			} else if valid == 1 && first == 0xf4 {
				u8(0x8f)
			} else {
				u8(0xbf)
			}
			if byte < minimum || byte > maximum { break }
			valid++
		}
		if valid == width { bytes << raw[i..i + width] } else { bytes << [u8(0xef), 0xbf, 0xbd] }
		i += valid
	}
	return bytes.bytestr()
}

fn normalize_line_endings(text string) string {
	return text.replace('\r\n', '\n').replace('\r', '\n')
}
