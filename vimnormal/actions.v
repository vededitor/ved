// SPDX-License-Identifier: GPL-3.0-or-later
module vimnormal

import math

pub enum Action {
	insert_after
	insert_before
	insert_first_non_whitespace
	insert_end_of_line
	insert_line_above
	insert_line_below
	insert_empty_line_above
	insert_empty_line_below
	insert_at_previous
	join_lines
	join_lines_no_whitespace
	delete_left
	delete_right
	helix_delete
	helix_collapse_selection
	change_to_end_of_line
	delete_to_end_of_line
	yank
	yank_line
	yank_to_end_of_line
	change_case
	convert_to_upper_case
	convert_to_lower_case
	convert_to_rot13
	convert_to_rot47
	toggle_comments
	toggle_block_comments
	show_location
	undo
	redo
	undo_last_line
	go_to_tab
	go_to_previous_tab
	go_to_previous_reference
	go_to_next_reference
	paste
	indent
	outdent
	auto_indent
}

// The external registry binds these typed actions to dispatch_action. The
// unregistered action declarations are retained, as in the source actions! block.
pub fn register(mut vim Vim) ! {
	vim.call(Command{
		kind:    .register_actions
		actions: [Action.insert_after, .insert_before, .insert_first_non_whitespace,
			.insert_end_of_line, .insert_line_above, .insert_line_below, .insert_empty_line_above,
			.insert_empty_line_below, .insert_at_previous, .change_case, .convert_to_upper_case,
			.convert_to_lower_case, .convert_to_rot13, .convert_to_rot47, .yank_line,
			.yank_to_end_of_line, .toggle_comments, .toggle_block_comments, .paste, .show_location,
			.delete_left, .delete_right, .helix_delete, .helix_collapse_selection,
			.change_to_end_of_line, .delete_to_end_of_line, .join_lines, .join_lines_no_whitespace,
			.go_to_previous_reference, .go_to_next_reference, .undo, .redo, .undo_last_line]
	})!
	register_indent(mut vim)!
	for name in ['repeat', 'scroll', 'search', 'substitute', 'increment'] {
		vim.call(Command{ kind: .register_module, text: name.clone() })!
	}
}

pub fn (mut vim Vim) dispatch_action(action Action) ! {
	match action {
		.indent { vim.indent_action(.inward)! }
		.outdent { vim.indent_action(.outward)! }
		.auto_indent { vim.indent_action(.auto)! }
		.insert_after { vim.insert_after()! }
		.insert_before { vim.insert_before()! }
		.insert_first_non_whitespace { vim.insert_first_non_whitespace()! }
		.insert_end_of_line { vim.insert_end_of_line()! }
		.insert_line_above { vim.insert_line_above()! }
		.insert_line_below { vim.insert_line_below()! }
		.insert_empty_line_above { vim.insert_empty_line_above()! }
		.insert_empty_line_below { vim.insert_empty_line_below()! }
		.insert_at_previous { vim.insert_at_previous()! }
		.join_lines, .join_lines_no_whitespace { vim.join_lines_impl(action == .join_lines)! }
		.delete_left { vim.delete_or_change(Motion{ kind: .left }, false)! }
		.delete_right { vim.delete_or_change(Motion{ kind: .right }, false)! }
		.delete_to_end_of_line { vim.delete_or_change(Motion{ kind: .end_of_line }, false)! }
		.change_to_end_of_line { vim.delete_or_change(Motion{ kind: .end_of_line }, true)! }
		.helix_delete { vim.helix_delete()! }
		.helix_collapse_selection { vim.helix_collapse_selection()! }
		.yank_line { vim.yank_line()! }
		.yank_to_end_of_line { vim.yank_to_end_of_line()! }
		.toggle_comments { vim.toggle_comments()! }
		.toggle_block_comments { vim.toggle_block_comments()! }
		.show_location { vim.show_location()! }
		.undo, .redo { vim.undo_or_redo(action == .redo)! }
		.undo_last_line { vim.undo_last_line()! }
		.go_to_previous_reference, .go_to_next_reference {
			count := (vim.count()!).value or { u64(1) }
			vim.call(Command{
				kind:      .go_to_reference
				direction: if action == .go_to_next_reference {
					.next
				} else {
					.previous
				}
				count:     count
			})!
		}
		.change_case, .convert_to_lower_case, .convert_to_upper_case, .convert_to_rot13,
		.convert_to_rot47 {
			target := match action {
				.convert_to_lower_case { ConvertTarget.lower_case }
				.convert_to_upper_case { .upper_case }
				.convert_to_rot13 { .rot13 }
				.convert_to_rot47 { .rot47 }
				else { .opposite_case }
			}
			vim.call(Command{ kind: .convert_case, convert: target })!
		}
		.paste { vim.call(Command{ kind: .paste })! }
		.yank, .go_to_tab, .go_to_previous_tab {
			return error('vimnormal: ${action} is declared but not registered in normal.rs')
		}
	}
}

fn (mut vim Vim) delete_or_change(motion Motion, change bool) ! {
	vim.call(Command{ kind: if change { .start_recording } else { .record_current_action } })!
	times := vim.count()!
	forced := vim.forced()!
	vim.call(Command{
		kind:          .motion_operator
		operator:      Operator{
			kind: if change {
				.change
			} else {
				.delete
			}
		}
		motion:        motion
		count:         times.value
		forced_motion: forced
	})!
}

