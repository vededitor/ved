// SPDX-License-Identifier: GPL-3.0-or-later
module hyperlinks

import strings
import encoding.utf8

// OSC 8 mandates that file:// URIs must be encoded as file://{host}{path}
// We need to skip the {host} part if it's set
pub fn try_osc8_url_to_path(url ParsedUrl) ?string {
	if url.scheme != 'file' || !url.path_segments_present { return none }
	mut bytes := []u8{}
	// Preserve the pinned source's exact skip(1)/flat_map behavior, including its
	// omission of path separators. URL parsing and ordinary file conversion are native leaves.
	for index in 1 .. url.path_segments.len {
		decoded := percent_decode(&url.path_segments[index])
		bytes << decoded
	}
	result := bytes.bytestr()
	if !utf8.validate_str(result) { return none }
	return result
}

fn hex_value(value u8) int {
	if value >= `0` && value <= `9` { return int(value - `0`) }
	if value >= `a` && value <= `f` { return int(value - `a`) + 10 }
	if value >= `A` && value <= `F` { return int(value - `A`) + 10 }
	return -1
}

fn percent_decode(value &string) []u8 {
	mut result := []u8{cap: value.len}
	mut offset := 0
	for offset < value.len {
		if (*value)[offset] == `%` && offset + 2 < value.len {
			hi := hex_value((*value)[offset + 1])
			lo := hex_value((*value)[offset + 2])
			if hi >= 0 && lo >= 0 {
				result << u8(hi * 16 + lo)
				offset += 3
				continue
			}
		}
		result << (*value)[offset]
		offset++
	}
	return result
}

/// Returns the byte offset just past the first unbalanced `(` in `s`, or `None`
/// if all parentheses are balanced. Used to strip prefixes like `Update(` from
/// path matches while preserving balanced parens in filenames like `file(copy).txt`.
pub fn first_unbalanced_open_paren(value &string) ?int {
	mut balance := 0
	mut first_unmatched := -1
	// Parentheses are ASCII, so their byte indexes equal Rust char_indices offsets.
	for index in 0 .. value.len {
		match (*value)[index] {
			`(` {
				if balance == 0 { first_unmatched = index + 1 }
				balance++
			}
			`)` {
				balance--
				if balance <= 0 { balance = 0; first_unmatched = -1 }
			}
			else {}
		}
	}
	if balance > 0 && first_unmatched >= 0 { return first_unmatched }
	return none
}

pub fn path_match(term &Term, start Point, end Point, hovered Point, searches &RegexSearches) !FindResult {
	timeout_ns := searches.path_hyperlink_timeout_ns
	if searches.path_hyperlink_regexes.len == 0 || timeout_ns / 1_000_000 == 0 { return FindResult{} }
	$if debug {
		assert point_compare(start, hovered) <= 0
		assert point_compare(end, hovered) >= 0
	}
	search_start := clock_now(&searches.host)
	reconstructed := read_grid_line(term, start, end, hovered)!
	line := reconstructed.text.clone()
	hover_offset := reconstructed.hover_offset
	if hover_offset < 0 || line.len <= hover_offset { return FindResult{} }
	for regex_index in 0 .. searches.path_hyperlink_regexes.len {
		// The private cursor is dropped inside this helper before checking the
		// next regex or the timeout, exactly like Rust's scoped captures_iter.
		result := match_one_regex(term, start, hovered, &line, hover_offset,
			&searches.path_hyperlink_regexes[regex_index])!
		if result.found.present { return result.found.clone() }
		// A higher-priority regex matching anywhere blocks lower-priority regexes.
		if result.matched { return FindResult{} }
		now := clock_now(&searches.host)
		elapsed := if now >= search_start { now - search_start } else { u64(0) }
		// This is intentionally checked between regexes, after the no-match branch.
		if elapsed > timeout_ns {
			emit_log(&searches.host, .warning, 'Timed out processing path hyperlink regexes after ${elapsed / 1_000_000}ms')
			emit_log(&searches.host, .info, '${timeout_ns / 1_000_000}ms time out specified in `terminal.path_hyperlink_timeout_ms`')
			return FindResult{}
		}
	}
	return FindResult{}
}

