// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

struct InsertedMarkers implements Copy {
	id         u64
	prefix_len int
	suffix_len int
	was_empty  bool
	suffix_row int
}

struct InsertedSuffix implements Copy {
	row int
	len int
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.toggle_block_comments
// input.rs:L1256 — translated comment
// Collect full lines spanning the selection as the search region
// input.rs:L1276 — translated comment
// Find rightmost /* at or before the selection end
// input.rs:L1283 — translated comment
// Find the first */ after that /*
// input.rs:L1291 — translated comment
// Case 1: /* ... */ surrounds the selection
// input.rs:L1296 — translated comment
// Case 2: selection contains /* ... */ (only whitespace padding)
// input.rs:L1327 — translated comment
// Also remove the space after /* and before */
// END TRANSLATED INPUT COMMENTS Editor.toggle_block_comments
pub fn (mut e Editor) toggle_block_comments() ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	mut edits := []Edit{}
	mut inserted := []InsertedMarkers{}
	for selection in e.selections {
		start_point := e.snapshot.point(selection.start)
		end_point := e.snapshot.point(selection.end)
		language := e.snapshot.language_at(selection.start) or { continue }
		block := language.block_comment or { continue }
		prefix := trim_end_ws(&block.start)
		suffix := trim_start_ws(&block.end)
		if prefix.len == 0 || suffix.len == 0 { return error('empty block-comment delimiter') }
		// Search complete lines spanning the selection.
		region_start := e.snapshot.line_start(start_point.row)
		region_end := e.snapshot.line_end(end_point.row)
		region := e.snapshot.text[region_start..region_end]
		start_byte := selection.start - region_start
		end_byte := selection.end - region_start
		mut commented := false
		mut prefix_range := Range{selection.start, selection.start}
		mut suffix_range := Range{selection.end, selection.end}
		// The rightmost opener before the selection end pairs with its first closer.
		if prefix_pos := region[..min(end_byte, region.len)].last_index(prefix) {
			after_prefix := prefix_pos + prefix.len
			if relative_suffix := region[after_prefix..].index(suffix) {
				suffix_pos := relative_suffix + after_prefix
				suffix_end := suffix_pos + suffix.len
				surrounds := prefix_pos <= start_byte && suffix_end >= end_byte && start_byte < suffix_end
				mut contains := false
				if start_byte <= prefix_pos && suffix_end <= end_byte {
					before := region[start_byte..prefix_pos]
					after := region[suffix_end..end_byte]
					contains = byte_whitespace(&before) && byte_whitespace(&after)
				}
				// Either markers surround the selection, or it contains the markers
				// with only ASCII whitespace outside them.
				if surrounds || contains {
					commented = true
					prefix_range = Range{region_start + prefix_pos, region_start + after_prefix}
					suffix_range = Range{region_start + suffix_pos, region_start + suffix_end}
				}
			}
		}
		if commented {
			// Remove the optional single spaces immediately inside the markers.
			if prefix_range.end < e.snapshot.text.len && e.snapshot.text[prefix_range.end] == ` ` {
				prefix_range.end++
			}
			if e.snapshot.point(suffix_range.start).column > 0 && e.snapshot.text[suffix_range.start - 1] == ` ` {
				suffix_range.start--
			}
			edits << Edit{ range: prefix_range, text: text('') }
			edits << Edit{ range: suffix_range, text: text('') }
		} else {
			opening := if block.start.ends_with(' ') {
				block.start.clone()
			} else {
				block.start + ' '
			}
			closing := if block.end.starts_with(' ') { block.end.clone() } else { ' ' + block.end }
			edits << Edit{ range: Range{selection.start, selection.start}, text: text(opening.clone()) }
			edits << Edit{ range: Range{selection.end, selection.end}, text: text(closing.clone()) }
			inserted << InsertedMarkers{selection.id, opening.len, closing.len, selection.is_empty(), end_point.row}
		}
	}
	_ := e.apply(edits, []Anchor{}, .disabled, false)!
	mut selections := e.selections.clone()
	for mut selection in selections {
		for marker in inserted {
			if marker.id != selection.id { continue }
			mut start := e.snapshot.point(selection.start)
			mut end := e.snapshot.point(selection.end)
			if marker.was_empty {
				start.column = max(0, start.column - marker.prefix_len - marker.suffix_len)
			} else {
				start.column = max(0, start.column - marker.prefix_len)
				if end.row == marker.suffix_row { end.column += marker.suffix_len }
			}
			selection.start = e.snapshot.offset(start)
			selection.end = e.snapshot.offset(end)
			break
		}
	}
	e.select(selections, true, true)!
}

