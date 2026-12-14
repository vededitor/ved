// SPDX-License-Identifier: GPL-3.0-or-later
module migrator

import sync.arc

pub enum NativeKind {
	parser
	syntax_tree
	query
	query_cursor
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

pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('migrator requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn clone_handle(owner &NativeHandle) NativeHandle {
	return NativeHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.clone() }
}

pub fn (owner &NativeHandle) clone() NativeHandle { return clone_handle(owner) }

pub fn strong_count(owner &NativeHandle) u64 { return owner.resource.strong_count() }

@[markused]
pub fn (mut owner NativeHandle) drop() { drop_native_handle(mut owner) }

fn drop_native_handle(mut owner NativeHandle) { owner.resource.drop() }
