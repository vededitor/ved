// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

pub fn entire_file(snapshot &Snapshot) ?Range { return Range{end: snapshot.max_point()} }

pub fn indent(snapshot &Snapshot, relative_to vimmotion.Point, around bool, include_below bool) ?Range {
	point := snapshot.display.to_buffer(relative_to)
	row := point.row
	desired := snapshot.display.line_indent(row)
	mut start_row := row
	// Blank lines do not stop indentation searches and do not become the edge.
	for previous := row - 1; previous >= 0; previous-- {
		value := snapshot.display.line_indent(previous)
		if value.empty { continue }
		if value.spaces < desired.spaces || value.tabs < desired.tabs {
			if around { start_row = previous }
			break
		}
		start_row = previous
	}
	mut end_row := row
	for next := row + 1; next <= snapshot.display.raw_max_point().row; next++ {
		value := snapshot.display.line_indent(next)
		if value.empty { continue }
		if value.spaces < desired.spaces || value.tabs < desired.tabs {
			if around && include_below { end_row = next }
			break
		}
		end_row = next
	}
	return Range{
		start: snapshot.display.from_buffer(vimmotion.Point{row: start_row})
		end: snapshot.display.from_buffer(vimmotion.Point{row: end_row, column: snapshot.display.raw_line_len(end_row)})
	}
}

pub fn sentence(snapshot &Snapshot, relative_to vimmotion.Point, around bool) ?Range {
	mut start := ?int(none)
	relative_offset := snapshot.to_offset(relative_to, .left)
	mut previous_end := relative_offset
	first := snapshot.display.char_index(previous_end)
	// Include the character under the cursor before scanning backwards.
	mut index := if first < snapshot.display.characters.len { first } else { first - 1 }
	for index >= 0 {
		ch := snapshot.display.characters[index]
		if is_sentence_end(snapshot, ch.offset) { break }
		if is_possible_sentence_start(ch.value) { start = ch.offset }
		previous_end = ch.offset
		index--
	}
	mut end := relative_offset
	for next := first; next < snapshot.display.characters.len; next++ {
		ch := snapshot.display.characters[next]
		if start == none && is_possible_sentence_start(ch.value) {
			if around { start = ch.offset; continue }
			end = ch.offset
			break
		}
		if ch.value != `\n` { end = ch.offset + ch.len }
		if is_sentence_end(snapshot, end) { break }
	}
	mut range := display_range(snapshot, OffsetRange{start: start or { previous_end }, end: end})
	if around { range = expand_to_include_whitespace(snapshot, range, false) }
	return range
}

pub fn is_possible_sentence_start(character rune) bool {
	return !vimmotion.unicode_whitespace(character) && character != `.`
}

pub fn is_sentence_end(snapshot &Snapshot, offset int) bool {
	index := snapshot.display.char_index(offset)
	if index < snapshot.display.characters.len {
		ch := snapshot.display.characters[index].value
		if ch == `\n` && index + 1 < snapshot.display.characters.len && snapshot.display.characters[index + 1].value == `\n` { return true }
		// Only ASCII space, tab and newline terminate sentences here.
		if ch !in [` `, `\t`, `\n`] { return false }
	}
	for previous := index - 1; previous >= 0; previous-- {
		ch := snapshot.display.characters[previous].value
		if ch in [`.`, `!`, `?`] { return true }
		if ch !in [`)`, `]`, `"`, `'`] { return false }
	}
	return false
}

fn line_is_blank(snapshot &Snapshot, row int) bool {
	start := snapshot.display.raw_offset(vimmotion.Point{row: row})
	end := start + snapshot.display.raw_line_len(row)
	for index := snapshot.display.char_index(start); index < snapshot.display.characters.len; index++ {
		ch := snapshot.display.characters[index]
		if ch.offset >= end { break }
		if !vimmotion.unicode_whitespace(ch.value) { return false }
	}
	return true
}

// A paragraph is a run of either blank or non-blank lines. Its trailing newline
// is outside the returned range. Around-paragraph EOF behavior is intentional.
pub fn paragraph(snapshot &Snapshot, relative_to vimmotion.Point, around bool, times int) ?Range {
	mut start := start_of_paragraph(snapshot, relative_to)
	mut end := end_of_paragraph(snapshot, relative_to)
	for i := 0; i < times; i++ {
		ends_at_eof := end.row == snapshot.max_point().row
		point := snapshot.display.to_buffer(relative_to)
		current_line_empty := line_is_blank(snapshot, point.row)
		if around {
			if ends_at_eof {
				if current_line_empty { return none }
				start_point := snapshot.display.to_buffer(start)
				if start_point.row != 0 {
					previous := snapshot.display.from_buffer(vimmotion.Point{row: start_point.row - 1})
					start = start_of_paragraph(snapshot, previous)
				}
			} else {
				end_point := snapshot.display.to_buffer(end)
				mut start_row := end_point.row + 1
				if i > 0 { start_row++ }
				end = end_of_paragraph(snapshot, snapshot.display.from_buffer(vimmotion.Point{row: start_row}))
			}
		}
	}
	return Range{start: start, end: end}
}

pub fn start_of_paragraph(snapshot &Snapshot, display_point vimmotion.Point) vimmotion.Point {
	point := snapshot.display.to_buffer(display_point)
	if point.row == 0 { return vimmotion.Point{} }
	current_blank := line_is_blank(snapshot, point.row)
	for row := point.row - 1; row >= 0; row-- {
		if line_is_blank(snapshot, row) != current_blank {
			return snapshot.display.from_buffer(vimmotion.Point{row: row + 1})
		}
	}
	return vimmotion.Point{}
}

pub fn end_of_paragraph(snapshot &Snapshot, display_point vimmotion.Point) vimmotion.Point {
	point := snapshot.display.to_buffer(display_point)
	maximum := snapshot.display.raw_max_point().row
	if point.row == maximum { return snapshot.max_point() }
	current_blank := line_is_blank(snapshot, point.row)
	for row := point.row + 1; row <= maximum; row++ {
		if line_is_blank(snapshot, row) != current_blank {
			previous := row - 1
			return snapshot.display.from_buffer(vimmotion.Point{row: previous, column: snapshot.display.raw_line_len(previous)})
		}
	}
	return snapshot.max_point()
}
