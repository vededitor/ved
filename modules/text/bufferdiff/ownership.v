// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

import sync.arc

pub struct SharedText implements IClone {
	owner arc.Arc[string]
}

pub fn shared_text(value string) SharedText {
	$if !ownership ? {
		$compile_error('bufferdiff requires V -ownership')
	}
	return SharedText{ owner: arc.new(value) }
}

pub fn (value &SharedText) clone() SharedText { return SharedText{ owner: value.owner.clone() } }

pub fn shared_text_copy(value &SharedText) string { return value.owner.get().clone() }

pub fn shared_text_owner_count(value &SharedText) u64 { return value.owner.strong_count() }

pub struct OptionalText implements IClone {
	values []SharedText
}

pub fn some_text(value string) OptionalText { return OptionalText{ values: [shared_text(value)] } }

pub fn optional_shared_text(value SharedText) OptionalText {
	return OptionalText{ values: [value] }
}

pub fn text_is_present(value &OptionalText) bool { return value.values.len == 1 }

pub fn optional_text_copy(value &OptionalText) string {
	if value.values.len == 0 { return '' }
	return shared_text_copy(&value.values[0])
}

pub enum NativeKind {
	buffer
	diff_entity
	operations
	language
	language_registry
	diff_task
	edited_snapshot_task
	background_task
	text_snapshot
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

pub fn native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	return NativeHandle{ id: id, kind: kind, owner: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn (value &NativeHandle) clone() NativeHandle {
	return NativeHandle{ id: value.id, kind: value.kind, owner: value.owner.clone() }
}

pub fn native_owner_count(value &NativeHandle) u64 { return value.owner.strong_count() }

pub fn downgrade_native(value &NativeHandle) WeakHandle {
	return WeakHandle{ id: value.id, kind: value.kind, owner: value.owner.downgrade() }
}

pub fn (value &WeakHandle) clone() WeakHandle {
	return WeakHandle{ id: value.id, kind: value.kind, owner: value.owner.clone() }
}

pub struct NativeOwners implements Owned, IClone {
pub mut:
	values []NativeHandle
}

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

pub struct SharedSnapshot implements IClone {
	owner arc.Arc[DiffSnapshot]
}

pub fn share_snapshot(snapshot DiffSnapshot) SharedSnapshot {
	return SharedSnapshot{ owner: arc.new(snapshot) }
}

pub fn (value &SharedSnapshot) clone() SharedSnapshot {
	return SharedSnapshot{ owner: value.owner.clone() }
}

pub fn shared_snapshot_copy(value &SharedSnapshot) DiffSnapshot { return value.owner.get().clone() }
