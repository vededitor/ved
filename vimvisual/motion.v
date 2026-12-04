// SPDX-License-Identifier: GPL-3.0-or-later
module vimvisual

pub fn (mut vim Vim) visual_motion(motion Motion, times ?int, host &Host) {
	if !vim.editor.available { return }
	layout := host.layout(&vim.editor)
	if vim.mode == .visual_block && !(motion.tag == .end_of_line && !motion.display_lines) {
		vim.visual_block_motion(motion.tag in [.up, .down], Mover{motion: motion, times: times}, host)
		return
	}
	snapshot := host.snapshot(&vim.editor)
	mut selections := vim.editor.selections.clone()
	for mut selection in selections {
		was_reversed := selection.reversed
		mut current_head := selection.head()
		// our motions assume the current character is after the cursor,
		// but in (forward) visual mode the current character is just
		// before the end of the selection.
		if !selection.reversed && !selection.is_empty() {
			current_head = host.movement(&snapshot, .left, selection.end)
		}
		moved := host.motion_move(&snapshot, motion, current_head, selection.goal, times, &layout) or { continue }
		selection.set_head(moved.point, moved.goal)
		// ensure the current character is included in the selection.
		if !selection.reversed {
			selection.end = host.movement(&snapshot,
				if vim.mode == .visual_block { Movement.saturating_right } else { Movement.right },
				selection.end)
		}
		// vim always ensures the anchor character stays selected.
		// if our selection has reversed, we need to move the opposite end
		// to ensure the anchor is still selected.
		if was_reversed && !selection.reversed {
			selection.start = host.movement(&snapshot, .left, selection.start)
		} else if !was_reversed && selection.reversed {
			selection.end = host.movement(&snapshot, .right, selection.end)
		}
	}
	host.select(mut vim.editor, selections, false)
}

pub fn (mut vim Vim) visual_block_motion(preserve_goal bool, mover Mover, host &Host) {
	if !vim.editor.available { return }
	newest := host.newest_selection(&vim.editor) or { return }
	oldest := host.oldest_selection(&vim.editor) or { return }
	layout := host.layout(&vim.editor)
	snapshot := host.snapshot(&vim.editor)
	mut head := newest.head()
	mut tail := oldest.tail()
	mut head_x := host.x_for_point(&snapshot, head, &layout)
	mut tail_x := host.x_for_point(&snapshot, tail, &layout)
	mut goal := SelectionGoal{kind: .horizontal_range, start: f64(tail_x), end: f64(head_x)}
	if preserve_goal {
		if newest.goal.kind == .horizontal_range {
			goal = newest.goal
		} else if newest.goal.kind == .horizontal_position {
			goal = SelectionGoal{kind: .horizontal_range, start: newest.goal.start, end: newest.goal.start}
		}
	}
	was_reversed := tail_x > head_x
	if !was_reversed && !preserve_goal { head = host.movement(&snapshot, .saturating_left, head) }
	reverse_aware_goal := if was_reversed {
		SelectionGoal{kind: .horizontal_range, start: goal.end, end: goal.start}
	} else { goal }
	moved := mover.callback(&snapshot, head, reverse_aware_goal, mover.motion, mover.times, &layout, host) or { return }
	head = moved.point
	head_x = host.x_for_point(&snapshot, head, &layout)
	is_reversed := tail_x > head_x
	if was_reversed && !is_reversed {
		tail = host.movement(&snapshot, .saturating_left, tail)
		tail_x = host.x_for_point(&snapshot, tail, &layout)
	} else if !was_reversed && is_reversed {
		tail = host.movement(&snapshot, .saturating_right, tail)
		tail_x = host.x_for_point(&snapshot, tail, &layout)
	}
	head_row := head.row
	head_buffer_row := host.relative_buffer_row(&snapshot, head, 0).row
	if !is_reversed && !preserve_goal {
		head = host.movement(&snapshot, .saturating_right, head)
		head_x = host.x_for_point(&snapshot, head, &layout)
	}
	position_start := if is_reversed { head_x } else { tail_x }
	position_end := if is_reversed { tail_x } else { head_x }
	if !preserve_goal {
		goal = SelectionGoal{kind: .horizontal_range, start: f64(position_start), end: f64(position_end)}
	}
	mut selections := []Selection{}
	mut row := tail.row
	going_up := tail.row > head_row
	direction := if going_up { -1 } else { 1 }
	for {
		line := host.layout_row(&snapshot, row, &layout)
		start := DisplayPoint{row: row, column: host.closest_index(&line, position_start)}
		mut end := DisplayPoint{row: row, column: host.closest_index(&line, position_end)}
		if display_le(end, start) {
			if start.column == host.line_len(&snapshot, start.row) { end = start }
			else { end = host.movement(&snapshot, .saturating_right, start) }
		}
		if position_start <= line.width {
			selections << Selection{
				id: vim.editor.new_selection_id()
				start: start
				end: end
				// For neovim parity: cursor is not reversed when column is a single character
				reversed: is_reversed && end.column - start.column > 1
				goal: goal
			}
		}
		// When dealing with soft wrapped lines, it's possible that
		// row ends up being set to a value other than head.row() as
		// head.row() might be a DisplayPoint mapped to a soft
		// wrapped line, hence the need for <= and >= instead of
		// ==.
		if (going_up && row <= head_row) || (!going_up && row >= head_row) { break }
		// Find the next or previous buffer row where the row should
		// be moved to, so that wrapped lines are skipped.
		next_row := host.relative_buffer_row(&snapshot, DisplayPoint{row: row}, direction).row
		reached_head := if going_up { next_row <= head_buffer_row } else { next_row >= head_buffer_row }
		row = if reached_head { head_row } else { next_row }
	}
	host.select(mut vim.editor, selections, false)
}

