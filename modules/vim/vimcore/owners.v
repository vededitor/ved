// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

import sync.arc

// GPUI updates run on one UI thread. The shared owner enforces its entity's
// non-reentrant update contract and never exports a borrowed mutable Vim value.
struct VimCell implements Owned, Drop {
mut:
	values   []Vim
	updating bool
}

pub struct SharedVim implements Owned, IClone, Drop {
	owner arc.Arc[VimCell]
}

pub struct WeakVim implements Owned, IClone, Drop {
	owner arc.Weak[VimCell]
}

pub fn (v &SharedVim) clone() SharedVim { return SharedVim{ owner: v.owner.clone() } }

pub fn (v &SharedVim) downgrade() WeakVim { return WeakVim{ owner: v.owner.downgrade() } }

pub fn (v &WeakVim) clone() WeakVim { return WeakVim{ owner: v.owner.clone() } }

pub fn (v &WeakVim) upgrade() ?SharedVim {
	if owner := v.owner.upgrade() { return SharedVim{ owner: owner } }
	return none
}

pub fn (v &SharedVim) id() u64 { return v.owner.get().values[0].id }

pub fn (v &SharedVim) mode() Mode { return v.owner.get().values[0].mode }

@[markused]
pub fn (mut v SharedVim) drop() { v.owner.drop() }

@[markused]
pub fn (mut v WeakVim) drop() { v.owner.drop() }

@[markused]
fn (mut cell VimCell) drop() {
	for i in 0 .. cell.values.len { cell.values[i].drop() }
	cell.values = []Vim{}
}

fn (v &Vim) weak_self_clone() !WeakVim {
	if v.self_ref.len != 1 { return error('vimcore: Vim entity has not been attached') }
	return v.self_ref[0].clone()
}

pub struct VimAddon implements Owned, IClone, Drop {
pub:
	entity SharedVim
}

pub fn (addon &VimAddon) extend_key_context(mut context KeyContext, globals &Globals) {
	addon.entity.extend_key_context(mut context, globals)
}

pub fn (addon &'a VimAddon) to_any['a]() &'a VimAddon { return addon }

@[markused]
pub fn (mut addon VimAddon) drop() { addon.entity.drop() }

pub struct ActionBinding implements Owned, IClone, Drop {
pub:
	vim  WeakVim
	kind ActionKind
}

pub fn (binding &ActionBinding) dispatch(action &Action, mut globals Globals, host &Host) !bool {
	if action.kind != binding.kind {
		return error('vimcore: editor action does not match its registered binding')
	}
	mut value := binding.vim.upgrade() or { return false }
	defer { value.drop() }
	value.dispatch_action(action, mut globals, host)!
	return true
}

@[markused]
pub fn (mut binding ActionBinding) drop() { binding.vim.drop() }

pub struct DeferredBinding implements Owned, IClone, Drop {
pub:
	vim      WeakVim
	kind     DeferredKind
	number   u64
	preserve bool
}

pub fn (binding &DeferredBinding) run(mut globals Globals, host &Host) !bool {
	mut value := binding.vim.upgrade() or { return false }
	defer { value.drop() }
	mut cell := unsafe { value.owner.get() }
	assert !cell.updating
	cell.updating = true
	defer { cell.updating = false }
	match binding.kind {
		.push_count_digit { cell.values[0].push_count_digit(binding.number, mut globals, host)! }
		.search_submit {
			cell.values[0].sibling_void(mut globals, Request{ kind: .search_submit }, host)!
		}
		.focused { cell.values[0].focused(binding.preserve, mut globals, host)! }
		.refresh_selection_anchors {
			cell.values[0].call_editor_void(Request{ kind: .refresh_selection_anchors }, host)!
		}
	}
	return true
}

@[markused]
pub fn (mut binding DeferredBinding) drop() { binding.vim.drop() }

@[markused]
pub fn (mut vim Vim) drop() {
	if vim.closed { return }
	vim.closed = true
	vim.editor_ref.drop()
	vim.self_ref = []WeakVim{}
	vim.status_label = []SharedText{}
	vim.operator_stack = []Operator{}
	vim.replacements = []Replacement{}
	vim.stored_visual_mode = none
	vim.helix_append_state = none
	vim.undo_modes = map[u64]Mode{}
	vim.search = SearchState{}
	vim.last_command = none
	for i in 0 .. vim.running_command.len { vim.running_command[i].drop() }
	vim.running_command = []Handle{}
	for i in 0 .. vim.subscriptions.len { vim.subscriptions[i].drop() }
	vim.subscriptions = []Handle{}
}

@[markused]
pub fn (mut globals Globals) drop() {
	if globals.closed { return }
	globals.closed = true
	globals.settings = VimSettings{}
	globals.recording_actions = []ReplayableAction{}
	globals.recorded_actions = []ReplayableAction{}
	globals.focused = []WeakVim{}
	for i in 0 .. globals.replayer.len { globals.replayer[i].drop() }
	globals.replayer = []Handle{}
}

pub fn (value &SharedVim) dispatch_action(action &Action, mut globals Globals, host &Host) ! {
	mut cell := unsafe { value.owner.get() }
	assert !cell.updating
	cell.updating = true
	defer { cell.updating = false }
	if !globals.dot_replaying && cell.values[0].status_label.len > 0 {
		cell.values[0].status_label = []SharedText{}
		host.notify(value.id())
	}
	cell.values[0].dispatch_action(action, mut globals, host)!
}

pub fn (value &SharedVim) extend_key_context(mut context KeyContext, globals &Globals) {
	assert !value.owner.get().updating
	value.owner.get().values[0].extend_key_context(mut context, globals)
}

pub fn (value &SharedVim) handle_editor_event(event &EditorEvent, mut globals Globals, host &Host) ! {
	mut cell := unsafe { value.owner.get() }
	assert !cell.updating
	cell.updating = true
	defer { cell.updating = false }
	cell.values[0].handle_editor_event(event, mut globals, host)!
}

pub fn (value &SharedVim) observe_keystrokes(event &KeystrokeEvent, mut globals Globals, host &Host) ! {
	mut cell := unsafe { value.owner.get() }
	assert !cell.updating
	cell.updating = true
	defer { cell.updating = false }
	cell.values[0].observe_keystrokes(event, mut globals, host)!
}
