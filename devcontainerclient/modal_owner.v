// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

import sync.arc

struct ModalData {
mut:
	state            State
	template_pickers []Picker
	feature_pickers  []Picker
}

struct ModalCell {
	host      Host
	workspace WeakObject
	focus     Object
	confirm   Object
	back      Object
mut:
	data  ModalData
	mutex NativeMutex
}

pub struct Modal implements Owned, IClone, Drop {
	owner arc.Arc[devcontainerclient.ModalCell]
}

pub struct WeakModal implements Owned, IClone, Drop {
	owner arc.Weak[devcontainerclient.ModalCell]
}

pub fn new_modal(workspace WeakObject, host Host) !Modal {
	focus := host.object(NativeRequest{ op: .new_focus })!
	confirm := host.object(NativeRequest{ op: .new_navigable_entry })!
	back := host.object(NativeRequest{ op: .new_navigable_entry })!
	owner := arc.new(ModalCell{ host: host, workspace: workspace, focus: focus, confirm: confirm, back: back })
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return Modal{ owner: owner }
}

pub fn (modal &Modal) clone() Modal { return Modal{ owner: modal.owner.clone() } }

pub fn (modal &Modal) downgrade() WeakModal { return WeakModal{ owner: modal.owner.downgrade() } }

pub fn (modal &Modal) strong_count() u64 { return modal.owner.strong_count() }

pub fn (modal &WeakModal) clone() WeakModal { return WeakModal{ owner: modal.owner.clone() } }

pub fn (modal &WeakModal) upgrade() ?Modal {
	owner := modal.owner.upgrade() or { return none }
	return Modal{ owner: owner }
}

@[markused]
pub fn (mut modal Modal) drop() { modal.owner.drop() }

@[markused]
pub fn (mut modal WeakModal) drop() { modal.owner.drop() }

struct ModalGuard['a] implements Owned, Drop {
	cell &'a ModalCell
mut:
	data     &'a ModalData
	released bool
}

fn (modal &'a Modal) borrow_mut['a]() ModalGuard['a] {
	mut cell := unsafe { modal.owner.get() }
	cell.mutex.value.lock()
	return ModalGuard{ cell: cell, data: &cell.data }
}

@[markused]
fn (mut guard ModalGuard) drop() {
	if guard.released { return }
	guard.released = true
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
}

pub fn (modal &Modal) state() State {
	guard := modal.borrow_mut()
	state := guard.data.state.clone()
	drop_owned(guard)
	return state
}

pub fn (modal &Modal) focus_handle() Object { return modal.owner.get().focus.clone() }

fn (modal &'a Modal) host['a]() &'a Host { return &modal.owner.get().host }

pub fn (modal &Modal) dismiss() ! { modal.host().discard(NativeRequest{ op: .dismiss_event })! }

fn (modal &Modal) replace_state(state State) ! {
	mut guard := modal.borrow_mut()
	guard.data.state.drop()
	guard.data.state = state
	drop_owned(guard)
	modal.host().focus(&modal.owner.get().focus)!
}
