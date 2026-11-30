// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

pub struct CharacterPair {
pub:
	open       rune
	close      rune
	is_opening bool
}

pub fn matching_tag(snapshot &DisplaySnapshot, head Point) ?Point {
	offset := snapshot.to_offset(head, .left)
	mut selected := -1
	mut width := max_int
	// surrounding_html_tag belongs to vim/object.rs. Supplied syntax captures
	// retain its exact inner and outer ranges, including nested tags.
	for index, tag in snapshot.html_tags {
		if tag.outer.start <= offset && offset <= tag.outer.end && tag.outer.end - tag.outer.start < width {
			selected = index
			width = tag.outer.end - tag.outer.start
		}
	}
	if selected < 0 { return none }
	tag := snapshot.html_tags[selected]
	if point_lt(snapshot.from_offset(tag.outer.start), head) && point_lt(head, snapshot.from_offset(tag.inner.start)) {
		for index := snapshot.char_index(tag.inner.end); index < snapshot.characters.len; index++ {
			character := snapshot.characters[index]
			if character.value in [`/`, `\n`, `>`] { return snapshot.from_offset(character.offset) }
		}
	} else {
		for index := snapshot.char_index(tag.outer.start); index < snapshot.characters.len; index++ {
			character := snapshot.characters[index]
			if character.value in [`<`, `\n`] {
				return snapshot.from_offset(character.offset + character.len)
			}
		}
	}
	return none
}

pub fn get_bracket_pair(ch rune) ?CharacterPair {
	for pair in [CharacterPair{ open: `(`, close: `)` }, CharacterPair{ open: `[`, close: `]` },
		CharacterPair{ open: `{`, close: `}` }] {
		if ch == pair.open {
			return CharacterPair{ open: pair.open, close: pair.close, is_opening: true }
		}
		if ch == pair.close {
			return CharacterPair{ open: pair.open, close: pair.close, is_opening: false }
		}
	}
	return none
}

pub fn find_matching_bracket_text_based(snapshot &DisplaySnapshot, offset int, line_range OffsetRange) ?int {
	mut found := false
	mut bracket := CharacterPair{}
	mut bracket_index := 0
	for index := snapshot.char_index(offset); index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		if character.offset >= line_range.end { break }
		if info := get_bracket_pair(character.value) {
			bracket = info
			bracket_index = index
			found = true
			break
		}
	}
	if !found { return find_matching_c_preprocessor_directive(snapshot, line_range, offset) }
	mut depth := 0
	if bracket.is_opening {
		for index := bracket_index; index < snapshot.characters.len; index++ {
			character := snapshot.characters[index]
			if character.value == bracket.open {
				depth++
			} else if character.value == bracket.close {
				depth--
				if depth == 0 { return character.offset }
			}
		}
	} else {
		for index := bracket_index; index >= 0; index-- {
			character := snapshot.characters[index]
			if character.value == bracket.close {
				depth++
			} else if character.value == bracket.open {
				depth--
				if depth == 0 { return character.offset }
			}
		}
	}
	return none
}

fn (snapshot &DisplaySnapshot) skip_ascii_indent(from int) int {
	return display_snapshot_skip_ascii_indent_impl(snapshot, from)
}

fn display_snapshot_skip_ascii_indent_impl(snapshot &DisplaySnapshot, from int) int {
	mut offset := from
	for offset < snapshot.text.len && (snapshot.text[offset] == ` ` || snapshot.text[offset] == `\t`) {
		offset++
	}
	return offset
}

fn (snapshot &DisplaySnapshot) starts_with_at(offset int, text string) bool {
	return display_snapshot_starts_with_at_impl(snapshot, offset, text)
}

fn display_snapshot_starts_with_at_impl(snapshot &DisplaySnapshot, offset int, text string) bool {
	if offset < 0 || offset + text.len > snapshot.text.len { return false }
	for index in 0 .. text.len { if snapshot.text[offset + index] != text[index] { return false } }
	return true
}

