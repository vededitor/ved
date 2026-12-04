// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

import sync.arc

pub enum NativeKind {
	project
	workspace
	project_diff
	diff_multibuffer
	diff_buffer_list
	repository
	editor
	splittable_editor
	multibuffer
	focus
	subscription
	navigation
	task
	project_item
}

struct NativeResource implements Owned, Drop {
	id u64
	kind NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut resource NativeResource) drop() {
	resource.release(resource.kind, resource.id)
}

// Entity and Arc clones retain one allocation; WeakEntity does not keep it alive.
pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id u64
	kind NativeKind
}

pub struct WeakHandle implements Owned, IClone, Drop {
	resource arc.Weak[NativeResource]
pub:
	id u64
	kind NativeKind
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('projectdiff requires V -ownership')
	}
	return NativeHandle{
		id: id
		kind: kind
		resource: arc.new(NativeResource{ id: id, kind: kind, release: release })
	}
}

pub fn (value &NativeHandle) clone() NativeHandle {
	return NativeHandle{ id: value.id, kind: value.kind, resource: value.resource.clone() }
}

pub fn (value &NativeHandle) downgrade() WeakHandle {
	return WeakHandle{ id: value.id, kind: value.kind, resource: value.resource.downgrade() }
}

pub fn (value &NativeHandle) strong_count() u64 {
	return value.resource.strong_count()
}

pub fn (value &WeakHandle) clone() WeakHandle {
	return WeakHandle{ id: value.id, kind: value.kind, resource: value.resource.clone() }
}

pub fn (value &WeakHandle) upgrade() ?NativeHandle {
	if resource := value.resource.upgrade() {
		return NativeHandle{ id: value.id, kind: value.kind, resource: resource }
	}
	return none
}

@[markused]
pub fn (mut value NativeHandle) drop() {
	value.resource.drop()
}

@[markused]
pub fn (mut value WeakHandle) drop() {
	value.resource.drop()
}
