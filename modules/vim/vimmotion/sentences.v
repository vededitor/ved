// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

pub fn next_non_blank(snapshot &DisplaySnapshot, start int) int {
	for index := snapshot.char_index(start); index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		if character.value == `\n` || !unicode_whitespace(character.value) {
			return character.offset
		}
	}
	return snapshot.text.len
}

// Given the byte offset after '.', '!' or '?', return the next sentence start,
// or none when the punctuation does not actually terminate a sentence.
pub fn start_of_next_sentence(snapshot &DisplaySnapshot, end_of_sentence int) ?int {
	mut seen_space := false
	for index := snapshot.char_index(end_of_sentence); index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		ch := character.value
		if !seen_space && ch in [`)`, `]`, `"`, `'`] { continue }
		if ch == `\n` && seen_space { return character.offset }
		if unicode_whitespace(ch) {
			seen_space = true
		} else if seen_space {
			return character.offset
		} else {
			return none
		}
	}
	return snapshot.text.len
}

pub fn sentence_backwards(snapshot &DisplaySnapshot, point Point, count int) Point {
	mut times := count
	mut start := snapshot.to_offset(point, .left)
	mut was_newline := false
	if character := snapshot.char_at(start) { was_newline = character == `\n` }
	for index := snapshot.char_index(start) - 1; index >= 0; index-- {
		character := snapshot.characters[index]
		ch := character.value
		offset := character.offset
		mut next := ?int(none)
		if was_newline && ch == `\n` {
			next = offset + character.len
		} else if ch == `\n` && index > 0 && snapshot.characters[index - 1].value == `\n` {
			next = next_non_blank(snapshot, offset + character.len)
		} else if ch in [`.`, `?`, `!`] {
			next = start_of_next_sentence(snapshot, offset + character.len)
		}
		if destination := next {
			if destination < start { times = int_max(0, times - 1) }
			if times == 0 || offset == 0 {
				return snapshot.clip(snapshot.from_offset(destination), .left)
			}
		}
		if was_newline { start = offset }
		was_newline = ch == `\n`
	}
	return Point{}
}

pub fn sentence_forwards(snapshot &DisplaySnapshot, point Point, count int) Point {
	mut times := count
	start := snapshot.to_offset(point, .left)
	first := snapshot.char_index(start)
	mut was_newline := first > 0 && snapshot.characters[first - 1].value == `\n`
		&& first < snapshot.characters.len && snapshot.characters[first].value == `\n`
	for index := first; index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		ch := character.value
		offset := character.offset
		if was_newline && ch == `\n` { continue }
		next_is_newline := index + 1 < snapshot.characters.len && snapshot.characters[index + 1].value == `\n`
		mut next := ?int(none)
		if was_newline {
			next = next_non_blank(snapshot, offset)
		} else if ch == `\n` && next_is_newline {
			next = next_non_blank(snapshot, offset + character.len)
		} else if ch in [`.`, `?`, `!`] {
			next = start_of_next_sentence(snapshot, offset + character.len)
		}
		if destination := next {
			times = int_max(0, times - 1)
			if times == 0 { return snapshot.clip(snapshot.from_offset(destination), .right) }
		}
		was_newline = ch == `\n` && next_is_newline
	}
	return snapshot.max_point()
}
