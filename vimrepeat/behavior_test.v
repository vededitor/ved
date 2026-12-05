// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module vimrepeat

import sync.arc

__global (
	window_queue        []WindowTask
	app_queue           []ObservationTask
	installed_handlers  []RegisteredAction
	events              []string
	dispatched          []ActionKind
	clone_calls         int
	capture_drops       int
	workspace_releases  int
	editor_releases     int
	workspace_available bool
	editor_available    bool
	nested_dispatch     bool
	nested_dispatched   bool
	apply_end_repeat    bool
	host_vim            Vim
)

struct CapturedAction implements Owned, Drop, Action {
	owner arc.Arc[int]
}

fn (action &CapturedAction) kind() ActionKind { return .other }

fn (action &CapturedAction) boxed_clone() Action {
	clone_calls++
	return CapturedAction{ owner: action.owner.clone() }
}

@[markused]
fn (mut action CapturedAction) drop() {
	capture_drops++
	action.owner.drop()
}

fn fixture() Host {
	for window_queue.len > 0 { drop_owned(window_queue.pop()) }
	for app_queue.len > 0 { drop_owned(app_queue.pop()) }
	installed_handlers.clear()
	events.clear()
	dispatched.clear()
	clone_calls = 0
	capture_drops = 0
	workspace_releases = 0
	editor_releases = 0
	workspace_available = true
	editor_available = true
	nested_dispatch = false
	nested_dispatched = false
	apply_end_repeat = true
	host_vim = Vim{}
	return Host{
		install_action:            install
		defer_window:              queue_window
		defer_app:                 queue_app
		workspace_for_window:      workspace_for_window
		active_editor:             active_editor
		finalize_last_transaction: finalize
		dispatch_action:           dispatch
		observe_action:            observe
		replay_insert_event:       insert_text
		log_error:                 log_error
		take_count:                take_count
		take_forced_motion:        take_forced
		clear_operator:            clear_operator
		push_record_operator:      record_operator
		switch_mode:               switch_mode
		visual_motion:             visual_motion
	}
}

fn install(_ u64, action RegisteredAction) { installed_handlers << action }

fn queue_window(_ u64, task WindowTask) { window_queue << task }

fn queue_app(_ u64, task ObservationTask) { app_queue << task }

fn workspace_for_window(_ u64) ?arc.Arc[Workspace] {
	if !workspace_available { return none }
	return arc.new(Workspace{ release: release_workspace })
}

fn active_editor(_ u64, _ &Workspace) ?arc.Arc[Editor] {
	if !editor_available { return none }
	return arc.new(Editor{ release: release_editor })
}

fn release_workspace(_ u64) { workspace_releases++ }

fn release_editor(_ u64) { editor_releases++ }

fn finalize(_ u64, _ &Editor) { events << 'finalize' }

fn dispatch(_ u64, action Action, mut globals Globals) {
	defer { drop_owned(action) }
	kind := action.kind()
	host := current_host()
	dispatched << kind
	events << 'dispatch:${kind}'
	if kind == .end_repeat && apply_end_repeat {
		RegisteredAction{ kind: .end_repeat }.invoke(mut host_vim, mut globals, &host)
	}
	if nested_dispatch && !nested_dispatched && kind == .other {
		nested_dispatched = true
		mut replayer := globals.ensure_replayer()
		defer { drop_owned(replayer) }
		replayer.replay([action_event(command(.insert_before))], &host)
	}
}

fn observe(_ u64, action Action, mut _ Globals) {
	defer { drop_owned(action) }
	events << 'observe:${action.kind()}'
}

fn insert_text(_ u64, _ &Editor, text &string, range ?Utf16Range) {
	if value := range {
		events << 'insert:${*text}:${value.start}:${value.end}'
	} else {
		events << 'insert:${*text}:none'
	}
}

fn log_error(_ u64, message &string) { events << 'error:${*message}' }

fn take_count(_ u64, mut globals Globals) ?uint {
	value := globals.pending_count
	globals.pending_count = none
	return value
}

fn take_forced(_ u64, mut globals Globals) { globals.forced_motion_pending = false }

