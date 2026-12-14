// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed normal/repeat.rs, revision
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module vimrepeat

import sync.arc

pub enum ActionKind {
	show_character_palette
	insert_before
	insert_after
	insert_first_non_whitespace
	insert_end_of_line
	insert_line_above
	insert_line_below
	toggle_replace
	normal_before
	/// Repeats the last change.
	repeat
	/// Ends the repeat recording.
	end_repeat
	/// Toggles macro recording.
	toggle_record
	/// Replays the last recorded macro.
	replay_last_recording
	other
}

// An owning dynamic action is the native Box<dyn gpui::Action> boundary.
// boxed_clone must clone the whole action and its captures. Implementations
// declare Drop and release all captured owners in their concrete drop method.
pub interface Action {
	kind() ActionKind
	boxed_clone() Action
mut:
	drop()
}

struct Command implements Owned, Drop, Action {
	action_kind ActionKind
}

fn (command &Command) kind() ActionKind { return command.action_kind }

fn (command &Command) boxed_clone() Action { return Command{ action_kind: command.action_kind } }

@[markused]
fn (mut command Command) drop() {}

pub fn command(kind ActionKind) Action { return Command{ action_kind: kind } }

// An integration can use this uniquely owned native action box, or implement
// Action directly. The hooks are stateless and the native id owns its payload.
pub struct NativeAction implements Owned, Drop, Action {
pub:
	id           u64
	action_kind  ActionKind   = .other
	clone_native fn (u64) u64 = missing_action_clone
	release      fn (u64)     = missing_action_release
mut:
	released bool
}

fn (action &NativeAction) kind() ActionKind { return action.action_kind }

fn (action &NativeAction) boxed_clone() Action {
	return NativeAction{ id: action.clone_native(action.id), action_kind: action.action_kind, clone_native: action.clone_native, release: action.release }
}

@[markused]
fn (mut action NativeAction) drop() {
	if action.released { return }
	action.released = true
	action.release(action.id)
}

pub struct Utf16Range implements Copy {
pub:
	start int
	end   int
}

pub struct Insertion implements Owned, Drop {
pub:
	text                   arc.Arc[string]
	utf16_range_to_replace ?Utf16Range
}

@[markused]
fn (mut insertion Insertion) drop() { insertion.text.drop() }

pub enum ReplayKind {
	action
	insertion
}

// Explicit tagged owning storage mirrors Rust's ReplayableAction enum. Each
// constructor fills exactly one one-slot payload; callers cannot copy owners.
pub struct ReplayableAction implements Owned, Drop {
pub:
	kind ReplayKind
mut:
	actions    []Action
	insertions []Insertion
}

pub fn action_event(action Action) ReplayableAction {
	return ReplayableAction{ kind: .action, actions: [action] }
}

pub fn insertion_event(text arc.Arc[string], range ?Utf16Range) ReplayableAction {
	return ReplayableAction{ kind: .insertion, insertions: [Insertion{ text: text, utf16_range_to_replace: range }] }
}

pub fn (event &ReplayableAction) action_kind() ?ActionKind {
	if event.kind == .action { return event.actions[0].kind() }
	return none
}

pub fn (event &'a ReplayableAction) insertion_text['a]() ?&'a string {
	if event.kind != .insertion { return none }
	return event.insertions[0].text.get()
}

pub fn (event &ReplayableAction) clone() ReplayableAction {
	if event.kind == .action { return action_event(event.actions[0].boxed_clone()) }
	return clone_insertion(&event.insertions[0])
}

fn clone_insertion(insertion &Insertion) ReplayableAction {
	return insertion_event(insertion.text.clone(), insertion.utf16_range_to_replace)
}

@[markused]
fn (mut event ReplayableAction) drop() {
	for event.actions.len > 0 { drop_owned(event.actions.pop()) }
	for event.insertions.len > 0 { drop_owned(event.insertions.pop()) }
	event.actions = []Action{}
	event.insertions = []Insertion{}
}

fn clone_actions(actions &[]ReplayableAction) []ReplayableAction {
	mut output := []ReplayableAction{}
	for index in 0 .. actions.len { output << actions[index].clone() }
	return output
}

fn destroy_actions(mut actions []ReplayableAction) {
	for actions.len > 0 { drop_owned(actions.pop()) }
	actions.clear()
}