pub fn find_matching_c_preprocessor_directive(snapshot &DisplaySnapshot, line_range OffsetRange, offset int) ?int {
	start := snapshot.skip_ascii_indent(line_range.start)
	mut end := start
	for index := snapshot.char_index(start); index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		if character.offset >= line_range.end || unicode_whitespace(character.value) { break }
		end += character.len
	}
	// Deliberately preserve upstream's comparison with the original line start.
	if line_range.start + end - start < offset { return none }
	if snapshot.starts_with_at(start, '#if') || snapshot.starts_with_at(start, '#el') {
		mut depth := 0
		for index := snapshot.char_index(line_range.end); index < snapshot.characters.len; index++ {
			character := snapshot.characters[index]
			if character.value != `\n` { continue }
			line_offset := snapshot.skip_ascii_indent(character.offset + 1)
			if snapshot.starts_with_at(line_offset, '#if') {
				depth++
			} else if snapshot.starts_with_at(line_offset, '#endif') {
				if depth > 0 { depth-- } else { return line_offset }
			} else if (snapshot.starts_with_at(line_offset, '#else') || snapshot.starts_with_at(line_offset, '#elif')) && depth == 0 {
				return line_offset
			}
		}
	} else if snapshot.starts_with_at(start, '#endif') {
		mut depth := 0
		for index := snapshot.char_index(int_max(0, line_range.start - 1)) - 1; index >= 0; index-- {
			character := snapshot.characters[index]
			mut line_offset := 0
			if character.offset == 0 {
				line_offset = 0
			} else if character.value != `\n` {
				continue
			} else {
				line_offset = character.offset + 1
			}
			line_offset = snapshot.skip_ascii_indent(line_offset)
			if snapshot.starts_with_at(line_offset, '\n\n') { continue }
			if snapshot.starts_with_at(line_offset, '#endif') {
				depth++
			} else if snapshot.starts_with_at(line_offset, '#if') {
				if depth > 0 { depth-- } else { return line_offset }
			}
		}
	}
	return none
}

pub fn comment_delimiter_pair(snapshot &DisplaySnapshot, offset int) ?BracketPair {
	for object in snapshot.objects {
		if object.kind !in [.inside_comment, .around_comment] || !object.range.contains(offset) {
			continue
		}
		if !snapshot.starts_with_at(object.range.start, '/*') { continue }
		return BracketPair{ open: OffsetRange{ start: object.range.start, end: object.range.start + 2 }, close: OffsetRange{ start: object.range.end - 2, end: object.range.end } }
	}
	return none
}

fn quote_character(ch rune) bool { return ch in [`'`, `"`, rune(96)] }

fn (snapshot &DisplaySnapshot) innermost_bracket(offset int, match_quotes bool, require_on_bracket bool) ?BracketPair {
	return display_snapshot_innermost_bracket_impl(snapshot, offset, match_quotes, require_on_bracket)
}

fn display_snapshot_innermost_bracket_impl(snapshot &DisplaySnapshot, offset int, match_quotes bool, require_on_bracket bool) ?BracketPair {
	mut result := ?BracketPair(none)
	mut width := max_int
	for pair in snapshot.brackets {
		if pair.open.start > offset || pair.close.end < offset { continue }
		if !match_quotes {
			if ch := snapshot.char_at(pair.open.start) {
				if quote_character(ch) { continue }
			}
		}
		if require_on_bracket && !pair.open.contains(offset) && !pair.close.contains(offset) {
			continue
		}
		if pair.close.end - pair.open.start < width {
			result = pair
			width = pair.close.end - pair.open.start
		}
	}
	return result
}

