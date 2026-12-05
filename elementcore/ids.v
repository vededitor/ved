// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/gpui/src/element.rs.
module elementcore

// Preserved source documentation for the translated declarations in this file.
/// A globally unique identifier for an element, used to track state across frames.
///
/// The hash of the id path is computed once, when the id is built. Every
/// element with an id is looked up in the element-state maps of two frames
/// and recorded as accessed on every frame it is drawn, and each of those
/// hashes the whole path — every ancestor's id, string names byte by byte —
/// so on a deep tree the hashing alone was a visible share of a frame.
/// The hash of an element id path. Every path hash is folded from [`PathHash::EMPTY`] with
/// [`PathHash::extend`], one id at a time, so the window can keep the hash of each prefix
/// of its id stack and never re-hash a path.
/// The hash of an empty id path.
/// The hash of this path with `id` appended.
/// `ids` with its hash already known, as the window's id stack keeps it.

import sync.arc

pub struct PathHash implements Copy {
pub:
	value u64
}

pub const empty_path_hash = PathHash{}

pub fn (hash PathHash) extend(id &ElementId) PathHash {
	return PathHash{ value: id.hash_from(hash.value) }
}

struct IdPath {
	items []ElementId
}

pub struct GlobalElementId implements Owned, IClone, Drop {
	ids arc.Arc[IdPath]
pub:
	path_hash PathHash
}

pub fn global_element_id(ids &[]ElementId) GlobalElementId {
	mut hash := empty_path_hash
	for i in 0 .. ids.len { hash = hash.extend(&(*ids)[i]) }
	return global_element_id_with_hash(ids, hash)
}

pub fn global_element_id_with_hash(ids &[]ElementId, hash PathHash) GlobalElementId {
	$if !prod {
		mut expected := empty_path_hash
		for i in 0 .. ids.len { expected = expected.extend(&(*ids)[i]) }
		assert hash == expected
	}
	mut items := []ElementId{cap: ids.len}
	for i in 0 .. ids.len { items << (*ids)[i].clone() }
	return GlobalElementId{ ids: arc.new(IdPath{ items: items }), path_hash: hash }
}

pub fn default_global_element_id() GlobalElementId {
	return global_element_id(&[]ElementId{})
}

pub fn (id &GlobalElementId) clone() GlobalElementId {
	return GlobalElementId{ ids: id.ids.clone(), path_hash: id.path_hash }
}

pub fn (id &GlobalElementId) accesskit_node_id() u64 { return id.path_hash.value }

pub fn (id &'a GlobalElementId) deref['a]() &'a []ElementId { return &id.ids.get().items }

pub fn (id &GlobalElementId) eq(other &GlobalElementId) bool {
	if id.path_hash != other.path_hash { return false }
	if arc.ptr_eq(&id.ids, &other.ids) { return true }
	left := id.deref()
	right := other.deref()
	if left.len != right.len { return false }
	for i in 0 .. left.len { if !(*left)[i].eq(&(*right)[i]) { return false } }
	return true
}

pub fn (id &GlobalElementId) hash(mut writer HashWriter) { writer.write_u64(id.path_hash.value) }

pub fn (id &GlobalElementId) str() string {
	mut result := ''
	ids := id.deref()
	for i in 0 .. ids.len {
		if i > 0 { result += '.' }
		result += (*ids)[i].str()
	}
	return result
}

pub fn (mut id GlobalElementId) drop() { id.ids.drop() }

// Window's imported stack maintains a hash for each prefix. Keeping the actual
// owned IDs here also makes the push/pop assertions in Drawable executable.
pub struct ElementIdStack implements Owned, Drop {
mut:
	ids    []ElementId
	hashes []PathHash
}

pub fn (stack &ElementIdStack) len() int { return stack.ids.len }

pub fn (mut stack ElementIdStack) push(id ElementId) {
	previous := if stack.hashes.len == 0 { empty_path_hash } else { stack.hashes.last() }
	stack.hashes << previous.extend(&id)
	stack.ids << id
}

pub fn (mut stack ElementIdStack) pop() {
	assert stack.ids.len > 0
	drop_owned(stack.ids.pop())
	stack.hashes.pop()
}

pub fn (stack &ElementIdStack) global_id() GlobalElementId {
	hash := if stack.hashes.len == 0 { empty_path_hash } else { stack.hashes.last() }
	return global_element_id_with_hash(&stack.ids, hash)
}

pub fn (stack &ElementIdStack) matches(id &GlobalElementId) bool {
	ids := id.deref()
	if stack.ids.len != ids.len { return false }
	for i in 0 .. ids.len { if !stack.ids[i].eq(&(*ids)[i]) { return false } }
	return true
}

pub fn (mut stack ElementIdStack) drop() {
	for stack.ids.len > 0 { drop_owned(stack.ids.pop()) }
	unsafe {
		stack.ids.free()
		stack.hashes.free()
	}
}

pub fn prepare_element_id(id ElementId, mut window Window) GlobalElementId {
	window.element_id_stack.push(id)
	return window.element_id_stack.global_id()
}

pub fn prepare_inspector_id(source SourceLocation, mut window Window) InspectorElementId {
	path := InspectorElementPath{ global_id: window.element_id_stack.global_id(), source_location: source }
	return window.host.build_inspector_element_id(path)
}
