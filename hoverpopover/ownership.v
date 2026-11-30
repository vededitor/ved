// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

import sync.arc
import math

pub enum NativeKind {
	editor
	project
	provider
	buffer
	language_registry
	markdown
	debugger
	subscription
	timer
	request
	workspace
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut resource NativeResource) drop() { release_native_resource(mut resource) }

fn release_native_resource(mut resource NativeResource) {
	resource.release(resource.kind, resource.id)
}

// Arc/Entity clones share an allocation. Weak captures cannot resurrect it.
pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakHandle implements Owned, IClone, Drop {
	resource arc.Weak[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('hoverpopover requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn clone_handle(owner &NativeHandle) NativeHandle {
	return NativeHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.clone() }
}

pub fn (owner &NativeHandle) clone() NativeHandle { return clone_handle(owner) }

pub fn downgrade_handle(owner &NativeHandle) WeakHandle {
	return WeakHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.downgrade() }
}

pub fn clone_weak(weak &WeakHandle) WeakHandle {
	return WeakHandle{ id: weak.id, kind: weak.kind, resource: weak.resource.clone() }
}

pub fn (weak &WeakHandle) clone() WeakHandle { return clone_weak(weak) }

pub fn upgrade_handle(weak &WeakHandle) ?NativeHandle {
	if resource := weak.resource.upgrade() {
		return NativeHandle{ id: weak.id, kind: weak.kind, resource: resource }
	}
	return none
}

pub fn weak_alive(weak &WeakHandle) bool {
	if mut owner := upgrade_handle(weak) {
		owner.drop()
		return true
	}
	return false
}

pub fn strong_count(owner &NativeHandle) u64 { return owner.resource.strong_count() }

@[markused]
pub fn (mut owner NativeHandle) drop() { drop_handle(mut owner) }

fn drop_handle(mut owner NativeHandle) { owner.resource.drop() }

@[markused]
pub fn (mut weak WeakHandle) drop() { drop_weak(mut weak) }

fn drop_weak(mut weak WeakHandle) { weak.resource.drop() }

// Rc<RefCell<bool>>, Rc<Cell<Bounds>> and ScrollHandle's cloned mutable
// storage are retained by render callbacks. Events run on the GUI thread;
// atomics avoid an unchecked mutable borrow from shared Arc storage.
struct UiCell implements Owned, Drop {
	grace      arc.Atomic[bool]
	has_bounds arc.Atomic[bool]
	bx         arc.Atomic[u32]
	by         arc.Atomic[u32]
	bw         arc.Atomic[u32]
	bh         arc.Atomic[u32]
	sx         arc.Atomic[u32]
	sy         arc.Atomic[u32]
	vx         arc.Atomic[u32]
	vy         arc.Atomic[u32]
	vw         arc.Atomic[u32]
	vh         arc.Atomic[u32]
}

pub struct PopoverCells implements Owned, IClone, Drop {
	cell arc.Arc[UiCell]
}

pub fn new_popover_cells(keyboard_grace bool) PopoverCells {
	return PopoverCells{
		cell: arc.new(UiCell{
			grace:      arc.new_atomic(keyboard_grace)
			has_bounds: arc.new_atomic(false)
			bx:         arc.new_atomic(u32(0))
			by:         arc.new_atomic(u32(0))
			bw:         arc.new_atomic(u32(0))
			bh:         arc.new_atomic(u32(0))
			sx:         arc.new_atomic(u32(0))
			sy:         arc.new_atomic(u32(0))
			vx:         arc.new_atomic(u32(0))
			vy:         arc.new_atomic(u32(0))
			vw:         arc.new_atomic(u32(0))
			vh:         arc.new_atomic(u32(0))
		})
	}
}

pub fn clone_cells(cells &PopoverCells) PopoverCells {
	return PopoverCells{ cell: cells.cell.clone() }
}

pub fn (cells &PopoverCells) clone() PopoverCells { return clone_cells(cells) }