// BEGIN TRANSLATED INPUT COMMENTS comment_prefix_range
// input.rs:L1449 — translated comment
// If this line currently begins with the line comment prefix, then record
// input.rs:L1450 — translated comment
// the range containing the prefix.
// input.rs:L1456 — translated comment
// Include any whitespace that matches the comment prefix.
// END TRANSLATED INPUT COMMENTS comment_prefix_range
pub fn comment_prefix_range(snapshot &Snapshot, row int, prefix &string, whitespace &string, ignore_indent bool) Range {
	column := if ignore_indent { 0 } else { snapshot.indent(row).len }
	start := snapshot.line_start(row) + column
	return Range{ start, line_comment_end(&snapshot.text, start, prefix, whitespace) }
}

// Match the marker at a known offset so callers with a line index can reuse the
// rule without constructing a multibuffer snapshot.
pub fn line_comment_end(text &string, start int, prefix &string, whitespace &string) int {
	if start < 0 || start > text.len || prefix.len > text.len - start { return start }
	for i in 0 .. prefix.len {
		if (*text)[start + i] != (*prefix)[i] { return start }
	}
	mut end := start + prefix.len
	// Match and remove only whitespace actually present after the prefix.
	for i in 0 .. whitespace.len {
		if end >= text.len || (*text)[end] != (*whitespace)[i] { break }
		end++
	}
	return end
}

