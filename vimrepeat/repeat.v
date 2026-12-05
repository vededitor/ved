// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed normal/repeat.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module vimrepeat

pub fn should_replay(action &Action) bool {
	// skip so that we don't leave the character palette open
	// Skip the palette action so replay cannot leave the character palette open.
	return action.kind() != .show_character_palette
}

pub fn repeatable_insert(action &ReplayableAction) ?Action {
	if action.kind != .action { return none }
	return match action.actions[0].kind() {
		.insert_before, .insert_after, .insert_first_non_whitespace, .insert_end_of_line {
			command(.insert_before)
		}
		.insert_line_above, .insert_line_below { command(.insert_line_below) }
		.toggle_replace { command(.toggle_replace) }
		else { none }
	}
}

fn (action &ReplayableAction) insert_equivalent() ?Action { return repeatable_insert(action) }

pub fn register(host &Host) {
	for kind in [ActionKind.end_repeat, .repeat, .toggle_record, .replay_last_recording] {
		host.install_action(host.id, RegisteredAction{ kind: kind })
	}
}

pub fn (handler RegisteredAction) invoke(mut vim Vim, mut globals Globals, host &Host) {
	match handler.kind {
		.end_repeat {
			globals.dot_replaying = false
			host.switch_mode(host.id, mut vim, .normal, false)
		}
		.repeat { vim.repeat(false, mut globals, host) }
		.toggle_record {
			if register := globals.recording_register {
				globals.recording_register = none
				globals.last_recorded_register = register
			} else {
				host.push_record_operator(host.id, mut vim)
			}
		}
		.replay_last_recording {
			if register := globals.last_recorded_register {
				vim.replay_register(register, mut globals, host)
			}
		}
		else { panic('not a registered repeat handler') }
	}
}

pub fn (mut vim Vim) record_register(register rune, mut globals Globals, host &Host) {
	globals.recording_register = register
	globals.recordings.delete(register)
	globals.ignore_current_insertion = true
	host.clear_operator(host.id, mut vim)
}

pub fn (mut vim Vim) replay_register(register rune, mut globals Globals, host &Host) {
	mut selected_register := register
	mut count := host.take_count(host.id, mut globals) or { uint(1) }
	host.take_forced_motion(host.id, mut globals)
	host.clear_operator(host.id, mut vim)
	if selected_register == `@` {
		selected_register = globals.last_replayed_register or { return }
	}
	if selected_register !in globals.recordings { return }
	mut repeated := []ReplayableAction{}
	for count > 0 {
		append_actions(mut repeated, clone_recording(&globals, selected_register))
		count--
	}
	globals.last_replayed_register = selected_register
	mut replayer := globals.ensure_replayer()
	defer { drop_owned(replayer) }
	replayer.replay(repeated, host)
}

fn clone_recording(globals &Globals, register rune) []ReplayableAction {
	if recording := globals.recordings[register] { return clone_actions(&recording) }
	return []ReplayableAction{}
}

fn push_recording(mut globals Globals, register rune, action ReplayableAction) {
	if register !in globals.recordings {
		globals.recordings[register] = []ReplayableAction{}
	}
	append_recorded_action(mut globals.recordings[register], action)
}

fn append_recorded_action(mut actions []ReplayableAction, action ReplayableAction) {
	actions << action
}

fn last_action_kind(actions &[]ReplayableAction) ?ActionKind {
	if actions.len == 0 { return none }
	return actions[actions.len - 1].action_kind()
}

