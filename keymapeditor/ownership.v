// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

import sync.arc

pub enum NativeKind {
	editor
	workspace
	project
	filesystem
	keyboard_mapper
	focus
	subscription
	table
	columns
	filter_input
	keystroke_input
	context_input
	action_input
	arguments_input
	context_menu
	language
	task
	temp_directory
	worktree
	buffer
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
		$compile_error('keymapeditor requires V -ownership')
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
