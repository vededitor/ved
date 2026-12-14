// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import strings
import modules.text.textbuffer as tb

struct LineRows implements Copy {
	first int
	last  int
}

enum LineOrder {
	alphabetical
	case_insensitive
	by_length
	reversed
}

struct LineLength implements Copy {
	index  int
	length int
}

struct FoldedLineKey implements Owned {
	index int
	text  string
}

struct RetainedLine implements Copy {
	row    int
	offset int
}

fn (d &Document) selected_rows() LineRows {
	return d.rows_for_range(d.selection_range())
}

// A selection ending at column zero leaves that final line untouched.
fn (d &Document) rows_for_range(range SelectionRange) LineRows {
	first := d.position(range.start).row
	mut last := d.position(range.end).row
	if last > first && range.end == d.line_start(last) { last-- }
	return LineRows{ first: first, last: last }
}

pub fn (mut d Document) select_lines() {
	if d.has_other_selections() {
		mut expanded := []SelectionState{cap: d.selection_count()}
		for selection in d.selections() {
			expanded << d.expand_to_lines(selection)
		}
		d.select_ranges(&expanded)
		return
	}
	line := d.expand_to_lines(SelectionState{ anchor: d.anchor, cursor: d.cursor })
	d.select_range(line.anchor, line.cursor)
}

fn (d &Document) expand_to_lines(selection SelectionState) SelectionState {
	range := selection.range()
	rows := d.rows_for_range(range)
	mut start := d.line_start(rows.first)
	mut end := d.line_start(rows.last + 1)
	backwards := selection.cursor < selection.anchor
	if start < end && range.start == start && range.end == end {
		if backwards {
			start = d.line_start(rows.first - 1)
		} else {
			end = d.line_start(rows.last + 2)
		}
	}
	if backwards { start, end = end, start }
	return SelectionState{ anchor: start, cursor: end, id: selection.id }
}

pub fn (mut d Document) paste_above_line(text &string) ! {
	if text.len == 0 { return }
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(text)!
	mut lines := tb.normalize_text(text)
	if !lines.ends_with('\n') {
		lines += '\n'
	}
	if d.has_other_selections() {
		defer { drop_owned(lines) }
		d.paste_above_selections(&lines)
		return
	}
	row := d.position(d.selection_range().start).row
	start := d.line_start(row)
	d.apply_edits_preserving_selection([tb.TextEdit{
		range: tb.Range[int]{ start: start, end: start }
		text: lines
	}])
}

fn (mut d Document) paste_above_selections(lines &string) {
	all := d.selections()
	mut edits := []tb.TextEdit{}
	for selection in all {
		start := d.line_start(d.position(selection.range().start).row)
		if edits.len > 0 && edits.last().range.start == start { continue }
		edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: start }, text: lines.clone() }
	}

	// Selections and insertions are in document order. An insertion exactly
	// at the far end of a nonempty selection belongs to the following line.
	mut shifted := []SelectionState{cap: all.len}
	mut index := 0
	for selection in all {
		range := selection.range()
		for index < edits.len && edits[index].range.start <= range.start { index++ }
		start := range.start + index * lines.len
		for index < edits.len && edits[index].range.start < range.end { index++ }
		end := range.end + index * lines.len
		backward := selection.cursor < selection.anchor
		shifted << SelectionState{
			anchor: if backward { end } else { start }
			cursor: if backward { start } else { end }
			id: selection.id
		}
	}
	d.break_undo_group()
	d.apply_multi_edits(edits, &shifted, true)
	d.break_undo_group()
}

pub fn (mut d Document) delete_lines() ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	following := rows.last + 1
	mut start := d.line_start(rows.first)
	end := d.line_start(following)
	column := d.position(d.cursor).column
	cursor := if following < d.line_count() {
		d.offset_at(following, column) - (end - start)
	} else if rows.first > 0 {
		// When deleting through EOF, remove the preceding separator.
		start--
		d.offset_at(rows.first - 1, column)
	} else {
		0
	}
	if start == end { return }
	edits := [tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: ''.to_owned() }]
	d.apply_separate_edits(edits, SelectionState{ anchor: cursor, cursor: cursor })
}

pub fn (mut d Document) join_lines() ! {
	mut highlights := SyntaxHighlights{}
	defer { drop_owned(highlights) }
	d.join_lines_with_highlights(mut highlights)!
}

