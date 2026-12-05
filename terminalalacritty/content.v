// SPDX-License-Identifier: GPL-3.0-or-later
module terminalalacritty

import strings

fn grid_index(grid &Grid, line int) int {
	index := line - grid.topmost
	assert index >= 0 && index < grid.rows.len
	return index
}

fn bottommost_line(grid &Grid) int { return grid.topmost + grid.rows.len - 1 }

pub fn clear_saved_screen(mut term Term, api &NativeApi) {
	api.clear_saved_screen(mut term)
	cursor := term.grid.cursor
	api.reset_region(mut term.grid, none, cursor.line)
	source_index := grid_index(&term.grid, cursor.line)
	line := term.grid.rows[source_index].cells[..term.grid.columns].clone()
	destination := grid_index(&term.grid, 0)
	for index, cell in line { term.grid.rows[destination].cells[index] = cell.clone() }
	term.grid.cursor = AlacPoint{ line: 0, column: term.grid.cursor.column }
	new_cursor := term.grid.cursor
	if new_cursor.line < term.grid.screen_lines - 1 {
		api.reset_region(mut term.grid, new_cursor.line + 1, none)
	}
}

pub fn shrink_to_used(mut term Term, api &NativeApi) { api.truncate_grid(mut term.grid) }

pub fn used_lines(term &Term, api &NativeApi) u64 {
	if term.mode & alac_mode_alt_screen == alac_mode_alt_screen { return term.grid.total_lines }
	cursor := if term.grid.cursor.line > 0 { term.grid.cursor.line } else { 0 }
	mut last_occupied := cursor
	mut line := term.grid.screen_lines - 1
	for line > cursor {
		index := grid_index(&term.grid, line)
		if !api.row_is_clear(&term.grid.rows[index]) {
			last_occupied = line
			break
		}
		line--
	}
	return term.history_size + u64(last_occupied) + 1
}

fn checked_signed_diff(value u64, previous u64) ?i64 {
	if value >= previous {
		difference := value - previous
		if difference > u64(0x7fff_ffff_ffff_ffff) { return none }
		return i64(difference)
	}
	difference := previous - value
	if difference > u64(0x8000_0000_0000_0000) { return none }
	if difference == u64(0x8000_0000_0000_0000) { return i64(-9223372036854775807) - 1 }
	return -i64(difference)
}

pub fn adjusted_last_hovered_word(grid &Grid, previous &Content) ([]HoveredWord, GridLinesChange) {
	size_changed := grid.columns != previous.columns || grid.screen_lines != previous.screen_lines
	total_delta := checked_signed_diff(grid.total_lines, previous.total_lines) or { return []HoveredWord{}, .unchanged }
	offset_delta := checked_signed_diff(grid.display_offset, previous.display_offset) or { return []HoveredWord{}, .unchanged }
	visible_changed := total_delta != offset_delta
	change := if size_changed || visible_changed {
		GridLinesChange.changed
	} else {
		GridLinesChange.unchanged
	}
	if previous.last_hovered_word.len > 0 && change == .unchanged {
		// Viewport and content are the same, we can reuse existing match
		if total_delta == 0 { return [previous.last_hovered_word[0].clone()], change }
		// Content is changed, but viewport is shifted the same, reuse
		// the match, but need to shift the match lines by the same amount.
		mut adjusted := previous.last_hovered_word[0].clone()
		original := previous.last_hovered_word[0].word_match
		adjusted.word_match = Range{ start: Point{ line: original.start.line - int(offset_delta), column: original.start.column }, end: Point{ line: original.end.line - int(offset_delta), column: original.end.column } }
		return [adjusted], change
	}
	return []HoveredWord{}, change
}