fn clear_operator(_ u64, mut vim Vim) {
	vim.active_operator = false
	events << 'clear_operator'
}

fn record_operator(_ u64, mut vim Vim) {
	vim.active_operator = true
	events << 'record_operator'
}

fn switch_mode(_ u64, mut vim Vim, mode Mode, leave_selections bool) {
	vim.mode = mode
	events << 'mode:${mode}:${leave_selections}'
}

fn visual_motion(_ u64, mut _ Vim, motion Motion, count ?uint) {
	if value := count {
		events << 'motion:${motion.kind}:${motion.display_lines}:${value}'
	} else {
		events << 'motion:${motion.kind}:${motion.display_lines}:none'
	}
}

// Constructing this stateless handle must not reset the owning task queues.
fn current_host() Host {
	return Host{
		install_action:            install
		defer_window:              queue_window
		defer_app:                 queue_app
		workspace_for_window:      workspace_for_window
		active_editor:             active_editor
		finalize_last_transaction: finalize
		dispatch_action:           dispatch
		observe_action:            observe
		replay_insert_event:       insert_text
		log_error:                 log_error
		take_count:                take_count
		take_forced_motion:        take_forced
		clear_operator:            clear_operator
		push_record_operator:      record_operator
		switch_mode:               switch_mode
		visual_motion:             visual_motion
	}
}

fn run_one_window(mut globals Globals, host &Host) {
	task := WindowTask(window_queue.pop_left())
	run_window_task(task, mut globals, host)
}

fn drain(mut globals Globals, host &Host) {
	mut iterations := 0
	for window_queue.len > 0 || app_queue.len > 0 {
		iterations++
		assert iterations < 30000
		if app_queue.len > 0 {
			task := ObservationTask(app_queue.pop_left())
			run_observation_task(task, mut globals, host)
		} else {
			run_one_window(mut globals, host)
		}
	}
}

fn recording_kind(globals &Globals, register rune, index int) ?ActionKind {
	if recording := globals.recordings[register] {
		return recording[index].action_kind()
	}
	return none
}

fn test_registered_callbacks_toggle_record_end_repeat_and_missing_last_recording() {
	host := fixture()
	register(&host)
	assert installed_handlers.map(it.kind) == [.end_repeat, .repeat, .toggle_record,
		.replay_last_recording]
	mut vim := Vim{ mode: .insert }
	mut globals := Globals{ dot_replaying: true }
	installed_handlers[0].invoke(mut vim, mut globals, &host)
	assert vim.mode == .normal && !globals.dot_replaying
	installed_handlers[2].invoke(mut vim, mut globals, &host)
	assert vim.active_operator
	globals.recording_register = `q`
	installed_handlers[2].invoke(mut vim, mut globals, &host)
	assert globals.recording_register == none
	assert globals.last_recorded_register == ?rune(`q`)
	globals.last_recorded_register = none
	globals.pending_count = uint(7)
	installed_handlers[3].invoke(mut vim, mut globals, &host)
	assert globals.pending_count == ?uint(7)
	assert window_queue.len == 0
	drop_owned(globals)
}

fn test_repeatable_insert_classification_and_palette_skip() {
	for kind in [ActionKind.insert_before, .insert_after, .insert_first_non_whitespace,
		.insert_end_of_line, .insert_line_above, .insert_line_below, .toggle_replace, .other] {
		event := action_event(command(kind))
		if result := repeatable_insert(&event) {
			expected := match kind {
				.insert_line_above, .insert_line_below { ActionKind.insert_line_below }
				.toggle_replace { ActionKind.toggle_replace }
				else { ActionKind.insert_before }
			}
			assert result.kind() == expected
			drop_owned(result)
		} else {
			assert kind == .other
		}
		drop_owned(event)
	}
	text := arc.new('text')
	weak := text.downgrade()
	insertion := insertion_event(text, none)
	assert repeatable_insert(&insertion) == none
	drop_owned(insertion)
	assert weak.upgrade() == none
	host := fixture()
	mut globals := Globals{ dot_replaying: true }
	mut replayer := globals.ensure_replayer()
	replayer.replay([action_event(command(.show_character_palette))], &host)
	drop_owned(replayer)
	drain(mut globals, &host)
	assert dispatched.len == 0 && app_queue.len == 0
	assert !globals.has_replayer() && !globals.dot_replaying
	drop_owned(globals)
}

