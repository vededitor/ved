// SPDX-License-Identifier: Apache-2.0 OR MIT
module rulesskillsmigration

// Rust str::Debug quotes and escapes strings; Display leaves them unquoted.
// The generated Unicode predicate also preserves grapheme extender, invisible,
// private-use and unassigned-code-point escaping, rather than JSON escaping.
fn rust_debug_string(value &string) string {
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