pub fn make_content(term &Term, previous &Content, api &NativeApi) Content {
	content := &term.rendering
	mut cells := []IndexedCell{cap: content.cells.len}
	for native in content.cells {
		cells << IndexedCell{ point: terminal_point_from_alacritty(native.point), cell: terminal_cell_from_alacritty(&native.cell) }
	}
	mut selected_text := ?string(none)
	if content.selection.len > 0 { selected_text = api.selection_text(term) }
	hovered, change := adjusted_last_hovered_word(&term.grid, previous)
	bottom := term.grid.screen_lines - 1 - int(content.display_offset)
	mut occupied := content.cursor.point.line >= bottom
	if !occupied {
		mut index := cells.len - 1
		for index >= 0 && cells[index].point.line >= bottom {
			if cells[index].cell.character() != ` ` {
				occupied = true
				break
			}
			index--
		}
	}
	mut selection := []SelectionRange{}
	if content.selection.len > 0 {
		selection << terminal_selection_range_from_alacritty(content.selection[0])
	}
	cursor_row := grid_index(&term.grid, content.cursor.point.line)
	cursor_character := term.grid.rows[cursor_row].cells[content.cursor.point.column].c
	return Content{
		cells:               cells
		mode:                terminal_modes_from_alacritty(content.mode)
		total_lines:         term.grid.total_lines
		display_offset:      term.grid.display_offset
		columns:             term.grid.columns
		screen_lines:        term.grid.screen_lines
		selection_text:      selected_text
		selection:           selection
		cursor:              cursor_from_alacritty(content.cursor)
		cursor_char:         cursor_character
		terminal_bounds:     previous.terminal_bounds
		last_hovered_word:   hovered
		grid_lines_change:   change
		scrolled_to_top:     content.display_offset == term.history_size
		scrolled_to_bottom:  content.display_offset == 0
		bottom_row_occupied: occupied
	}
}

pub fn content_text(term &Term, api &NativeApi) string {
	start := AlacPoint{ line: term.grid.topmost, column: 0 }
	end := AlacPoint{ line: bottommost_line(&term.grid), column: term.grid.columns - 1 }
	return api.bounds_to_string(term, start, end)
}

pub fn total_lines(term &Term) u64 { return term.grid.total_lines }

pub fn screen_lines(term &Term) int { return term.grid.screen_lines }

pub fn full_content_range(term &Term) Range {
	start := AlacPoint{ line: term.grid.topmost, column: 0 }
	end := AlacPoint{ line: bottommost_line(&term.grid), column: term.grid.columns - 1 }
	return range_from_alacritty(AlacRange{ start: start, end: end })
}

pub fn last_non_empty_lines(term &Term, count int) []string {
	mut lines := []string{}
	mut current := bottommost_line(&term.grid)
	topmost := term.grid.topmost
	for current >= topmost && lines.len < count {
		start, text := logical_line_for_row(&term.grid, current, topmost)
		if line := process_line(text) { lines << line }
		current = start - 1
	}
	lines.reverse_in_place()
	return lines
}

pub fn update_vi_cursor_for_scroll(mut term Term, scroll Scroll, api &NativeApi) {
	match scroll.kind {
		.delta { term.vi_mode_cursor = api.vi_scroll(term, term.vi_mode_cursor, scroll.delta) }
		.page_up {
			term.vi_mode_cursor = api.vi_scroll(term, term.vi_mode_cursor, term.grid.screen_lines)
		}
		.page_down {
			term.vi_mode_cursor = api.vi_scroll(term, term.vi_mode_cursor, -term.grid.screen_lines)
		}
		.top { term.vi_mode_cursor = AlacPoint{ line: term.grid.topmost, column: 0 } }
		.bottom { term.vi_mode_cursor = AlacPoint{ line: bottommost_line(&term.grid), column: 0 } }
	}
}

pub fn update_selection_to_vi_cursor(mut term Term, api &NativeApi) ?Point {
	if term.selection.len == 0 { return none }
	mut selection := term.selection.pop()
	point := term.vi_mode_cursor
	api.selection_update(mut selection, point, .right)
	term.selection = [selection]
	return terminal_point_from_alacritty(point)
}

