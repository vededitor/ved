// SPDX-License-Identifier: GPL-3.0-or-later AND Apache-2.0
// The byte parser/quote strategy adapts rust-shlex 2.0.1, revision
// 653936e120cdd0a8d1b4f0837e2cce0f347da4c0. Copyright 2015 Nicholas Allegra.
// Apache-2.0 license text is in LICENSES/Apache-2.0.txt.
module shellutil

pub fn (kind ShellKind) split(input &string) ?[]string {
	_ = kind
	mut result := []string{}
	mut index := 0
	for index < input.len {
		for index < input.len && (*input)[index] in [` `, `\t`, `\n`] { index++ }
		if index == input.len { break }
		if (*input)[index] == `#` {
			for index < input.len && (*input)[index] != `\n` { index++ }
			continue
		}
		mut word := ''
		for index < input.len && (*input)[index] !in [` `, `\t`, `\n`] {
			byte := (*input)[index]
			index++
			if byte == `'` {
				start := index
				for index < input.len && (*input)[index] != `'` { index++ }
				if index == input.len { return none }
				word += (*input)[start..index]
				index++
			} else if byte == `"` {
				mut closed := false
				for index < input.len {
					character := (*input)[index]
					index++
					if character == `"` {
						closed = true
						break
					}
					if character == `\\` {
						if index == input.len { return none }
						escaped := (*input)[index]
						index++
						if escaped == `\n` { continue }
						if escaped !in [`$`, `\u0060`, `"`, `\\`] { word += '\\' }
						word += (*input)[index - 1..index]
					} else {
						word += (*input)[index - 1..index]
					}
				}
				if !closed { return none }
			} else if byte == `\\` {
				if index == input.len { return none }
				if (*input)[index] != `\n` { word += (*input)[index..index + 1] }
				index++
			} else {
				word += (*input)[index - 1..index]
			}
		}
		result << word
	}
	return result
}

fn shlex_quote['a](input &'a string) ?CowText['a] {
	if input.contains('\x00') { return none }
	if input.len == 0 { return constant(input, "''") }
	mut output := ''
	mut index := 0
	for index < input.len {
		start := index
		mut allowed := 7
		if (*input)[index] == `^` {
			allowed = 2
			index++
		}
		for index < input.len {
			byte := (*input)[index]
			mut current := 7
			if byte >= 128 || (!(byte >= `a` && byte <= `z`) && !(byte >= `A` && byte <= `Z`) && !(byte >= `0` && byte <= `9`) && !'+-./:@]_'.contains_u8(byte)) {
				current &= ~1
			}
			if byte in [`'`, `^`, `\\`] { current &= ~2 }
			if byte in [`\u0060`, `$`, `!`, `^`] { current &= ~4 }
			combined := current & allowed
			if combined == 0 { break }
			allowed = combined
			index++
		}
		if allowed & 1 != 0 {
			if start == 0 && index == input.len { return borrowed(input) }
			output += (*input)[start..index]
		} else if allowed & 2 != 0 {
			output += "'" + (*input)[start..index] + "'"
		} else {
			output += '"'
			for byte_index in start .. index {
				if (*input)[byte_index] in [`$`, `\u0060`, `"`, `\\`] { output += '\\' }
				output += (*input)[byte_index..byte_index + 1]
			}
			output += '"'
		}
	}
	return owned(input, output)
}