pub fn (mut d Document) join_lines_with_highlights(mut highlights SyntaxHighlights) ! {
	d.join_lines_impl(mut highlights, true)!
}

pub fn (mut d Document) join_lines_without_spaces(mut highlights SyntaxHighlights) ! {
	d.join_lines_impl(mut highlights, false)!
}

fn (mut d Document) join_lines_impl(mut highlights SyntaxHighlights, insert_whitespace bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	last := imin(d.last_content_row(), imax(rows.first + 1, rows.last))
	if last <= rows.first { return }
	highlights.prepare(&d, last + 1)
	text := &d.buffer.snapshot_value.visible_text
	mut marker := highlights.line_comment_for_join(text, rows.first, d.line_start(rows.first)).marker
	mut edits := []tb.TextEdit{cap: last - rows.first}
	first_end := d.line_end(rows.first)
	mut needs_space := insert_whitespace && d.needs_join_separator(d.line_start(rows.first), first_end)
	mut shift := 0
	mut cursor := 0
	for row in rows.first .. last {
		start := d.line_end(row)
		mut end := d.line_indentation(row + 1).end
		next_end := d.line_end(row + 1)
		next_comment := highlights.line_comment_for_join(text, row + 1, d.line_start(row + 1))
		if marker !in [.none, .decorative] && next_comment.marker == marker && next_comment.start == end {
			end = next_comment.body_start
		}
		if marker == .none { marker = next_comment.marker }
		separator := if end < next_end && needs_space { ' '.to_owned() } else { ''.to_owned() }
		cursor = start + shift
		shift += separator.len - (end - start)
		edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: separator }
		if insert_whitespace && end < next_end { needs_space = d.needs_join_separator(end, next_end) }
	}
	d.apply_separate_edits(edits, SelectionState{ anchor: cursor, cursor: cursor })
}

fn (d &Document) needs_join_separator(start int, end int) bool {
	if end <= start { return false }
	last := d.buffer.snapshot_value.visible_text[end - 1]
	return last != ` ` && last != `\t`
}

// A final newline creates an empty row at EOF. Keep the terminator when
// moving or joining the lines before it.
fn (d &Document) last_content_row() int {
	row := d.line_count() - 1
	return if row > 0 && d.line_start(row) == d.len() { row - 1 } else { row }
}

fn (d &Document) selected_or_all_rows() LineRows {
	return if d.has_selection() { d.selected_rows() } else { LineRows{ last: d.last_content_row() } }
}

pub fn (mut d Document) remove_blank_lines() ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_or_all_rows()
	mut edits := []tb.TextEdit{}
	mut row := rows.first
	for row <= rows.last {
		if !d.is_blank_line(row) {
			row++
			continue
		}
		first := row
		row++
		for row <= rows.last && d.is_blank_line(row) { row++ }
		mut start := d.line_start(first)
		end := d.line_start(row)
		// An unterminated final row has no separator after it.
		if row == d.line_count() && first > 0 { start-- }
		if start < end {
			edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: end } }
		}
	}
	d.apply_edits_preserving_selection(edits)
}

pub fn (mut d Document) trim_trailing_whitespace() ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_or_all_rows()
	mut edits := []tb.TextEdit{}
	for row in rows.first .. rows.last + 1 {
		line_start := d.line_start(row)
		end := d.line_end(row)
		mut start := end
		for start > line_start && d.buffer.snapshot_value.visible_text[start - 1] in [` `, `\t`] {
			start--
		}
		if start < end {
			edits << tb.TextEdit{ range: tb.Range[int]{ start: start, end: end } }
		}
	}
	d.apply_edits_preserving_selection(edits)
}

pub fn (mut d Document) ensure_final_newline() ! {
	if d.read_only { return error('The document is read-only.') }
	text := &d.buffer.snapshot_value.visible_text
	if text.len == 0 { return }
	mut end := text.len
	for end > 0 && (*text)[end - 1] in [u8(9), 10, 11, 12, 13, 32] { end-- }
	// Leave the first terminating newline in place when only its suffix needs trimming.
	keep_newline := end < text.len && (*text)[end] == `\n`
	start := if keep_newline { end + 1 } else { end }
	if keep_newline && start == text.len { return }
	d.apply_edits_preserving_selection([tb.TextEdit{
		range: tb.Range[int]{ start: start, end: text.len }
		text: if keep_newline { ''.to_owned() } else { '\n'.to_owned() }
	}])
}

pub fn (mut d Document) sort_lines() ! {
	d.reorder_lines(.alphabetical)!
}

