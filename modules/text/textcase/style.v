// SPDX-License-Identifier: GPL-3.0-or-later
module textcase

import encoding.utf8
import strings
import unicode

pub enum Style {
	uppercase
	lowercase
	title
	snake
	kebab
	upper_camel
	lower_camel
	sentence
	opposite
	toggle
}

pub fn convert(text &string, style Style) string {
	match style {
		.uppercase { return uppercase(text) }
		.lowercase { return lowercase(text) }
		.opposite { return opposite_case(text) }
		.toggle { return toggle_case(text) }
		else {}
	}
	chars := text.runes()
	defer { drop_owned(chars) }
	mut result := strings.new_builder(text.len)
	defer { drop_owned(result) }
	mut start := 0
	for end, ch in chars {
		if ch == `\n` {
			write_case_line(mut result, &chars, start, end, style)
			result.write_u8(`\n`)
			start = end + 1
		}
	}
	write_case_line(mut result, &chars, start, chars.len, style)
	return result.str()
}

// Preserve each line's margins, including all whitespace on blank lines.
fn write_case_line(mut result strings.Builder, chars &[]rune, start int, end int, style Style) {
	mut first := start
	for first < end && utf8.is_space(chars[first]) {
		result.write_rune(chars[first])
		first++
	}
	mut last := end
	for last > first && utf8.is_space(chars[last - 1]) { last-- }

	sentence_start := if style == .sentence { first_cased_index(chars, first, last) } else { -1 }
	separate_whitespace := style in [.title, .sentence]
	mut word_start := first
	mut first_word := true
	mut previous := rune(0)
	for i in first .. last {
		ch := chars[i]
		if ch in [` `, `_`, `-`] || (separate_whitespace && utf8.is_space(ch)) {
			if word_start < i {
				write_case_word(mut result, chars, word_start, i, style, first_word, sentence_start)
				first_word = false
			}
			word_start = i + 1
			previous = ch
			continue
		}
		// Keep the base character's case across combining marks.
		if unicode.is_mark(ch) { continue }
		if word_start < i && case_boundary(chars, previous, i, last) {
			write_case_word(mut result, chars, word_start, i, style, first_word, sentence_start)
			first_word = false
			word_start = i
		}
		previous = ch
	}
	if word_start < last {
		write_case_word(mut result, chars, word_start, last, style, first_word, sentence_start)
	}
	for i in last .. end { result.write_rune(chars[i]) }
}

fn case_boundary(chars &[]rune, previous rune, index int, end int) bool {
	ch := chars[index]
	previous_upper := unicode.is_upper(previous)
	previous_lower := unicode.is_lower(previous)
	upper := unicode.is_upper(ch)
	lower := unicode.is_lower(ch)
	if (previous_lower && upper)
		|| (ch >= `0` && ch <= `9` && (previous_upper || previous_lower))
		|| (previous >= `0` && previous <= `9` && (upper || lower)) {
		return true
	}
	if previous_upper && upper {
		mut next := index + 1
		for next < end && unicode.is_mark(chars[next]) { next++ }
		return next < end && unicode.is_lower(chars[next])
	}
	return false
}

fn first_cased_index(chars &[]rune, start int, end int) int {
	for index in start .. end {
		if !unicode.is_mark(chars[index]) && editing_cased_property(chars[index]) { return index }
	}
	return -1
}

fn write_case_word(mut result strings.Builder, chars &[]rune, start int, end int, style Style, first bool, sentence_start int) {
	if !first {
		match style {
			.snake { result.write_u8(`_`) }
			.kebab { result.write_u8(`-`) }
			.title, .sentence { result.write_u8(` `) }
			else {}
		}
	}
	capital := match style {
		.title { first_cased_index(chars, start, end) }
		.sentence { sentence_start }
		.upper_camel { start }
		.lower_camel { if first { -1 } else { start } }
		else { -1 }
	}
	for index in start .. end {
		if index == capital {
			write_uppercase_rune(mut result, chars[index])
		} else {
			write_lowercase_rune(mut result, chars, index, start, end)
		}
	}
}
