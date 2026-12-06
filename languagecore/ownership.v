// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

import sync
import sync.arc

// A concrete holder keeps Drop reachable after generic/interface erasure.
fn release_owned[T](value T) {
	mut values := [value]
	values = []T{}
	_ = values.len
}

// The zero/one container makes optional owned values addressable without
// manufacturing a reference to a temporary Option payload.
pub struct OptionalValue[T] implements Owned, IClone, Drop {
mut:
	values []T
}

pub fn some_value[T](value T) OptionalValue[T] { return OptionalValue[T]{ values: [value] } }

pub fn (value &OptionalValue[T]) clone() OptionalValue[T] {
	return OptionalValue[T]{ values: value.values.clone() }
}

pub fn (value &'a OptionalValue[T]) get['a, T]() ?&'a T {
	if value.values.len == 0 { return none }
	return &value.values[0]
}

pub fn (value &OptionalValue[T]) present() bool { return value.values.len != 0 }

@[markused]
pub fn (mut value OptionalValue[T]) drop() { value.values = []T{} }

pub struct Shared[T] implements Owned, IClone, Drop {
	core arc.Arc[SharedValue[T]]
}

struct SharedValue[T] implements Owned {
mut:
	values []T
}

pub fn shared[T](value T) Shared[T] {
	return Shared[T]{ core: arc.new(SharedValue[T]{ values: [value] }) }
}

pub fn (value &Shared[T]) clone() Shared[T] { return Shared[T]{ core: value.core.clone() } }

pub fn (value &'a Shared[T]) get['a, T]() &'a T { return &value.core.get().values[0] }

pub fn (value &Shared[T]) strong_count() u64 { return value.core.strong_count() }

@[markused]
pub fn (mut value Shared[T]) drop() { value.core.drop() }

pub struct WeakShared[T] implements Owned, IClone, Drop {
	core arc.Weak[SharedValue[T]]
}

pub fn (value &Shared[T]) downgrade() WeakShared[T] {
	return WeakShared[T]{ core: value.core.downgrade() }
}

pub fn (value &WeakShared[T]) clone() WeakShared[T] {
	return WeakShared[T]{ core: value.core.clone() }
}

pub fn (value &WeakShared[T]) upgrade() ?Shared[T] {
	if owner := value.core.upgrade() { return Shared[T]{ core: owner } }
	return none
}

@[markused]
pub fn (mut value WeakShared[T]) drop() { value.core.drop() }

struct NativeMutex implements Owned, Drop {
mut:
	value sync.Mutex
}

@[markused]
fn (mut mutex NativeMutex) drop() { mutex.value.destroy() }

// Rust owned mutex guards retain the allocation until unlock. Access to state
// is restricted to a live guard, whose native mutex excludes other guards.
pub struct SharedCell[T] implements Owned, IClone, Drop {
	core arc.Arc[LockedValue[T]]
}

struct LockedValue[T] implements Owned {
mut:
	mutex NativeMutex
	value T
}

pub fn shared_cell[T](value T) SharedCell[T] {
	owner := SharedCell[T]{ core: arc.new(LockedValue[T]{ value: value }) }
	mut inner := unsafe { owner.core.get() }
	inner.mutex.value.init()
	return owner
}

pub fn (value &SharedCell[T]) clone() SharedCell[T] {
	return SharedCell[T]{ core: value.core.clone() }
}

@[markused]
pub fn (mut value SharedCell[T]) drop() { value.core.drop() }

pub struct CellGuard[T] implements Owned, Drop {
	core arc.Arc[LockedValue[T]]
mut:
	held bool = true
}

pub fn (value &SharedCell[T]) lock() CellGuard[T] {
	mut inner := unsafe { value.core.get() }
	inner.mutex.value.lock()
	return CellGuard[T]{ core: value.core.clone() }
}

pub fn (guard &'a CellGuard[T]) get['a, T]() &'a T {
	assert guard.held
	return &guard.core.get().value
}

fn (guard &CellGuard[T]) replace(value T) {
	assert guard.held
	mut inner := unsafe { guard.core.get() }
	inner.value = value
}

@[markused]
pub fn (mut guard CellGuard[T]) drop() {
	if !guard.held { return }
	guard.held = false
	mut inner := unsafe { guard.core.get() }
	inner.mutex.value.unlock()
	guard.core.drop()
}

// External native resources provide their actual destructor at adoption.
// A zero pointer is inert; release is idempotent even after explicit Drop.
pub struct NativeResource implements Owned, Drop {
mut:
	pointer voidptr
	release fn (voidptr) = empty_native_release
}

fn empty_native_release(_ voidptr) {}

pub fn native_resource(pointer voidptr, release fn (voidptr)) NativeResource {
	return NativeResource{ pointer: pointer, release: release }
}

@[markused]
pub fn (mut value NativeResource) drop() {
	if isnil(value.pointer) { return }
	value.release(value.pointer)
	value.pointer = unsafe { nil }
}

pub fn (value &NativeResource) address() voidptr { return value.pointer }
