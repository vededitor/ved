// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// editor.rs:5248.
pub fn (mut e Editor) clear(mut window EditorWindow, mut cx EditorContext) {
	e.editing_begin(mut window, mut cx)
	e.editing_select([Selection{ id: 0, start: e.buffer.anchor_before(0), end: e.buffer.anchor_after(e.buffer.text.len) }], false, mut cx)
	if !e.is_read_only() {
		e.editing_apply([TextEdit{ range: OffsetRange{ start: 0, end: e.buffer.text.len }, text: '' }], mut cx)
	}
	e.editing_end(mut window, mut cx)
}

// editor.rs:5255. Character movement uses UTF-8 byte boundaries. Display
// mappings retain the host's fold/wrap clipping while indentation uses buffer
// columns exactly as the Rust implementation does.
pub fn (mut e Editor) backspace(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	e.editing_begin(mut window, mut cx)
	e.editing_effect('select_autoclose_pair', map[string]string{}, mut cx)
	if cx.editing_host.has_autoclose_selections {
		e.selections = cx.editing_host.autoclose_selections.clone()
	}
	linked := e.editing_anchor_edits(cx.editing_host.linked_backspace_edits.clone())
	e.editing_effect('linked_edits_for_selections', {
		'text':        ''
		'expand_left': 'true'
	}, mut cx)
	mut points := e.editing_points()
	for mut selection in points {
		if selection.start == selection.end {
			head := selection.head()
			offset := e.buffer.point_to_offset(head)
			mut previous := e.buffer.offset_to_point(e.buffer.clip_offset(editing_saturating_sub(offset, 1), .left))
			display_point := e.display.to_display_point(previous, .left)
			previous = e.display.to_point(display_point, .left)
			indent := editing_indent(e.buffer.line(head.row))
			if head.column > 0 && head.column <= indent.len {
				language := e.editing_language_at(offset, &cx)
				step := if indent.tabs { 1 } else { editing_max(language.tab_size, 1) }
				indent_point := Point{ row: head.row, column: (head.column - 1) / step * step }
				if editing_point_less(indent_point, previous) { previous = indent_point }
			}
			selection.set_head(previous)
			selection.goal = SelectionGoal{}
		}
	}
	e.editing_select_points(points, true, mut cx)
	mut edits := []TextEdit{}
	for selection in e.selections {
		edits << TextEdit{ range: selection.offsets(&e.buffer), text: '' }
	}
	e.editing_apply(edits, mut cx)
	if linked.len > 0 { e.editing_apply_anchored(linked, mut cx) }
	e.editing_effect('refresh_edit_prediction', {
		'force':    'true'
		'debounce': 'false'
		'reason':   'buffer_edit'
	}, mut cx)
	e.editing_effect('refresh_linked_editing_ranges', map[string]string{}, mut cx)
	e.editing_end(mut window, mut cx)
}

// editor.rs:5313.
pub fn (mut e Editor) delete(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	e.editing_begin(mut window, mut cx)
	mut points := e.editing_points()
	for mut selection in points {
		if selection.start == selection.end {
			offset := e.buffer.point_to_offset(selection.head())
			point := e.buffer.offset_to_point(e.buffer.clip_offset(offset + 1, .right))
			selection.end = e.display.to_point(e.display.to_display_point(point, .right), .right)
			selection.reversed = true
			selection.goal = SelectionGoal{}
		}
	}
	e.editing_select_points(points, true, mut cx)
	linked := e.editing_anchor_edits(cx.editing_host.linked_edits.clone())
	e.editing_effect('linked_edits_for_selections', {
		'text': ''
	}, mut cx)
	mut edits := []TextEdit{}
	for selection in e.selections {
		edits << TextEdit{ range: selection.offsets(&e.buffer), text: '' }
	}
	e.editing_apply(edits, mut cx)
	if linked.len > 0 { e.editing_apply_anchored(linked, mut cx) }
	e.editing_effect('refresh_edit_prediction', {
		'force':    'true'
		'debounce': 'false'
		'reason':   'buffer_edit'
	}, mut cx)
	e.editing_effect('refresh_linked_editing_ranges', map[string]string{}, mut cx)
	e.editing_end(mut window, mut cx)
}

pub fn (mut e Editor) backtab(mut window EditorWindow, mut cx EditorContext) {
	if e.mode.kind == .single_line {
		e.editing_effect('propagate', map[string]string{}, mut cx)
		return
	}
	if e.move_to_prev_snippet_tabstop(mut window, mut cx) { return }
	e.outdent(mut window, mut cx)
}

pub fn (mut e Editor) next_snippet_tabstop(mut window EditorWindow, mut cx EditorContext) {
	if e.mode.kind == .single_line || !e.move_to_next_snippet_tabstop(mut window, mut cx) {
		e.editing_effect('propagate', map[string]string{}, mut cx)
	}
}