fn test_replay_dispatch_observe_finalize_insertion_and_capture_destruction() {
	host := fixture()
	mut globals := Globals{ dot_replaying: true }
	mut replayer := globals.ensure_replayer()
	weak_replayer := replayer.downgrade()
	capture := arc.new(7)
	weak_capture := capture.downgrade()
	text := arc.new('é')
	weak_text := text.downgrade()
	replayer.replay([
		action_event(CapturedAction{ owner: capture }),
		insertion_event(text, Utf16Range{ start: -1, end: 2 }),
	], &host)
	assert replayer.owner_count() == 3
	drop_owned(replayer)
	assert globals.replayer_owner_count() == 2
	drain(mut globals, &host)
	assert events == ['dispatch:other', 'finalize', 'observe:other', 'insert:é:-1:2']
	assert clone_calls == 3 && capture_drops == 4
	assert weak_capture.upgrade() == none
	assert weak_text.upgrade() == none
	assert weak_replayer.upgrade() == none
	assert workspace_releases == 2 && editor_releases == 2
	assert !globals.has_replayer() && !globals.dot_replaying
	drop_owned(globals)
}

fn test_nested_replay_splices_at_next_index_without_second_start_task() {
	host := fixture()
	nested_dispatch = true
	mut globals := Globals{}
	mut replayer := globals.ensure_replayer()
	replayer.replay([action_event(command(.other)), action_event(command(.insert_after))], &host)
	drop_owned(replayer)
	drain(mut globals, &host)
	assert dispatched == [.other, .insert_before, .insert_after]
	assert events.filter(it == 'finalize').len == 1
	drop_owned(globals)
}

fn test_record_register_replaces_owned_recording_and_sets_ignore_flag() {
	host := fixture()
	text := arc.new('old recording')
	weak := text.downgrade()
	mut globals := Globals{}
	globals.recordings[`q`] = [insertion_event(text, none)]
	mut vim := Vim{ active_operator: true }
	vim.record_register(`q`, mut globals, &host)
	assert globals.recording_register == ?rune(`q`)
	assert `q` !in globals.recordings
	assert globals.ignore_current_insertion && !vim.active_operator
	assert weak.upgrade() == none
	assert events == ['clear_operator']
	drop_owned(globals)
}

fn test_macro_count_at_register_and_missing_recordings_consume_pending_state() {
	host := fixture()
	mut globals := Globals{ pending_count: uint(3), forced_motion_pending: true, last_replayed_register: rune(`q`) }
	globals.recordings[`q`] = [action_event(command(.other))]
	mut vim := Vim{ active_operator: true }
	vim.replay_register(`@`, mut globals, &host)
	assert globals.pending_count == none && !globals.forced_motion_pending && !vim.active_operator
	assert globals.last_replayed_register == ?rune(`q`)
	drain(mut globals, &host)
	assert dispatched == [.other, .other, .other]
	globals.pending_count = uint(4)
	globals.forced_motion_pending = true
	vim.replay_register(`z`, mut globals, &host)
	assert globals.pending_count == none && !globals.forced_motion_pending
	assert globals.last_replayed_register == ?rune(`q`)
	globals.last_replayed_register = none
	globals.pending_count = uint(2)
	vim.replay_register(`@`, mut globals, &host)
	assert globals.pending_count == none && window_queue.len == 0
	drop_owned(globals)
}

