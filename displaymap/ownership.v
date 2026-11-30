// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

import sync.arc

pub struct HighlightSet implements IClone {
pub:
	style  HighlightStyle
	ranges []AnchorRange
}

pub struct HighlightEntry implements IClone {
pub:
	key   HighlightKey
	value arc.Arc[HighlightSet]
}

pub struct HighlightData implements IClone {
pub:
	entries []HighlightEntry
}

pub struct SharedHighlights implements IClone, Drop {
	value arc.Arc[HighlightData]
}

pub fn empty_highlights() SharedHighlights {
	return SharedHighlights{ value: arc.new(HighlightData{}) }
}

pub fn (h &SharedHighlights) clone() SharedHighlights {
	return SharedHighlights{ value: h.value.clone() }
}

@[markused]
pub fn (mut h SharedHighlights) drop() { h.value.drop() }

pub struct SemanticData implements IClone {
pub:
	entries []SemanticHighlightSet
}

pub struct SharedSemantic implements IClone, Drop {
	value arc.Arc[SemanticData]
}

pub fn empty_semantic() SharedSemantic { return SharedSemantic{ value: arc.new(SemanticData{}) } }

pub fn (h &SharedSemantic) clone() SharedSemantic {
	return SharedSemantic{ value: h.value.clone() }
}

@[markused]
pub fn (mut h SharedSemantic) drop() { h.value.drop() }

pub enum NativeKind {
	buffer
	subscription
	display_map
	wrap_map
	companion
	renderer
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
		$compile_error('displaymap requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(Resource{ id: id, kind: kind, release: release }) }
}

pub fn (h &NativeHandle) clone() NativeHandle {
	return NativeHandle{ id: h.id, kind: h.kind, resource: h.resource.clone() }
}

pub fn (h &NativeHandle) downgrade() WeakHandle {
	return WeakHandle{ id: h.id, kind: h.kind, resource: h.resource.downgrade() }
}

pub fn (h &NativeHandle) strong_count() u64 { return h.resource.strong_count() }

pub fn (h &WeakHandle) clone() WeakHandle {
	return WeakHandle{ id: h.id, kind: h.kind, resource: h.resource.clone() }
}

pub fn weak_upgrade(h &WeakHandle) []NativeHandle {
	if r := h.resource.upgrade() { return [NativeHandle{ id: h.id, kind: h.kind, resource: r }] }
	return []NativeHandle{}
}

@[markused]
pub fn (mut h NativeHandle) drop() { h.resource.drop() }

@[markused]
pub fn (mut h WeakHandle) drop() { h.resource.drop() }
