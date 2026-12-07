// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import strings

pub fn unicode_space(character rune) bool {
	return (character >= 9 && character <= 13) || character in [rune(0x20), 0x85, 0xa0, 0x1680,
		0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (character >= 0x2000 && character <= 0x200a)
}

pub fn normalize_action_query(input &string) string {
	characters := input.runes()
	defer { drop_owned(characters) }
	mut first := 0
	mut last := characters.len
	for first < last && unicode_space(characters[first]) { first++ }
	for last > first && unicode_space(characters[last - 1]) { last-- }
	mut result := strings.new_builder(input.len)
	defer { unsafe { result.free() } }
	mut has_previous := false
	mut previous := rune(0)
	for i in first .. last {
		character := if characters[i] == `_` { rune(` `) } else { characters[i] }
		if has_previous && previous == `:` && character == `:` { continue }
		if has_previous && unicode_space(previous) && unicode_space(character) { continue }
		has_previous = true
		previous = character
		result.write_rune(character)
	}
	return result.str()
}

pub fn humanize_action_name(name &string) string {
	characters := name.runes()
	mut result := []rune{cap: name.len}
	mut index := 0
	for index < characters.len {
		character := characters[index]
		if character == `:` {
			result << if result.len > 0 && result.last() == `:` { rune(` `) } else { rune(`:`) }
			index++
		} else if character == `_` {
			result << ` `
			index++
		} else if unicode_upper(character) {
			start := index
			index++
			for index < characters.len && unicode_upper(characters[index]) { index++ }
			length := index - start
			if length > 1 {
				split := index < characters.len && unicode_lower(characters[index])
				acronym_end := if split { length - 1 } else { length }
				if acronym_end > 0 {
					if result.len == 0 || result.last() != ` ` { result << ` ` }
					for i in start .. start + acronym_end { result << characters[i] }
				}
				if split {
					if result.len == 0 || result.last() != ` ` { result << ` ` }
					lower := unicode_lowercase(characters[start + acronym_end])
					result << lower.runes()
				}
			} else {
				if result.len == 0 || result.last() != ` ` { result << ` ` }
				lower := unicode_lowercase(character)
				result << lower.runes()
			}
		} else {
			result << character
			index++
		}
	}
	return result.string()
}
