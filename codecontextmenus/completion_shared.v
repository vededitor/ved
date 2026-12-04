// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/code_context_menus.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module codecontextmenus

import sync
import sync.arc

pub struct Shared[T] implements Owned, IClone, Drop {
mut:
	inner arc.Arc[Locked[T]]
}

// A concrete owner keeps native mutex destruction visible when V recursively
// releases a generic Arc payload. Initialize it only after the Arc is placed.
struct SharedMutex implements Owned, Drop {
mut:
	inner sync.RwMutex
}

struct Locked[T] implements Owned {
mut:
	mutex SharedMutex
	value T
}

@[markused]
fn (mut mutex SharedMutex) drop() { mutex.inner.destroy() }

fn (mut shared_value Shared[T]) drop() { shared_value.inner.drop() }

pub fn (shared_value &Shared[T]) clone() Shared[T] {
	return Shared[T]{ inner: shared_value.inner.clone() }
}

pub fn share[T](value T) Shared[T] {
	owner := Shared[T]{ inner: arc.new(Locked[T]{ value: value }) }
	initialize_shared(&owner)
	return owner
}

fn initialize_shared[T](owner &Shared[T]) {
	mut cell := unsafe { owner.inner.get() }
	cell.mutex.inner.init()
}

// Interior mutation is restricted to a live Arc owner and a held mutex. No
// borrowed payload escapes; readers receive an owned deep clone.
pub fn (shared_value &Shared[T]) snapshot() T {
	mut cell := unsafe { shared_value.inner.get() }
	cell.mutex.inner.rlock()
	defer { cell.mutex.inner.runlock() }
	$if T is bool || T is ScrollData || T is MarkdownState {
		return cell.value
	} $else {
		return cell.value.clone()
	}
}

pub fn (shared_value &Shared[T]) replace(value T) {
	mut cell := unsafe { shared_value.inner.get() }
	cell.mutex.inner.lock()
	defer { cell.mutex.inner.unlock() }
	cell.value = value
}
