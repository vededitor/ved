// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import encoding.utf8

fn debug_text(value &string) string {
	mut text := '"'.to_owned()
	for character in value.runes() {
		text += match character {
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			`\0` { '\\0' }
			`\\` { '\\\\' }
			`"` { '\\"' }
			else {
				if rust_debug_needs_escape(u32(character)) {
					'\\u{${u32(character).hex()}}'
				} else {
					character.str()
				}
			}
		}
	}
	return text + '"'
}

fn debug_os(value &OsString) string {
	mut output := '"'.to_owned()
	mut index := 0
	for index < value.bytes.len {
		byte := value.bytes[index]
		size := if byte < 0x80 {
			1
		} else if byte >= 0xc2 && byte <= 0xdf {
			2
		} else if byte >= 0xe0 && byte <= 0xef {
			3
		} else if byte >= 0xf0 && byte <= 0xf4 {
			4
		} else {
			0
		}
		if size != 0 && index + size <= value.bytes.len && utf8.validate(&value.bytes[index], size) {
			scalar := value.bytes[index..index + size].bytestr()
			quoted := debug_text(&scalar)
			output += quoted[1..quoted.len - 1]
			index += size
		} else {
			output += '\\x' + byte.hex().to_upper()
			index++
		}
	}
	return output + '"'
}
