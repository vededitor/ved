// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import sync.arc

struct Cell[T] implements Drop {
mut:
	value T
	busy arc.Atomic[bool]
}

@[markused]
fn (mut cell Cell[T]) drop() {
	drop_owned(cell.value)
	cell.busy.drop()
}

@[noinit]
pub struct CellHandle[T] implements IClone, Drop {
mut:
	owner arc.Arc[Cell[T]]
}

@[noinit]
pub struct WeakCell[T] implements Drop {
mut:
	owner arc.Weak[Cell[T]]
}

pub fn cell[T](value T) CellHandle[T] {
	return CellHandle[T]{ owner: arc.new(Cell[T]{ value: value, busy: arc.new_atomic(false) }) }
}

pub fn (cell &CellHandle[T]) clone() CellHandle[T] { return CellHandle[T]{ owner: cell.owner.clone() } }
pub fn (cell &CellHandle[T]) downgrade() WeakCell[T] { return WeakCell[T]{ owner: cell.owner.downgrade() } }
pub fn (cell &CellHandle[T]) strong_count() u64 { return cell.owner.strong_count() }

pub fn (weak &WeakCell[T]) upgrade() ?CellHandle[T] {
	owner := weak.owner.upgrade() or { return none }
	return CellHandle[T]{ owner: owner }
}

@[markused]
pub fn (mut cell CellHandle[T]) drop() { cell.owner.drop() }
@[markused]
pub fn (mut weak WeakCell[T]) drop() { weak.owner.drop() }

pub struct Guard[T] implements Drop {
mut:
	owner arc.Arc[Cell[T]]
	released bool
}

pub fn (cell &CellHandle[T]) read() Guard[T] {
	if !cell.owner.get().busy.compare_and_swap(false, true) { panic('OpenCode entity is already borrowed') }
	return Guard[T]{ owner: cell.owner.clone() }
}

pub fn (guard &'a Guard[T]) get['a]() &'a T { return &guard.owner.get().value }

@[markused]
pub fn (mut guard Guard[T]) drop() {
	if guard.released { return }
	guard.released = true
	guard.owner.get().busy.store(false)
	guard.owner.drop()
}

@[noinit]
pub struct Resource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}

@[markused]
fn (mut resource Resource) drop() { resource.release(resource.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{ id: id, release: release }) }

fn release_resources(mut owners []arc.Arc[Resource]) {
	for owners.len > 0 { mut owner := owners.pop(); owner.drop() }
}
