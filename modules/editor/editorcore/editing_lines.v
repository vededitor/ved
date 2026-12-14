// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// editor.rs:5739.
pub fn (mut e Editor) delete_line(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	selections := e.editing_points()
	mut edits := []TextEdit{}
	mut cursors := []Selection{}
	mut index := 0
	maximum := e.buffer.max_point()
	for index < selections.len {
		selection := selections[index]
		mut rows := e.editing_rows(selection, false)
		index++
		for index < selections.len && selections[index].start.row <= rows.end {
			rows.end = editing_max(rows.end, e.editing_rows(selections[index], false).end)
			index++
		}
		mut start := e.buffer.point_to_offset(Point{ row: rows.start, column: 0 })
		mut end := 0
		mut target_row := 0
		if maximum.row >= rows.end {
			end = e.buffer.point_to_offset(Point{ row: rows.end, column: 0 })
			target_row = rows.end
		} else {
			start = editing_saturating_sub(start, 1)
			end = e.buffer.text.len
			target_row = editing_saturating_sub(rows.start, 1)
		}
		x := cx.editing_host.cursor_x(&e.buffer, selection.head())
		point := Point{ row: target_row, column: cx.editing_host.column_for_x(&e.buffer, target_row, x) }
		anchor := e.buffer.anchor_after(e.buffer.point_to_offset(point))
		cursors << Selection{ id: selection.id, start: anchor, end: anchor, goal: SelectionGoal{} }
		edits << TextEdit{ range: OffsetRange{ start: start, end: end }, text: '' }
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select(cursors, true, mut cx)
	e.editing_end(mut window, mut cx)
}

// editor.rs:5828. Row ranges have inclusive join endpoints; multiple cursors
// on a row therefore do not remove the same newline twice.
pub fn (mut e Editor) join_lines_impl(insert_whitespace bool, mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	mut ranges := []RowRange{}
	for selection in e.editing_points() {
		start := selection.start.row
		end := if selection.start.row == selection.end.row {
			start + 1
		} else if selection.end.column == 0 {
			if selection.end.row == start + 1 { selection.end.row } else { selection.end.row - 1 }
		} else {
			selection.end.row
		}
		if ranges.len > 0 && start <= ranges.last().end {
			ranges[ranges.len - 1].end = editing_max(end, ranges.last().end)
		} else {
			ranges << RowRange{ start: start, end: end }
		}
	}
	mut cursors := []Selection{}
	for i, range in ranges {
		row := editing_saturating_sub(range.end, 1)
		anchor := e.buffer.anchor_before(e.buffer.point_to_offset(Point{ row: row, column: e.buffer.line_len(row) }))
		cursors << Selection{ id: u64(i), start: anchor, end: anchor }
	}
	mut edits := []TextEdit{}
	for range in ranges.reverse() {
		for row := range.end - 1; row >= range.start; row-- {
			if row >= e.buffer.max_point().row { continue }
			next_line := e.buffer.line(row + 1)
			indent := editing_indent(next_line.clone())
			mut join_start := indent.len
			language := e.editing_language_at(e.buffer.point_to_offset(Point{ row: row + 1, column: indent.len }), &cx)
			content := next_line[indent.len..]
			if content.len > 0 {
				mut prefixes := []string{}
				mut unordered := []bool{}
				for prefix in language.line_comments {
					prefixes << prefix
					unordered << false
				}
				if language.comment_scope {
					if language.block_comment_start.len > 0 && (language.block_comment_end.len == 0 || !content.starts_with(language.block_comment_end)) {
						prefixes << language.block_comment_start
						unordered << false
					}
					if language.doc_comment_prefix.len > 0 && (language.doc_comment_end.len == 0 || !content.starts_with(language.doc_comment_end)) {
						prefixes << language.doc_comment_prefix
						unordered << false
					}
				}
				for prefix in language.unordered_list_prefixes {
					prefixes << prefix
					unordered << true
				}
				mut prefix_length := 0
				for index, prefix in prefixes {
					trimmed := editing_trim_end(prefix.clone())
					full_match := content.starts_with(prefix)
					if full_match || (!unordered[index] && content.starts_with(trimmed)) || content == trimmed {
						prefix_length = editing_max(prefix_length, if full_match {
							prefix.len
						} else {
							trimmed.len
						})
					}
				}
				join_start += prefix_length
			}
			start := e.buffer.point_to_offset(Point{ row: row, column: e.buffer.line_len(row) })
			end := e.buffer.point_to_offset(Point{ row: row + 1, column: join_start })
			text := if next_line.len > join_start && insert_whitespace { ' ' } else { '' }
			edits << TextEdit{ range: OffsetRange{ start: start, end: end }, text: text }
		}
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select(cursors, true, mut cx)
	e.editing_end(mut window, mut cx)
}

pub fn (mut e Editor) join_lines(mut window EditorWindow, mut cx EditorContext) {
	e.join_lines_impl(true, mut window, mut cx)
}

pub fn (mut e Editor) rotate_selections_forward(mut window EditorWindow, mut cx EditorContext) {
	e.rotate_selections(false, mut window, mut cx)
}

pub fn (mut e Editor) rotate_selections_backward(mut window EditorWindow, mut cx EditorContext) {
	e.rotate_selections(true, mut window, mut cx)
}

// editor.rs:6841.
pub fn (mut e Editor) rotate_selections(reverse bool, mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() || e.selections.len < 2 { return }
	selections := e.selections.clone()
	mut any_nonempty := false
	for selection in selections {
		range := selection.offsets(&e.buffer)
		if range.start != range.end {
			any_nonempty = true
			break
		}
	}
	mut edits := []TextEdit{}
	mut updated := []EditingOffsetSelection{}
	if any_nonempty {
		mut texts := []string{}
		for selection in selections { texts << e.buffer.slice(selection.offsets(&e.buffer)) }
		mut delta := 0
		for i, selection in selections {
			range := selection.offsets(&e.buffer)
			text_index := if reverse {
				(i + 1) % texts.len
			} else {
				(i + texts.len - 1) % texts.len
			}
			text := texts[text_index].clone()
			start := range.start + delta
			updated << EditingOffsetSelection{ id: selection.id, range: OffsetRange{ start: start, end: start + text.len }, reversed: selection.reversed, goal: selection.goal }
			edits << TextEdit{ range: range, text: text.clone() }
			delta += text.len - (range.end - range.start)
		}
	} else {
		points := e.editing_points()
		mut rows := []int{}
		for selection in points {
			if rows.len == 0 || rows.last() != selection.start.row { rows << selection.start.row }
		}
		if rows.len < 2 { return }
		mut old_starts := []int{}
		mut texts := []string{}
		for row in rows {
			old_starts << e.buffer.point_to_offset(Point{ row: row, column: 0 })
			texts << e.buffer.line(row)
		}
		mut new_starts := []int{}
		mut delta := 0
		for i, row in rows {
			text_index := if reverse {
				(i + 1) % texts.len
			} else {
				(i + texts.len - 1) % texts.len
			}
			text := texts[text_index].clone()
			new_starts << old_starts[i] + delta
			edits << TextEdit{ range: OffsetRange{ start: old_starts[i], end: old_starts[i] + e.buffer.line_len(row) }, text: text.clone() }
			delta += text.len - texts[i].len
		}
		for selection in points {
			old_index := rows.index(selection.start.row)
			new_index := if reverse {
				(old_index + rows.len - 1) % rows.len
			} else {
				(old_index + 1) % rows.len
			}
			offset := new_starts[new_index] + selection.start.column
			updated << EditingOffsetSelection{ id: selection.id, range: OffsetRange{ start: offset, end: offset }, reversed: selection.reversed, goal: selection.goal }
		}
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select_offsets(updated, true, mut cx)
	e.editing_end(mut window, mut cx)
}

// editor.rs:7524. The drop anchor is captured before deleting a cut selection,
// preserving positions on either side of the source range.
pub fn (mut e Editor) move_selection_on_drop(selection Selection, target DisplayPoint, is_cut bool, mut window EditorWindow, mut cx EditorContext) {
	point := e.display.to_point(target, .left)
	offset := e.buffer.point_to_offset(point)
	range := selection.offsets(&e.buffer)
	text := e.buffer.slice(range)
	left := e.buffer.anchor_before(offset)
	right := e.buffer.anchor_after(offset)
	mut edits := []TextEdit{}
	if is_cut { edits << TextEdit{ range: range, text: '' } }
	edits << TextEdit{ range: OffsetRange{ start: offset, end: offset }, text: text }
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select([Selection{ id: selection.id, start: left, end: right }], true, mut cx)
	e.editing_end(mut window, mut cx)
}

pub fn (mut e Editor) clear_selection_drag_state() { e.editing.selection_dragging = false }

// editor.rs:7562.
pub fn (mut e Editor) duplicate(upwards bool, whole_lines bool, mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	selections := e.editing_points()
	mut edits := []TextEdit{}
	mut index := 0
	maximum := e.buffer.max_point()
	for index < selections.len {
		selection := selections[index]
		index++
		if whole_lines || selection.start == selection.end {
			mut rows := e.editing_rows(selection, false)
			for index < selections.len && selections[index].start.row < rows.end {
				rows.end = editing_max(rows.end, e.editing_rows(selections[index], false).end)
				index++
			}
			start := e.buffer.point_to_offset(Point{ row: rows.start, column: 0 })
			last_row := editing_saturating_sub(rows.end, 1)
			end := e.buffer.point_to_offset(Point{ row: last_row, column: e.buffer.line_len(last_row) })
			mut text := e.buffer.slice(OffsetRange{ start: start, end: end })
			mut insertion := start
			if upwards {
				if rows.end >= maximum.row && maximum.column > 0 && !text.ends_with('\n') {
					text = '\n' + text
					insertion = end
				} else {
					text += '\n'
				}
			} else {
				text += '\n'
			}
			edits << TextEdit{ range: OffsetRange{ start: insertion, end: insertion }, text: text }
		} else {
			start := e.buffer.point_to_offset(selection.start)
			end := e.buffer.point_to_offset(selection.end)
			edits << TextEdit{ range: OffsetRange{ start: end, end: end }, text: e.buffer.slice(OffsetRange{ start: start, end: end }) }
		}
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	if upwards && whole_lines {
		mut updated := e.editing_points()
		mut i := 0
		for i < updated.len {
			first := i
			mut rows := e.editing_rows(updated[i], false)
			i++
			for i < updated.len && updated[i].start.row < rows.end {
				rows.end = editing_max(rows.end, e.editing_rows(updated[i], false).end)
				i++
			}
			delta := rows.end - rows.start
			for j in first .. i {
				updated[j].start.row = editing_saturating_sub(updated[j].start.row, delta)
				updated[j].end.row = editing_saturating_sub(updated[j].end.row, delta)
			}
		}
		e.editing_select_points(updated, false, mut cx)
	}
	e.editing_effect('autoscroll_fit', map[string]string{}, mut cx)
	e.editing_end(mut window, mut cx)
}

pub fn (mut e Editor) duplicate_line_up(mut window EditorWindow, mut cx EditorContext) {
	e.duplicate(true, true, mut window, mut cx)
}

pub fn (mut e Editor) duplicate_line_down(mut window EditorWindow, mut cx EditorContext) {
	e.duplicate(false, true, mut window, mut cx)
}

pub fn (mut e Editor) duplicate_selection(mut window EditorWindow, mut cx EditorContext) {
	e.duplicate(false, false, mut window, mut cx)
}

pub struct EditingAnchoredEdit implements IClone {
pub:
	range AnchorRange
	text  string
}

// editor.rs:7715 and 7823. Up/down share the same owned implementation of the
// mirrored source algorithms; direction controls boundaries and newline side.
fn (mut e Editor) editing_move_lines(down bool, mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	if e.mode.kind == .single_line {
		e.editing_effect('propagate', map[string]string{}, mut cx)
		return
	}
	selections := e.editing_points()
	mut updated := []EditingPointSelection{}
	mut edits := []EditingAnchoredEdit{}
	mut unfolded := []AnchorRange{}
	mut shifted_folds := []EditingPointFold{}
	mut folds := cx.editing_host.folds.clone()
	for range in e.display.folded_ranges {
		mut present := false
		for fold in folds {
			if fold.range == range {
				present = true
				break
			}
		}
		if !present { folds << EditingFold{ range: range } }
	}
	mut index := 0
	for index < selections.len {
		first := index
		mut rows := e.editing_contiguous_rows(selections[index])
		index++
		for index < selections.len && selections[index].start.row <= rows.end {
			rows.end = editing_max(rows.end, e.editing_contiguous_rows(selections[index]).end)
			index++
		}
		mut can_move := if down { rows.end <= e.buffer.max_point().row } else { rows.start > 0 }
		mut range_start := Point{}
		mut range_end := Point{}
		mut insertion := Point{}
		if can_move {
			if down {
				range_start = Point{ row: rows.start, column: 0 }
				range_end = Point{ row: rows.end, column: 0 }
				insertion = cx.editing_host.next_line_boundaries[rows.end] or { e.display.next_line_boundary(Point{ row: rows.end, column: 0 }) }
			} else {
				range_start = Point{ row: rows.start - 1, column: e.buffer.line_len(rows.start - 1) }
				range_end = Point{ row: rows.end - 1, column: e.buffer.line_len(rows.end - 1) }
				insertion = cx.editing_host.previous_line_boundaries[rows.start - 1] or { e.display.prev_line_boundary(Point{ row: rows.start - 1, column: 0 }) }
			}
			start := e.buffer.point_to_offset(range_start)
			end := e.buffer.point_to_offset(range_end)
			insertion_offset := e.buffer.point_to_offset(insertion)
			can_move = e.editing_same_excerpt(if down { start } else { insertion_offset }, if down {
				insertion_offset
			} else {
				end
			}, &cx)
			if can_move {
				text := e.buffer.slice(OffsetRange{ start: start, end: end })
				moved := if down {
					'\n' + text[..editing_saturating_sub(text.len, 1)]
				} else {
					text[editing_min(1, text.len)..] + '\n'
				}
				anchor := e.buffer.anchor_after(e.buffer.point_to_offset(insertion))
				edits << EditingAnchoredEdit{ range: AnchorRange{ start: e.buffer.anchor_after(start), end: e.buffer.anchor_before(end) }, text: '' }
				edits << EditingAnchoredEdit{ range: AnchorRange{ start: anchor, end: anchor }, text: moved }
				delta := if down {
					insertion.row - range_end.row + 1
				} else {
					range_start.row - insertion.row + 1
				}
				for j in first .. index {
					mut selection := selections[j].clone()
					selection.start.row = if down {
						selection.start.row + delta
					} else {
						editing_saturating_sub(selection.start.row, delta)
					}
					selection.end.row = if down {
						selection.end.row + delta
					} else {
						editing_saturating_sub(selection.end.row, delta)
					}
					updated << selection
				}
				fold_range := AnchorRange{ start: e.buffer.anchor_before(start), end: e.buffer.anchor_after(end) }
				unfolded << fold_range
				for fold in folds {
					fold_start := e.buffer.resolve_anchor(fold.range.start)
					fold_end := e.buffer.resolve_anchor(fold.range.end)
					if fold_start > end || fold_end < start { continue }
					mut start_point := e.buffer.offset_to_point(fold_start)
					mut end_point := e.buffer.offset_to_point(fold_end)
					start_point.row = if down {
						start_point.row + delta
					} else {
						editing_saturating_sub(start_point.row, delta)
					}
					end_point.row = if down {
						end_point.row + delta
					} else {
						editing_saturating_sub(end_point.row, delta)
					}
					shifted_folds << EditingPointFold{ range: PointRange{ start: start_point, end: end_point }, placeholder: fold.placeholder }
				}
			}
		}
		if !can_move {
			for j in first .. index { updated << selections[j] }
		}
	}
	e.editing_begin(mut window, mut cx)
	if unfolded.len > 0 {
		mut retained := []AnchorRange{}
		for range in e.display.folded_ranges {
			start := e.buffer.resolve_anchor(range.start)
			end := e.buffer.resolve_anchor(range.end)
			mut remove := false
			for affected in unfolded {
				if start <= e.buffer.resolve_anchor(affected.end) && end >= e.buffer.resolve_anchor(affected.start) {
					remove = true
					break
				}
			}
			if !remove { retained << range }
		}
		e.display.folded_ranges = retained
		cx.request(EditorRequest{
			editor_id: e.id
			kind:      'display_unfold_ranges'
			ranges:    unfolded
			payload:   {
				'inclusive':  'true'
				'autoscroll': 'true'
			}
		})
	}
	for edit in edits {
		range := OffsetRange{ start: e.buffer.resolve_anchor(edit.range.start), end: e.buffer.resolve_anchor(edit.range.end) }
		e.editing_apply([TextEdit{ range: range, text: edit.text }], mut cx)
	}
	for fold in shifted_folds {
		range := AnchorRange{ start: e.buffer.anchor_before(e.buffer.point_to_offset(fold.range.start)), end: e.buffer.anchor_after(e.buffer.point_to_offset(fold.range.end)) }
		e.display.folded_ranges << range
		cx.request(EditorRequest{
			editor_id: e.id
			kind:      'display_fold_crease'
			ranges:    [range]
			text:      fold.placeholder
			payload:   {
				'autoscroll': 'true'
			}
		})
	}
	e.editing_select_points(updated, true, mut cx)
	e.editing_end(mut window, mut cx)
}

pub struct EditingPointFold implements IClone {
pub:
	range       PointRange
	placeholder string
}

pub fn (mut e Editor) move_line_up(mut window EditorWindow, mut cx EditorContext) {
	e.editing_move_lines(false, mut window, mut cx)
}

pub fn (mut e Editor) move_line_down(mut window EditorWindow, mut cx EditorContext) {
	e.editing_move_lines(true, mut window, mut cx)
}

// editor.rs:7924.
pub fn (mut e Editor) transpose(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	e.editing_begin(mut window, mut cx)
	mut points := e.editing_points()
	mut edits := []TextEdit{}
	for mut selection in points {
		if selection.start != selection.end { continue }
		head := selection.head()
		mut offset := e.buffer.point_to_offset(head)
		mut display_head := e.display.to_display_point(head, .right)
		if display_head.column == e.display.line_len(display_head.row) {
			offset = e.buffer.clip_offset(editing_saturating_sub(offset, 1), .left)
		}
		if offset == 0 { continue }
		display_head.column++
		point := e.display.to_point(display_head, .right)
		selection.start = point
		selection.end = point
		selection.goal = SelectionGoal{ kind: .horizontal, column: f32(cx.editing_host.cursor_x(&e.buffer, point)) }
		start := e.buffer.clip_offset(offset - 1, .left)
		if edits.len > 0 && edits.last().range.end > start { continue }
		end := e.buffer.clip_offset(offset + 1, .right)
		if start >= e.buffer.text.len { continue }
		char_end := e.buffer.clip_offset(start + 1, .right)
		text := e.buffer.slice(OffsetRange{ start: start, end: char_end })
		edits << TextEdit{ range: OffsetRange{ start: start, end: offset }, text: '' }
		edits << TextEdit{ range: OffsetRange{ start: end, end: end }, text: text }
	}
	e.editing_select_points(points, true, mut cx)
	e.editing_apply(edits, mut cx)
	retained := e.selections.clone()
	e.editing_select(retained, true, mut cx)
	e.editing_end(mut window, mut cx)
}

pub struct EditingOffsetSelection {
pub:
	id       u64
	range    OffsetRange
	reversed bool
	goal     SelectionGoal
}

fn (mut e Editor) editing_select_offsets(values []EditingOffsetSelection, scroll bool, mut cx EditorContext) {
	mut selections := []Selection{}
	for value in values {
		selections << Selection{ id: value.id, start: e.buffer.anchor_before(value.range.start), end: e.buffer.anchor_after(value.range.end), reversed: value.reversed, goal: value.goal }
	}
	e.editing_select(selections, scroll, mut cx)
}