pub fn (mut vim Vim) visual_object(object Object, count ?int, host &Host) {
	operator := vim.active_operator() or { return }
	if operator.kind != .object { return }
	_ := vim.pop_operator() or { return }
	host.sync_vim_settings(mut vim)
	current_mode := vim.mode
	target_mode := host.object_target_mode(object, current_mode, operator.around)
	if target_mode != current_mode { host.switch_mode(mut vim, target_mode, true) }
	if !vim.editor.available { return }
	snapshot := host.snapshot(&vim.editor)
	mut selections := vim.editor.selections.clone()
	for mut selection in selections {
		mut working := selection
		// all our motions assume that the current character is
		// after the cursor; however in the case of a visual selection
		// the current character is before the cursor.
		// But this will affect the judgment of the html tag
		// so the html tag needs to skip this logic.
		if !selection.reversed && object.tag != .tag {
			working.set_head(host.movement(&snapshot, .left, working.head()), working.goal)
		}
		original_point := host.to_point(&snapshot, selection.tail())
		range := host.object_range(&snapshot, object, working, operator.around, count) or { continue }
		if range.start != range.end {
			expands := host.object_expands_both(object)
			expand_both := expands || selection.is_empty() || host.movement(&snapshot, .right, selection.start) == selection.end
			if expand_both {
				if selection.start == range.start && selection.end == range.end && expands {
					if expanded := host.object_range(&snapshot, object, selection, operator.around, count) {
						selection.start = expanded.start
						selection.end = expanded.end
					}
				} else {
					selection.start = range.start
					selection.end = range.end
				}
			} else if selection.reversed {
				selection.start = range.start
			} else {
				selection.end = range.end
			}
		}
		// In the visual selection result of a paragraph object, the cursor is
		// placed at the start of the last line. And in the visual mode, the
		// selection end is located after the end character. So, adjustment of
		// selection end is needed.
		//
		// We don't do this adjustment for a one-line blank paragraph since the
		// trailing newline is included in its selection from the beginning.
		if object.tag == .paragraph && range.start != range.end {
			end_row := host.to_point(&snapshot, selection.end).row
			new_end := if host.buffer_line_len(&snapshot, end_row) == 0 {
				Point{row: end_row + 1}
			} else { Point{row: end_row, column: 1} }
			selection.end = host.to_display(&snapshot, new_end)
		}
		// To match vim, if the range starts of the same line as it originally
		// did, we keep the tail of the selection in the same place instead of
		// snapping it to the start of the line
		if target_mode == .visual_line {
			new_start := host.to_point(&snapshot, selection.start)
			if new_start.row == original_point.row {
				if host.to_point(&snapshot, selection.end).row > new_start.row {
					original_display := host.to_display(&snapshot, original_point)
					if original_point.column == host.buffer_line_len(&snapshot, original_point.row) {
						selection.start = host.movement(&snapshot, .saturating_left, original_display)
					} else { selection.start = original_display }
				} else {
					original_display := host.to_display(&snapshot, original_point)
					if display_le(selection.end, original_display) {
						selection.end = host.movement(&snapshot, .saturating_right, original_display)
						if original_point.column > 0 { selection.reversed = true }
					}
				}
			}
		}
	}
	host.select(mut vim.editor, selections, false)
}
