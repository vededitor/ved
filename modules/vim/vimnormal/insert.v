// SPDX-License-Identifier: GPL-3.0-or-later
module vimnormal

fn (mut vim Vim) move_insert_cursors(operation PointOperation) ! {
	snapshot := vim.snapshot()!
	mut selections := snapshot.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		point := vim.point(&snapshot, PointQuery{ operation: operation, point: selections[index].head(), count: u64(1) })!
		selections[index].collapse(point.point, SelectionGoal{})
	}
	vim.select_display(selections, SelectionEffects{})!
}

pub fn (mut vim Vim) insert_after() ! {
	vim.call(Command{ kind: .start_recording })!
	vim.switch_mode(.insert, false)!
	vim.move_insert_cursors(.move_right)!
}

pub fn (mut vim Vim) insert_before() ! {
	vim.call(Command{ kind: .start_recording })!
	if vim.state.mode.is_visual() {
		mode := vim.state.mode
		snapshot := vim.snapshot()!
		mut selections := snapshot.data.get().display_selections.clone()
		for index in 0 .. selections.len {
			mut point := selections[index].start
			if mode == .visual_line {
				moved := vim.point(&snapshot, PointQuery{ operation: .start_of_line, point: point })!
				point = moved.point
			}
			selections[index].collapse(point, SelectionGoal{})
		}
		vim.select_display(selections, SelectionEffects{})!
	}
	vim.switch_mode(.insert, false)!
}

pub fn (mut vim Vim) insert_first_non_whitespace() ! {
	vim.call(Command{ kind: .start_recording })!
	vim.switch_mode(.insert, false)!
	vim.move_insert_cursors(.first_non_whitespace)!
}

pub fn (mut vim Vim) insert_end_of_line() ! {
	vim.call(Command{ kind: .start_recording })!
	vim.switch_mode(.insert, false)!
	vim.move_insert_cursors(.next_line_end)!
}

pub fn (mut vim Vim) insert_at_previous() ! {
	vim.call(Command{ kind: .start_recording })!
	vim.switch_mode(.insert, false)!
	mark := vim.call(Command{ kind: .get_mark, text: '^' })!
	if mark.mark_kind == .local && mark.anchors.len > 0 {
		vim.select_anchors(&mark.anchors, SelectionEffects{})!
	}
}

fn selected_rows(selections &[]Selection, at_end bool, exclude_next_line bool) []u32 {
	mut rows := []u32{}
	for selection in *selections {
		mut row := if at_end { selection.end.row } else { selection.start.row }
		if at_end && exclude_next_line && !selection.is_empty() && selection.end.column == 0 && row > 0 {
			row--
		}
		if row !in rows { rows << row }
	}
	rows.sort()
	return rows
}

pub fn (mut vim Vim) insert_line_above() ! {
	vim.call(Command{ kind: .start_recording })!
	vim.switch_mode(.insert, false)!
	tx := vim.call(Command{ kind: .begin_transaction })!
	snapshot := vim.snapshot()!
	rows := selected_rows(&snapshot.data.get().buffer_selections, false, false)
	mut plain := []Edit{}
	mut automatic := []Edit{}
	for row in rows {
		line := snapshot.line(row)
		indent := if line.auto_indent == .none { '' } else { line.indent_and_comment.clone() }
		point := Point{ row: row }
		edit := point_edit(point, point, indent + '\n')
		if line.auto_indent == .none { plain << edit } else { automatic << edit }
	}
	if plain.len > 0 { vim.call(Command{ kind: .edit, edits: plain, edit_mode: .plain })! }
	if automatic.len > 0 {
		vim.call(Command{ kind: .edit, edits: automatic, edit_mode: .before_with_autoindent })!
	}
	updated := vim.snapshot()!
	mut selections := updated.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		previous := vim.point(&updated, PointQuery{ operation: .relative_buffer_row, point: selections[index].start, row_delta: -1 })!
		end := vim.point(&updated, PointQuery{ operation: .end_of_line, point: previous.point, count: u64(1) })!
		selections[index].collapse(end.point, SelectionGoal{})
	}
	vim.select_display(selections, SelectionEffects{})!
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
}

pub fn (mut vim Vim) insert_line_below() ! {
	vim.call(Command{ kind: .start_recording })!
	vim.switch_mode(.insert, false)!
	tx := vim.call(Command{ kind: .begin_transaction })!
	snapshot := vim.snapshot()!
	rows := selected_rows(&snapshot.data.get().buffer_selections, true, true)
	mut plain := []Edit{}
	mut automatic := []Edit{}
	for row in rows {
		line := snapshot.line(row)
		indent := if line.auto_indent == .none { '' } else { line.indent_and_comment.clone() }
		point := Point{ row: row, column: line.length }
		edit := point_edit(point, point, '\n' + indent)
		if line.auto_indent == .none { plain << edit } else { automatic << edit }
	}
	mut selections := snapshot.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		mut point := selections[index].end
		if !selections[index].is_empty() && point.column == 0 {
			previous := vim.point(&snapshot, PointQuery{ operation: .relative_buffer_row, point: point, row_delta: -1 })!
			point = previous.point
		}
		end := vim.point(&snapshot, PointQuery{ operation: .end_of_line, point: point, count: u64(1) })!
		selections[index].collapse(end.point, SelectionGoal{})
	}
	vim.select_display(selections, SelectionEffects{})!
	if plain.len > 0 { vim.call(Command{ kind: .edit, edits: plain, edit_mode: .plain })! }
	if automatic.len > 0 {
		vim.call(Command{ kind: .edit, edits: automatic, edit_mode: .with_autoindent })!
	}
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
}

pub fn (mut vim Vim) insert_empty_line_above() ! {
	vim.call(Command{ kind: .record_current_action })!
	count := (vim.count()!).value or { u64(1) }
	vim.forced()!
	tx := vim.call(Command{ kind: .begin_transaction })!
	snapshot := vim.snapshot()!
	rows := selected_rows(&snapshot.data.get().buffer_selections, false, false)
	mut edits := []Edit{}
	for row in rows {
		point := Point{ row: row }
		edits << point_edit(point, point, '\n'.repeat(int(count)))
	}
	vim.call(Command{ kind: .edit, edits: edits })!
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
}

pub fn (mut vim Vim) insert_empty_line_below() ! {
	vim.call(Command{ kind: .record_current_action })!
	count := (vim.count()!).value or { u64(1) }
	vim.forced()!
	tx := vim.call(Command{ kind: .begin_transaction })!
	snapshot := vim.snapshot()!
	mut positions := map[u64]Point{}
	for selection in snapshot.data.get().display_selections {
		positions[selection.id] = selection.head()
	}
	rows := selected_rows(&snapshot.data.get().buffer_selections, true, false)
	mut edits := []Edit{}
	for row in rows {
		point := Point{ row: row, column: snapshot.line(row).length }
		edits << point_edit(point, point, '\n'.repeat(int(count)))
	}
	vim.call(Command{ kind: .edit, edits: edits })!
	updated := vim.snapshot()!
	mut selections := updated.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		if point := positions[selections[index].id] {
			selections[index].collapse(point, SelectionGoal{})
		}
	}
	vim.select_display(selections, SelectionEffects{ no_scroll: true })!
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
}
