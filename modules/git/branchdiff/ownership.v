// SPDX-License-Identifier: GPL-3.0-or-later
module branchdiff

import sync.arc

pub enum NativeKind {
	other
	workspace
	project
	repository
	git_store
	branch_list
	diff_multibuffer
	editor
	splittable_editor
	focus
	subscription
	task
	database
	navigation
	project_item
	editor_event
	action
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	kind    NativeKind
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease]
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeLease]
}

pub fn handle(id u64, kind NativeKind, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeLease{ id: id, kind: kind, release: release }) }
}

pub fn (h &Handle) clone() Handle { return Handle{ owner: h.owner.clone() } }

pub fn (h &Handle) id() u64 { return h.owner.get().id }

pub fn (h &Handle) kind() NativeKind { return h.owner.get().kind }

pub fn (h &Handle) strong_count() u64 { return h.owner.strong_count() }

pub fn (h &Handle) downgrade() WeakHandle { return WeakHandle{ owner: h.owner.downgrade() } }

pub fn (h &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: h.owner.clone() } }

pub fn (h &WeakHandle) upgrade() ?Handle {
	owner := h.owner.upgrade() or { return none }
	return Handle{ owner: owner }
}

pub fn (mut h Handle) drop() { h.owner.drop() }

pub fn (mut h WeakHandle) drop() { h.owner.drop() }

pub struct BranchCell {
mut:
	value    BranchDiff
	borrowed bool
}

pub struct BranchHandle implements Owned, IClone, Drop {
	owner arc.Arc[BranchCell]
}

pub struct WeakBranch implements Owned, IClone, Drop {
	owner arc.Weak[BranchCell]
}

pub struct BranchGuard implements Owned, Drop {
mut:
	owner    arc.Arc[BranchCell]
	released bool
}

pub fn branch_handle(value BranchDiff) BranchHandle {
	return BranchHandle{ owner: arc.new(BranchCell{ value: value }) }
}

pub fn (h &BranchHandle) clone() BranchHandle { return BranchHandle{ owner: h.owner.clone() } }

pub fn (h &BranchHandle) downgrade() WeakBranch { return WeakBranch{ owner: h.owner.downgrade() } }

pub fn (h &BranchHandle) strong_count() u64 { return h.owner.strong_count() }

pub fn (h &WeakBranch) clone() WeakBranch { return WeakBranch{ owner: h.owner.clone() } }

pub fn (h &WeakBranch) upgrade() ?BranchHandle {
	owner := h.owner.upgrade() or { return none }
	return BranchHandle{ owner: owner }
}

pub fn (mut h BranchHandle) drop() { h.owner.drop() }

pub fn (mut h WeakBranch) drop() { h.owner.drop() }

pub fn (h &BranchHandle) borrow() BranchGuard {
	mut cell := unsafe { &BranchCell(h.owner.get()) }
	assert !cell.borrowed, 'branch diff is already borrowed'
	cell.borrowed = true
	return BranchGuard{ owner: h.owner.clone() }
}

pub fn (mut guard BranchGuard) drop() {
	if guard.released { return }
	guard.released = true
	mut cell := unsafe { &BranchCell(guard.owner.get()) }
	cell.borrowed = false
	guard.owner.drop()
}

pub fn (guard &'a BranchGuard) read['a]() &'a BranchDiff { return &guard.owner.get().value }

pub fn (mut guard BranchGuard) state() &BranchDiff {
	return unsafe { &BranchDiff(&guard.owner.get().value) }
}