pub fn (mut d Document) sort_lines_case_insensitive() ! {
	d.reorder_lines(.case_insensitive)!
}

pub fn (mut d Document) sort_lines_by_length() ! {
	d.reorder_lines(.by_length)!
}

pub fn (mut d Document) reverse_lines() ! {
	d.reorder_lines(.reversed)!
}

fn (mut d Document) reorder_lines(order LineOrder) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_or_all_rows()
	if rows.first >= rows.last { return }
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	original := d.text_range(start, end)
	defer { drop_owned(original) }
	mut lines := original.split('\n')
	match order {
		.alphabetical { lines.sort() }
		.case_insensitive { lines = lines_sorted_by_folded_text(lines) }
		.by_length { lines = lines_sorted_by_length(lines) }
		.reversed { lines.reverse_in_place() }
	}
	defer { drop_owned(lines) }
	cursor := d.cursor_after_reordering(rows, &lines)
	d.replace_line_block(rows, lines.join('\n'), cursor)
}

fn lines_sorted_by_folded_text(lines []string) []string {
	defer { drop_owned(lines) }
	mut keys := []FoldedLineKey{cap: lines.len}
	defer { drop_owned(keys) }
	for index in 0 .. lines.len {
		keys << FoldedLineKey{ index: index, text: fold_case(&lines[index]) }
	}
	keys.sort_with_compare(fn (a &FoldedLineKey, b &FoldedLineKey) int {
		comparison := compare_strings(&a.text, &b.text)
		if comparison != 0 { return comparison }
		return a.index - b.index
	})
	mut sorted := []string{cap: lines.len}
	for index in 0 .. keys.len { sorted << lines[keys[index].index].clone() }
	return sorted
}

fn lines_sorted_by_length(lines []string) []string {
	defer { drop_owned(lines) }
	mut lengths := []LineLength{cap: lines.len}
	defer { drop_owned(lengths) }
	for index, line in lines {
		lengths << LineLength{ index: index, length: line.len_utf8() }
	}
	lengths.sort_with_compare(fn (a &LineLength, b &LineLength) int {
		if a.length != b.length { return a.length - b.length }
		return a.index - b.index
	})
	mut sorted := []string{cap: lines.len}
	for entry in lengths { sorted << lines[entry.index].clone() }
	return sorted
}

fn (d &Document) cursor_after_reordering(rows LineRows, lines &[]string) int {
	if d.has_selection() { return d.cursor }
	position := d.position(d.cursor)
	if position.row > rows.last { return d.cursor }
	row := position.row - rows.first
	mut cursor := d.line_start(rows.first)
	for previous in 0 .. row {
		cursor += lines[previous].len + 1
	}
	line := lines[row].clone()
	defer { drop_owned(line) }
	mut column := 0
	for _ in 0 .. position.column {
		if column >= line.len { break }
		column = next_scalar(&line, column)
	}
	return cursor + column
}

pub fn (mut d Document) remove_duplicate_lines() ! {
	d.remove_duplicate_lines_matching(false)!
}

pub fn (mut d Document) remove_duplicate_lines_case_insensitive() ! {
	d.remove_duplicate_lines_matching(true)!
}

fn (mut d Document) remove_duplicate_lines_matching(ignore_case bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_or_all_rows()
	if rows.first >= rows.last { return }
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	caret := d.position(d.cursor)
	mut cursor := d.cursor
	mut retained_lines := map[string]RetainedLine{}
	defer { drop_owned(retained_lines) }
	mut unique := strings.new_builder(end - start)
	defer { drop_owned(unique) }
	for row in rows.first .. rows.last + 1 {
		line := d.line(row)
		defer { drop_owned(line) }
		folded := if ignore_case { fold_case(&line) } else { ''.to_owned() }
		defer { drop_owned(folded) }
		key := if ignore_case { &folded } else { &line }
		retained := retained_lines[*key] or {
			if retained_lines.len > 0 { unique.write_u8(`\n`) }
			first := RetainedLine{ row: row, offset: unique.len }
			unique.write_string(line)
			retained_lines[*key] = first
			first
		}
		if row == caret.row {
			column := d.offset_at(retained.row, caret.column) - d.line_start(retained.row)
			cursor = start + retained.offset + column
		}
	}
	if caret.row > rows.last {
		cursor += unique.len - (end - start)
	}
	d.replace_line_block(rows, unique.str(), cursor)
}

