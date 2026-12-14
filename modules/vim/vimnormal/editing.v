// SPDX-License-Identifier: GPL-3.0-or-later
module vimnormal

import sync.arc

pub fn (mut vim Vim) join_lines_impl(insert_whitespace bool) ! {
	vim.call(Command{ kind: .record_current_action })!
	mut times := (vim.count()!).value or { u64(1) }
	vim.forced()!
	if vim.state.mode.is_visual() {
		times = 1
	} else if times > 1 {
		times--
	}
	tx := vim.call(Command{ kind: .begin_transaction })!
	for _ in 0 .. times { vim.call(Command{ kind: .join_lines, flag: insert_whitespace })! }
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
	if vim.state.mode.is_visual() { vim.switch_mode(.normal, true)! }
}

fn (mut vim Vim) yank_with_motion(motion Motion) ! {
	times := vim.count()!
	forced := vim.forced()!
	vim.call(Command{ kind: .motion_operator, operator: Operator{ kind: .yank }, motion: motion, count: times.value, forced_motion: forced })!
}

pub fn (mut vim Vim) yank_line() ! { vim.yank_with_motion(Motion{ kind: .current_line })! }

pub fn (mut vim Vim) yank_to_end_of_line() ! { vim.yank_with_motion(Motion{ kind: .end_of_line })! }

pub fn (mut vim Vim) show_location() ! {
	count := vim.count()!
	vim.forced()!
	snapshot := vim.snapshot()!
	reply := vim.call(Command{ kind: .buffer_location, anchors: [snapshot.data.get().newest_head] })!
	location := &reply.location
	if !location.found { return }
	filename := if location.has_file {
		if count.value != none {
			if location.local { location.absolute_path.clone() } else { location.full_path.clone() }
		} else {
			location.display_path.clone()
		}
	} else {
		'[No Name]'.clone()
	}
	percentage := f32(location.current_line) / f32(location.lines) * f32(100.0)
	modified := if location.dirty { ' [modified]' } else { '' }
	vim.call(Command{ kind: .set_status_label, text: '${filename}${modified} ${location.lines} lines --${percentage:.0f}%--' })!
}

pub fn (vim &Vim) save_selection_starts() !map[u64]Anchor {
	return vim.selection_anchors(false)
}

fn (vim &Vim) selection_anchors(use_head bool) !map[u64]Anchor {
	snapshot := vim.snapshot()!
	mut positions := map[u64]Anchor{}
	for selection in snapshot.data.get().display_selections {
		point := if use_head { selection.head() } else { selection.start }
		anchor := vim.point(&snapshot, PointQuery{ operation: .display_point_to_anchor, point: point, bias: .right })!
		positions[selection.id] = anchor.anchor
	}
	return positions
}

pub fn (mut vim Vim) restore_selection_cursors(original_positions map[u64]Anchor) ! {
	vim.restore_cursors(original_positions, SelectionEffects{})!
}

fn (mut vim Vim) restore_cursors(original_positions map[u64]Anchor, effects SelectionEffects) ! {
	mut positions := original_positions.clone()
	snapshot := vim.snapshot()!
	mut selections := snapshot.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		if anchor := positions[selections[index].id] {
			positions.delete(selections[index].id)
			point := vim.point(&snapshot, PointQuery{ operation: .anchor_to_display, anchor: anchor })!
			selections[index].collapse(point.point, SelectionGoal{})
		}
	}
	vim.select_display(selections, effects)!
}

pub fn (mut vim Vim) toggle_comments() ! {
	vim.call(Command{ kind: .record_current_action })!
	vim.call(Command{ kind: .store_visual_marks })!
	tx := vim.call(Command{ kind: .begin_transaction })!
	positions := vim.save_selection_starts()!
	vim.call(Command{ kind: .toggle_comments })!
	vim.restore_selection_cursors(positions)!
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
	if vim.state.mode.is_visual() { vim.switch_mode(.normal, true)! }
}