fn append_actions(mut destination []ReplayableAction, incoming []ReplayableAction) {
	mut source := ActionListOwner{ values: incoming }
	defer { drop_owned(source) }
	transfer_actions(mut destination, mut source)
}

struct ActionListOwner implements Owned, Drop {
mut:
	values []ReplayableAction
}

fn (mut owner ActionListOwner) take_first() ReplayableAction {
	return ReplayableAction(owner.values.pop_left())
}

fn transfer_actions(mut destination []ReplayableAction, mut owner ActionListOwner) {
	for owner.values.len > 0 { destination << owner.take_first() }
}

@[markused]
fn (mut owner ActionListOwner) drop() {
	destroy_actions(mut owner.values)
	owner.values = []ReplayableAction{}
}

fn replace_first(mut actions []ReplayableAction, value ReplayableAction) {
	old := ReplayableAction(actions.pop_left())
	drop_owned(old)
	actions.insert(0, value)
}

pub enum Mode {
	normal
	insert
	replace
	visual
	visual_line
	visual_block
}

pub enum SelectionKind {
	none
	single_line
	visual
	visual_line
	visual_block
}

pub struct RecordedSelection implements Copy {
pub:
	kind SelectionKind
	rows u32
	cols u32
}

pub enum MotionKind {
	right
	down
	start_of_line
}

pub struct Motion implements Copy {
pub:
	kind          MotionKind
	display_lines bool
}

pub struct Vim {
pub mut:
	id                u64
	mode              Mode
	selected_register ?rune
	temp_mode         bool
	active_operator   bool
}

pub struct ReplayerState {
mut:
	actions []ReplayableAction
	running bool
	ix      uint
}

// Rust Rc<RefCell<ReplayerState>> is a real shared owner around a private
// synchronized state. No callback runs while a state borrow is held, so all
// accessible borrows are exclusive without exposing unchecked mutable aliases.
pub struct ReplayerCell implements Owned, Drop {
mut:
	state shared ReplayerState
}

@[markused]
fn (mut cell ReplayerCell) drop() {
	lock cell.state {
		destroy_actions(mut cell.state.actions)
		cell.state.actions = []ReplayableAction{}
	}
}

pub struct Replayer implements Owned, Drop {
mut:
	cell arc.Arc[ReplayerCell]
}

pub fn (replayer &Replayer) clone() Replayer { return Replayer{ cell: replayer.cell.clone() } }

pub fn (replayer &Replayer) owner_count() u64 { return replayer.cell.strong_count() }

pub fn (replayer &Replayer) downgrade() arc.Weak[ReplayerCell] { return replayer.cell.downgrade() }

@[markused]
fn (mut replayer Replayer) drop() { replayer.cell.drop() }

pub struct Globals implements Owned, Drop {
pub mut:
	recording_register               ?rune
	last_recorded_register           ?rune
	last_replayed_register           ?rune
	ignore_current_insertion         bool
	recordings                       map[rune][]ReplayableAction
	dot_replaying                    bool
	recording_actions                []ReplayableAction
	recording_count                  ?uint
	dot_recording                    bool
	stop_recording_after_next_action bool
	recorded_actions                 []ReplayableAction
	recorded_selection               RecordedSelection
	recorded_count                   ?uint
	recorded_register_for_dot        ?rune
	// Native count/forced-motion adapters can use these typed context slots.
	pending_count         ?uint
	forced_motion_pending bool
mut:
	replayers []Replayer
}

pub fn (globals &Globals) has_replayer() bool { return globals.replayers.len > 0 }

pub fn (mut globals Globals) ensure_replayer() Replayer {
	if globals.replayers.len == 0 { globals.replayers << new() }
	return globals.replayers[0].clone()
}

fn (mut globals Globals) take_replayer() {
	for globals.replayers.len > 0 { drop_owned(globals.replayers.pop()) }
}

@[markused]
fn (mut globals Globals) drop() {
	globals.take_replayer()
	destroy_actions(mut globals.recording_actions)
	destroy_actions(mut globals.recorded_actions)
	globals.recording_actions = []ReplayableAction{}
	globals.recorded_actions = []ReplayableAction{}
	globals.replayers = []Replayer{}
	globals.recordings.clear()
}

pub enum WindowTaskKind {
	start
	next
}

pub struct WindowTask implements Owned, Drop {
pub:
	kind WindowTaskKind
mut:
	replayers []Replayer
}

fn window_task(kind WindowTaskKind, replayer Replayer) WindowTask {
	return WindowTask{ kind: kind, replayers: [replayer] }
}

