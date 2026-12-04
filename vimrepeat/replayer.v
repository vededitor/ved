// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed normal/repeat.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module vimrepeat

import sync.arc

pub fn new() Replayer {
	owner := arc.new(ReplayerCell{})
	initialize_cell(&owner)
	return Replayer{ cell: owner }
}

fn initialize_cell(owner &arc.Arc[ReplayerCell]) {
	// Interior mutation is confined to this private RefCell equivalent. The
	// Arc allocation remains alive, and initialization precedes every clone.
	mut cell := unsafe { owner.get() }
	cell.mutex.init()
}

fn splice_actions(replayer &Replayer, incoming []ReplayableAction) bool {
	mut cell := unsafe { replayer.cell.get() }
	assert cell.mutex.try_lock(), 'ReplayerState is already mutably borrowed'
	defer { cell.mutex.unlock() }
	assert cell.state.ix <= uint(cell.state.actions.len)
	mut combined := []ReplayableAction{}
	for _ in 0 .. int(cell.state.ix) { combined << cell.state.actions.pop_left() }
	append_actions(mut combined, incoming)
	for cell.state.actions.len > 0 { combined << cell.state.actions.pop_left() }
	append_actions(mut cell.state.actions, combined)
	if cell.state.running { return false }
	cell.state.running = true
	return true
}

pub fn (mut replayer Replayer) replay(actions []ReplayableAction, host &Host) {
	if !splice_actions(&replayer, actions) { return }
	// The deferred callback owns its cloned Replayer. It must be queued,
	// never called inline by the native Window.defer adapter.
	host.defer_window(host.id, window_task(.start, replayer.clone()))
}

pub fn stop(replayer Replayer) {
	mut owner := replayer
	defer { owner.drop() }
	clear_state(&owner)
}

fn clear_state(replayer &Replayer) {
	mut cell := unsafe { replayer.cell.get() }
	assert cell.mutex.try_lock(), 'ReplayerState is already mutably borrowed'
	defer { cell.mutex.unlock() }
	// stop intentionally leaves running and ix unchanged, matching Rust.
	destroy_actions(mut cell.state.actions)
}

struct NextAction implements Owned, Drop {
	limit_reached bool
mut:
	actions []ReplayableAction
}

@[markused]
fn (mut action NextAction) drop() { destroy_actions(mut action.actions) }

fn clone_at(actions &[]ReplayableAction, index uint) ?ReplayableAction {
	if index >= uint(actions.len) { return none }
	return actions[int(index)].clone()
}

fn advance(replayer &Replayer) NextAction {
	mut cell := unsafe { replayer.cell.get() }
	assert cell.mutex.try_lock(), 'ReplayerState is already mutably borrowed'
	defer { cell.mutex.unlock() }
	limit := cell.state.ix >= 10000
	mut actions := []ReplayableAction{}
	if !limit {
		if action := clone_at(&cell.state.actions, cell.state.ix) { actions << action }
	}
	cell.state.ix++
	return NextAction{ limit_reached: limit, actions: actions }
}

struct ReplayerOwner implements Owned, Drop {
mut:
	values []Replayer
}

@[markused]
fn (mut owner ReplayerOwner) drop() {
	for owner.values.len > 0 { drop_owned(owner.values.pop()) }
	unsafe { owner.values.free() }
}

pub fn next(replayer Replayer, mut globals Globals, host &Host) {
	mut owner := ReplayerOwner{ values: [replayer] }
	defer { drop_owned(owner) }
	mut selected := advance(&owner.values[0])
	defer { drop_owned(selected) }
	if selected.limit_reached {
		message := 'Aborting replay after 10000 actions'
		host.log_error(host.id, &message)
	}
	if selected.actions.len == 0 {
		// Reset dot_replaying even when focus changes prevent EndRepeat from
		// reaching the editor. Release the global Replayer owner as well.
		globals.take_replayer()
		globals.dot_replaying = false
		return
	}
	mut event := selected.actions.pop()
	defer { drop_owned(event) }
	if event.kind == .action {
		replay_action(event.actions.pop(), mut globals, host)
	} else {
		if !replay_insertion(event.insertions.pop(), host) { return }
	}
	host.defer_window(host.id, window_task(.next, owner.values.pop()))
}

fn replay_action(action Action, mut globals Globals, host &Host) {
	if should_replay(&action) {
		host.dispatch_action(host.id, action.boxed_clone(), mut globals)
		host.defer_app(host.id, ObservationTask{ actions: [action] })
	} else {
		drop_owned(action)
	}
}

fn replay_insertion(insertion Insertion, host &Host) bool {
	defer { drop_owned(insertion) }
	mut workspace := host.workspace_for_window(host.id) or { return false }
	defer { workspace.drop() }
	mut editor := host.active_editor(host.id, workspace.get()) or { return false }
	defer { editor.drop() }
	host.replay_insert_event(host.id, editor.get(), insertion.text.get(), insertion.utf16_range_to_replace)
	return true
}

pub fn run_window_task(task WindowTask, mut globals Globals, host &Host) {
	mut owned := task
	defer { drop_owned(owned) }
	next(owned.replayers.pop(), mut globals, host)
	if owned.kind == .start {
		mut workspace := host.workspace_for_window(host.id) or { return }
		defer { workspace.drop() }
		mut editor := host.active_editor(host.id, workspace.get()) or { return }
		defer { editor.drop() }
		host.finalize_last_transaction(host.id, editor.get())
	}
}

pub fn run_observation_task(task ObservationTask, mut globals Globals, host &Host) {
	defer { drop_owned(task) }
	host.observe_action(host.id, task.actions[0].boxed_clone(), mut globals)
}

pub fn (globals &Globals) replayer_owner_count() u64 {
	if globals.replayers.len == 0 { return 0 }
	return globals.replayers[0].owner_count()
}
