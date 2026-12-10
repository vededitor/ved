// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/which_key/src/which_key.rs.
module whichkey

import sync.arc

$if !ownership ? { $compile_error('whichkey requires V -ownership') }

pub struct Keystroke implements IClone {
pub:
	key string
	control bool
	shift bool
	alt bool
	platform bool
	function_key bool
}
pub struct KeybindingKeystroke implements IClone { pub: inner Keystroke display_key string display_modifiers string }
pub struct Action { pub: name string spawn_task_name ?string }
pub struct KeyBinding { pub: keystrokes []KeybindingKeystroke action Action }
pub struct PendingBinding { pub: remaining_keystrokes []KeybindingKeystroke action_name arc.Arc[string] }
pub interface KeyboardMapper {
	map_key_equivalent(keystroke Keystroke, use_key_equivalents bool) KeybindingKeystroke
}
pub interface WindowBindings {
	possible_bindings_for_input(pending &[]Keystroke) []KeyBinding
	humanize_action_name(name &string) string
}
pub struct ShowPendingBindings {}

pub fn map_pending_keystrokes(keystrokes &[]Keystroke, keyboard_mapper &KeyboardMapper) []KeybindingKeystroke {
	mut result := []KeybindingKeystroke{cap: keystrokes.len}
	for keystroke in *keystrokes {
		result << keyboard_mapper.map_key_equivalent(keystroke.clone(), false)
	}
	return result
}

pub fn bindings_for_pending_input(window &WindowBindings, pending &[]Keystroke) []PendingBinding {
	return collect_bindings_for_pending_input(window, pending, false)
}

pub fn bindings_for_which_key(window &WindowBindings, pending &[]Keystroke) []PendingBinding {
	return collect_bindings_for_pending_input(window, pending, true)
}

fn is_filtered(binding &KeyBinding, filtered &[][]Keystroke) bool {
	for sequence in *filtered {
		if binding.keystrokes.len < sequence.len { continue }
		mut equal := true
		for index, keystroke in sequence {
			if binding.keystrokes[index].inner != keystroke { equal = false; break }
		}
		if equal { return true }
	}
	return false
}

// Use UI2's candidate provider unchanged, including longer chords shadowed by
// later short bindings. The source deliberately avoids repeating dispatch rules.
pub fn collect_bindings_for_pending_input(window &WindowBindings, pending &[]Keystroke, filter_which_key bool) []PendingBinding {
	bindings := window.possible_bindings_for_input(pending)
	filtered := filtered_keystrokes()
	mut result := []PendingBinding{}
	for binding in bindings {
		if filter_which_key && is_filtered(&binding, &filtered) { continue }
		if pending.len >= binding.keystrokes.len { continue }
		mut remaining := []KeybindingKeystroke{}
		for index in pending.len .. binding.keystrokes.len { remaining << binding.keystrokes[index].clone() }
		result << PendingBinding{remaining_keystrokes: remaining, action_name: arc.new(binding_label(&binding.action, window))}
	}
	return result
}

pub fn binding_label(action &Action, window &WindowBindings) string {
	if task := action.spawn_task_name { return task.clone() }
	return window.humanize_action_name(&action.name)
}

// All tokens here are validated constants. Modifier order is normalized into
// fields so equality follows the keystroke's semantic representation.
fn constant_keystroke(token &string) Keystroke {
	parts := token.split('-')
	mut control := false
	mut shift := false
	for part in parts[..parts.len - 1] {
		if part == 'ctrl' { control = true }
		if part == 'shift' { shift = true }
	}
	return Keystroke{key: parts.last().clone(), control: control, shift: shift}
}