pub fn keyboard_grace(cells &PopoverCells) bool { return cells.cell.get().grace.load() }

pub fn set_keyboard_grace(cells &PopoverCells, value bool) { cells.cell.get().grace.store(value) }

pub fn set_bounds(cells &PopoverCells, bounds Bounds) {
	cell := cells.cell.get()
	cell.bx.store(math.f32_bits(bounds.origin.x))
	cell.by.store(math.f32_bits(bounds.origin.y))
	cell.bw.store(math.f32_bits(bounds.size.width))
	cell.bh.store(math.f32_bits(bounds.size.height))
	cell.has_bounds.store(true)
}

pub fn last_bounds(cells &PopoverCells) ?Bounds {
	cell := cells.cell.get()
	if !cell.has_bounds.load() { return none }
	return Bounds{ origin: PixelPoint{ x: math.f32_from_bits(cell.bx.load()), y: math.f32_from_bits(cell.by.load()) }, size: PixelSize{ width: math.f32_from_bits(cell.bw.load()), height: math.f32_from_bits(cell.bh.load()) } }
}

pub fn scroll_offset(cells &PopoverCells) PixelPoint {
	cell := cells.cell.get()
	return PixelPoint{ x: math.f32_from_bits(cell.sx.load()), y: math.f32_from_bits(cell.sy.load()) }
}

pub fn set_scroll_offset(cells &PopoverCells, offset PixelPoint) {
	cell := cells.cell.get()
	cell.sx.store(math.f32_bits(offset.x))
	cell.sy.store(math.f32_bits(offset.y))
}

pub fn viewport_bounds(cells &PopoverCells) Bounds {
	cell := cells.cell.get()
	return Bounds{ origin: PixelPoint{ x: math.f32_from_bits(cell.vx.load()), y: math.f32_from_bits(cell.vy.load()) }, size: PixelSize{ width: math.f32_from_bits(cell.vw.load()), height: math.f32_from_bits(cell.vh.load()) } }
}

pub fn set_viewport_bounds(cells &PopoverCells, bounds Bounds) {
	cell := cells.cell.get()
	cell.vx.store(math.f32_bits(bounds.origin.x))
	cell.vy.store(math.f32_bits(bounds.origin.y))
	cell.vw.store(math.f32_bits(bounds.size.width))
	cell.vh.store(math.f32_bits(bounds.size.height))
}

@[markused]
pub fn (mut cells PopoverCells) drop() { drop_cells(mut cells) }

fn drop_cells(mut cells PopoverCells) { cells.cell.drop() }

@[markused]
fn (mut cell UiCell) drop() { drop_ui_cell(mut cell) }

fn drop_ui_cell(mut cell UiCell) {
	cell.grace.drop()
	cell.has_bounds.drop()
	cell.bx.drop()
	cell.by.drop()
	cell.bw.drop()
	cell.bh.drop()
	cell.sx.drop()
	cell.sy.drop()
	cell.vx.drop()
	cell.vy.drop()
	cell.vw.drop()
	cell.vh.drop()
}

// Deferred LSP documentation shares only the keyboard grace cell with its
// debugger companion; bounds and scrolling start independently, as in Rust.
fn documentation_cells(cells &PopoverCells) PopoverCells {
	return PopoverCells{
		cell: arc.new(UiCell{
			grace:      cells.cell.get().grace.clone()
			has_bounds: arc.new_atomic(false)
			bx:         arc.new_atomic(u32(0))
			by:         arc.new_atomic(u32(0))
			bw:         arc.new_atomic(u32(0))
			bh:         arc.new_atomic(u32(0))
			sx:         arc.new_atomic(u32(0))
			sy:         arc.new_atomic(u32(0))
			vx:         arc.new_atomic(u32(0))
			vy:         arc.new_atomic(u32(0))
			vw:         arc.new_atomic(u32(0))
			vh:         arc.new_atomic(u32(0))
		})
	}
}