pub fn (mut e Editor) previous_snippet_tabstop(mut window EditorWindow, mut cx EditorContext) {
	if e.mode.kind == .single_line || !e.move_to_prev_snippet_tabstop(mut window, mut cx) {
		e.editing_effect('propagate', map[string]string{}, mut cx)
	}
}

// editor.rs:5563. The mutable point selection and edit accumulator correspond
// to disjoint Rust borrows. The return value carries prior edits on this row.
fn editing_indent_selection(mut selection EditingPointSelection, snapshot &BufferSnapshot, language EditingLanguage, mut edits []TextEdit, delta_for_start int) int {
	mut start_row := selection.start.row
	mut end_row := selection.end.row + 1
	if selection.end.column == 0 && selection.end.row > selection.start.row { end_row-- }
	if delta_for_start > 0 {
		start_row++
		selection.start.column += delta_for_start
		if selection.end.row == selection.start.row { selection.end.column += delta_for_start }
	}
	multiple_rows := start_row + 1 != end_row
	mut delta_for_end := 0
	tab_size := editing_max(language.tab_size, 1)
	for row in start_row .. end_row {
		indent := editing_indent(snapshot.line(row))
		mut delta := 1
		mut text := '\t'
		if !language.hard_tabs {
			delta = if indent.tabs {
				tab_size
			} else if delta_for_start > 0 {
				delta_for_start
			} else if multiple_rows {
				tab_size
			} else {
				tab_size - indent.len % tab_size
			}
			text = ' '.repeat(delta)
		}
		column := if multiple_rows || indent.len < selection.start.column {
			0
		} else {
			selection.start.column
		}
		offset := snapshot.point_to_offset(Point{ row: row, column: column })
		edits << TextEdit{ range: OffsetRange{ start: offset, end: offset }, text: text }
		if row == selection.start.row { selection.start.column += delta }
		if row == selection.end.row {
			selection.end.column += delta
			delta_for_end = delta
		}
	}
	return if selection.start.row == selection.end.row {
		delta_for_start + delta_for_end
	} else {
		delta_for_end
	}
}