pub fn filtered_keystrokes() [][]Keystroke {
	sequences := ['g j', 'g k', 'ctrl-w ctrl-a', 'ctrl-w ctrl-c', 'ctrl-w ctrl-h',
		'ctrl-w ctrl-j', 'ctrl-w ctrl-k', 'ctrl-w ctrl-l', 'ctrl-w ctrl-n', 'ctrl-w ctrl-o',
		'ctrl-w ctrl-p', 'ctrl-w ctrl-q', 'ctrl-w ctrl-s', 'ctrl-w ctrl-v', 'ctrl-w ctrl-w',
		'ctrl-w ctrl-]', 'ctrl-w ctrl-shift-w', 'ctrl-w ctrl-g t', 'ctrl-w ctrl-g shift-t']
	mut result := [][]Keystroke{}
	for sequence in sequences {
		mut keys := []Keystroke{}
		for token in sequence.split(' ') { keys << constant_keystroke(&token) }
		result << keys
	}
	return result
}

pub struct WorkspaceIdentity { pub: id u64 }
pub struct Settings { pub: enabled bool delay_ms u64 }
pub struct TimerTask implements Owned, Drop {
mut:
	id u64
	cancel fn (u64) = empty_cancel
}
fn empty_cancel(_ u64) {}
pub fn timer_task(id u64, cancel fn (u64)) TimerTask { return TimerTask{id: id, cancel: cancel} }
pub fn (mut timer TimerTask) drop() { if timer.id != 0 { timer.cancel(timer.id); timer.id = 0 } }
pub struct WorkspaceObserver {
pub:
	workspace arc.Weak[WorkspaceIdentity]
pub mut:
	generation u64
	timer ?TimerTask
}
// UI2's event loop calls workspace_created, pending_input_changed, timer_fired,
// and popup_dismissed. TimerTask drops cancel replaced asynchronous waits.
pub interface Ui2Host {
mut:
	register_settings()
	observe_new_workspaces()
	observe_pending_input(workspace_id u64)
	settings() Settings
	has_pending_input(workspace_id u64) bool
	set_pending_popup(workspace_id u64, popup ?u64)
	pending_popup(workspace_id u64) ?u64
	schedule_timer(workspace_id u64, generation u64, delay_ms u64) TimerTask
	new_which_key_modal(workspace_id u64) !u64
	subscribe_popup_dismissed(workspace_id u64, popup_id u64)
	log_error(message &string)
}
pub struct WhichKey { pub mut: observers map[u64]WorkspaceObserver }

pub fn init(mut host Ui2Host) WhichKey {
	host.register_settings()
	host.observe_new_workspaces()
	return WhichKey{}
}

pub fn (mut runtime WhichKey) workspace_created(workspace &arc.Arc[WorkspaceIdentity], has_window bool, mut host Ui2Host) {
	if !has_window { return }
	id := workspace.get().id
	host.observe_pending_input(id)
	runtime.observers[id] = WorkspaceObserver{workspace: workspace.downgrade()}
}

pub fn (mut runtime WhichKey) pending_input_changed(workspace_id u64, mut host Ui2Host) {
	if workspace_id !in runtime.observers { return }
	if !host.has_pending_input(workspace_id) {
		host.set_pending_popup(workspace_id, none)
		runtime.observers[workspace_id].generation++
		runtime.observers[workspace_id].timer = none
		return
	}
	settings := host.settings()
	if !settings.enabled { return }
	runtime.observers[workspace_id].generation++
	generation := runtime.observers[workspace_id].generation
	runtime.observers[workspace_id].timer = host.schedule_timer(workspace_id, generation, settings.delay_ms)
}

pub fn (mut runtime WhichKey) timer_fired(workspace_id u64, generation u64, mut host Ui2Host) {
	if workspace_id !in runtime.observers || runtime.observers[workspace_id].generation != generation { return }
	_ := runtime.observers[workspace_id].workspace.upgrade() or { return }
	if host.pending_popup(workspace_id) != none { return }
	popup := host.new_which_key_modal(workspace_id) or {
		message := err.msg()
		host.log_error(&message)
		return
	}
	host.subscribe_popup_dismissed(workspace_id, popup)
	host.set_pending_popup(workspace_id, popup)
}

pub fn popup_dismissed(workspace_id u64, mut host Ui2Host) { host.set_pending_popup(workspace_id, none) }
