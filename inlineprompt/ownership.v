// SPDX-License-Identifier: GPL-3.0-or-later
module inlineprompt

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

pub struct MarginCell {
mut:
	data  EditorMargins
	mutex NativeMutex
}

struct MarginGuard['a] implements Owned, Drop {
mut:
	cell   &'a MarginCell
	data   &'a EditorMargins
	locked bool = true
}

fn (cell &'a MarginCell) borrow_mut['a]() MarginGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return MarginGuard{ cell: cell, data: &inner.data }
}

@[markused]
fn (mut guard MarginGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub fn new_margins(data EditorMargins) arc.Arc[inlineprompt.MarginCell] {
	owner := arc.new(MarginCell{ data: data })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

pub fn (cell &MarginCell) snapshot() EditorMargins {
	guard := cell.borrow_mut()
	result := *guard.data
	drop_owned(guard)
	return result
}

pub fn (cell &MarginCell) replace(value EditorMargins) {
	mut guard := cell.borrow_mut()
	// The private lifetime guard exclusively owns this mutex-protected payload.
	unsafe { *guard.data = value }
	drop_owned(guard)
}