// editor.rs:5388.
pub fn (mut e Editor) tab(mut window EditorWindow, mut cx EditorContext) {
	if e.mode.kind == .single_line {
		e.editing_effect('propagate', map[string]string{}, mut cx)
		return
	}
	if e.move_to_next_snippet_tabstop(mut window, mut cx) { return }
	if e.is_read_only() { return }
	mut selections := e.editing_points()
	mut any_in_whitespace := false
	for selection in selections {
		if selection.start == selection.end && selection.start.column < editing_indent(e.buffer.line(selection.start.row)).len {
			any_in_whitespace = true
			break
		}
	}
	mut edits := []TextEdit{}
	mut row_delta := 0
	mut previous_row := 0
	for mut selection in selections {
		if selection.start.row != previous_row { row_delta = 0 }
		previous_row = selection.end.row
		cursor := selection.head()
		offset := e.buffer.point_to_offset(cursor)
		language := e.editing_language_at(e.buffer.point_to_offset(selection.start), &cx)
		mut on_list_prefix := cx.editing_host.list_prefix_rows[cursor.row]
		if selection.start == selection.end && language.indent_list_on_tab {
			line := e.buffer.line(cursor.row)
			indent := editing_indent(line.clone())
			for prefix in language.unordered_list_prefixes {
				if line[indent.len..].starts_with(prefix) {
					on_list_prefix = true
					break
				}
			}
		}
		if selection.start != selection.end || on_list_prefix {
			row_delta = editing_indent_selection(mut selection, &e.buffer, language, mut edits, row_delta)
			continue
		}
		current := editing_indent(e.buffer.line(cursor.row))
		if suggested := cx.editing_host.suggested_indents[cursor.row] {
			if any_in_whitespace && cursor.column == current.len && current.len == suggested.len {
				continue
			}
			if cursor.column < suggested.len && cursor.column <= current.len && current.len <= suggested.len {
				selection.start = Point{ row: cursor.row, column: suggested.len }
				selection.end = selection.start
				if row_delta == 0 {
					start := e.buffer.point_to_offset(Point{ row: cursor.row, column: 0 })
					same_kind := suggested.tabs == current.tabs
					length := if same_kind { suggested.len - current.len } else { suggested.len }
					text := if suggested.tabs { '\t'.repeat(length) } else { ' '.repeat(length) }
					if !same_kind || length > 0 {
						edits << TextEdit{ range: OffsetRange{ start: start, end: if same_kind {
							start
						} else {
							start + current.len
						} }, text: text }
					}
					row_delta = suggested.len - current.len
				}
				continue
			}
			if cursor.column < current.len && current.len > suggested.len {
				selection.start = Point{ row: cursor.row, column: current.len }
				selection.end = selection.start
				continue
			}
		}
		tab_size := editing_max(language.tab_size, 1)
		mut width := 1
		mut text := '\t'
		if !language.hard_tabs {
			mut column_modulo := row_delta % tab_size
			line := e.buffer.line(cursor.row)
			for ch in line[..editing_min(cursor.column, line.len)].runes() {
				column_modulo = if ch == `\t` { 0 } else { (column_modulo + 1) % tab_size }
			}
			width = tab_size - column_modulo
			text = ' '.repeat(width)
		}
		selection.start = Point{ row: cursor.row, column: cursor.column + row_delta + width }
		selection.end = selection.start
		edits << TextEdit{ range: OffsetRange{ start: offset, end: offset }, text: text }
		row_delta += width
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select_points(selections, true, mut cx)
	e.editing_effect('refresh_edit_prediction', {
		'force':    'true'
		'debounce': 'false'
		'reason':   'buffer_edit'
	}, mut cx)
	e.editing_end(mut window, mut cx)
}

// editor.rs:5532.
pub fn (mut e Editor) indent(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	if e.mode.kind == .single_line {
		e.editing_effect('propagate', map[string]string{}, mut cx)
		return
	}
	mut selections := e.editing_points()
	mut edits := []TextEdit{}
	mut previous_row := 0
	mut row_delta := 0
	for mut selection in selections {
		if selection.start.row != previous_row { row_delta = 0 }
		previous_row = selection.end.row
		language := e.editing_language_at(e.buffer.point_to_offset(selection.start), &cx)
		row_delta = editing_indent_selection(mut selection, &e.buffer, language, mut edits, row_delta)
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select_points(selections, true, mut cx)
	e.editing_end(mut window, mut cx)
}

// editor.rs:5645.
pub fn (mut e Editor) outdent(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	if e.mode.kind == .single_line {
		e.editing_effect('propagate', map[string]string{}, mut cx)
		return
	}
	mut edits := []TextEdit{}
	mut last_row := -1
	for selection in e.editing_points() {
		rows := e.editing_rows(selection, false)
		multiple := rows.end - rows.start > 1
		for row in rows.start .. rows.end {
			if row == last_row { continue }
			indent := editing_indent(e.buffer.line(row))
			if indent.len == 0 { continue }
			language := e.editing_language_at(e.buffer.point_to_offset(Point{ row: row, column: 0 }), &cx)
			tab_size := editing_max(language.tab_size, 1)
			length := if indent.tabs {
				1
			} else if indent.len % tab_size == 0 {
				tab_size
			} else {
				indent.len % tab_size
			}
			column := if multiple || length > selection.start.column || indent.len < selection.start.column {
				0
			} else {
				selection.start.column - length
			}
			start := e.buffer.point_to_offset(Point{ row: row, column: column })
			edits << TextEdit{ range: OffsetRange{ start: start, end: start + length }, text: '' }
			last_row = row
		}
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	selections := e.selections.clone()
	e.editing_select(selections, true, mut cx)
	e.editing_end(mut window, mut cx)
}

// editor.rs:5713. Computing language-specific indentation belongs to
// MultiBuffer::autoindent_ranges; the host returns its concrete edit batch.
pub fn (mut e Editor) autoindent(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	if e.mode.kind == .single_line {
		e.editing_effect('propagate', map[string]string{}, mut cx)
		return
	}
	mut ranges := []OffsetRange{}
	for selection in e.selections { ranges << selection.offsets(&e.buffer) }
	cx.request(EditorRequest{ editor_id: e.id, kind: 'buffer_autoindent_ranges', offset_ranges: ranges })
	e.editing_begin(mut window, mut cx)
	edits := cx.editing_host.autoindent_edits.clone()
	e.editing_apply(edits, mut cx)
	selections := e.selections.clone()
	e.editing_select(selections, true, mut cx)
	e.editing_end(mut window, mut cx)
}

fn (e &Editor) editing_anchor_edits(edits []TextEdit) []EditingAnchoredEdit {
	mut result := []EditingAnchoredEdit{}
	for edit in edits {
		result << EditingAnchoredEdit{ range: AnchorRange{ start: e.buffer.anchor_before(edit.range.start), end: e.buffer.anchor_after(edit.range.end) }, text: edit.text }
	}
	return result
}

fn (mut e Editor) editing_apply_anchored(anchored []EditingAnchoredEdit, mut cx EditorContext) {
	mut edits := []TextEdit{}
	for edit in anchored {
		edits << TextEdit{ range: OffsetRange{ start: e.buffer.resolve_anchor(edit.range.start), end: e.buffer.resolve_anchor(edit.range.end) }, text: edit.text }
	}
	e.editing_apply(edits, mut cx)
}
