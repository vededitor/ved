// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

import sync.arc

pub enum NativeKind {
	panel
	workspace
	filesystem
	focus
	editor
	channel_store
	user_store
	client
	project
	notification_store
	active_call
	subscription
	user
	channel
	contact
	menu
	screen_source
	app_state
}

struct Resource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut r Resource) drop() { release_resource(mut r) }

fn release_resource(mut r Resource) { r.release(r.kind, r.id) }

pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[Resource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakHandle implements Owned, IClone, Drop {
	resource arc.Weak[Resource]
pub:
	id   u64
	kind NativeKind
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('collabpanel requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(Resource{ id: id, kind: kind, release: release }) }
}

pub fn clone_handle(h &NativeHandle) NativeHandle {
	return NativeHandle{ id: h.id, kind: h.kind, resource: h.resource.clone() }
}

pub fn (h &NativeHandle) clone() NativeHandle { return clone_handle(h) }

pub fn downgrade_handle(h &NativeHandle) WeakHandle {
	return WeakHandle{ id: h.id, kind: h.kind, resource: h.resource.downgrade() }
}

pub fn clone_weak(h &WeakHandle) WeakHandle {
	return WeakHandle{ id: h.id, kind: h.kind, resource: h.resource.clone() }
}

pub fn (h &WeakHandle) clone() WeakHandle { return clone_weak(h) }

pub fn upgrade_handle(h &WeakHandle) ?NativeHandle {
	if value := h.resource.upgrade() {
		return NativeHandle{ id: h.id, kind: h.kind, resource: value }
	}
	return none
}

pub fn weak_alive(h &WeakHandle) bool {
	if mut value := upgrade_handle(h) {
		value.drop()
		return true
	}
	return false
}

pub fn strong_count(h &NativeHandle) u64 { return h.resource.strong_count() }

@[markused]
pub fn (mut h NativeHandle) drop() { h.resource.drop() }

@[markused]
pub fn (mut h WeakHandle) drop() { h.resource.drop() }

pub enum TaskStatus {
	pending
	completed
	cancelled
}

struct GuardState implements Owned, Drop {
	state arc.Atomic[int]
}

@[markused]
fn (mut s GuardState) drop() { drop_guard_state(mut s) }

fn drop_guard_state(mut s GuardState) {
	s.state.compare_and_swap(0, 2)
	s.state.drop()
}

pub struct TaskGuard implements Owned, IClone, Drop {
	state arc.Arc[GuardState]
}

pub struct TaskReceiver implements Owned, IClone, Drop {
	state arc.Atomic[int]
}

pub fn (g &TaskGuard) clone() TaskGuard { return TaskGuard{ state: g.state.clone() } }

pub fn (r &TaskReceiver) clone() TaskReceiver { return TaskReceiver{ state: r.state.clone() } }

@[markused]
pub fn (mut g TaskGuard) drop() { g.state.drop() }

@[markused]
pub fn (mut r TaskReceiver) drop() { r.state.drop() }

pub fn task_status(r &TaskReceiver) TaskStatus {
	return match r.state.load() {
		1 { .completed }
		2 { .cancelled }
		else { .pending }
	}
}

fn complete_guard(g &TaskGuard) { g.state.get().state.compare_and_swap(0, 1) }

fn task_pair() (TaskGuard, TaskReceiver) {
	state := arc.new_atomic(0)
	receiver := TaskReceiver{ state: state.clone() }
	guard := TaskGuard{ state: arc.new(GuardState{ state: state }) }
	return guard, receiver
}
