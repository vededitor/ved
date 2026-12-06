// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

import sync.arc
import sync.stdatomic

pub interface NativeResource {
	id() u64
	release()
}

struct ResourceOwner implements Drop {
mut:
	values []NativeResource
}

@[markused]
fn (mut owner ResourceOwner) drop() {
	if owner.values.len > 0 {
		value := owner.values.pop()
		value.release()
		drop_owned(value)
	}
	owner.values = []NativeResource{}
}

pub struct Resource implements Owned, IClone, Drop {
	core arc.Arc[ResourceOwner]
}

pub fn resource(value NativeResource) Resource {
	return Resource{ core: arc.new(ResourceOwner{ values: [value] }) }
}

pub fn (value &Resource) clone() Resource { return Resource{ core: value.core.clone() } }

pub fn (value &'a Resource) borrow['a]() &'a NativeResource { return &value.core.get().values[0] }

pub fn (value &Resource) id() u64 { return value.borrow().id() }

@[markused]
pub fn (mut value Resource) drop() { value.core.drop() }

struct ApiOwner implements Drop {
mut:
	values []NativeApi
}

@[markused]
fn (mut owner ApiOwner) drop() {
	if owner.values.len > 0 {
		value := owner.values.pop()
		drop_owned(value)
	}
	owner.values = []NativeApi{}
}

pub struct Api implements Owned, IClone, Drop {
	core arc.Arc[ApiOwner]
}

pub fn api(value NativeApi) Api { return Api{ core: arc.new(ApiOwner{ values: [value] }) } }

pub fn (value &Api) clone() Api { return Api{ core: value.core.clone() } }

pub fn (value &'a Api) borrow['a]() &'a NativeApi { return &value.core.get().values[0] }

@[markused]
pub fn (mut value Api) drop() { value.core.drop() }

fn invoke(value &Api, call Call) !Reply {
	mut results := []Reply{}
	results << value.borrow().invoke(&call) or {
		drop_owned(call)
		return err
	}
	drop_owned(call)
	result := results.pop()
	results = []Reply{}
	return result
}

fn tree_invoke(value &Worktree, call TreeCall) !TreeReply {
	mut results := []TreeReply{}
	results << value.borrow().invoke(&call) or {
		drop_owned(call)
		return err
	}
	drop_owned(call)
	result := results.pop()
	results = []TreeReply{}
	return result
}

fn effect(value &Api, call Call) {
	reply := invoke(value, call) or {
		log_error(value, err)
		return
	}
	drop_owned(reply)
}

fn log_error(value &Api, failure IError) {
	message := failure.msg().clone()
	value.borrow().log_error(&message)
	drop_owned(failure)
}

fn path_call(value &Api, call Call) ?string {
	mut reply := invoke(value, call) or {
		log_error(value, err)
		return none
	}
	if reply.text.len == 0 { return none }
	return reply.text.pop()
}

struct WorktreeOwner implements Drop {
mut:
	values []NativeWorktree
}

@[markused]
fn (mut owner WorktreeOwner) drop() {
	if owner.values.len > 0 {
		value := owner.values.pop()
		drop_owned(value)
	}
	owner.values = []NativeWorktree{}
}

pub struct Worktree implements Owned, IClone, Drop {
	core arc.Arc[WorktreeOwner]
}

pub struct WeakWorktree implements Owned, IClone, Drop {
	core arc.Weak[WorktreeOwner]
}

pub fn worktree(value NativeWorktree) Worktree {
	return Worktree{ core: arc.new(WorktreeOwner{ values: [value] }) }
}

pub fn (value &Worktree) clone() Worktree { return Worktree{ core: value.core.clone() } }

pub fn (value &'a Worktree) borrow['a]() &'a NativeWorktree { return &value.core.get().values[0] }

pub fn (value &Worktree) downgrade() WeakWorktree {
	return WeakWorktree{ core: value.core.downgrade() }
}

pub fn (value &WeakWorktree) clone() WeakWorktree {
	return WeakWorktree{ core: value.core.clone() }
}

pub fn (value &WeakWorktree) upgrade() ?Worktree {
	return Worktree{ core: value.core.upgrade() or { return none } }
}

@[markused]
pub fn (mut value Worktree) drop() { value.core.drop() }

