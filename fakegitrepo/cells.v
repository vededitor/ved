// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync
import sync.arc

// Mutex guards retain their shared allocation. Only a live exclusive guard can
// expose the interior, and its reference is tied to that guard's lifetime.
pub struct SharedCell[T] implements Owned, IClone, Drop {
mut:
	core arc.Arc[Locked[T]]
}

struct NativeMutex implements Owned, Drop {
mut:
	value sync.Mutex
}

struct Locked[T] implements Owned {
mut:
	mutex NativeMutex
	value T
}

pub fn shared_cell[T](value T) SharedCell[T] {
	owner := SharedCell[T]{ core: arc.new(Locked[T]{ value: value }) }
	mut cell := unsafe { owner.core.get() }
	cell.mutex.value.init()
	return owner
}

@[markused]
fn (mut mutex NativeMutex) drop() { mutex.value.destroy() }

pub fn (cell &SharedCell[T]) clone() SharedCell[T] {
	return SharedCell[T]{ core: cell.core.clone() }
}

@[markused]
pub fn (mut cell SharedCell[T]) drop() { cell.core.drop() }

pub struct CellGuard[T] implements Owned, Drop {
mut:
	core arc.Arc[Locked[T]]
	held bool = true
}

pub fn (cell &SharedCell[T]) lock() CellGuard[T] {
	mut value := unsafe { cell.core.get() }
	value.mutex.value.lock()
	return CellGuard[T]{ core: cell.core.clone() }
}

pub fn (guard &'a CellGuard[T]) get['a, T]() &'a T { return &guard.core.get().value }

@[markused]
pub fn (mut guard CellGuard[T]) drop() {
	if !guard.held { return }
	guard.held = false
	mut value := unsafe { guard.core.get() }
	value.mutex.value.unlock()
	guard.core.drop()
}

pub fn (cell &SharedCell[T]) strong_count() u64 { return cell.core.strong_count() }
