// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

pub fn cover_or_next(candidates []DelimiterRange, caret vimmotion.Point, snapshot &Snapshot) ?CandidateWithRanges {
	caret_offset := snapshot.to_offset(caret, .left)
	mut covering := ?CandidateWithRanges(none)
	mut next_one := ?CandidateWithRanges(none)
	mut width := 2147483647
	mut distance := 2147483647
	for pair in candidates {
		start := pair.open.start
		end := pair.close.end
		if snapshot.from_offset(start).row != snapshot.from_offset(caret_offset).row { continue }
		candidate := CandidateWithRanges{
			candidate: CandidateRange{start: snapshot.from_offset(start), end: snapshot.from_offset(end)}
			open_range: pair.open
			close_range: pair.close
		}
		if start <= caret_offset && caret_offset < end {
			// 1) covering -> smallest width, with the iterator's stable tie order.
			candidate_width := snapshot.to_offset(candidate.candidate.end, .right) - snapshot.to_offset(candidate.candidate.start, .left)
			if candidate_width < width { covering = candidate; width = candidate_width }
		} else if start >= caret_offset {
			// 2) next -> closest by start.
			candidate_distance := snapshot.to_offset(candidate.candidate.start, .left) - caret_offset
			if candidate_distance < distance { next_one = candidate; distance = candidate_distance }
		}
	}
	if found := covering { return found }
	return next_one
}

pub fn (pair &DelimiterRange) to_display_range(snapshot &Snapshot, around bool) Range {
	return if around {
		Range{start: snapshot.from_offset(pair.open.start), end: snapshot.from_offset(pair.close.end)}
	} else {
		Range{start: snapshot.from_offset(pair.open.end), end: snapshot.from_offset(pair.close.start)}
	}
}

pub enum PairMatchKind { any expand_selection }

pub struct PairMatchMode implements Copy, IClone {
pub:
	kind PairMatchKind
	around bool
}

pub fn innermost_surrounding_pair(snapshot &Snapshot, relative_to Range) ?DelimiterRange {
	return innermost_surrounding_pair_impl(snapshot, relative_to, PairMatchMode{})
}

pub fn innermost_surrounding_pair_for_text_object(snapshot &Snapshot, relative_to Range, around bool) ?DelimiterRange {
	return innermost_surrounding_pair_impl(snapshot, relative_to, PairMatchMode{kind: .expand_selection, around: around})
}

pub fn innermost_surrounding_pair_impl(snapshot &Snapshot, relative_to Range, mode PairMatchMode) ?DelimiterRange {
	if !snapshot.bracket_queries_available { return none }
	input := offset_range(snapshot, relative_to)
	for excerpt in snapshot.excerpts {
		local := mapped_input(excerpt, input) or { continue }
		if !valid_buffer(snapshot, excerpt.buffer) { return none }
		buffer := &snapshot.buffers[excerpt.buffer]
		mut nearest := ?DelimiterRange(none)
		mut width := 2147483647
		for pair in buffer.brackets {
			if !spans(OffsetRange{start: pair.open.start, end: pair.close.end}, local) { continue }
			if mode.kind == .expand_selection {
				selects_around := local == OffsetRange{start: pair.open.start, end: pair.close.end}
				selects_inside := local == OffsetRange{start: pair.open.end, end: pair.close.start}
				// mam after mim changes form; every other exact match expands outward.
				if selects_around || (selects_inside && !mode.around) { continue }
			}
			if !is_surround_pair_delimiter(buffer, pair.open, pair.close) { continue }
			if pair.close.end - pair.open.start < width {
				nearest = pair
				width = pair.close.end - pair.open.start
			}
		}
		pair := nearest or { return none }
		return DelimiterRange{open: map_result(excerpt, pair.open)?, close: map_result(excerpt, pair.close)?}
	}
	return none
}

// Language bracket queries may match HTML tags or other multiple-byte tokens;
// closest-pair selection accepts only known single-byte surround delimiters.
pub fn is_surround_pair_delimiter(buffer &SyntaxBuffer, open OffsetRange, close OffsetRange) bool {
	if open.end - open.start != 1 || close.end - close.start != 1 { return false }
	a := buffer.text.char_at(open.start) or { return false }
	b := buffer.text.char_at(close.start) or { return false }
	return (a == `(` && b == `)`) || (a == `[` && b == `]`) || (a == `{` && b == `}`)
		|| (a == `<` && b == `>`) || (a == b && a in [`"`, `'`, rune(96), `|`])
}