@[markused]
fn (mut task WindowTask) drop() {
	for task.replayers.len > 0 { drop_owned(task.replayers.pop()) }
	task.replayers = []Replayer{}
}

pub struct ObservationTask implements Owned, Drop {
mut:
	actions []Action
}

@[markused]
fn (mut task ObservationTask) drop() {
	for task.actions.len > 0 { drop_owned(task.actions.pop()) }
	task.actions = []Action{}
}

pub struct Workspace implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

pub struct Editor implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

@[markused]
fn (mut workspace Workspace) drop() {
	if workspace.released { return }
	workspace.released = true
	workspace.release(workspace.id)
}

@[markused]
fn (mut editor Editor) drop() {
	if editor.released { return }
	editor.released = true
	editor.release(editor.id)
}

// The installed handler is a typed action, not a registration-only event.
pub struct RegisteredAction implements Copy {
pub:
	kind ActionKind
}

pub struct Host {
pub:
	id                        u64
	install_action            fn (u64, RegisteredAction)              = missing_install
	defer_window              fn (u64, WindowTask)                    = missing_window_defer
	defer_app                 fn (u64, ObservationTask)               = missing_app_defer
	workspace_for_window      fn (u64) ?arc.Arc[Workspace]            = missing_workspace
	active_editor             fn (u64, &Workspace) ?arc.Arc[Editor]   = missing_editor
	finalize_last_transaction fn (u64, &Editor)                       = missing_finalize
	dispatch_action           fn (u64, Action, mut Globals)           = missing_dispatch
	observe_action            fn (u64, Action, mut Globals)           = missing_observe
	replay_insert_event       fn (u64, &Editor, &string, ?Utf16Range) = missing_insert
	log_error                 fn (u64, &string)                       = missing_log
	take_count                fn (u64, mut Globals) ?uint             = missing_count
	take_forced_motion        fn (u64, mut Globals)                   = missing_forced
	clear_operator            fn (u64, mut Vim)                       = missing_clear
	push_record_operator      fn (u64, mut Vim)                       = missing_record_operator
	switch_mode               fn (u64, mut Vim, Mode, bool)           = missing_mode
	visual_motion             fn (u64, mut Vim, Motion, ?uint)        = missing_motion
}

fn no_release(_ u64) {}

fn missing_action_clone(_ u64) u64 { panic('Action.boxed_clone is not connected') }

fn missing_action_release(_ u64) { panic('native Action destruction is not connected') }

fn missing_install(_ u64, _ RegisteredAction) { panic('Vim.action registration is not connected') }

fn missing_window_defer(_ u64, _ WindowTask) { panic('Window.defer is not connected') }

fn missing_app_defer(_ u64, _ ObservationTask) { panic('App.defer is not connected') }

fn missing_workspace(_ u64) ?arc.Arc[Workspace] { panic('Workspace.for_window is not connected') }

fn missing_editor(_ u64, _ &Workspace) ?arc.Arc[Editor] {
	panic('Workspace.active_item.act_as<Editor> is not connected')
}

fn missing_finalize(_ u64, _ &Editor) {
	panic('MultiBuffer.finalize_last_transaction is not connected')
}

fn missing_dispatch(_ u64, _ Action, mut _ Globals) {
	panic('Window.dispatch_action is not connected')
}

fn missing_observe(_ u64, _ Action, mut _ Globals) {
	panic('VimGlobals.observe_action is not connected')
}

fn missing_insert(_ u64, _ &Editor, _ &string, _ ?Utf16Range) {
	panic('Editor.replay_insert_event is not connected')
}

fn missing_log(_ u64, _ &string) { panic('log.error is not connected') }

fn missing_count(_ u64, mut _ Globals) ?uint { panic('Vim.take_count is not connected') }

fn missing_forced(_ u64, mut _ Globals) { panic('Vim.take_forced_motion is not connected') }

fn missing_clear(_ u64, mut _ Vim) { panic('Vim.clear_operator is not connected') }

fn missing_record_operator(_ u64, mut _ Vim) {
	panic('Vim.push_operator(RecordRegister) is not connected')
}

fn missing_mode(_ u64, mut _ Vim, _ Mode, _ bool) { panic('Vim.switch_mode is not connected') }

fn missing_motion(_ u64, mut _ Vim, _ Motion, _ ?uint) {
	panic('Vim.visual_motion is not connected')
}
