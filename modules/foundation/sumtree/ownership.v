module sumtree

import sync.arc

// Upstream369a192 can emit an empty Drop helper for a nested generic Arc.
// ArcSlot gives that owner a concrete destructor. It owns one heap ArcBox,
// whose monomorphized finalizer calls the real sync.arc.Arc.drop exactly once.
// This changes no compiler code and introduces no replacement reference count.
struct ArcSlot implements Owned, Drop {
mut:
	pointer voidptr
	release fn (voidptr) = unsafe { nil }
}

@[markused]
fn (mut slot ArcSlot) drop() {
	if !isnil(slot.pointer) {
		slot.release(slot.pointer)
		slot.pointer = unsafe { nil }
	}
}

struct ArcBox[T] {
mut:
	value arc.Arc[T]
}

// Strong is the owning, generic-safe Arc adapter used for persistent nodes.
// The opaque pointer is private, and every public borrow is tied to this owner.
pub struct Strong[T] implements IClone, Owned {
	slot ArcSlot
}

pub fn new_strong[T](value T) Strong[T] {
	box := &ArcBox[T]{ value: arc.new(value) }
	return Strong[T]{ slot: ArcSlot{ pointer: box, release: release_arc[T] } }
}

fn release_arc[T](pointer voidptr) {
	// Only new_strong/clone construct the slot. The callback's T is fixed at
	// allocation and cannot be changed by callers; the box is freed once.
	mut box := unsafe { &ArcBox[T](pointer) }
	box.value.drop()
	unsafe { free(box) }
}

pub fn (owner &Strong[T]) clone() Strong[T] {
	box := unsafe { &ArcBox[T](owner.slot.pointer) }
	copy := &ArcBox[T]{ value: box.value.clone() }
	return Strong[T]{ slot: ArcSlot{ pointer: copy, release: release_arc[T] } }
}

pub fn (owner &'a Strong[T]) get['a]() &'a T {
	assert !isnil(owner.slot.pointer)
	box := unsafe { &ArcBox[T](owner.slot.pointer) }
	return box.value.get()
}

pub fn (owner &Strong[T]) strong_count() u64 {
	box := unsafe { &ArcBox[T](owner.slot.pointer) }
	return box.value.strong_count()
}

pub fn strong_ptr_eq[T](left &Strong[T], right &Strong[T]) bool {
	a := unsafe { &ArcBox[T](left.slot.pointer) }
	b := unsafe { &ArcBox[T](right.slot.pointer) }
	return arc.ptr_eq(&a.value, &b.value)
}