pub fn (mut vim Vim) toggle_block_comments() ! {
	vim.call(Command{ kind: .record_current_action })!
	vim.call(Command{ kind: .store_visual_marks })!
	is_visual_line := vim.state.mode == .visual_line
	tx := vim.call(Command{ kind: .begin_transaction })!
	positions := vim.save_selection_starts()!
	if is_visual_line {
		snapshot := vim.snapshot()!
		mut selections := snapshot.data.get().display_selections.clone()
		for index in 0 .. selections.len {
			start := vim.point(&snapshot, PointQuery{ operation: .display_to_buffer, point: selections[index].start })!
			end := vim.point(&snapshot, PointQuery{ operation: .display_to_buffer, point: selections[index].end })!
			start_display := vim.point(&snapshot, PointQuery{ operation: .buffer_to_display, point: Point{ row: start.point.row } })!
			end_display := vim.point(&snapshot, PointQuery{ operation: .buffer_to_display, point: Point{ row: end.point.row, column: snapshot.line(end.point.row).length } })!
			selections[index].start = start_display.point
			selections[index].end = end_display.point
		}
		vim.select_display(selections, SelectionEffects{ no_scroll: true })!
	}
	vim.call(Command{ kind: .toggle_block_comments })!
	vim.restore_selection_cursors(positions)!
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
	if vim.state.mode.is_visual() { vim.switch_mode(.normal, true)! }
}

pub fn (mut vim Vim) normal_replace(text arc.Arc[string]) ! {
	// Rust counts Unicode scalar values, not UTF-8 bytes.
	char_count := text.get().runes().len
	count := (vim.count()!).value or { u64(char_count) }
	is_return := *text.get() == '\n' || *text.get() == '\r'
	repeat_count := if is_return {
		u64(0)
	} else if char_count == 1 {
		count
	} else {
		u64(1)
	}
	vim.forced()!
	vim.call(Command{ kind: .stop_recording })!
	tx := vim.call(Command{ kind: .begin_transaction })!
	vim.replace_in_transaction(&text, count, repeat_count, is_return)!
	vim.call(Command{ kind: .end_transaction, transaction: tx.transaction })!
	vim.call(Command{ kind: .pop_operator })!
}

fn (mut vim Vim) replace_in_transaction(text &arc.Arc[string], count u64, repeat_count u64, is_return bool) ! {
	vim.call(Command{ kind: .set_clip, flag: false })!
	snapshot := vim.snapshot()!
	mut edits := []Edit{}
	for selection in snapshot.data.get().display_selections {
		mut end := selection.end
		for _ in 0 .. count {
			next := vim.point(&snapshot, PointQuery{ operation: .saturating_right, point: end })!
			// Preserve the source closure's early return: no partial edits and no
			// clip restoration, but the surrounding transaction/operator still end.
			if end == next.point { return }
			end = next.point
		}
		start_offset := vim.point(&snapshot, PointQuery{ operation: .display_to_offset, point: selection.start, bias: .left })!
		end_offset := vim.point(&snapshot, PointQuery{ operation: .display_to_offset, point: end, bias: .left })!
		edits << Edit{ start: Coordinate{ kind: .offset, offset: start_offset.offset }, end: Coordinate{ kind: .offset, offset: end_offset.offset }, text: text.get().repeat(int(repeat_count)) }
	}
	vim.call(Command{ kind: .edit, edits: edits })!
	if is_return { vim.call(Command{ kind: .newline })! }
	vim.call(Command{ kind: .set_clip, flag: true })!
	updated := vim.snapshot()!
	mut selections := updated.data.get().display_selections.clone()
	for index in 0 .. selections.len {
		point := vim.point(&updated, PointQuery{ operation: .saturating_left, point: selections[index].head() })!
		selections[index].collapse(point.point, SelectionGoal{})
	}
	vim.select_display(selections, SelectionEffects{ no_scroll: true })!
}
