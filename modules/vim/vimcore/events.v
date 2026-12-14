// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

pub fn (mut vim Vim) observe_keystrokes(event &KeystrokeEvent, mut globals Globals, host &Host) ! {
	if vim.exit_temporary_mode {
		vim.exit_temporary_mode = false
		if action := copy_option(event.action) {
			if action.kind == .temporary_normal { return }
		}
		vim.switch_mode(.insert, false, mut globals, host)!
	}
	if action := copy_option(event.action) {
		if action_name(&action).starts_with('vim::') { return }
	} else if event.pending_keystrokes || event.keystroke.ime_in_progress {
		return
	}
	if operator := vim.active_operator() {
		if operator.kind == .literal {
			vim.sibling_void(mut globals, Request{ kind: .handle_literal_keystroke, text: operator.prefix.text.clone(), action: copy_option(event.action) or { Action{} }, name: event.keystroke.key.clone(), flag: event.keystroke.control, flag2: event.keystroke.alt, keystroke: event.clone() }, host)!
		} else if operator.kind == .helix_jump && event.action == none {
			keys := event.keystroke.key.runes()
			if !event.keystroke.control && !event.keystroke.alt && !event.keystroke.platform && !event.keystroke.function && keys.len == 1 {
				vim.handle_helix_jump_input(operator, keys[0], mut globals, host)!
				host.call_void(Request{ kind: .stop_propagation })!
			}
		} else if !operator.is_waiting(vim.mode) {
			vim.clear_operator(mut globals, host)!
			vim.stop_recording_immediately(Action{ kind: .clear_operators }, mut globals)
		}
	}
}

pub fn (mut vim Vim) handle_editor_event(event &EditorEvent, mut globals Globals, host &Host) ! {
	match event.kind {
		.focused { vim.focused(true, mut globals, host)! }
		.blurred { vim.blurred(mut globals, host)! }
		.selections_changed {
			if event.local { vim.local_selections_changed(mut globals, host)! }
		}
		.input_ignored {
			mut text := shared_text(event.text.clone())
			defer { text.drop() }
			vim.input_ignored(&text, mut globals, host)!
			vim.sibling_void(mut globals, Request{ kind: .observe_insertion, text: event.text.clone() }, host)!
		}
		.input_handled {
			vim.sibling_void(mut globals, Request{ kind: .observe_insertion, text: event.text.clone(), utf16_range: event.utf16_range }, host)!
		}
		.transaction_begun { vim.transaction_begun(event.transaction) }
		.transaction_undone { vim.transaction_undone(event.transaction, mut globals, host)! }
		.edited { vim.sibling_void(mut globals, Request{ kind: .push_to_change_list }, host)! }
		.focused_in { vim.sync_vim_settings(globals, host)! }
		.cursor_shape_changed { vim.cursor_shape_changed(globals, host)! }
		.pushed_to_nav_history {
			if mut editor := vim.editor() {
				defer { editor.drop() }
				mark := if event.is_deactivate { '"' } else { "'" }
				vim.sibling_void(mut globals, Request{ kind: .set_mark, target_id: editor.id(), name: mark, anchors: [event.anchor] }, host)!
			}
		}
		.other {}
	}
}

pub fn (mut vim Vim) focused(preserve_selection bool, mut globals Globals, host &Host) ! {
	if vim.search.prior_selections.len > 0 {
		mut maybe_pane := vim.pane(host)!
		defer { maybe_pane.drop() }
		if maybe_pane.values.len > 0 {
			mut result := host.call(Request{ kind: .search_bar_open, target_id: maybe_pane.values[0].id() })!
			defer { result.drop() }
			if result.flag { vim.search.prior_selections = []AnchorRange{} }
		}
	}
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	data := snap.data()
	assert data.anchors.len > 0
	newest := data.anchors[data.newest_index]
	empty := host.query(&snap, PointQuery{ operation: .compare_anchors, anchor: newest.start, other_anchor: newest.end })!.ordering == 0
	if data.full_mode && !empty && vim.mode == .normal && data.leader_id == none {
		if preserve_selection {
			vim.switch_mode(.visual, true, mut globals, host)!
		} else {
			host.editor_call_void(&editor, Request{ kind: .set_clip, flag: false })!
			begin_change(&editor, true, host)!
			defer { end_change(&editor, host) }
			mut selections := data.selections.clone()
			for i in 0 .. selections.len {
				selections[i].collapse(selections[i].start, selections[i].goal)
			}
			host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
		}
	}
	host.call_void(Request{ kind: .focused_event, vim_id: vim.id })!
	vim.sync_vim_settings(globals, host)!
	if globals.settings.toggle_relative_line_numbers {
		mut different := true
		if globals.focused.len > 0 {
			if mut old := globals.focused[0].upgrade() {
				defer { old.drop() }
				different = old.id() != vim.id
				if different {
					mut cell := unsafe { old.owner.get() }
					cell.values[0].call_editor_void(Request{ kind: .set_relative_lines, optional_flag: none }, host)!
				}
			}
		}
		if different {
			host.editor_call_void(&editor, Request{ kind: .set_relative_lines, optional_flag: vim.mode != .insert })!
		}
	}
	globals.focused = [vim.weak_self_clone()!]
}