fn test_dot_register_increment_saturation_and_macro_recording_side_effect() {
	host := fixture()
	mut globals := Globals{ recording_register: rune(`q`), recorded_register_for_dot: rune(`1`) }
	globals.recorded_actions << action_event(command(.other))
	mut vim := Vim{ selected_register: rune(`z`) }
	vim.repeat(false, mut globals, &host)
	assert vim.selected_register == ?rune(`2`)
	assert globals.recorded_register_for_dot == ?rune(`2`)
	assert globals.recordings[`q`].len == 1
	assert recording_kind(&globals, `q`, 0) == ?ActionKind(.repeat)
	drain(mut globals, &host)
	globals.recorded_register_for_dot = rune(`9`)
	vim.repeat(false, mut globals, &host)
	assert vim.selected_register == ?rune(`9`)
	drain(mut globals, &host)
	globals.recorded_register_for_dot = rune(`b`)
	vim.repeat(false, mut globals, &host)
	assert vim.selected_register == ?rune(`b`)
	drain(mut globals, &host)
	drop_owned(globals)
}

fn test_visual_selection_reconstruction_and_existing_mode_short_circuit() {
	host := fixture()
	mut globals := Globals{ recorded_count: uint(4), recorded_selection: RecordedSelection{ kind: .visual, rows: 2, cols: 3 } }
	globals.recorded_actions << action_event(command(.other))
	mut vim := Vim{}
	vim.repeat(false, mut globals, &host)
	assert globals.recorded_count == none
	assert events == ['mode:visual:false', 'motion:down:false:2', 'motion:start_of_line:false:none',
		'motion:right:false:2']
	drain(mut globals, &host)
	events.clear()
	vim.mode = .visual
	vim.repeat(false, mut globals, &host)
	assert events.len == 0
	drain(mut globals, &host)
	for selection in [RecordedSelection{ kind: .single_line, cols: 1 },
		RecordedSelection{ kind: .visual_line, rows: 3 },
		RecordedSelection{ kind: .visual_block, rows: 2, cols: 4 }] {
		events.clear()
		vim.mode = .normal
		globals.recorded_selection = selection
		vim.repeat(false, mut globals, &host)
		match selection.kind {
			.single_line {
				assert events == ['mode:visual:false']
			}
			.visual_line {
				assert events == ['mode:visual_line:false', 'motion:down:false:3']
			}
			else {
				assert events == ['mode:visual_block:false', 'motion:down:false:2',
					'motion:right:false:3']
			}
		}
		drain(mut globals, &host)
	}
	drop_owned(globals)
}

fn insert_recording() []ReplayableAction {
	return [action_event(command(.insert_after)), insertion_event(arc.new('x'), none),
		action_event(command(.normal_before))]
}

fn test_insert_count_normalization_temp_mode_and_from_insert_remainder() {
	host := fixture()
	mut globals := Globals{ recorded_count: uint(3), recorded_actions: insert_recording() }
	mut vim := Vim{ temp_mode: true }
	vim.repeat(false, mut globals, &host)
	assert !vim.temp_mode
	drain(mut globals, &host)
	assert dispatched == [.insert_after, .insert_before, .insert_before, .normal_before, .end_repeat,
		.insert_before]
	assert events.filter(it == 'insert:x:none').len == 3
	events.clear()
	dispatched.clear()
	vim.repeat(true, mut globals, &host)
	drain(mut globals, &host)
	assert dispatched == [.insert_before, .insert_before, .normal_before, .end_repeat]
	assert events.filter(it == 'insert:x:none').len == 2
	drop_owned(globals)
}

fn test_active_operator_cancels_recording_without_consuming_count() {
	host := fixture()
	text := arc.new('partial')
	weak := text.downgrade()
	mut globals := Globals{ recording_count: uint(2), dot_recording: true, stop_recording_after_next_action: true, pending_count: uint(5), forced_motion_pending: true }
	globals.recording_actions << insertion_event(text, none)
	mut vim := Vim{ active_operator: true }
	vim.repeat(false, mut globals, &host)
	assert globals.recording_actions.len == 0 && globals.recording_count == none
	assert !globals.dot_recording && !globals.stop_recording_after_next_action
	assert globals.pending_count == ?uint(5) && globals.forced_motion_pending
	assert !vim.active_operator && events == ['clear_operator']
	assert weak.upgrade() == none
	drop_owned(globals)
}