fn (mut vim Vim) helix_delete() ! {
	vim.call(Command{ kind: .record_current_action })!
	original := vim.call(Command{ kind: .original_selection_anchors })!
	snapshot := vim.snapshot()!
	mut selections := snapshot.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		if selections[index].is_empty() {
			next := vim.point(&snapshot, PointQuery{ operation: .move_right, point: selections[index].end })!
			selections[index].end = next.point
		}
	}
	vim.select_display(selections, SelectionEffects{ no_scroll: true })!
	deleted := vim.call(Command{ kind: .visual_delete, flag: false })!
	if transaction := deleted.transaction {
		if original.anchor_selections.len > 0 {
			updated := vim.call(Command{ kind: .modify_undo_selection, transaction: transaction, undo_selections: original.anchor_selections.clone() })!
			assert updated.flag
		}
	}
	vim.switch_mode(.helix_normal, true)!
}

fn (mut vim Vim) helix_collapse_selection() ! {
	snapshot := vim.snapshot()!
	mut selections := snapshot.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		mut point := selections[index].head()
		if !selections[index].reversed && !selections[index].is_empty() {
			previous := vim.point(&snapshot, PointQuery{ operation: .move_left, point: point })!
			point = previous.point
		}
		selections[index].collapse(point, selections[index].goal)
	}
	vim.select_display(selections, SelectionEffects{ no_scroll: true })!
}

fn (mut vim Vim) undo_or_redo(redo bool) ! {
	times := (vim.count()!).value or { u64(1) }
	vim.forced()!
	for _ in 0 .. times { vim.call(Command{ kind: if redo { .redo } else { .undo } })! }
}

struct LineRange implements Copy {
	start Point
	end   Point
}

// Rust's char_indices are UTF-8 byte indices. Keep its two fallback values
// (old.len for suffix, zero for prefix), including the strict-prefix cases.
fn undo_line_edit(range LineRange, old_text &string, new_text &string) ?Edit {
	if *old_text == *new_text { return none }
	old_runes := old_text.runes()
	new_runes := new_text.runes()
	mut offsets := []int{cap: old_runes.len + 1}
	mut offset := 0
	for character in old_runes {
		offsets << offset
		offset += character.str().len
	}
	offsets << old_text.len
	mut suffix := old_text.len
	for index in 0 .. math.min(old_runes.len, new_runes.len) {
		old_index := old_runes.len - index - 1
		if old_runes[old_index] != new_runes[new_runes.len - index - 1] {
			suffix = offsets[old_index + 1]
			break
		}
	}
	mut prefix := 0
	for index in 0 .. math.min(old_runes.len, new_runes.len) {
		if offsets[index] >= suffix { break }
		if old_runes[index] != new_runes[index] {
			prefix = offsets[index]
			break
		}
	}
	return point_edit(Point{ row: range.start.row, column: u32(prefix) }, Point{ row: range.end.row, column: range.end.column - u32(old_text.len - suffix) }, old_text[prefix..suffix])
}

fn (mut vim Vim) undo_last_line() ! {
	vim.forced()!
	snapshot := vim.snapshot()!
	anchors := snapshot.data.get().last_change.clone()
	if anchors.len == 0 { return }
	mut last_row := ?u32(none)
	mut ranges := []AnchorRange{}
	mut points := []LineRange{}
	for anchor in anchors {
		point := vim.point(&snapshot, PointQuery{ operation: .anchor_to_buffer, anchor: anchor })!
		if last_row == ?u32(point.point.row) { continue }
		last_row = point.point.row
		start := Point{ row: point.point.row }
		end := Point{ row: point.point.row, column: snapshot.line(point.point.row).length }
		left := vim.point(&snapshot, PointQuery{ operation: .anchor_before, point: start })!
		right := vim.point(&snapshot, PointQuery{ operation: .anchor_after, point: end })!
		ranges << AnchorRange{ start: left.anchor, end: right.anchor }
		points << LineRange{ start: start, end: end }
	}
	current := vim.call(Command{ kind: .text_for_anchor_ranges, anchor_ranges: ranges.clone() })!
	mut previous := current.texts.clone()
	mut undo_count := u64(0)
	for {
		undone := vim.call(Command{ kind: .buffer_undo })!
		undo_count++
		after := vim.call(Command{ kind: .text_for_anchor_ranges, anchor_ranges: ranges.clone() })!
		changed := after.texts != previous
		previous = after.texts.clone()
		if !changed || undone.transaction == vim.state.undo_last_line_tx { break }
	}
	mut edits := []Edit{}
	for index in 0 .. math.min(points.len, math.min(previous.len, current.texts.len)) {
		old_text := previous[index].clone()
		if edit := undo_line_edit(points[index], &old_text, &current.texts[index]) {
			edits << edit
		}
	}
	for _ in 0 .. undo_count { vim.call(Command{ kind: .buffer_redo })! }
	tx := vim.call(Command{ kind: .begin_transaction })!
	vim.call(Command{ kind: .invert_last_change })!
	vim.call(Command{ kind: .edit, edits: edits })!
	vim.select_anchors(&anchors, SelectionEffects{})!
	finished := vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
	vim.state.undo_last_line_tx = finished.transaction
}