pub fn (mut vim Vim) blurred(mut globals Globals, host &Host) ! {
	vim.stop_recording_immediately(Action{ kind: .normal_before }, mut globals)
	vim.sibling_void(mut globals, Request{ kind: .store_visual_marks }, host)!
	vim.clear_operator(mut globals, host)!
	if vim.cursor_shape(globals) == .block {
		vim.call_editor_void(Request{ kind: .set_cursor, count: u64(CursorShape.hollow) }, host)!
	}
}

pub fn (mut vim Vim) transaction_begun(id u64) {
	mut recorded := vim.mode
	if vim.mode in [.insert, .replace, .normal] && vim.current_tx == none {
		vim.current_tx = id
		recorded = vim.last_mode
	}
	if recorded in [.visual_line, .visual_block] { vim.undo_modes[id] = recorded }
}

pub fn (mut vim Vim) transaction_undone(id u64, mut globals Globals, host &Host) ! {
	if vim.mode !in [.visual_line, .visual_block, .visual, .helix_select, .normal] { return }
	if mut editor := vim.editor() {
		defer { editor.drop() }
		begin_change(&editor, true, host)!
		defer { end_change(&editor, host) }
		mut snap := host.snapshot(host.runtime.resource(), editor.id())!
		defer { snap.drop() }
		mut selections := snap.data().selections.clone()
		if vim.mode != .normal {
			original := vim.undo_modes[id] or { Mode.normal }
			if original == .visual_block {
				assert snap.data().anchors.len > 0
				mut first := snap.data().anchors[snap.data().first_index]
				first.collapse(first.start, first.goal)
				host.editor_call_void(&editor, Request{ kind: .select_anchors, anchor_selections: [first] })!
			} else {
				for i in 0 .. selections.len {
					point := if original == .visual_line {
						buffer_point := display_query(host, &snap, .display_to_buffer, selections[i].start)!
						display_query(host, &snap, .previous_line_boundary, buffer_point)!
					} else {
						display_query(host, &snap, .clip_at_line_end, selections[i].start)!
					}
					selections[i].collapse(point, if original == .visual_line {
						SelectionGoal{}
					} else {
						selections[i].goal
					})
				}
				host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
			}
		} else {
			for i in 0 .. selections.len {
				selections[i].collapse(display_query(host, &snap, .clip_at_line_end, selections[i].end)!, selections[i].goal)
			}
			host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
		}
	}
	if vim.mode != .normal { vim.switch_mode(.normal, true, mut globals, host)! }
}

pub fn (mut vim Vim) local_selections_changed(mut globals Globals, host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	data := snap.data()
	if data.leader_id != none { return }
	assert data.anchors.len > 0
	newest := data.anchors[data.newest_index]
	multi := data.anchors.len > 1
	if vim.mode == .insert && vim.current_tx != none {
		if current := vim.current_anchor {
			if current != newest {
				if tx := vim.current_tx {
					vim.current_tx = none
					host.editor_call_void(&editor, Request{ kind: .group_until_transaction, transaction: tx })!
				}
			}
		} else {
			vim.current_anchor = newest
		}
	} else if vim.mode == .normal && newest.start != newest.end {
		vim.switch_mode(if newest.goal.kind == .horizontal_range {
			Mode.visual_block
		} else {
			Mode.visual
		}, false, mut globals, host)!
	} else if newest.start == newest.end && !multi && vim.mode in [.visual, .visual_line,
		.visual_block] {
		vim.switch_mode(.normal, false, mut globals, host)!
	}
}