@[markused]
pub fn (mut value WeakWorktree) drop() { value.core.drop() }

pub struct WorktreeHandle implements Owned {
	strong []Worktree
	weak   []WeakWorktree
}

pub fn strong_handle(value &Worktree) WorktreeHandle {
	return WorktreeHandle{ strong: [value.clone()] }
}

pub fn weak_handle(value &Worktree) WorktreeHandle {
	return WorktreeHandle{ weak: [value.downgrade()] }
}

pub fn (value &WorktreeHandle) upgrade() ?Worktree {
	if value.strong.len > 0 { return value.strong[0].clone() }
	if value.weak.len > 0 { return value.weak[0].upgrade() }
	return none
}

pub struct SnapshotLease implements Owned, IClone, Drop {
	core arc.Arc[Snapshot]
}

pub fn (value &Worktree) snapshot() SnapshotLease {
	return SnapshotLease{ core: arc.new(value.borrow().snapshot()) }
}

pub fn (value &SnapshotLease) clone() SnapshotLease {
	return SnapshotLease{ core: value.core.clone() }
}

pub fn (value &'a SnapshotLease) borrow['a]() &'a Snapshot { return value.core.get() }

@[markused]
pub fn (mut value SnapshotLease) drop() { value.core.drop() }

pub struct EntryRef implements Owned, Drop {
	snapshot SnapshotLease
	index    int
}

pub fn (value &'a EntryRef) borrow['a]() &'a Entry {
	return &value.snapshot.borrow().entries[value.index]
}

@[markused]
pub fn (mut value EntryRef) drop() { value.snapshot.drop() }

pub struct WorktreeAndEntry implements Owned {
pub:
	worktree Worktree
	entry    EntryRef
}

pub struct FoundWorktree implements Owned {
pub:
	worktree      Worktree
	relative_path string
}

struct Counter {
mut:
	value u64
}

pub struct WorktreeIdCounter implements Owned, IClone, Drop {
	core arc.Arc[Counter]
}

pub fn default_counter() WorktreeIdCounter { return counter_at(1) }

fn counter_at(value u64) WorktreeIdCounter {
	return WorktreeIdCounter{ core: arc.new(Counter{ value: value }) }
}

pub fn (value &WorktreeIdCounter) clone() WorktreeIdCounter {
	return WorktreeIdCounter{ core: value.core.clone() }
}

pub fn (value &WorktreeIdCounter) next() u64 {
	// Shared mutation is exclusively an atomic operation. V's default order is
	// stronger than Rust Relaxed while preserving unique fetch-add results.
	mut counter := unsafe { value.core.get() }
	return unsafe { stdatomic.fetch_add_u64(&counter.value, 1) }
}

@[markused]
pub fn (mut value WorktreeIdCounter) drop() { value.core.drop() }

pub struct AppIds implements Owned {
pub:
	counter WorktreeIdCounter
}

pub fn new_app_ids() AppIds { return AppIds{ counter: default_counter() } }

pub fn get_counter(app &AppIds) WorktreeIdCounter { return app.counter.clone() }

struct ErrorOwner implements Drop {
mut:
	values []IError
}

@[markused]
fn (mut value ErrorOwner) drop() {
	if value.values.len > 0 {
		failure := value.values.pop()
		drop_owned(failure)
	}
	value.values = []IError{}
}

pub struct SharedError implements IError, Owned, IClone, Drop {
	core arc.Arc[ErrorOwner]
}

pub fn shared_error(failure IError) SharedError {
	return SharedError{ core: arc.new(ErrorOwner{ values: [failure] }) }
}

pub fn (value &SharedError) clone() SharedError { return SharedError{ core: value.core.clone() } }

pub fn (value &SharedError) msg() string { return value.core.get().values[0].msg() }

pub fn (value &SharedError) code() int { return value.core.get().values[0].code() }

@[markused]
pub fn (mut value SharedError) drop() { value.core.drop() }

fn (value &Worktree) entry_ref(id u64) ?EntryRef {
	mut snapshot := value.snapshot()
	for i in 0 .. snapshot.borrow().entries.len {
		if snapshot.borrow().entries[i].id == id { return EntryRef{ snapshot: snapshot, index: i } }
	}
	snapshot.drop()
	return none
}