fn read_grid_line(term &Term, start Point, end Point, hovered Point) !GridLine {
	// This used to be: `let line = term.bounds_to_string(line_start, line_end)`, however, that
	// api compresses tab characters into a single space, whereas we require a cell accurate
	// string representation of the line. The below algorithm does this, but seems a bit odd.
	// Maybe there is a clean api for doing this, but I couldn't find it.
	dimensions := call(&term.resource.host, Request{ op: .dimensions, resource: term.resource.id })!
	mut builder := strings.new_builder((end.line - start.line + 1) * dimensions.columns)
	first := cell_at(term, start)!
	builder.write_rune(first.c)
	mut previous_len := 0
	mut hover_offset := if start == hovered { 0 } else { -1 }
	cursor := iterate_after(term, start, end)!
	for {
		indexed := next_cell(&cursor)!
		if !indexed.present || point_compare(indexed.point, end) > 0 { break }
		if indexed.cell.flags & wide_char_spacers == 0 {
			previous_len = builder.len
			if indexed.cell.c == ` ` || indexed.cell.c == `\t` {
				builder.write_u8(` `)
			} else {
				builder.write_rune(indexed.cell.c)
			}
		}
		if indexed.point == hovered {
			$if debug { assert hover_offset == -1 }
			hover_offset = previous_len
		}
	}
	whole_line := builder.str()
	mut trimmed_end := whole_line.len
	for trimmed_end > 0 && whole_line[trimmed_end - 1] in [u8(9), 10, 11, 12, 13, 32] { trimmed_end-- }
	return GridLine{ text: whole_line[..trimmed_end], hover_offset: hover_offset }
}

fn match_one_regex(term &Term, start Point, hovered Point, line &string, hover_offset int, regex &Handle) !RegexResult {
	cursor := regex_captures(regex, line)!
	mut path_found := false
	for {
		next := next_capture(&cursor)!
		if !next.present { break }
		capture := next.capture
		path_found = true
		validate_range(line, capture.whole)!
		mut path_range := if capture.path.present { capture.path.value } else { capture.whole }
		mut link_range := if capture.link.present { capture.link.value } else { capture.whole }
		validate_range(line, path_range)!
		validate_range(line, link_range)!
		mut position := Position{}
		if capture.path.present {
			if row := parse_capture_u32(line, capture.line) {
				if column := parse_capture_u32(line, capture.column) {
					position = Position{ present: true, line: row, column_present: true, column: column }
				} else {
					position = Position{ present: true, line: row }
				}
			}
		}
		// The source's captures iterator always supplies line_start_offset = 0.
		// Strip prefix up to the first unbalanced `(` in the matched path.
		// This handles delimiter parens like `Update(.claude/SKILL.md)` while
		// preserving balanced parens in filenames like `file(copy).txt`.
		// Analogous to `sanitize_url_punctuation` which strips unbalanced
		// trailing `)` from URLs.
		path_text := (*line)[path_range.start..path_range.end]
		if trim := first_unbalanced_open_paren(&path_text) {
			path_range.start += trim
			if link_range.start < path_range.start { link_range.start = path_range.start }
		}
		if !link_range.contains(hover_offset) {
			// No match, just skip.
			continue
		}
		found := found_from_range(term, start, line, path_range, link_range, position)!
		if found.range.contains(hovered) {
			return RegexResult{ matched: true, found: FindResult{ present: true, value: found } }
		}
	}
	return RegexResult{ matched: path_found }
}

fn validate_range(line &string, range ByteRange) ! {
	if range.start < 0 || range.end < range.start || range.end > line.len {
		return error('native regex returned an invalid byte range')
	}
	for offset in [range.start, range.end] {
		if offset < line.len && ((*line)[offset] & u8(0xc0)) == u8(0x80) {
			return error('native regex returned a non-UTF-8 boundary')
		}
	}
}

fn parse_capture_u32(line &string, capture ByteRangeOption) ?u32 {
	if !capture.present { return none }
	validate_range(line, capture.value) or { return none }
	mut offset := capture.value.start
	end := capture.value.end
	if offset < end && (*line)[offset] == `+` { offset++ }
	if offset == end { return none }
	mut result := u64(0)
	for offset < end {
		c := (*line)[offset]
		if c < `0` || c > `9` { return none }
		result = result * 10 + u64(c - `0`)
		if result > u64(4294967295) { return none }
		offset++
	}
	return u32(result)
}

fn advance_point_by_str(term &Term, start Point, text &string) !Point {
	mut point := start
	for _ in text.runes() {
		expanded := expand_wide(term, point, .right)!
		point = move_point(term, expanded, .grid, .right, 1)!
	}
	// There does not appear to be an alacritty api that is
	// "move to start of current wide char", so we have to do it ourselves.
	cell := cell_at(term, point)!
	if cell.flags & leading_wide_char_spacer != 0 { return Point{ line: point.line + 1, column: 0 } }
	if cell.flags & wide_char_spacer != 0 { return Point{ line: point.line, column: point.column - 1 } }
	return point
}

fn found_from_range(term &Term, start Point, line &string, path_range ByteRange, link_range ByteRange, position Position) !HyperlinkMatch {
	prefix := (*line)[..link_range.start]
	link := (*line)[link_range.start..link_range.end]
	first := advance_point_by_str(term, start, &prefix)!
	after := advance_point_by_str(term, first, &link)!
	expanded := expand_wide(term, after, .left)!
	last := move_point(term, expanded, .grid, .left, 1)!
	mut path := (*line)[path_range.start..path_range.end]
	if position.present {
		path += ':${position.line}'
		if position.column_present { path += ':${position.column}' }
	}
	return from_parts(path, false, Range{ start: first, end: last })
}