fn (mut d Document) replace_line_block(rows LineRows, text string, cursor int) {
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	if d.buffer.snapshot_value.visible_text[start..end] == text {
		drop_owned(text)
		return
	}
	selection_end := d.line_start(rows.last + 1) + text.len - (end - start)
	selection := if d.cursor < d.anchor {
		SelectionState{ anchor: selection_end, cursor: start }
	} else if d.cursor > d.anchor {
		SelectionState{ anchor: start, cursor: selection_end }
	} else {
		SelectionState{ anchor: cursor, cursor: cursor }
	}
	d.apply_separate_edits([tb.TextEdit{
		range: tb.Range[int]{ start: start, end: end }
		text: text
	}], selection)
}

pub fn (mut d Document) duplicate_selection() ! {
	if d.has_other_selections() {
		if d.read_only { return error('The document is read-only.') }
		d.duplicate_selections()
		return
	}
	if !d.has_selection() {
		d.duplicate_lines(true)!
		return
	}
	end := d.selection_range().end
	d.copy_selected_text(end)!
}

// Insert copies in document order. For each row, duplicate explicit
// selections first, then the original line once for any empty carets.
fn (mut d Document) duplicate_selections() {
	all := d.selections()
	mut edits := []tb.TextEdit{}
	mut after := []SelectionState{cap: all.len}
	mut shift := 0
	mut first := 0
	for first < all.len {
		row := d.position(all[first].range().end).row
		end := d.line_end(row)
		mut next := first
		mut copy_line := false
		for next < all.len && all[next].range().end <= end {
			selection := all[next]
			next++
			range := selection.range()
			if range.start == range.end {
				copy_line = true
				continue
			}
			edits << tb.TextEdit{
				range: tb.Range[int]{ start: range.end, end: range.end }
				text: d.text_range(range.start, range.end)
			}
			shift += range.end - range.start
			after << SelectionState{ anchor: selection.anchor + shift, cursor: selection.cursor + shift, id: selection.id }
		}
		if copy_line {
			edits << tb.TextEdit{ range: tb.Range[int]{ start: end, end: end }, text: '\n' + d.line(row) }
			shift += end - d.line_start(row) + 1
			for i in first .. next {
				selection := all[i]
				if selection.anchor != selection.cursor { continue }
				cursor := selection.cursor + shift
				after << SelectionState{ anchor: cursor, cursor: cursor, id: selection.id }
			}
		}
		first = next
	}
	d.break_undo_group()
	d.apply_multi_edits(edits, &after, true)
	d.break_undo_group()
}

pub fn (mut d Document) duplicate_lines(down bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	block := d.buffer.snapshot_value.visible_text[start..end]
	if down {
		d.apply_edit_shifting_selection(end, end, '\n' + block, end - start + 1)
	} else {
		d.apply_edit_shifting_selection(start, start, block + '\n', 0)
	}
}

pub fn (mut d Document) move_lines(down bool) ! {
	if d.read_only { return error('The document is read-only.') }
	rows := d.selected_rows()
	last_movable := d.last_content_row()
	if rows.last > last_movable || (down && rows.last == last_movable)
		|| (!down && rows.first == 0) {
		return
	}
	start := d.line_start(rows.first)
	end := d.line_end(rows.last)
	block := d.buffer.snapshot_value.visible_text[start..end]
	if down {
		next := rows.last + 1
		line := d.line(next)
		shift := line.len + 1
		d.apply_edit_shifting_selection(start, d.line_end(next), line + '\n' + block, shift)
	} else {
		previous := rows.first - 1
		destination := d.line_start(previous)
		line := d.line(previous)
		d.apply_edit_shifting_selection(destination, end, block + '\n' + line, destination - start)
	}
}

fn (mut d Document) apply_edit_shifting_selection(start int, end int, text string, shift int) {
	length := d.len() - (end - start) + text.len
	// Moving a selection to an unterminated last line can remove the final
	// separator from the selection. Clamp its endpoint to the new EOF.
	selection := SelectionState{
		anchor: imin(length, d.anchor + shift)
		cursor: imin(length, d.cursor + shift)
	}
	if d.buffer.snapshot_value.visible_text[start..end] == text {
		d.select_range(selection.anchor, selection.cursor)
		return
	}
	edits := [tb.TextEdit{ range: tb.Range[int]{ start: start, end: end }, text: text }]
	d.apply_separate_edits(edits, selection)
}
