// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

import sync.arc

// SharedString/Rc allocations remain real shared owners. The public borrows
// carry the lifetime of the handle; only the native adapter uses erased memory.
struct TextCell {
	value string
}

pub struct SharedText implements Owned, IClone, Drop {
	owner arc.Arc[acpconnection.TextCell]
}

pub fn shared_text(value string) SharedText {
	return SharedText{ owner: arc.new(TextCell{ value: value }) }
}

pub fn (text &SharedText) clone() SharedText {
	return SharedText{ owner: text.owner.clone() }
}

pub fn (text &'a SharedText) as_str['a]() &'a string {
	return &text.owner.get().value
}

pub fn (text &SharedText) to_string() string { return text.as_str().clone() }

pub fn (text &SharedText) equals(other &SharedText) bool {
	return *text.as_str() == *other.as_str()
}

pub fn (text &SharedText) strong_count() u64 { return text.owner.strong_count() }

@[markused]
pub fn (mut text SharedText) drop() { text.owner.drop() }

pub struct NativeResource implements Owned, Drop {
pub:
	context voidptr      = unsafe { nil }
	release fn (voidptr) = unsafe { nil }
mut:
	released bool
}

@[markused]
pub fn (mut resource NativeResource) drop() {
	if resource.released { return }
	resource.released = true
	if !isnil(resource.release) { resource.release(resource.context) }
}

struct PayloadBox[T] {
mut:
	values []T
}

pub struct NativeContext implements Owned {
	resource  NativeResource
	type_name string
}

fn native_context[T](value T) NativeContext {
	box := &PayloadBox[T]{ values: [value] }
	return NativeContext{
		resource:  NativeResource{ context: box, release: release_payload[T] }
		type_name: T.name
	}
}

@[markused]
fn release_payload[T](pointer voidptr) {
	mut box := unsafe { &PayloadBox[T](pointer) }
	for box.values.len > 0 {
		value := box.values.pop()
		drop_owned(value)
	}
	unsafe {
		box.values.free()
		free(box)
	}
}

// Allocation fixes T and its destructor together. A mismatch is an adapter
// error, never an unchecked cast or a fabricated downcast success.
pub fn (context &'a NativeContext) borrow['a, T]() !&'a T {
	if context.type_name != T.name { return error('ACP native context type mismatch') }
	box := unsafe { &PayloadBox[T](context.resource.context) }
	return &box.values[0]
}

struct HandleCell {
	context NativeContext
	hooks   AgentHooks
}

pub struct SharedHandle implements Owned, IClone, Drop {
	owner arc.Arc[acpconnection.HandleCell]
}

fn new_handle[T](value T, hooks AgentHooks) SharedHandle {
	return SharedHandle{ owner: arc.new(HandleCell{ context: native_context(value), hooks: hooks }) }
}

pub fn (handle &SharedHandle) clone() SharedHandle {
	return SharedHandle{ owner: handle.owner.clone() }
}

pub fn (handle &SharedHandle) strong_count() u64 { return handle.owner.strong_count() }

pub fn (handle &'a SharedHandle) context['a]() &'a NativeContext {
	return &handle.owner.get().context
}

fn (handle &'a SharedHandle) hooks['a]() &'a AgentHooks { return &handle.owner.get().hooks }

@[markused]
pub fn (mut handle SharedHandle) drop() { handle.owner.drop() }

pub struct WeakHandle implements Owned, Drop {
	owner arc.Weak[acpconnection.HandleCell]
}

pub fn (handle &SharedHandle) downgrade() WeakHandle {
	return WeakHandle{ owner: handle.owner.downgrade() }
}

pub fn (weak &WeakHandle) upgrade() ?SharedHandle {
	owner := weak.owner.upgrade() or { return none }
	return SharedHandle{ owner: owner }
}

@[markused]
pub fn (mut weak WeakHandle) drop() { weak.owner.drop() }

pub struct AnyAgent implements Owned {
	handle SharedHandle
}

pub struct TypedAgent[T] implements Owned {
	handle SharedHandle
}

pub fn (agent &'a TypedAgent[T]) get['a]() &'a T {
	return agent.handle.context().borrow[T]() or { panic(err) }
}

pub fn (agent &TypedAgent[T]) strong_count() u64 { return agent.handle.strong_count() }

pub fn downcast_any[T](agent AnyAgent) ?TypedAgent[T] {
	if agent.handle.context().type_name != T.name {
		drop_owned(agent)
		return none
	}
	return TypedAgent[T]{ handle: agent.handle }
}

fn release_strings(mut values []string) {
	for values.len > 0 {
		value := values.pop()
		drop_owned(value)
	}
	unsafe { values.free() }
}

fn release_texts(mut values []SharedText) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}
