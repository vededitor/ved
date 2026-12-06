// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

import sync
import sync.arc

fn release_owned[T](value T) {
	mut values := [value]
	values = []T{}
	_ = values.len
}

pub struct Shared[T] implements Owned, IClone, Drop {
	core arc.Arc[SharedValue[T]]
}

struct SharedValue[T] implements Owned {
	values []T
}

pub fn shared[T](value T) Shared[T] {
	return Shared[T]{ core: arc.new(SharedValue[T]{ values: [value] }) }
}

pub fn (owner &Shared[T]) clone() Shared[T] { return Shared[T]{ core: owner.core.clone() } }

pub fn (owner &'a Shared[T]) get['a, T]() &'a T { return &owner.core.get().values[0] }

pub fn (owner &Shared[T]) strong_count() u64 { return owner.core.strong_count() }

@[markused]
pub fn (mut owner Shared[T]) drop() { owner.core.drop() }

pub struct Weak[T] implements Owned, IClone, Drop {
	core arc.Weak[SharedValue[T]]
}

pub fn (owner &Shared[T]) downgrade() Weak[T] { return Weak[T]{ core: owner.core.downgrade() } }

pub fn (owner &Weak[T]) clone() Weak[T] { return Weak[T]{ core: owner.core.clone() } }

pub fn (owner &Weak[T]) upgrade() ?Shared[T] {
	if value := owner.core.upgrade() { return Shared[T]{ core: value } }
	return none
}

@[markused]
pub fn (mut owner Weak[T]) drop() { owner.core.drop() }

// Rc<RefCell<T>> becomes a shared allocation with checked borrow guards.
// Only the short borrow-counter update holds the mutex; a live read or write
// guard controls access to the payload. Callback dispatch releases the guard
// wherever the Rust RefCell borrow is released, preserving reentrant callbacks.
// UI callbacks and detached jobs are executed by the native UI executor.
struct BorrowCounter implements Owned, Drop {
mut:
	mutex   sync.Mutex
	readers int
	writer  bool
}

@[markused]
fn (mut counter BorrowCounter) drop() { counter.mutex.destroy() }

struct CellStorage[T] implements Owned {
mut:
	counter BorrowCounter
	value   T
}

pub struct Cell[T] implements Owned, IClone, Drop {
	core arc.Arc[CellStorage[T]]
}

pub fn cell[T](value T) Cell[T] {
	owner := Cell[T]{ core: arc.new(CellStorage[T]{ value: value }) }
	mut state := unsafe { owner.core.get() }
	state.counter.mutex.init()
	return owner
}

pub fn (owner &Cell[T]) clone() Cell[T] { return Cell[T]{ core: owner.core.clone() } }

pub fn (owner &Cell[T]) ptr_eq(other &Cell[T]) bool { return arc.ptr_eq(&owner.core, &other.core) }

@[markused]
pub fn (mut owner Cell[T]) drop() { owner.core.drop() }

pub struct ReadGuard[T] implements Owned, Drop {
	core arc.Arc[CellStorage[T]]
mut:
	held bool = true
}

pub struct WriteGuard[T] implements Owned, Drop {
	core arc.Arc[CellStorage[T]]
mut:
	held bool = true
}

pub fn (owner &Cell[T]) read() ReadGuard[T] {
	mut state := unsafe { owner.core.get() }
	state.counter.mutex.lock()
	assert !state.counter.writer, 'already mutably borrowed'
	state.counter.readers++
	state.counter.mutex.unlock()
	return ReadGuard[T]{ core: owner.core.clone() }
}

pub fn (owner &Cell[T]) write() WriteGuard[T] {
	mut state := unsafe { owner.core.get() }
	state.counter.mutex.lock()
	assert !state.counter.writer && state.counter.readers == 0, 'already borrowed'
	state.counter.writer = true
	state.counter.mutex.unlock()
	return WriteGuard[T]{ core: owner.core.clone() }
}

pub fn (guard &'a ReadGuard[T]) get['a, T]() &'a T {
	assert guard.held
	return &guard.core.get().value
}

fn (guard &'a WriteGuard[T]) get['a, T]() &'a T {
	assert guard.held
	return &guard.core.get().value
}

@[markused]
pub fn (mut guard ReadGuard[T]) drop() {
	if !guard.held { return }
	guard.held = false
	mut state := unsafe { guard.core.get() }
	state.counter.mutex.lock()
	state.counter.readers--
	state.counter.mutex.unlock()
	guard.core.drop()
}

@[markused]
pub fn (mut guard WriteGuard[T]) drop() {
	if !guard.held { return }
	guard.held = false
	mut state := unsafe { guard.core.get() }
	state.counter.mutex.lock()
	state.counter.writer = false
	state.counter.mutex.unlock()
	guard.core.drop()
}

// A native allocation is adopted with its actual destructor. Protocol destroy
// requests are separate typed operations; dropping the proxy owner releases
// its client-side allocation even on construction failures and cancellation.
pub struct NativeResource implements Owned, Drop {
mut:
	pointer voidptr
	release fn (voidptr) = empty_release
}

fn empty_release(_ voidptr) {}

pub fn native_resource(pointer voidptr, release fn (voidptr)) NativeResource {
	return NativeResource{ pointer: pointer, release: release }
}

pub fn (value &NativeResource) address() voidptr { return value.pointer }

@[markused]
pub fn (mut value NativeResource) drop() {
	if isnil(value.pointer) { return }
	value.release(value.pointer)
	value.pointer = unsafe { nil }
}

pub struct NativeProxy implements Owned {
pub:
	native  NativeResource
	id      u64
	version u32
}

pub struct Proxy implements Owned, IClone, Drop {
	owner Shared[NativeProxy]
}

pub fn proxy(native NativeResource, id u64, version u32) Proxy {
	return Proxy{ owner: shared(NativeProxy{ native: native, id: id, version: version }) }
}

pub fn (value &Proxy) clone() Proxy { return Proxy{ owner: value.owner.clone() } }

pub fn (value &Proxy) id() u64 { return value.owner.get().id }

pub fn (value &Proxy) version() u32 { return value.owner.get().version }

pub fn (value &Proxy) address() voidptr { return value.owner.get().native.address() }

@[markused]
pub fn (mut value Proxy) drop() { value.owner.drop() }

pub struct WeakCell[T] implements Owned, IClone, Drop {
	core arc.Weak[CellStorage[T]]
}

pub fn (owner &Cell[T]) downgrade() WeakCell[T] {
	return WeakCell[T]{ core: owner.core.downgrade() }
}

pub fn (owner &WeakCell[T]) clone() WeakCell[T] { return WeakCell[T]{ core: owner.core.clone() } }

pub fn (owner &WeakCell[T]) upgrade() ?Cell[T] {
	if value := owner.core.upgrade() { return Cell[T]{ core: value } }
	return none
}

@[markused]
pub fn (mut owner WeakCell[T]) drop() { owner.core.drop() }
