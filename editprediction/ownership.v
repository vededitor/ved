// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import sync.arc

pub enum NativeKind {
	store
	client
	user_store
	llm_token
	credentials
	project
	buffer
	file
	excerpt_store
	license_watcher
	subscription
	task
	channel
	copilot
	mercury
	buffer_diff
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut resource NativeResource) drop() { release_native(mut resource) }

fn release_native(mut resource NativeResource) { resource.release(resource.kind, resource.id) }

pub struct NativeHandle implements IClone {
	owner arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakHandle implements IClone {
	owner arc.Weak[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct NativeOwners implements Owned, IClone {
pub mut:
	values []NativeHandle
}

pub fn native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('editprediction requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, owner: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn clone_native(value &NativeHandle) NativeHandle {
	return NativeHandle{ id: value.id, kind: value.kind, owner: value.owner.clone() }
}

pub fn (value &NativeHandle) clone() NativeHandle { return clone_native(value) }

pub fn native_owner_count(value &NativeHandle) u64 { return value.owner.strong_count() }

pub fn downgrade_native(value &NativeHandle) WeakHandle {
	return WeakHandle{ id: value.id, kind: value.kind, owner: value.owner.downgrade() }
}

pub fn clone_weak(value &WeakHandle) WeakHandle {
	return WeakHandle{ id: value.id, kind: value.kind, owner: value.owner.clone() }
}

pub fn (value &WeakHandle) clone() WeakHandle { return clone_weak(value) }

pub fn upgrade_native(value &WeakHandle) NativeOwners {
	if owner := value.owner.upgrade() {
		return NativeOwners{ values: [NativeHandle{ id: value.id, kind: value.kind, owner: owner }] }
	}
	return NativeOwners{}
}

pub fn native_alive(value &WeakHandle) bool {
	owners := upgrade_native(value)
	return owners.values.len > 0
}

pub struct SharedEvent implements IClone {
	owner arc.Arc[Event]
}

pub fn share_event(value Event) SharedEvent { return SharedEvent{ owner: arc.new(value) } }

pub fn clone_event(value &SharedEvent) SharedEvent {
	return SharedEvent{ owner: value.owner.clone() }
}

pub fn (value &SharedEvent) clone() SharedEvent { return clone_event(value) }

pub fn event_snapshot(value &SharedEvent) Event { return value.owner.get().clone() }

pub struct FileContextRef implements IClone {
	owner arc.Arc[FileContextCore]
pub:
	id u64
}

pub struct WeakFileContext implements IClone {
	owner arc.Weak[FileContextCore]
}

struct FileContextCore implements Owned, Drop {
mut:
	state shared FileContextStorage
}

struct FileContextStorage {
mut:
	values []StoredFileContext
}

pub struct FileContextOwners implements Owned {
pub mut:
	values []FileContextRef
}

pub fn new_file_context(id u64) FileContextRef {
	return FileContextRef{ id: id, owner: arc.new(FileContextCore{ state: FileContextStorage{ values: [StoredFileContext{}] } }) }
}

pub fn clone_file_context(value &FileContextRef) FileContextRef {
	return FileContextRef{ id: value.id, owner: value.owner.clone() }
}

pub fn (value &FileContextRef) clone() FileContextRef { return clone_file_context(value) }

pub fn downgrade_file_context(value &FileContextRef) WeakFileContext {
	return WeakFileContext{ owner: value.owner.downgrade() }
}

pub fn (value &WeakFileContext) clone() WeakFileContext {
	return WeakFileContext{ owner: value.owner.clone() }
}

pub fn upgrade_file_context(value &WeakFileContext, id u64) FileContextOwners {
	if core := value.owner.upgrade() {
		return FileContextOwners{ values: [FileContextRef{ id: id, owner: core }] }
	}
	return FileContextOwners{}
}

pub fn file_context_snapshot(value &FileContextRef) StoredFileContext {
	core := value.owner.get()
	rlock core.state {
		return core.state.values[0].clone()
	}
}

fn set_file_context(value &FileContextRef, state StoredFileContext) {
	mut core := value.owner.get()
	lock core.state {
		core.state.values = [state]
	}
}

@[markused]
fn (mut core FileContextCore) drop() { drop_file_context_core(mut core) }

fn drop_file_context_core(mut core FileContextCore) {
	lock core.state {
		core.state.values.clear()
	}
}

pub struct SharedTask implements IClone {
	owner arc.Arc[TaskCore]
}

struct TaskCore implements Owned, Drop {
mut:
	state shared TaskStorage
}

struct TaskStorage {
mut:
	ticket []TaskTicket
	result []TaskReply
}

pub fn share_task(ticket TaskTicket) SharedTask {
	return SharedTask{ owner: arc.new(TaskCore{ state: TaskStorage{ ticket: [ticket] } }) }
}

pub fn clone_task(value &SharedTask) SharedTask { return SharedTask{ owner: value.owner.clone() } }

pub fn (value &SharedTask) clone() SharedTask { return clone_task(value) }

pub fn task_snapshot(value &SharedTask, api &NativeApi) TaskReply {
	mut core := value.owner.get()
	lock core.state {
		if core.state.result.len > 0 { return core.state.result[0].clone() }
		result := api.poll_task(&core.state.ticket[0])
		if result.status != .pending {
			core.state.result = [result.clone()]
			core.state.ticket.clear()
		}
		return result
	}
}

@[markused]
fn (mut core TaskCore) drop() { drop_task_core(mut core) }

fn drop_task_core(mut core TaskCore) {
	lock core.state {
		core.state.ticket.clear()
		core.state.result.clear()
	}
}

pub struct StoreRef implements IClone {
	owner arc.Arc[StoreCore]
}

struct StoreCore implements Owned, Drop {
mut:
	state shared StoreStorage
}

struct StoreStorage {
mut:
	values []EditPredictionStore
}

pub struct StoreOwners implements Owned {
pub mut:
	values []StoreRef
}

pub struct Globals implements Owned {
mut:
	stores []StoreRef
}

pub fn share_store(store EditPredictionStore) StoreRef {
	return StoreRef{ owner: arc.new(StoreCore{ state: StoreStorage{ values: [store] } }) }
}

pub fn (value &StoreRef) clone() StoreRef { return StoreRef{ owner: value.owner.clone() } }

pub fn store_update(value &StoreRef, callback fn (mut EditPredictionStore, mut Host) !, mut host Host) ! {
	mut core := value.owner.get()
	lock core.state {
		callback(mut core.state.values[0], mut host)!
	}
}

@[markused]
fn (mut core StoreCore) drop() { drop_store_core(mut core) }

fn drop_store_core(mut core StoreCore) {
	lock core.state {
		core.state.values.clear()
	}
}