// BEGIN TRANSLATED INPUT COMMENTS comment_suffix_range
// input.rs:L1494 — translated comment
// If this line currently begins with the line comment prefix, then record
// input.rs:L1495 — translated comment
// the range containing the prefix.
// END TRANSLATED INPUT COMMENTS comment_suffix_range
pub fn comment_suffix_range(snapshot &Snapshot, row int, suffix &string, has_leading_space bool) Range {
	end := snapshot.line_end(row)
	start := max(snapshot.line_start(row), end - suffix.len)
	if snapshot.contains_at(start, suffix) && start + suffix.len == end {
		space := if start > snapshot.line_start(row) && has_leading_space && snapshot.text[start - 1] == ` ` {
			1
		} else {
			0
		}
		return Range{start - space, end}
	}
	return Range{end, end}
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.toggle_comments
// input.rs:L1504 — translated comment
// TODO: Handle selections that cross excerpts
// input.rs:L1519 — translated comment
// If multiple selections contain a given row, avoid processing that
// input.rs:L1520 — translated comment
// row more than once.
// input.rs:L1537 — translated comment
// If the language has line comments, toggle those.
// input.rs:L1540 — translated comment
// If ignore_indent is set, trim spaces from the right side of all full_comment_prefixes
// input.rs:L1582 — translated comment
// Blank rows are left out of the tally. They never carry a marker,
// input.rs:L1583 — translated comment
// so counting them would make a commented block that contains one
// input.rs:L1584 — translated comment
// look uncommented, and it could then never be uncommented. VS Code
// input.rs:L1585 — translated comment
// and IntelliJ exclude them here for the same reason.
// input.rs:L1586 — translated comment
// Without this, commenting a block with an empty line in between,
// input.rs:L1587 — translated comment
// and then changing the action parameter of
// input.rs:L1588 — translated comment
// ToggleComments with `comment_empty_lines: true` would add comment to the block,
// input.rs:L1589 — translated comment
// even though it should be uncommented
// input.rs:L1601 — translated comment
// Remove markers only when at least one row was counted as commented
// input.rs:L1602 — translated comment
// and none were counted as uncommented.
// input.rs:L1666 — translated comment
// Adjust selections so that they end before any comment suffixes that
// input.rs:L1667 — translated comment
// were inserted.
// END TRANSLATED INPUT COMMENTS Editor.toggle_comments
pub fn (mut e Editor) toggle_comments(action ToggleComments) ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	mut edits := []Edit{}
	mut last_row := -1
	mut suffixes := []InsertedSuffix{}
	// TODO upstream: fully support selections crossing excerpts.
	for selection in e.selections {
		start_point := e.snapshot.point(selection.start)
		end_point := e.snapshot.point(selection.end)
		indent := e.snapshot.indent(start_point.row)
		language := e.snapshot.language_at(e.snapshot.line_start(start_point.row) + indent.len) or { continue }
		// Avoid processing a row twice when multiple selections overlap it.
		start_row := start_point.row + if last_row == start_point.row { 1 } else { 0 }
		end_row := end_point.row - if end_point.row > start_point.row && end_point.column == 0 {
			1
		} else {
			0
		}
		last_row = end_row
		if start_row > end_row { continue }
		mut prefixes := []string{}
		for prefix in language.line_comments {
			prefixes << if action.ignore_indent { trim_end_ws(&prefix) } else { prefix.clone() }
		}
		if prefixes.len > 0 {
			mut ranges := []Range{}
			mut commented := 0
			mut uncommented := 0
			for row in start_row .. end_row + 1 {
				blank := start_row < end_row && e.snapshot.is_line_blank(row)
				if !action.comment_empty_lines && blank { continue }
				mut best := Range{}
				mut found := false
				for prefix in prefixes {
					trimmed := prefix.trim_right(' ')
					whitespace := prefix[trimmed.len..]
					range := comment_prefix_range(&e.snapshot, row, &trimmed, &whitespace, action.ignore_indent)
					if !found || range.end - range.start >= best.end - best.start {
						best = range
						found = true
					}
				}
				// Blank rows do not enter the tally: otherwise an already commented
				// block containing an empty line could never be uncommented.
				if !blank {
					if best.is_empty() { uncommented++ } else { commented++ }
				}
				ranges << best
			}
			if uncommented == 0 && commented > 0 {
				// Remove markers only when every counted nonblank row is commented.
				for range in ranges { edits << Edit{ range: range, text: text('') } }
			} else {
				mut min_column := -1
				for range in ranges {
					column := e.snapshot.point(range.start).column
					if min_column < 0 || column < min_column { min_column = column }
				}
				for range in ranges {
					position := e.snapshot.line_start(e.snapshot.point(range.start).row) + max(0, min_column)
					edits << Edit{ range: Range{position, position}, text: text(prefixes[0].clone()) }
				}
			}
		} else if block := language.block_comment {
			prefix := block.start.trim_right(' ')
			whitespace := block.start[prefix.len..]
			suffix := block.end.trim_left(' ')
			opening := comment_prefix_range(&e.snapshot, start_row, &prefix, &whitespace, action.ignore_indent)
			closing := comment_suffix_range(&e.snapshot, end_row, &suffix, block.end.starts_with(' '))
			if opening.is_empty() || closing.is_empty() {
				edits << Edit{ range: Range{opening.start, opening.start}, text: text(block.start.clone()) }
				edits << Edit{ range: Range{closing.end, closing.end}, text: text(block.end.clone()) }
				suffixes << InsertedSuffix{end_row, block.end.len}
			} else {
				edits << Edit{ range: opening, text: text('') }
				edits << Edit{ range: closing, text: text('') }
			}
		}
	}
	_ := e.apply(edits, []Anchor{}, .disabled, false)!
	mut selections := e.selections.clone()
	mut suffix_index := 0
	for mut selection in selections {
		point := e.snapshot.point(selection.end)
		for suffix_index < suffixes.len {
			suffix := suffixes[suffix_index]
			if suffix.row < point.row {
				suffix_index++
				continue
			}
			if suffix.row == point.row && point.column == e.snapshot.line_len(point.row) {
				// Selection endpoints stay before newly inserted comment suffixes.
				if selection.is_empty() { selection.start -= suffix.len }
				selection.end -= suffix.len
			}
			break
		}
	}
	e.select(selections, true, true)!
	mut single_row := true
	mut selecting := false
	for i, selection in e.selections {
		if !selection.is_empty() { selecting = true }
		if i > 0 {
			a := e.snapshot.point(e.selections[i - 1].start)
			b := e.snapshot.point(selection.start)
			a_end := e.snapshot.point(e.selections[i - 1].end)
			b_end := e.snapshot.point(selection.end)
			if a.row != b.row || a_end.row != b_end.row || a.row != a_end.row { single_row = false }
		}
	}
	if action.advance_downwards && single_row && !selecting && !e.single_line {
		mut advanced := []Selection{}
		for selection in e.selections {
			point := e.snapshot.point(selection.head())
			cursor := e.snapshot.offset(Point{point.row + 1, point.column})
			goal := e.host.core.get().api.horizontal_position(e.host.core.get().id, cursor)!
			advanced << Selection{ id: selection.id, start: cursor, end: cursor, horizontal_goal: goal }
		}
		e.select(advanced, true, true)!
	}
}
