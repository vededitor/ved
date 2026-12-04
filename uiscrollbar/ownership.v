// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import sync
import sync.arc

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

struct StateCell implements Owned {
	host HostOwner
mut:
	mutex NativeMutex
	data  StateData
}

struct StateGuard['a] implements Owned, Drop {
mut:
	cell   &'a StateCell
	data   &'a StateData
	locked bool = true
}

fn (cell &'a StateCell) borrow_mut['a]() StateGuard['a] {
	mut c := unsafe { cell }
	c.mutex.value.lock()
	return StateGuard{ cell: cell, data: unsafe { &c.data } }
}

@[markused]
fn (mut guard StateGuard) drop() {
	if guard.locked {
		mut c := unsafe { guard.cell }
		c.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct State implements Owned, IClone, Drop {
pub:
	id         u64
	wrapper_id u64
mut:
	owner arc.Arc[uiscrollbar.StateCell]
}

pub fn (state &State) clone() State {
	return State{ id: state.id, wrapper_id: state.wrapper_id, owner: state.owner.clone() }
}

@[markused]
fn (mut state State) drop() { state.owner.drop() }

pub fn (state &State) strong_count() u64 { return state.owner.strong_count() }

pub struct StateView['a] implements Owned, Drop {
mut:
	guard StateGuard['a]
}

@[markused]
fn (mut view StateView) drop() { view.guard.drop() }

pub fn (state &'a State) view['a]() StateView['a] {
	return StateView{ guard: state.owner.get().borrow_mut() }
}

pub fn (view &'a StateView['a]) handle['a]() &'a ScrollHandle {
	return &view.guard.data.scroll_handle
}

pub fn (view &StateView['a]) visibility['a]() VisibilityState { return view.guard.data.show_state }

pub fn (view &StateView['a]) thumb['a]() ThumbState { return view.guard.data.thumb_state }

pub fn (view &StateView['a]) pending_hide['a]() bool { return view.guard.data.hide_pending }

pub struct HideJob implements Owned, Drop {
mut:
	state arc.Weak[uiscrollbar.StateCell]
	host  HostOwner
pub:
	id         u64
	wrapper_id u64
	generation u64
}

@[markused]
fn (mut job HideJob) drop() {
	job.state.drop()
	job.host.drop()
}

pub struct SettingsCallback implements Owned, Drop {
mut:
	state arc.Weak[uiscrollbar.StateCell]
pub:
	id         u64
	wrapper_id u64
}

@[markused]
fn (mut callback SettingsCallback) drop() { callback.state.drop() }

pub fn (callback &SettingsCallback) invoke() {
	if owner := callback.state.upgrade() {
		state := State{ id: callback.id, wrapper_id: callback.wrapper_id, owner: owner }
		state.settings_changed()
		drop_owned(state)
	}
}