pub fn (mut vim Vim) repeat(from_insert_mode bool, mut globals Globals, host &Host) {
	if vim.active_operator {
		destroy_actions(mut globals.recording_actions)
		globals.recording_count = none
		globals.dot_recording = false
		globals.stop_recording_after_next_action = false
		host.clear_operator(host.id, mut vim)
		return
	}
	host.take_forced_motion(host.id, mut globals)
	count := host.take_count(host.id, mut globals)
	mut actions := clone_actions(&globals.recorded_actions)
	if actions.len == 0 { return }
	if !globals.has_replayer() {
		if register := globals.recording_register {
			push_recording(mut globals, register, action_event(command(.repeat)))
		}
	}
	selection := globals.recorded_selection
	mut mode := ?Mode(none)
	match selection.kind {
		.single_line, .visual {
			globals.recorded_count = none
			mode = Mode.visual
		}
		.visual_line {
			globals.recorded_count = none
			mode = Mode.visual_line
		}
		.visual_block {
			globals.recorded_count = none
			mode = Mode.visual_block
		}
		.none {
			if count_value := count { globals.recorded_count = count_value }
		}
	}
	// Dot repeat always uses the recorded register, ignoring any "X
	// override, as the register is an inherent part of the recorded action.
	// For numbered registers, Neovim increments on each dot repeat so after
	// using `"1p`, using `.` will equate to `"2p", the next `.` to `"3p`,
	// etc..
	// Dot-repeat always uses the recorded register, ignoring a new "X override.
	// Numbered registers advance on each dot repeat and saturate at register 9.
	recorded_register := globals.recorded_register_for_dot
	mut next_register := ?rune(none)
	if recorded := recorded_register {
		if recorded >= `1` && recorded <= `9` {
			next_register = if recorded < `9` { recorded + 1 } else { rune(`9`) }
		}
	}
	vim.selected_register = if incremented := next_register {
		?rune(incremented)
	} else {
		recorded_register
	}
	if incremented := next_register { globals.recorded_register_for_dot = incremented }
	if mode != ?Mode(vim.mode) {
		if selected_mode := mode { host.switch_mode(host.id, mut vim, selected_mode, false) }
		match selection.kind {
			.single_line {
				if selection.cols > 1 {
					host.visual_motion(host.id, mut vim, Motion{ kind: .right }, uint(selection.cols - 1))
				}
			}
			.visual {
				host.visual_motion(host.id, mut vim, Motion{ kind: .down, display_lines: false }, uint(selection.rows))
				host.visual_motion(host.id, mut vim, Motion{ kind: .start_of_line, display_lines: false }, ?uint(none))
				if selection.cols > 1 {
					host.visual_motion(host.id, mut vim, Motion{ kind: .right }, uint(selection.cols - 1))
				}
			}
			.visual_block {
				host.visual_motion(host.id, mut vim, Motion{ kind: .down, display_lines: false }, uint(selection.rows))
				if selection.cols > 1 {
					host.visual_motion(host.id, mut vim, Motion{ kind: .right }, uint(selection.cols - 1))
				}
			}
			.visual_line {
				host.visual_motion(host.id, mut vim, Motion{ kind: .down, display_lines: false }, uint(selection.rows))
			}
			.none {}
		}
	}
	// insert internally uses repeat to handle counts
	// vim doesn't treat 3a1 as though you literally repeated a1
	// 3 times, instead it inserts the content thrice at the insert position.
	// Insert handles counts by repeating its content at the same insertion
	// position, instead of replaying the original cursor movement each time.
	if to_repeat := actions[0].insert_equivalent() {
		if last_action_kind(&actions) == ?ActionKind(.normal_before) { drop_owned(actions.pop()) }
		mut new_actions := clone_actions(&actions)
		replace_first(mut actions, action_event(to_repeat.boxed_clone()))
		mut repetitions := globals.recorded_count or { uint(1) }
		// if we came from insert mode we're just doing repetitions 2 onwards.
		// From insert mode only repetitions two onward remain to be replayed.
		if from_insert_mode {
			repetitions--
			replace_first(mut new_actions, actions[0].clone())
		}
		for i := uint(1); i < repetitions; i++ {
			append_actions(mut new_actions, clone_actions(&actions))
		}
		new_actions << action_event(command(.normal_before))
		destroy_actions(mut actions)
		append_actions(mut actions, new_actions)
		drop_owned(to_repeat)
	}
	actions << action_event(command(.end_repeat))
	if vim.temp_mode {
		vim.temp_mode = false
		actions << action_event(command(.insert_before))
	}
	globals.dot_replaying = true
	mut replayer := globals.ensure_replayer()
	defer { drop_owned(replayer) }
	replayer.replay(actions, host)
}
