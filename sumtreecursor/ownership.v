// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from the sibling sumtree/ownership.v Arc adapter.
module sumtreecursor

import sync.arc

// Upstream369a192 can emit an empty Drop helper for a nested generic Arc.
// CursorArcSlot gives that owner a concrete destructor. It owns one heap CursorArcBox,
// whose monomorphized finalizer calls the real sync.arc.Arc.drop exactly once.
// This changes no compiler code and introduces no replacement reference count.
struct CursorArcSlot implements Owned, Drop {
mut:
	pointer voidptr
	release fn (voidptr) = unsafe { nil }
}

@[markused]
fn (mut slot CursorArcSlot) drop() {
	if !isnil(slot.pointer) {
		slot.release(slot.pointer)
		slot.pointer = unsafe { nil }
	}
}

struct CursorArcBox[T] {
mut:
	value arc.Arc[T]
}

// CursorStrong is the owning, generic-safe Arc adapter used for persistent nodes.
// The opaque pointer is private, and every public borrow is tied to this owner.
pub struct CursorStrong[T] implements IClone, Owned {
	slot CursorArcSlot
}

pub fn new_cursor_strong[T](value T) CursorStrong[T] {
	box := &CursorArcBox[T]{ value: arc.new(value) }
	return CursorStrong[T]{ slot: CursorArcSlot{ pointer: box, release: release_cursor_arc[T] } }
}

fn release_cursor_arc[T](pointer voidptr) {
	// Only new_cursor_strong/clone construct the slot. The callback's T is fixed at
	// allocation and cannot be changed by callers; the box is freed once.
	mut box := unsafe { &CursorArcBox[T](pointer) }
	box.value.drop()
	unsafe { free(box) }
}

pub fn (owner &CursorStrong[T]) clone() CursorStrong[T] {
	box := unsafe { &CursorArcBox[T](owner.slot.pointer) }
	copy := &CursorArcBox[T]{ value: box.value.clone() }
	return CursorStrong[T]{ slot: CursorArcSlot{ pointer: copy, release: release_cursor_arc[T] } }
}

pub fn (owner &'a CursorStrong[T]) get['a]() &'a T {
	assert !isnil(owner.slot.pointer)
	box := unsafe { &CursorArcBox[T](owner.slot.pointer) }
	return box.value.get()
}

pub fn (owner &CursorStrong[T]) strong_count() u64 {
	box := unsafe { &CursorArcBox[T](owner.slot.pointer) }
	return box.value.strong_count()
}

pub fn cursor_strong_ptr_eq[T](left &CursorStrong[T], right &CursorStrong[T]) bool {
	a := unsafe { &CursorArcBox[T](left.slot.pointer) }
	b := unsafe { &CursorArcBox[T](right.slot.pointer) }
	return arc.ptr_eq(&a.value, &b.value)
}
