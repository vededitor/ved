// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import sync.arc

pub enum NativeKind {
	editor
	multibuffer
	buffer
	diff
	project
	workspace
	split_editor
	split_state
	subscription
	renderer
	task
	navigation_data
	focus_handle
}

// Each registration represents a real native entity. The final strong owner
// invokes the supplied release function, which also unregisters subscriptions
// or cancels an unfinished native task when that is the registration's kind.
struct NativeResource implements Owned, Drop {
	id u64
	kind NativeKind
	@[required]
	on_release fn (NativeKind, u64)
}

@[markused]
fn (mut resource NativeResource) drop() { resource.on_release(resource.kind, resource.id) }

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
	$if !ownership ? { $compile_error('editorsplit requires V -ownership') }
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{id: id, kind: kind, on_release: release}) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{id: handle.id, kind: handle.kind, resource: handle.resource.clone()}
}

pub fn (handle &NativeHandle) downgrade() WeakHandle {
	return WeakHandle{id: handle.id, kind: handle.kind, resource: handle.resource.downgrade()}
}

pub fn (weak &WeakHandle) clone() WeakHandle {
	return WeakHandle{id: weak.id, kind: weak.kind, resource: weak.resource.clone()}
}

pub fn (weak &WeakHandle) upgrade() ?NativeHandle {
	if value := weak.resource.upgrade() { return NativeHandle{id: weak.id, kind: weak.kind, resource: value} }
	return none
}

pub fn (weak &WeakHandle) is_alive() bool {
	if mut value := weak.upgrade() { value.drop(); return true }
	return false
}

pub fn (handle &NativeHandle) strong_count() u64 { return handle.resource.strong_count() }

@[markused]
pub fn (mut handle NativeHandle) drop() { handle.resource.drop() }

@[markused]
pub fn (mut weak WeakHandle) drop() { weak.resource.drop() }
