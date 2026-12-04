// SPDX-License-Identifier: GPL-3.0-or-later
module vimvisual

pub enum Action {
	// Toggles visual mode.
	toggle_visual
	// Toggles visual line mode.
	toggle_visual_line
	// Toggles visual block mode.
	toggle_visual_block
	// Deletes the visual selection.
	visual_delete
	// Deletes entire lines in visual selection.
	visual_delete_line
	// Yanks (copies) the visual selection.
	visual_yank
	// Yanks entire lines in visual selection.
	visual_yank_line
	// Moves cursor to the other end of the selection.
	other_end
	// Moves cursor to the other end of the selection (row-aware).
	other_end_row_aware
	// Selects the next occurrence of the current selection.
	select_next
	// Selects the previous occurrence of the current selection.
	select_previous
	// Selects the next match of the current selection.
	select_next_match
	// Selects the previous match of the current selection.
	select_previous_match
	// Selects the next smaller syntax node.
	select_smaller_syntax_node
	// Selects the next larger syntax node.
	select_larger_syntax_node
	// Selects the next syntax node sibling.
	select_next_syntax_node
	// Selects the previous syntax node sibling.
	select_previous_syntax_node
	// Restores the previous visual selection.
	restore_visual_selection
	// Inserts at the end of each line in visual selection.
	visual_insert_end_of_line
	// Inserts at the first non-whitespace character of each line.
	visual_insert_first_non_white_space
}

// The native action registry binds each action to dispatch below. The order is
// the same as Vim::action registrations in the source, not enum declaration order.
pub fn register(host &Host) {
	for action in [
		Action.toggle_visual, .toggle_visual_line, .toggle_visual_block,
		.other_end, .other_end_row_aware, .visual_insert_end_of_line,
		.visual_insert_first_non_white_space, .visual_delete, .visual_delete_line,
		.visual_yank, .visual_yank_line, .select_next, .select_previous,
		.select_next_match, .select_previous_match, .select_larger_syntax_node,
		.select_next_syntax_node, .select_previous_syntax_node,
		.select_smaller_syntax_node, .restore_visual_selection,
	] {
		host.register_action(action)
	}
}

pub fn (mut vim Vim) dispatch(action Action, host &Host) {
	match action {
		.toggle_visual { vim.toggle_mode(.visual, host) }
		.toggle_visual_line { vim.toggle_mode(.visual_line, host) }
		.toggle_visual_block { vim.toggle_mode(.visual_block, host) }
		.other_end { vim.other_end(host) }
		.other_end_row_aware { vim.other_end_row_aware(host) }
		.visual_insert_end_of_line { vim.visual_insert_end_of_line(host) }
		.visual_insert_first_non_white_space { vim.visual_insert_first_non_white_space(host) }
		.visual_delete { host.record_action(mut vim); _ := vim.visual_delete(false, host) or { u64(0) } }
		.visual_delete_line { host.record_action(mut vim); _ := vim.visual_delete(true, host) or { u64(0) } }
		.visual_yank { vim.visual_yank(false, host) }
		.visual_yank_line { vim.visual_yank(true, host) }
		.select_next { vim.select_next(host) }
		.select_previous { vim.select_previous(host) }
		.select_next_match { vim.select_match(.next, host) }
		.select_previous_match { vim.select_match(.prev, host) }
		.select_larger_syntax_node, .select_next_syntax_node,
		.select_previous_syntax_node, .select_smaller_syntax_node {
			count := vim.take_count() or { 1 }
			vim.take_forced_motion()
			for _ in 0 .. count {
				if vim.editor.available { host.syntax_select(mut vim.editor, action) }
			}
		}
		.restore_visual_selection { vim.restore_visual_selection(host) }
	}
}

pub fn (mut vim Vim) restore_visual_selection(host &Host) {
	stored := if value := vim.stored_visual_mode { value.clone() } else { return }
	vim.stored_visual_mode = none
	if !vim.editor.available { return }
	start_name := '<'
	end_name := '>'
	start := host.get_mark(&vim, &start_name) or { return }
	end := host.get_mark(&vim, &end_name) or { return }
	if start.kind != .local || end.kind != .local { return }
	if vim.mode.is_visual() { host.create_visual_marks(mut vim, vim.mode) }
	host.set_clip(mut vim.editor, false)
	snapshot := host.snapshot(&vim.editor)
	mut selections := []Selection{}
	for i in 0 .. min_int(min_int(start.anchors.len, end.anchors.len), stored.reversed.len) {
		mut new_end := host.movement(&snapshot, .saturating_right, host.anchor_display(&snapshot, end.anchors[i]))
		mut new_start := host.anchor_display(&snapshot, start.anchors[i])
		if !display_lt(new_start, new_end) {
			if new_end.column == 0 {
				new_end = host.movement(&snapshot, .right, new_end)
			} else {
				new_start = host.movement(&snapshot, .saturating_left, new_end)
			}
		}
		selections << Selection{
			id: vim.editor.new_selection_id()
			start: new_start
			end: new_end
			reversed: stored.reversed[i]
		}
	}
	host.select(mut vim.editor, selections, false)
	host.switch_mode(mut vim, stored.mode, true)
}

pub fn (mut vim Vim) toggle_mode(mode Mode, host &Host) {
	if vim.mode == mode { host.switch_mode(mut vim, .normal, false) }
	else { host.switch_mode(mut vim, mode, false) }
}

pub fn (mut vim Vim) visual_insert_end_of_line(host &Host) {
	if vim.editor.available {
		host.split_selection_lines(mut vim.editor)
		snapshot := host.snapshot(&vim.editor)
		mut selections := vim.editor.selections.clone()
		for mut selection in selections {
			cursor := host.movement(&snapshot, .next_line_end, selection.head())
			selection.collapse_to(cursor, SelectionGoal{})
		}
		host.select(mut vim.editor, selections, false)
	}
	host.switch_mode(mut vim, .insert, false)
}

pub fn (mut vim Vim) visual_insert_first_non_white_space(host &Host) {
	if vim.editor.available {
		host.split_selection_lines(mut vim.editor)
		snapshot := host.snapshot(&vim.editor)
		mut selections := vim.editor.selections.clone()
		for mut selection in selections {
			cursor := host.movement(&snapshot, .first_non_whitespace, selection.head())
			selection.collapse_to(cursor, SelectionGoal{})
		}
		host.select(mut vim.editor, selections, false)
	}
	host.switch_mode(mut vim, .insert, false)
}

pub fn (mut vim Vim) other_end(host &Host) {
	if !vim.editor.available { return }
	mut selections := vim.editor.selections.clone()
	for mut selection in selections { selection.reversed = !selection.reversed }
	host.select(mut vim.editor, selections, false)
}

pub fn (mut vim Vim) other_end_row_aware(host &Host) {
	if !vim.editor.available { return }
	mut selections := vim.editor.selections.clone()
	for mut selection in selections { selection.reversed = !selection.reversed }
	host.select(mut vim.editor, selections, false)
	if vim.mode == .visual_block { host.reverse_selections(mut vim.editor) }
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }
