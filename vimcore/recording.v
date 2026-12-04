// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

pub fn take_count(mut globals Globals) ?u64 {
	if globals.dot_replaying { return globals.recorded_count }
	if globals.post_count == none && globals.pre_count == none { return none }
	product := (globals.post_count or { u64(1) }) * (globals.pre_count or { u64(1) })
	count := if sizeof(voidptr) == 4 { u64(u32(product)) } else { product }
	globals.post_count = none
	globals.pre_count = none
	if globals.dot_recording { globals.recording_count = count }
	return count
}

pub fn take_forced_motion(mut globals Globals) bool {
	forced := globals.forced_motion
	globals.forced_motion = false
	return forced
}

fn checked_digit(current u64, digit u64, signed_limit bool) u64 {
	maximum := if sizeof(voidptr) == 4 { u64(4294967295) } else { u64(-1) }
	if digit > maximum || current > (maximum - digit) / 10 { return current }
	next := current * 10 + digit
	signed_max := if sizeof(voidptr) == 4 { u64(2147483647) } else { u64(9223372036854775807) }
	if signed_limit && next >= signed_max { return current }
	return next
}

pub fn (mut vim Vim) push_count_digit(number u64, mut globals Globals, host &Host) ! {
	if vim.operator_stack.len > 0 {
		globals.post_count = checked_digit(globals.post_count or { u64(0) }, number, true)
	} else {
		globals.pre_count = checked_digit(globals.pre_count or { u64(0) }, number, true)
	}
	vim.sync_vim_settings(globals, host)!
}

pub fn (mut vim Vim) start_recording(mut globals Globals, host &Host) ! {
	if globals.dot_replaying { return }
	globals.dot_recording = true
	globals.recording_actions = []ReplayableAction{}
	globals.recording_count = none
	globals.recording_register_for_dot = vim.selected_register
	globals.recorded_selection = RecordedSelection{}
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	data := snap.data()
	assert data.point_selections.len > 0
	oldest := data.point_selections[data.oldest_index]
	newest := data.point_selections[data.newest_index]
	globals.recorded_selection = match vim.mode {
		.visual {
			if newest.end.row == newest.start.row {
				RecordedSelection{ kind: .single_line, cols: newest.end.column - newest.start.column }
			} else {
				RecordedSelection{ kind: .visual, rows: newest.end.row - newest.start.row, cols: newest.end.column }
			}
		}
		.visual_line {
			RecordedSelection{ kind: .visual_line, rows: newest.end.row - newest.start.row }
		}
		.visual_block {
			RecordedSelection{ kind: .visual_block, rows: abs_u32(newest.end.row, oldest.start.row), cols: abs_u32(newest.end.column, oldest.start.column) }
		}
		else { RecordedSelection{} }
	}
}

fn abs_u32(a u32, b u32) u32 { return if a >= b { a - b } else { b - a } }

pub fn (mut vim Vim) stop_replaying(mut globals Globals, host &Host) ! {
	globals.dot_replaying = false
	if globals.replayer.len > 0 {
		mut owner := globals.replayer[0].clone()
		defer { owner.drop() }
		globals.replayer = []Handle{}
		host.call_void(Request{ kind: .stop_replayer, target_id: owner.id() })!
	}
}

pub fn (mut vim Vim) stop_recording(mut globals Globals) {
	if globals.dot_recording { globals.stop_recording_after_next_action = true }
	vim.exit_temporary_mode = vim.temp_mode
}

pub fn (mut vim Vim) stop_recording_immediately(action Action, mut globals Globals) {
	mut owned := action
	defer { owned.drop() }
	if globals.dot_recording {
		globals.recording_actions << ReplayableAction{ action: owned.clone() }
		globals.recorded_actions = globals.recording_actions.clone()
		globals.recording_actions = []ReplayableAction{}
		globals.recorded_count = globals.recording_count
		globals.recording_count = none
		globals.dot_recording = false
		globals.stop_recording_after_next_action = false
	}
	vim.exit_temporary_mode = vim.temp_mode
}

pub fn (mut vim Vim) record_current_action(mut globals Globals, host &Host) ! {
	vim.start_recording(mut globals, host)!
	vim.stop_recording(mut globals)
}

pub fn (mut vim Vim) select_register(register &SharedText, globals &Globals, host &Host) ! {
	chars := register.text().runes()
	if chars.len == 1 { vim.selected_register = chars[0] }
	vim.operator_stack = []Operator{}
	vim.sync_vim_settings(globals, host)!
}

pub fn (mut vim Vim) maybe_pop_operator() ?Operator {
	if vim.operator_stack.len == 0 { return none }
	return vim.operator_stack.pop()
}

pub fn (mut vim Vim) pop_operator(globals &Globals, host &Host) !Operator {
	if vim.operator_stack.len == 0 {
		panic('Operator popped when no operator was on the stack. This likely means there is an invalid keymap config')
	}
	operator := vim.operator_stack.pop()
	vim.sync_vim_settings(globals, host)!
	return operator
}

pub fn (vim &Vim) active_operator() ?Operator {
	if vim.operator_stack.len == 0 { return none }
	return vim.operator_stack[vim.operator_stack.len - 1].clone()
}

pub fn (mut vim Vim) push_operator(operator Operator, mut globals Globals, host &Host) ! {
	if operator.starts_dot_recording() { vim.start_recording(mut globals, host)! }
	if operator.kind in [.add_surrounds, .change_surrounds, .delete_surrounds, .exchange] {
		vim.operator_stack = []Operator{}
	}
	vim.operator_stack << operator
	vim.sync_vim_settings(globals, host)!
}

pub fn (mut vim Vim) clear_operator(mut globals Globals, host &Host) ! {
	if vim.operator_stack.len > 0 && vim.operator_stack[vim.operator_stack.len - 1].kind == .helix_jump {
		vim.clear_helix_jump_ui(host)!
	}
	_ = take_count(mut globals)
	_ = take_forced_motion(mut globals)
	vim.selected_register = none
	vim.operator_stack = []Operator{}
	vim.sync_vim_settings(globals, host)!
}

// Popped operators own their string/label/target arrays even when the caller
// only needs to remove the operator before installing its next state.
fn (mut vim Vim) pop_operator_void(globals &Globals, host &Host) ! {
	operator := vim.pop_operator(globals, host)!
	drop_owned(operator)
}