pub type DelimiterPredicate = fn (&SyntaxBuffer, int, int) bool

pub fn find_mini_delimiters(snapshot &Snapshot, display_point vimmotion.Point, around bool, predicate DelimiterPredicate) ?Range {
	point := snapshot.display.to_buffer(snapshot.display.clip_at_line_end(display_point))
	offset := snapshot.display.raw_offset(point)
	line := get_line_range(snapshot, point)
	visible := get_visible_line_range(line)
	visible_offsets := OffsetRange{start: snapshot.display.raw_offset(visible.start), end: snapshot.display.raw_offset(visible.end)}
	mut candidates := []DelimiterRange{}
	if snapshot.bracket_queries_available {
		for excerpt in snapshot.excerpts {
			if !valid_buffer(snapshot, excerpt.buffer) { continue }
			buffer := &snapshot.buffers[excerpt.buffer]
			for pair in buffer.brackets {
				open := map_result(excerpt, pair.open) or { continue }
				close := map_result(excerpt, pair.close) or { continue }
				if close.end <= visible_offsets.start || open.start > visible_offsets.end { continue }
				if predicate(buffer, pair.open.start, pair.close.start) {
					candidates << DelimiterRange{open: open, close: close}
				}
			}
		}
	}
	if candidate := cover_or_next(candidates, display_point, snapshot) {
		pair := DelimiterRange{open: candidate.open_range, close: candidate.close_range}
		return pair.to_display_range(snapshot, around)
	}
	for excerpt in snapshot.excerpts {
		local := mapped_input(excerpt, OffsetRange{start: offset, end: offset}) or { continue }
		if !valid_buffer(snapshot, excerpt.buffer) || !snapshot.bracket_queries_available { return none }
		buffer := &snapshot.buffers[excerpt.buffer]
		mut nearest := ?DelimiterRange(none)
		mut width := 2147483647
		for pair in buffer.brackets {
			if spans(OffsetRange{start: pair.open.start, end: pair.close.end}, local)
				&& predicate(buffer, pair.open.start, pair.close.start) && pair.close.end - pair.open.start < width {
				nearest = pair
				width = pair.close.end - pair.open.start
			}
		}
		pair := nearest or { return none }
		mapped := DelimiterRange{open: map_result(excerpt, pair.open)?, close: map_result(excerpt, pair.close)?}
		return mapped.to_display_range(snapshot, around)
	}
	return none
}

pub fn get_line_range(snapshot &Snapshot, point vimmotion.Point) Range {
	start := snapshot.display.prev_line_boundary(point).buffer_point
	mut end := snapshot.display.next_line_boundary(point).buffer_point
	if end == point { end = snapshot.display.to_buffer(snapshot.max_point()) }
	return Range{start: start, end: end}
}

pub fn get_visible_line_range(line Range) Range {
	return Range{start: line.start, end: vimmotion.Point{row: line.end.row, column: max(0, line.end.column - 1)}}
}

pub fn is_quote_delimiter(buffer &SyntaxBuffer, _ int, end int) bool {
	return (buffer.text.char_at(end) or { rune(0) }) in [`'`, `"`, rune(96)]
}

pub fn is_bracket_delimiter(buffer &SyntaxBuffer, start int, _ int) bool {
	return (buffer.text.char_at(start) or { rune(0) }) in [`(`, `[`, `{`, `<`, `|`]
}

pub fn find_mini_quotes(snapshot &Snapshot, point vimmotion.Point, around bool) ?Range {
	return find_mini_delimiters(snapshot, point, around, is_quote_delimiter)
}

pub fn find_mini_brackets(snapshot &Snapshot, point vimmotion.Point, around bool) ?Range {
	return find_mini_delimiters(snapshot, point, around, is_bracket_delimiter)
}