pub fn matching(snapshot &DisplaySnapshot, from Point, match_quotes bool) Point {
	display_point := snapshot.clip_at_line_end(from)
	point := snapshot.to_buffer(display_point)
	offset := snapshot.raw_offset(point)
	mut line_end := snapshot.next_line_boundary(point).buffer_point
	maximum := snapshot.to_buffer(snapshot.max_point())
	// Only widen to EOF when the cursor itself is at EOF, never on a blank line.
	if line_end == point && point == maximum { line_end = maximum }
	line_range := OffsetRange{ start: snapshot.raw_offset(snapshot.prev_line_boundary(point).buffer_point), end: snapshot.raw_offset(line_end) }
	if target := find_matching_c_preprocessor_directive(snapshot, line_range, offset) {
		return snapshot.from_offset(target)
	}
	if pair := comment_delimiter_pair(snapshot, offset) {
		if pair.open.contains(offset) { return snapshot.from_offset(pair.close.start) }
		if pair.close.contains(offset) { return snapshot.from_offset(pair.open.start) }
	}
	mut enclosing := snapshot.innermost_bracket(offset, match_quotes, true)
	if enclosing == none { enclosing = snapshot.innermost_bracket(offset, match_quotes, false) }
	if pair := enclosing {
		if (snapshot.char_at(offset) or { rune(0) }) != `/` {
			if pair.open.contains(offset) { return snapshot.from_offset(pair.close.start) }
			if pair.close.contains(offset) { return snapshot.from_offset(pair.open.start) }
		}
	}
	mut closest := ?int(none)
	mut distance := max_int
	for pair in snapshot.brackets {
		// bracket_ranges is queried for the visible current line. Ignore wholly
		// disjoint captures; the source-local candidate selection follows below.
		if pair.close.end <= line_range.start || pair.open.start > line_range.end { continue }
		ch := snapshot.char_at(pair.open.start) or { rune(0) }
		if !match_quotes && quote_character(ch) { continue }
		if ch == `<` {
			if offset > pair.open.start && offset < pair.close.start {
				if snapshot.starts_with_at(pair.close.start, '/>') { return display_point }
				if tag := matching_tag(snapshot, display_point) { return tag }
			} else if pair.close.contains(offset) {
				return snapshot.from_offset(pair.open.start)
			} else if pair.open.contains(offset) {
				return snapshot.from_offset(pair.close.end - 1)
			}
		}
		if (pair.open.contains(offset) || pair.open.start >= offset) && line_range.contains(pair.open.start) {
			delta := int_max(0, pair.open.start - offset)
			if delta < distance {
				distance = delta
				closest = pair.close.start
			}
		}
		if (pair.close.contains(offset) || pair.close.start >= offset) && line_range.contains(pair.close.start) {
			delta := int_max(0, pair.close.start - offset)
			if delta < distance {
				distance = delta
				closest = pair.open.start
			}
		}
	}
	if target := closest { return snapshot.from_offset(target) }
	if target := find_matching_bracket_text_based(snapshot, offset, line_range) {
		return snapshot.from_offset(target)
	}
	return display_point
}

pub fn unmatched_forward(snapshot &DisplaySnapshot, from Point, character rune, times int) Point {
	mut point := from
	for _ in 0 .. times {
		offset := snapshot.to_offset(point, .left)
		mut closest := offset
		mut distance := max_int
		for pair in snapshot.brackets {
			if pair.open.start > offset || pair.close.end < offset { continue }
			if pair.close.start > offset && (snapshot.char_at(pair.close.start) or { rune(0) }) == character {
				delta := pair.close.start - offset
				if delta < distance {
					closest = pair.close.start
					distance = delta
				}
			}
		}
		next := snapshot.from_offset(closest)
		if next == point { break }
		point = next
	}
	return point
}

pub fn unmatched_backward(snapshot &DisplaySnapshot, from Point, character rune, times int) Point {
	mut point := from
	for _ in 0 .. times {
		offset := snapshot.to_offset(point, .left)
		mut closest := offset
		mut distance := max_int
		for pair in snapshot.brackets {
			if pair.open.start > offset || pair.close.end < offset { continue }
			if pair.open.start < offset && (snapshot.char_at(pair.open.start) or { rune(0) }) == character {
				delta := offset - pair.open.start
				if delta < distance {
					closest = pair.open.start
					distance = delta
				}
			}
		}
		next := snapshot.from_offset(closest)
		if next == point { break }
		point = next
	}
	return point
}
