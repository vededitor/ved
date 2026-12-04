// SPDX-License-Identifier: GPL-3.0-or-later
module vimvisual

import sync.arc

pub fn (mut vim Vim) visual_delete(line_mode bool, host &Host) ?u64 {
	host.store_visual_marks(mut vim)
	mut transaction := ?u64(none)
	if vim.editor.available {
		mut original_columns := map[u64]u32{}
		effective_line_mode := line_mode || vim.editor.line_mode
		host.set_line_mode(mut vim.editor, false)
		host.begin_transaction(mut vim.editor)
		snapshot := host.snapshot(&vim.editor)
		mut selections := vim.editor.selections.clone()
		for mut selection in selections {
			if effective_line_mode {
				mut position := selection.head()
				if !selection.reversed { position = host.movement(&snapshot, .left, position) }
				original_columns[selection.id] = host.to_point(&snapshot, position).column
				if vim.mode == .visual_block {
					selection.end.column = host.line_len(&snapshot, selection.end.row)
				} else {
					start := host.to_point(&snapshot, selection.start)
					end := host.to_point(&snapshot, selection.end)
					selection.start = host.prev_line_boundary(&snapshot, start)
					if end.column == 0 && point_lt(start, end) {
						row := if end.row > 0 { end.row - 1 } else { u32(0) }
						selection.end = host.to_display(&snapshot, Point{row: row, column: host.buffer_line_len(&snapshot, row)})
					} else { selection.end = host.next_line_boundary(&snapshot, end) }
				}
			}
			selection.goal = SelectionGoal{}
		}
		host.select(mut vim.editor, selections, false)
		kind := if effective_line_mode { MotionKind.linewise } else { MotionKind.exclusive }
		host.copy_selections(mut vim, kind)
		if effective_line_mode && vim.mode != .visual_block {
			line_snapshot := host.snapshot(&vim.editor)
			mut expanded := vim.editor.selections.clone()
			for mut selection in expanded {
				end := host.to_point(&line_snapshot, selection.end)
				start := host.to_point(&line_snapshot, selection.start)
				if end.row < host.buffer_max_point(&line_snapshot).row {
					selection.end = host.to_display(&line_snapshot, Point{row: end.row + 1})
				} else if start.row > 0 {
					selection.start = host.to_display(&line_snapshot, Point{
						row: start.row - 1
						column: host.buffer_line_len(&line_snapshot, start.row - 1)
					})
				}
			}
			host.select(mut vim.editor, expanded, false)
		}
		host.delete_linked(mut vim.editor)
		// Fixup cursor position after the deletion. Helix keeps the
		// cursor on the trailing newline, so only clip in Vim modes.
		host.set_clip(mut vim.editor, !vim.mode.is_helix())
		after := host.snapshot(&vim.editor)
		mut collapsed := vim.editor.selections.clone()
		for mut selection in collapsed {
			mut cursor := host.to_point(&after, selection.head())
			if column := original_columns[selection.id] { cursor.column = column }
			position := host.clip_point(&after, host.to_display(&after, cursor), .left)
			selection.collapse_to(position, selection.goal)
		}
		if vim.mode == .visual_block && collapsed.len > 0 {
			first := host.first_selection(&vim.editor, &collapsed) or { panic('native selection collection is empty') }
			host.select(mut vim.editor, [first], false)
		} else {
			host.select(mut vim.editor, collapsed, false)
		}
		transaction = host.end_transaction(mut vim.editor)
	}
	host.switch_mode(mut vim, .normal, true)
	return transaction
}

pub fn (mut vim Vim) visual_yank(line_mode bool, host &Host) {
	host.store_visual_marks(mut vim)
	if vim.editor.available {
		effective_line_mode := line_mode || vim.editor.line_mode
		// For visual line mode, adjust selections to avoid yanking the next line when on \n
		if effective_line_mode && vim.mode != .visual_block {
			snapshot := host.snapshot(&vim.editor)
			mut adjusted := vim.editor.selections.clone()
			for mut selection in adjusted {
				start := host.to_point(&snapshot, selection.start)
				end := host.to_point(&snapshot, selection.end)
				if end.column == 0 && point_lt(start, end) {
					row := if end.row > 0 { end.row - 1 } else { u32(0) }
					selection.end = host.to_display(&snapshot, Point{row: row, column: host.buffer_line_len(&snapshot, row)})
				}
			}
			host.select(mut vim.editor, adjusted, true)
		}
		host.set_line_mode(mut vim.editor, effective_line_mode)
		host.yank_selections(mut vim, if effective_line_mode { MotionKind.linewise } else { MotionKind.exclusive })
		snapshot := host.snapshot(&vim.editor)
		mut collapsed := vim.editor.selections.clone()
		for mut selection in collapsed {
			if effective_line_mode { selection.start = host.movement(&snapshot, .start_of_line, selection.start) }
			selection.collapse_to(selection.start, SelectionGoal{})
		}
		if vim.mode == .visual_block && collapsed.len > 0 {
			first := collapsed[0]
			host.select(mut vim.editor, [first], true)
		} else {
			host.select(mut vim.editor, collapsed, true)
		}
	}
	host.switch_mode(mut vim, .normal, true)
}

pub fn (mut vim Vim) visual_replace(text arc.Arc[string], host &Host) {
	host.stop_recording(mut vim)
	if vim.editor.available {
		host.begin_transaction(mut vim.editor)
		snapshot := host.snapshot(&vim.editor)
		// Native all_adjusted_display supplies the source selections, including
		// visual-line and visual-block adjustments, through this callback.
		selections := host.adjusted_selections(&vim.editor, &snapshot)
		// Selections are biased right at the start. So we need to store
		// anchors that are biased left so that we can restore the selections
		// after the change
		anchors := host.disjoint_anchor_ranges(&vim.editor)
		mut stable_anchors := []AnchorRange{cap: anchors.len}
		for range in anchors {
			start := host.bias_left(&snapshot, range.start)
			stable_anchors << AnchorRange{start: start, end: start}
		}
		mut edits := []TextEdit{}
		for selection in selections {
			ranges := host.split_display_lines(&snapshot, DisplayRange{start: selection.start, end: selection.end})
			for row_range in ranges {
				range := OffsetRange{
					start: host.offset(&snapshot, row_range.start, .right)
					end: host.offset(&snapshot, row_range.end, .right)
				}
				count := host.grapheme_count(&snapshot, range)
				edits << TextEdit{range: range, text: text.get().repeat(count)}
			}
		}
		host.edit(mut vim.editor, edits)
		host.select_anchor_ranges(mut vim.editor, stable_anchors, true)
		_ := host.end_transaction(mut vim.editor) or { u64(0) }
	}
	host.switch_mode(mut vim, .normal, false)
}