pub fn surrounding_markers(snapshot &Snapshot, relative_to vimmotion.Point, around bool, search_across_lines bool, open_marker rune, close_marker rune) ?Range {
	point := snapshot.to_offset(relative_to, .left)
	index := snapshot.display.char_index(point)
	mut matched_closes := 0
	mut opening := ?OffsetRange(none)
	mut before_ch := if index > 0 { snapshot.display.characters[index - 1].value } else { rune(0) }
	if index < snapshot.display.characters.len {
		ch := snapshot.display.characters[index]
		if ch.value == open_marker && before_ch != `\\` {
			if open_marker == close_marker {
				mut total := 0
				for i := index - 1; i > 0; i-- {
					value := snapshot.display.characters[i].value
					if value == `\n` { break }
					if value == open_marker && snapshot.display.characters[i - 1].value != `\\` { total++ }
				}
				if total % 2 == 0 { opening = OffsetRange{start: ch.offset, end: ch.offset + ch.len} }
			} else { opening = OffsetRange{start: ch.offset, end: ch.offset + ch.len} }
		}
	}
	if opening == none {
		for i := index - 1; i >= 0; i-- {
			ch := snapshot.display.characters[i]
			if ch.value == `\n` && !search_across_lines { break }
			if i > 0 && snapshot.display.characters[i - 1].value == `\\` { continue }
			if ch.value == open_marker {
				if matched_closes == 0 { opening = OffsetRange{start: ch.offset, end: ch.offset + ch.len}; break }
				matched_closes--
			} else if ch.value == close_marker { matched_closes++ }
		}
	}
	if opening == none {
		// Upstream's forward-opening fallback deliberately has no newline guard.
		for i := index; i < snapshot.display.characters.len; i++ {
			ch := snapshot.display.characters[i]
			if before_ch != `\\` {
				if ch.value == open_marker { opening = OffsetRange{start: ch.offset, end: ch.offset + ch.len}; break }
				if ch.value == close_marker { break }
			}
			before_ch = ch.value
		}
	}
	mut open := opening or { return none }
	mut matched_opens := 0
	mut closing := ?OffsetRange(none)
	open_index := snapshot.display.char_index(open.end)
	before_ch = if open_index > 0 { snapshot.display.characters[open_index - 1].value } else { rune(0) }
	for i := open_index; i < snapshot.display.characters.len; i++ {
		ch := snapshot.display.characters[i]
		if ch.value == `\n` && !search_across_lines { break }
		if before_ch != `\\` {
			if ch.value == close_marker {
				if matched_opens == 0 { closing = OffsetRange{start: ch.offset, end: ch.offset + ch.len}; break }
				matched_opens--
			} else if ch.value == open_marker { matched_opens++ }
		}
		before_ch = ch.value
	}
	mut close := closing or { return none }
	if around && !search_across_lines {
		mut found := false
		for i := snapshot.display.char_index(close.end); i < snapshot.display.characters.len; i++ {
			ch := snapshot.display.characters[i]
			if vimmotion.unicode_whitespace(ch.value) && ch.value != `\n` {
				found = true
				close.end = ch.offset + ch.len
			} else { break }
		}
		if !found {
			for i := snapshot.display.char_index(open.start) - 1; i >= 0; i-- {
				ch := snapshot.display.characters[i]
				if vimmotion.unicode_whitespace(ch.value) && ch.value != `\n` { open.start = ch.offset } else { break }
			}
		}
	}
	// Multiline inner brackets trim edge whitespace only if their body contains
	// a non-whitespace character; empty/whitespace-only bodies retain their span.
	if !around && open_marker != close_marker && snapshot.from_offset(open.end).row != snapshot.from_offset(close.start).row {
		mut first_non_ws := -1
		mut last_non_ws := -1
		for i := snapshot.display.char_index(open.end); i < snapshot.display.characters.len; i++ {
			ch := snapshot.display.characters[i]
			if ch.offset >= close.start { break }
			if !vimmotion.unicode_whitespace(ch.value) {
				if first_non_ws < 0 { first_non_ws = ch.offset }
				last_non_ws = ch.offset + ch.len
			}
		}
		if first_non_ws >= 0 { open.end = first_non_ws; close.start = last_non_ws }
	}
	result := if around { OffsetRange{start: open.start, end: close.end} } else { OffsetRange{start: open.end, end: close.start} }
	return Range{start: snapshot.display.clip(snapshot.from_offset(result.start), .left), end: snapshot.display.clip(snapshot.from_offset(result.end), .right)}
}
