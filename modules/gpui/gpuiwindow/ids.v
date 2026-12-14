// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub enum ElementIdKind {
	view
	integer
	name
	uuid
	focus_handle
	named_integer
	path
	code_location
	named_child
	opaque_id
}

pub struct CodeLocation implements IClone {
pub mut:
	file   string
	line   u32
	column u32
}

// Recursive named children own their parent; the one-element array replaces
// Arc<ElementId> without exposing a pointer into movable V storage.
pub struct ElementId implements IClone {
pub mut:
	kind       ElementIdKind
	number     u64
	text       string
	uuid_bytes [16]u8
	location   CodeLocation
	parent     []ElementId
	opaque     [20]u8
}

pub fn ElementId.named_usize(name string, integer uint) ElementId {
	return ElementId{ kind: .named_integer, text: name, number: u64(integer) }
}

pub fn (id &ElementId) str() string {
	return match id.kind {
		.view { 'view-${id.number}' }
		.integer { id.number.str() }
		.name, .path { id.text.clone() }
		.focus_handle { 'FocusHandle' }
		.named_integer { '${id.text}-${id.number}' }
		.uuid {
			mut text := ''
			for index, byte in id.uuid_bytes {
				if index in [4, 6, 8, 10] { text += '-' }
				text += byte.hex().to_lower()
			}
			text
		}
		.code_location { '${id.location.file}:${id.location.line}:${id.location.column}' }
		.named_child {
			assert id.parent.len == 1
			'${id.parent[0]}-${id.text}'
		}
		.opaque_id {
			mut bytes := []string{cap: 20}
			for byte in id.opaque {
				bytes << u32(byte).hex().to_lower()
			}
			'[' + bytes.join(', ') + ']'
		}
	}
}

pub fn (id ElementId) try_into_string() !string {
	if id.kind != .name { return error('element id is not string') }
	return id.text
}

pub fn ElementId.from_u64(id u64) ElementId { return ElementId{ kind: .integer, number: id } }

pub fn ElementId.from_usize(id uint) ElementId {
	return ElementId{ kind: .integer, number: u64(id) }
}

pub fn ElementId.from_i32(id i32) ElementId {
	return ElementId{ kind: .integer, number: u64(i64(id)) }
}

pub fn ElementId.from_shared_string(name string) ElementId {
	return ElementId{ kind: .name, text: name }
}

pub fn ElementId.from_string(name string) ElementId { return ElementId{ kind: .name, text: name } }

pub fn ElementId.from_arc_string(name string) ElementId {
	return ElementId{ kind: .name, text: name }
}

pub fn ElementId.from_path(path string) ElementId { return ElementId{ kind: .path, text: path } }

pub fn ElementId.from_static_string(name string) ElementId {
	return ElementId{ kind: .name, text: name }
}

pub fn ElementId.from_focus_handle(handle &FocusHandle) ElementId {
	return ElementId{ kind: .focus_handle, number: handle.id }
}

pub fn ElementId.from_named_entity(name string, id u64) ElementId {
	return ElementId{ kind: .named_integer, text: name, number: id }
}

pub fn ElementId.from_named_usize(name string, id uint) ElementId {
	return ElementId{ kind: .named_integer, text: name, number: u64(id) }
}

pub fn ElementId.from_shared_named_usize(name string, id uint) ElementId {
	return ElementId{ kind: .named_integer, text: name, number: u64(id) }
}

pub fn ElementId.from_named_u64(name string, id u64) ElementId {
	return ElementId{ kind: .named_integer, text: name, number: id }
}

pub fn ElementId.from_uuid(value [16]u8) ElementId {
	return ElementId{ kind: .uuid, uuid_bytes: value }
}

pub fn ElementId.from_named_u32(name string, id u32) ElementId {
	return ElementId{ kind: .named_integer, text: name, number: u64(id) }
}

pub fn ElementId.from_named_child(id ElementId, name string) ElementId {
	return ElementId{ kind: .named_child, parent: [id], text: name }
}

pub fn ElementId.from_location(location CodeLocation) ElementId {
	return ElementId{ kind: .code_location, location: location }
}

pub fn ElementId.from_opaque(value [20]u8) ElementId {
	return ElementId{ kind: .opaque_id, opaque: value }
}

// Canonical map identity preserves the tagged equality classes. It is not the
// numeric output of Rust's external Hasher/PathHash acceleration cache.
pub fn (id &ElementId) key() string {
	return match id.kind {
		.view, .integer, .focus_handle { '${int(id.kind)}:${id.number}' }
		.name, .path { '${int(id.kind)}:' + json2.encode(id.text) }
		.named_integer { '${int(id.kind)}:${id.number}:' + json2.encode(id.text) }
		.uuid { '${int(id.kind)}:' + id.uuid_bytes[..].hex() }
		.code_location {
			'${int(id.kind)}:${id.location.line}:${id.location.column}:' + json2.encode(id.location.file)
		}
		.named_child {
			assert id.parent.len == 1
			'${int(id.kind)}:' + json2.encode([id.parent[0].key(), id.text.clone()])
		}
		.opaque_id { '${int(id.kind)}:' + id.opaque[..].hex() }
	}
}

pub fn (id &ElementId) equals(other &ElementId) bool { return id.key() == other.key() }

pub struct GlobalElementId implements IClone {
pub mut:
	ids        []ElementId
	cached_key string
}

pub fn (id &GlobalElementId) key() string { return id.cached_key.clone() }

pub struct ElementIdStack implements IClone {
pub mut:
	ids    []ElementId
	hashes []string
}

pub fn (mut stack ElementIdStack) push(id ElementId) {
	// Length-prefixing makes extension independent of punctuation in child IDs.
	part := id.key()
	stack.hashes << stack.hash() + '${part.len}:' + part
	stack.ids << id
}

pub fn (mut stack ElementIdStack) pop() ?ElementId {
	if stack.hashes.len > 0 { stack.hashes.delete_last() }
	if stack.ids.len == 0 { return none }
	last := (&stack).ids.last().clone()
	stack.ids.delete_last()
	return last
}

pub fn (mut stack ElementIdStack) clear() {
	stack.ids.clear()
	stack.hashes.clear()
}

pub fn (stack &ElementIdStack) hash() string {
	if stack.hashes.len == 0 { return '' }
	return stack.hashes.last().clone()
}

pub fn (stack &ElementIdStack) global_id() GlobalElementId {
	return GlobalElementId{ ids: stack.ids.clone(), cached_key: stack.hash() }
}

pub fn (stack &ElementIdStack) deref_ids() []ElementId { return stack.ids.clone() }

pub struct WindowId {
pub:
	value u64
}

pub fn (id WindowId) as_u64() u64 { return id.value }

pub fn WindowId.from_u64(value u64) WindowId { return WindowId{ value: value } }
