// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

// External selection transactions retain the editor while every local branch
// computes its own anchor/display changes. Finalization runs on early errors too.
fn begin_change(editor &Handle, no_scroll bool, host &Host) ! {
	host.editor_call_void(editor, Request{ kind: .begin_selection_change, flag: no_scroll })!
}

fn end_change(editor &Handle, host &Host) {
	host.editor_call_void(editor, Request{ kind: .end_selection_change }) or {
		message := err.msg()
		host.log(&message)
		return
	}
}

fn display_query(host &Host, snapshot &Snapshot, operation PointOperation, point Point) !Point {
	return host.query(snapshot, PointQuery{ operation: operation, point: point })!.point
}

fn anchor_display(host &Host, snapshot &Snapshot, anchor Anchor) !Point {
	return host.query(snapshot, PointQuery{ operation: .anchor_to_display, anchor: anchor })!.point
}

pub fn (mut vim Vim) switch_mode(mode Mode, leave_selections bool, mut globals Globals, host &Host) ! {
	if vim.temp_mode && mode == .normal {
		vim.temp_mode = false
		vim.switch_mode(.normal, leave_selections, mut globals, host)!
		vim.switch_mode(.insert, false, mut globals, host)!
		return
	} else if vim.temp_mode && mode !in [.visual, .visual_line, .visual_block] {
		vim.temp_mode = false
	}
	last_mode := vim.mode
	prior_mode := vim.last_mode
	prior_tx := vim.current_tx
	vim.last_mode = last_mode
	vim.mode = mode
	vim.operator_stack = []Operator{}
	vim.selected_register = none
	vim.sibling_void(mut globals, Request{ kind: .cancel_running_command }, host)!
	if mode == .normal || mode != last_mode {
		vim.current_tx = none
		vim.current_anchor = none
		if mode != .insert { vim.helix_append_state = none }
		vim.call_editor_void(Request{ kind: .clear_selection_drag }, host)!
	}
	_ = take_forced_motion(mut globals)
	if mode !in [.insert, .replace] { _ = take_count(mut globals) }
	vim.sync_vim_settings(globals, host)!
	if globals.settings.toggle_relative_line_numbers && vim.mode != vim.last_mode && (vim.mode == .insert || vim.last_mode == .insert) {
		vim.call_editor_void(Request{ kind: .set_relative_lines, optional_flag: vim.mode != .insert }, host)!
	}
	if globals.helix_enabled {
		if vim.mode == .normal {
			vim.mode = .helix_normal
		} else if vim.mode == .visual {
			vim.mode = .helix_select
		}
	}
	if last_mode == .insert && vim.mode in [.normal, .helix_normal] {
		vim.defer_action(.refresh_selection_anchors, 0, false, host)!
	}
	if leave_selections { return }
	if !mode.is_visual() && last_mode.is_visual() && !last_mode.is_helix() {
		vim.sibling_void(mut globals, Request{ kind: .create_visual_marks, mode: last_mode }, host)!
	}
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	if last_mode != .visual_block && last_mode.is_visual() && mode == .visual_block {
		vim.sibling_void(mut globals, Request{ kind: .visual_block_motion_identity, flag: true }, host)!
	}
	if last_mode in [.insert, .replace] {
		if tx := prior_tx {
			host.editor_call_void(&editor, Request{ kind: .group_until_transaction, transaction: tx })!
		}
	}
	begin_change(&editor, true, host)!
	defer { end_change(&editor, host) }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	if last_mode == .visual_block && mode !in [.visual_block, .insert] {
		data := snap.data()
		assert data.anchors.len > 0
		tail := data.anchors[data.oldest_index].tail()
		head := data.anchors[data.newest_index].head()
		host.editor_call_void(&editor, Request{ kind: .select_anchor_ranges, ranges: [AnchorRange{ start: tail, end: head }] })!
		snap = host.snapshot(host.runtime.resource(), editor.id())!
	} else if last_mode == .insert && prior_mode == .visual_block && mode != .visual_block {
		data := snap.data()
		assert data.anchors.len > 0
		pos := data.anchors[data.first_index].head()
		host.editor_call_void(&editor, Request{ kind: .select_anchor_ranges, ranges: [AnchorRange{ start: pos, end: pos }] })!
		snap = host.snapshot(host.runtime.resource(), editor.id())!
	}
	if !last_mode.is_visual() && mode.is_visual() {
		if mut pending := snap.data().pending {
			equal := host.query(&snap, PointQuery{ operation: .compare_anchors, anchor: pending.start, other_anchor: pending.end })!.ordering == 0
			if pending.reversed && !equal && vim.extended_pending_selection_id != ?u64(pending.id) {
				end := host.query(&snap, PointQuery{ operation: .anchor_to_point, anchor: pending.end })!.point
				display := display_query(host, &snap, .buffer_to_display, end)!
				moved := display_query(host, &snap, .move_right, display)!
				buffer_point := display_query(host, &snap, .display_to_buffer, moved)!
				pending.end = host.query(&snap, PointQuery{ operation: .anchor_before, point: buffer_point })!.anchor
				host.editor_call_void(&editor, Request{ kind: .set_pending_anchor, pending: pending })!
				vim.extended_pending_selection_id = pending.id
				snap = host.snapshot(host.runtime.resource(), editor.id())!
			}
		}
	}
	mut selections := snap.data().selections.clone()
	for i in 0 .. selections.len {
		if last_mode.is_visual() && !last_mode.is_helix() && !mode.is_visual() {
			mut point := selections[i].head()
			if !selections[i].reversed && !selections[i].is_empty() {
				point = display_query(host, &snap, .move_left, point)!
			} else if selections[i].is_empty() {
				point = host.query(&snap, PointQuery{ operation: .clip_point, point: point, bias: .left })!.point
			}
			selections[i].collapse(point, selections[i].goal)
		} else if !last_mode.is_visual() && mode.is_visual() {
			if selections[i].is_empty() {
				selections[i].end = display_query(host, &snap, .move_right, selections[i].start)!
			}
		}
	}
	host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
}