fn test_stop_and_unavailable_workspace_editor_preserve_source_early_return() {
	host := fixture()
	mut globals := Globals{ dot_replaying: true }
	mut replayer := globals.ensure_replayer()
	replayer.replay([action_event(command(.other))], &host)
	stop(replayer)
	drain(mut globals, &host)
	assert dispatched.len == 0 && !globals.has_replayer() && !globals.dot_replaying
	drop_owned(globals)
	for missing_workspace in [false, true] {
		workspace_available = !missing_workspace
		editor_available = false
		text := arc.new('unavailable')
		weak := text.downgrade()
		mut state := Globals{ dot_replaying: true }
		mut handle := state.ensure_replayer()
		handle.replay([insertion_event(text, none)], &host)
		drop_owned(handle)
		drain(mut state, &host)
		assert state.has_replayer() && state.dot_replaying
		assert window_queue.len == 0
		drop_owned(state)
		assert weak.upgrade() == none
	}
}

fn test_action_limit_aborts_at_ten_thousand_and_cleans_global_owner() {
	host := fixture()
	apply_end_repeat = false
	mut globals := Globals{ dot_replaying: true }
	mut actions := []ReplayableAction{}
	for _ in 0 .. 10001 { actions << action_event(command(.other)) }
	mut replayer := globals.ensure_replayer()
	weak := replayer.downgrade()
	replayer.replay(actions, &host)
	drop_owned(replayer)
	drain(mut globals, &host)
	assert dispatched.len == 10000
	assert events.last() == 'error:Aborting replay after 10000 actions'
	assert !globals.dot_replaying && !globals.has_replayer()
	assert weak.upgrade() == none
	drop_owned(globals)
}

fn test_dropping_queued_callback_releases_captured_replayer_and_native_actions() {
	host := fixture()
	capture := arc.new(7)
	weak_capture := capture.downgrade()
	mut globals := Globals{}
	mut replayer := globals.ensure_replayer()
	weak_replayer := replayer.downgrade()
	replayer.replay([action_event(CapturedAction{ owner: capture })], &host)
	drop_owned(replayer)
	assert globals.replayer_owner_count() == 2
	drop_owned(window_queue.pop())
	assert globals.replayer_owner_count() == 1
	drop_owned(globals)
	assert weak_capture.upgrade() == none
	assert weak_replayer.upgrade() == none
	assert clone_calls == 0 && capture_drops == 1
}

fn test_remaining_global_recordings_and_cancelled_observation_destroy_captures() {
	host := fixture()
	stored_capture := arc.new(3)
	weak_stored := stored_capture.downgrade()
	stored_text := arc.new('unplayed')
	weak_text := stored_text.downgrade()
	mut stored := Globals{}
	stored.recordings[`a`] = [action_event(CapturedAction{ owner: stored_capture })]
	stored.recorded_actions << insertion_event(stored_text, none)
	drop_owned(stored)
	assert weak_stored.upgrade() == none
	assert weak_text.upgrade() == none
	assert capture_drops == 1
	clone_calls = 0
	capture_drops = 0
	capture := arc.new(4)
	weak_capture := capture.downgrade()
	mut globals := Globals{}
	mut replayer := globals.ensure_replayer()
	replayer.replay([action_event(CapturedAction{ owner: capture })], &host)
	drop_owned(replayer)
	run_one_window(mut globals, &host)
	assert app_queue.len == 1 && window_queue.len == 1
	assert clone_calls == 2 && capture_drops == 1
	drop_owned(globals)
	drop_owned(window_queue.pop())
	assert capture_drops == 2
	drop_owned(app_queue.pop())
	assert capture_drops == 3
	assert weak_capture.upgrade() == none
}

