// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/vim/src/insert.rs.
module vimcore

// All positions in one insert_characters request refer to the same buffer snapshot.
pub struct CharacterInsertion implements Copy {
pub:
	point Point
	character rune
}

fn register_insert(entity &SharedVim, editor &Handle, host &Host) ! {
	/// Switches to normal mode with cursor positioned before the current character.
	entity.action(editor, .normal_before, host)!
	/// Temporarily switches to normal mode for one command.
	entity.action(editor, .temporary_normal, host)!
	/// Inserts the next character from the line above into the current line.
	entity.action(editor, .insert_from_above, host)!
	/// Inserts the next character from the line below into the current line.
	entity.action(editor, .insert_from_below, host)!
}

fn (mut vim Vim) normal_before(action &Action, mut globals Globals, host &Host) ! {
	if vim.operator_stack.len > 0 {
		vim.operator_stack = []Operator{}
		vim.sync_vim_settings(globals, host)!
		return
	}
	count := take_count(mut globals) or { u64(1) }
	_ = take_forced_motion(mut globals)
	vim.stop_recording_immediately(action.clone(), mut globals)
	if count > 1 && !globals.dot_replaying {
		vim.sibling_void(mut globals, Request{ kind: .repeat_insert, flag: true, count: count }, host)!
		return
	}
	vim.sibling_void(mut globals, Request{ kind: .create_mark, text: '^' }, host)!
	if globals.helix_enabled {
		// Restore the pre-append selections only if nothing happened in
		// insert mode: no edits (tracked by current_tx/current_anchor)
		// and the cursors are still where the append left them.
		state := vim.helix_append_state
		vim.helix_append_state = none
		vim.call_editor_void(Request{ kind: .dismiss_menus_and_popups, flag: false }, host)!
		if saved := state {
			if vim.current_tx == none && vim.current_anchor == none {
				vim.restore_append_selection(&saved, host)!
			}
		}
		vim.switch_mode(.helix_normal, false, mut globals, host)!
		return
	}
	vim.call_editor_void(Request{ kind: .dismiss_menus_and_popups, flag: false }, host)!
	vim.move_before_insert(host)!
	vim.switch_mode(.normal, false, mut globals, host)!
}

fn (vim &Vim) restore_append_selection(saved &HelixAppendState, host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	current := &snap.data().anchors
	if current.len != saved.cursors_after_append.len { return }
	for i, item in *current {
		if AnchorRange{start: item.start, end: item.end} != saved.cursors_after_append[i] { return }
	}
	begin_change(&editor, false, host)!
	defer { end_change(&editor, host) }
	host.editor_call_void(&editor, Request{ kind: .select_anchor_ranges, ranges: saved.selections_before_append.clone() })!
}

fn (vim &Vim) move_before_insert(host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	begin_change(&editor, false, host)!
	defer { end_change(&editor, host) }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	mut selections := snap.data().selections.clone()
	for mut selection in selections {
		head := selection.head()
		column := if head.column == 0 { u32(0) } else { head.column - 1 }
		clipped := host.query(&snap, PointQuery{ operation: .clip_point, point: Point{head.row, column}, bias: .left })!
		selection.collapse(clipped.point, SelectionGoal{})
	}
	host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
}

fn (mut vim Vim) temporary_normal(mut globals Globals, host &Host) ! {
	vim.switch_mode(.normal, true, mut globals, host)!
	vim.temp_mode = true
}

fn (vim &Vim) insert_around(below bool, host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	mut edits := []CharacterInsertion{}
	for selection in snap.data().point_selections {
		point := selection.head()
		if !below && point.row == 0 { continue }
		row := if below { point.row + 1 } else { point.row - 1 }
		source := host.query(&snap, PointQuery{ operation: .buffer_character_at,
			point: Point{row, point.column}, bias: .left })!
		if ch := source.character {
			if ch != `\n` { edits << CharacterInsertion{point, ch} }
		}
	}
	host.editor_call_void(&editor, Request{ kind: .insert_characters, insertions: edits })!
}
