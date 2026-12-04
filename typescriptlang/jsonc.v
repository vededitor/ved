// SPDX-License-Identifier: GPL-3.0-or-later
module typescriptlang

// The missing serde_json_lenient dependency accepts comments and trailing commas.
// Normalize those features without interpreting strings or rounding numbers.
fn jsonc_clean(raw &string) !string {
	mut clean := ''
	mut i := 0
	mut quoted := false
	for i < raw.len {
		ch := (*raw)[i]
		if quoted {
			clean += (*raw)[i..i + 1]
			if ch == `\\` && i + 1 < raw.len {
				i++
				clean += (*raw)[i..i + 1]
			} else if ch == `"` {
				quoted = false
			}
			i++
			continue
		}
		if ch == `"` {
			quoted = true
			clean += '"'
			i++
			continue
		}
		if ch == `/` && i + 1 < raw.len && (*raw)[i + 1] == `/` {
			i += 2
			for i < raw.len && (*raw)[i] != `\n` { i++ }
			clean += ' '
			continue
		}
		if ch == `/` && i + 1 < raw.len && (*raw)[i + 1] == `*` {
			i += 2
			mut closed := false
			for i + 1 < raw.len {
				if (*raw)[i] == `*` && (*raw)[i + 1] == `/` {
					i += 2
					closed = true
					break
				}
				i++
			}
			if !closed { return error('unterminated JSON block comment') }
			clean += ' '
			continue
		}
		clean += (*raw)[i..i + 1]
		i++
	}
	mut result := ''
	i = 0
	quoted = false
	mut previous := u8(0)
	for i < clean.len {
		ch := clean[i]
		if quoted {
			result += clean[i..i + 1]
			if ch == `\\` && i + 1 < clean.len {
				i++
				result += clean[i..i + 1]
			} else if ch == `"` {
				quoted = false
				previous = `"`
			}
			i++
			continue
		}
		if ch == `"` {
			quoted = true
			result += '"'
			i++
			continue
		}
		if ch == `,` && previous !in [u8(0), `{`, `[`, `,`, `:`] {
			mut next := i + 1
			for next < clean.len && clean[next] in [` `, `\t`, `\r`, `\n`] { next++ }
			if next < clean.len && clean[next] in [`}`, `]`] {
				i++
				continue
			}
		}
		result += clean[i..i + 1]
		if ch !in [` `, `\t`, `\r`, `\n`] { previous = ch }
		i++
	}
	return result
}