fn test_macro_clones_borrowed_recording_and_retains_original_capture() {
	host := fixture()
	capture := arc.new(9)
	weak := capture.downgrade()
	mut globals := Globals{ pending_count: uint(3) }
	globals.recordings[`q`] = [action_event(CapturedAction{ owner: capture })]
	mut vim := Vim{}
	vim.replay_register(`q`, mut globals, &host)
	assert clone_calls == 3 && capture_drops == 0, 'clones=${clone_calls}, drops=${capture_drops}'
	drain(mut globals, &host)
	assert clone_calls == 12 && capture_drops == 12
	if mut retained := weak.upgrade() {
		assert retained.strong_count() == 2
		assert *retained.get() == 9
		retained.drop()
	} else {
		assert false, 'the original recording must outlive replay'
	}
	drop_owned(globals)
	assert capture_drops == 13
	assert weak.upgrade() == none
}

fn test_dot_append_and_last_action_inspection_preserve_owned_box_identity() {
	host := fixture()
	capture := arc.new(5)
	weak := capture.downgrade()
	mut globals := Globals{ recording_register: rune(`q`) }
	globals.recordings[`q`] = [action_event(CapturedAction{ owner: capture })]
	globals.recorded_actions << action_event(command(.other))
	mut vim := Vim{}
	vim.repeat(false, mut globals, &host)
	assert clone_calls == 0 && capture_drops == 0
	assert globals.recordings[`q`].len == 2
	drain(mut globals, &host)
	drop_owned(globals)
	assert clone_calls == 0 && capture_drops == 1
	assert weak.upgrade() == none
	clone_calls = 0
	capture_drops = 0
	last_capture := arc.new(6)
	weak_last := last_capture.downgrade()
	mut inserts := Globals{ recorded_count: uint(1) }
	inserts.recorded_actions << action_event(command(.insert_after))
	inserts.recorded_actions << action_event(CapturedAction{ owner: last_capture })
	vim.repeat(false, mut inserts, &host)
	assert clone_calls == 2 && capture_drops == 1
	drain(mut inserts, &host)
	assert clone_calls == 5 && capture_drops == 5
	drop_owned(inserts)
	assert capture_drops == 6
	assert weak_last.upgrade() == none
}

fn test_registered_repeat_and_last_recording_execute_queued_behavior() {
	host := fixture()
	mut globals := Globals{ last_recorded_register: rune(`q`) }
	globals.recordings[`q`] = [action_event(command(.insert_end_of_line))]
	globals.recorded_actions << action_event(command(.other))
	mut vim := Vim{}
	RegisteredAction{ kind: .replay_last_recording }.invoke(mut vim, mut globals, &host)
	assert globals.last_replayed_register == ?rune(`q`)
	assert window_queue.len == 1 && dispatched.len == 0
	drain(mut globals, &host)
	assert dispatched == [.insert_end_of_line]
	RegisteredAction{ kind: .repeat }.invoke(mut vim, mut globals, &host)
	assert globals.dot_replaying
	drain(mut globals, &host)
	assert dispatched == [.insert_end_of_line, .other, .end_repeat]
	assert !globals.dot_replaying && !globals.has_replayer()
	drop_owned(globals)
}

fn test_empty_dot_recording_consumes_pending_count_without_changing_selection() {
	host := fixture()
	mut globals := Globals{ pending_count: uint(8), forced_motion_pending: true, recorded_register_for_dot: rune(`1`) }
	mut vim := Vim{ selected_register: rune(`z`) }
	vim.repeat(false, mut globals, &host)
	assert globals.pending_count == none && !globals.forced_motion_pending
	assert vim.selected_register == ?rune(`z`)
	assert globals.recorded_register_for_dot == ?rune(`1`)
	assert window_queue.len == 0 && !globals.has_replayer()
	drop_owned(globals)
}

fn test_borrowed_insertion_text_and_native_release_guards() {
	host := fixture()
	text := arc.new('borrowed insertion'.to_owned())
	weak := text.downgrade()
	event := insertion_event(text, none)
	assert *(event.insertion_text() or { panic('missing insertion') }) == 'borrowed insertion'
	drop_owned(event)
	assert weak.upgrade() == none
	mut workspace := Workspace{ release: release_workspace }
	workspace.drop()
	workspace.drop()
	assert workspace_releases == 1
	mut editor := Editor{ release: release_editor }
	editor.drop()
	editor.drop()
	assert editor_releases == 1
	_ = host
}
