// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import sync
import sync.arc

// Rust Rc<RefCell<T>>, with lock guards enforcing exclusive mutable access: the Arc owns both the payload and native lock. Only a
// live guard permits access, and references are tied to that guard's lifetime.
// The few mutability casts in callers are protected by a live WriteGuard:
// its native write lock excludes all other readers/writers until drop. Native
// executor callbacks are scheduled after the current update; no operation is
// awaited with a guard held. Shared data is never mutated through a ReadGuard.
pub struct SharedCell[T] implements Owned, IClone, Drop {
	core arc.Arc[Locked[T]]
}

// A concrete native lock owner makes finalization visible when V recursively
// destroys the generic Arc payload. The payload itself uses normal ownership.
struct CellMutex implements Owned, Drop {
mut:
	inner sync.RwMutex
}

struct Locked[T] implements Owned {
mut:
	mutex CellMutex
	value T
}

pub fn shared_cell[T](value T) SharedCell[T] {
	owner := SharedCell[T]{ core: arc.new(Locked[T]{ value: value }) }
	initialize_cell(&owner)
	return owner
}

fn initialize_cell[T](owner &SharedCell[T]) {
	mut cell := unsafe { owner.core.get() }
	cell.mutex.inner.init()
}

@[markused]
fn (mut mutex CellMutex) drop() { mutex.inner.destroy() }

pub fn (cell &SharedCell[T]) clone() SharedCell[T] {
	return SharedCell[T]{ core: cell.core.clone() }
}

pub struct ReadGuard[T] implements Owned, Drop {
	core arc.Arc[Locked[T]]
mut:
	held bool = true
}

pub struct WriteGuard[T] implements Owned, Drop {
	core arc.Arc[Locked[T]]
mut:
	held bool = true
}

// V's native rwlock does not poison: its panic path aborts rather than unwinds.
// Successful locks therefore have Rust's recovered-guard behavior directly.
pub fn read_recover[T](owner &SharedCell[T]) ReadGuard[T] {
	mut cell := unsafe { owner.core.get() }
	cell.mutex.inner.rlock()
	return ReadGuard[T]{ core: owner.core.clone() }
}

pub fn write_recover[T](owner &SharedCell[T]) WriteGuard[T] {
	mut cell := unsafe { owner.core.get() }
	cell.mutex.inner.lock()
	return WriteGuard[T]{ core: owner.core.clone() }
}

pub fn (guard &'a ReadGuard[T]) get['a, T]() &'a T {
	assert guard.held, 'read guard already released'
	return &guard.core.get().value
}

fn (guard &'a WriteGuard[T]) get['a, T]() &'a T {
	assert guard.held, 'write guard already released'
	return &guard.core.get().value
}

@[markused]
pub fn (mut guard ReadGuard[T]) drop() {
	if !guard.held { return }
	guard.held = false
	mut cell := unsafe { guard.core.get() }
	cell.mutex.inner.runlock()
	guard.core.drop()
}

@[markused]
pub fn (mut guard WriteGuard[T]) drop() {
	if !guard.held { return }
	guard.held = false
	mut cell := unsafe { guard.core.get() }
	cell.mutex.inner.unlock()
	guard.core.drop()
}

@[markused]
pub fn (mut cell SharedCell[T]) drop() { cell.core.drop() }

// GPUI entity tasks capture a WeakEntity, so cancellation cannot keep the
// provider alive. Upgrading returns a new, independently owned strong handle.
pub struct WeakCell[T] implements Owned, IClone {
	core arc.Weak[Locked[T]]
}

pub fn (cell &SharedCell[T]) downgrade() WeakCell[T] {
	return WeakCell[T]{ core: cell.core.downgrade() }
}

pub fn (cell &WeakCell[T]) clone() WeakCell[T] { return WeakCell[T]{ core: cell.core.clone() } }

pub fn (cell &WeakCell[T]) upgrade() ?SharedCell[T] {
	if owner := cell.core.upgrade() { return SharedCell[T]{ core: owner } }
	return none
}

pub fn (cell &SharedCell[T]) strong_count() u64 { return cell.core.strong_count() }

// Consume a guard at the end of its lexical borrow. Calling drop directly
// instantiates the generic destructor on current V, while consuming the
// parameter prevents cleanup from escaping a conditional declaration scope.
pub fn release_guard[T](guard T) {
	mut owner := guard
	owner.drop()
}

// A consuming direct call also makes generic cell destruction reachable when
// a cell is stored only in an optional/owning array.
pub fn release_shared[T](cell SharedCell[T]) {
	mut owner := cell
	owner.drop()
}
