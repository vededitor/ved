// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

import sync.arc

// A program-owned wrapper makes generic Arc fields and array elements release
// their real owner even when the compiler treats standard-library locals as
// GC-managed values. The allocation and reference counts are sync.arc's.
pub struct Shared[T] implements Owned, IClone, Drop {
mut:
	owner arc.Arc[T]
}

pub fn shared[T](value T) Shared[T] { return Shared[T]{ owner: arc.new(value) } }

pub fn (value &Shared[T]) clone() Shared[T] { return Shared[T]{ owner: value.owner.clone() } }

pub fn (value &'a Shared[T]) get['a]() &'a T { return value.owner.get() }

pub fn (value &Shared[T]) strong_count() u64 { return value.owner.strong_count() }

@[markused]
pub fn (mut value Shared[T]) drop() { value.owner.drop() }

// Owned query and metadata results carry their cleanup with the result, even
// after a fallible call or a borrow of an element.
pub struct OwnedList[T] implements Owned, IClone, Drop {
pub:
	values []T
}

pub fn (value &OwnedList[T]) clone() OwnedList[T] {
	return OwnedList[T]{ values: value.values.clone() }
}

@[markused]
pub fn (mut value OwnedList[T]) drop() {
	value.values.clear()
	unsafe { value.values.free() }
}

pub struct WeakShared[T] implements Owned, IClone, Drop {
mut:
	owner arc.Weak[T]
}

pub fn (value &Shared[T]) downgrade() WeakShared[T] {
	return WeakShared[T]{ owner: value.owner.downgrade() }
}

pub fn (value &WeakShared[T]) clone() WeakShared[T] {
	return WeakShared[T]{ owner: value.owner.clone() }
}

pub fn (value &WeakShared[T]) upgrade() ?Shared[T] {
	if owner := value.owner.upgrade() { return Shared[T]{ owner: owner } }
	return none
}

@[markused]
pub fn (mut value WeakShared[T]) drop() { value.owner.drop() }
