// SPDX-License-Identifier: Apache-2.0
module iosplatform

import sync

// Private mutable state lives inline in its owning Arc payload. The mutex is
// uniquely owned by this cell: the final payload destructor destroys its native
// synchronization resources and releases the allocation returned by new_mutex.
// A mutable reference to value is formed only while this mutex is held, remains
// inside that lexical scope, and is never returned or passed to native code.
struct StateCell[T] implements Owned, Drop {
mut:
	value    T
	gate     &sync.Mutex @[required]
	released bool
}

fn state_cell[T](value T) StateCell[T] {
	return StateCell[T]{ value: value, gate: sync.new_mutex() }
}

fn (cell &StateCell[T]) acquire() {
	mut gate := unsafe { cell.gate }
	gate.lock()
}

fn (cell &StateCell[T]) release() {
	mut gate := unsafe { cell.gate }
	gate.unlock()
}

fn (mut cell StateCell[T]) drop() {
	if cell.released { return }
	cell.released = true
	drop_owned(cell.value)
	cell.gate.destroy()
	unsafe { free(cell.gate) }
}

// Temporary callback slots are drained outside the state mutex. Keep their
// backing allocation owned even when a callback is moved out before return.
struct ScopedValues[T] implements Owned, Drop {
mut:
	values []T
}

fn (mut owner ScopedValues[T]) drop() {
	for owner.values.len > 0 { drop_owned(owner.values.pop()) }
	unsafe { owner.values.free() }
}