pub fn find_from_terminal_point(term &Term, point Point, mut searches RegexSearches, style PathStyle, api &NativeApi) ?HyperlinkMatch {
	clamped := api.grid_clamp(term, point.to_alacritty())
	return api.find_from_grid_point(term, clamped, mut searches, style)
}

pub fn logical_line_for_row(grid &Grid, current int, topmost int) (int, string) {
	start := find_logical_line_start(grid, current, topmost)
	mut text := strings.new_builder(0)
	for row in start .. current + 1 {
		text.write_string(row_to_string(&grid.rows[grid_index(grid, row)]))
	}
	return start, text.str()
}

pub fn find_logical_line_start(grid &Grid, current int, topmost int) int {
	mut start := current
	for start > topmost {
		row := &grid.rows[grid_index(grid, start - 1)]
		if row.cells[grid.columns - 1].flags & cell_wrapline != cell_wrapline { break }
		start--
	}
	return start
}

pub fn row_to_string(row &Row) string {
	mut text := strings.new_builder(row.cells.len)
	for cell in row.cells { text.write_rune(cell.c) }
	return text.str()
}

fn rust_whitespace(character rune) bool {
	return (character >= 0x9 && character <= 0xd) || character == 0x20 || character == 0x85 || character == 0xa0 || character == 0x1680 || (character >= 0x2000 && character <= 0x200a) || character == 0x2028 || character == 0x2029 || character == 0x202f || character == 0x205f || character == 0x3000
}

pub fn process_line(line string) ?string {
	characters := line.runes()
	mut last := characters.len
	for last > 0 && rust_whitespace(characters[last - 1]) { last-- }
	if last == 0 { return none }
	return characters[..last].string()
}

/// Appends a stringified task summary to the terminal, after its output.
///
/// SAFETY: This function should only be called after terminal's PTY is no longer alive.
/// New text being added to the terminal here, uses "less public" APIs,
/// which are not maintaining the entire terminal state intact.
///
///
/// The library
///
/// * does not increment inner grid cursor's _lines_ on `input` calls
///   (but displaying the lines correctly and incrementing cursor's columns)
///
/// * ignores `\n` and \r` character input, requiring the `newline` call instead
///
/// * does not alter grid state after `newline` call
///   so its `bottommost_line` is always the same additions, and
///   the cursor's `point` is not updated to the new line and column values
///
/// * ??? there could be more consequences, and any further "proper" streaming from the PTY might bug and/or panic.
///   Still, subsequent `append_text_to_term` invocations are possible and display the contents correctly.
///
/// Despite the quirks, this is the simplest approach to appending text to the terminal: its alternative, `grid_mut` manipulations,
/// do not properly set the scrolling state and display odd text after appending; also those manipulations are more tedious and error-prone.
/// The function achieves proper display and scrolling capabilities, at a cost of grid state not properly synchronized.
/// This is enough for printing moderately-sized texts like task summaries, but might break or perform poorly for larger texts.
pub fn append_text_to_term(mut term Term, text_lines &[]string, api &NativeApi) {
	api.newline(mut term)
	term.grid.cursor = AlacPoint{ line: term.grid.cursor.line, column: 0 }
	for line in text_lines {
		for character in line.runes() { api.input(mut term, character) }
		api.newline(mut term)
		term.grid.cursor = AlacPoint{ line: term.grid.cursor.line, column: 0 }
	}
}

pub fn search_matches(term &Term, searcher Search, api &NativeApi) []Range {
	mut regex := searcher.into_alacritty()
	matches := all_search_matches(term, mut regex, api)
	mut ranges := []Range{cap: matches.len}
	for found in matches { ranges << range_from_alacritty(found) }
	return ranges
}

pub fn all_search_matches(term &Term, mut regex AlacrittySearch, api &NativeApi) []AlacRange {
	start := AlacPoint{ line: term.grid.topmost, column: 0 }
	end := AlacPoint{ line: bottommost_line(&term.grid), column: term.grid.columns - 1 }
	return api.regex_matches(term, mut regex, start, end, .right)
}
