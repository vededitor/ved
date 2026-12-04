// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

import sync
import sync.arc

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	context voidptr           = unsafe { nil }
	release fn (voidptr, u64) = unsafe { nil }
mut:
	released bool
}

@[markused]
pub fn (mut resource NativeResource) drop() {
	if resource.released { return }
	resource.released = true
	if !isnil(resource.release) { resource.release(resource.context, resource.id) }
}

pub enum ObjectKind {
	workspace
	project_environment
	filesystem
	http_client
	focus
	navigable_entry
	picker
	worktree
	pending_operation
	path
}

struct ObjectCell {
	resource NativeResource
	kind     ObjectKind
	text     string
}

pub struct Object implements Owned, IClone, Drop {
	owner arc.Arc[devcontainerclient.ObjectCell]
}

pub struct WeakObject implements Owned, IClone, Drop {
	owner arc.Weak[devcontainerclient.ObjectCell]
}

pub fn new_object(kind ObjectKind, resource NativeResource, text string) Object {
	return Object{ owner: arc.new(ObjectCell{ kind: kind, resource: resource, text: text }) }
}

pub fn path_object(path string) Object { return new_object(.path, NativeResource{}, path) }

pub fn (object &Object) clone() Object { return Object{ owner: object.owner.clone() } }

pub fn (object &Object) downgrade() WeakObject {
	return WeakObject{ owner: object.owner.downgrade() }
}

pub fn (object &Object) id() u64 { return object.owner.get().resource.id }

pub fn (object &Object) kind() ObjectKind { return object.owner.get().kind }

pub fn (object &'a Object) text['a]() &'a string { return &object.owner.get().text }

pub fn (object &'a Object) native['a]() &'a NativeResource { return &object.owner.get().resource }

pub fn (object &Object) strong_count() u64 { return object.owner.strong_count() }

pub fn (object &WeakObject) clone() WeakObject { return WeakObject{ owner: object.owner.clone() } }

pub fn (object &WeakObject) upgrade() ?Object {
	owner := object.owner.upgrade() or { return none }
	return Object{ owner: owner }
}

@[markused]
pub fn (mut object Object) drop() { object.owner.drop() }

@[markused]
pub fn (mut object WeakObject) drop() { object.owner.drop() }

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

pub struct Host implements Owned, IClone, Drop {
	owner arc.Arc[devcontainerclient.Backend]
}

pub fn new_host(backend Backend) Host { return Host{ owner: arc.new(backend) } }

pub fn (host &Host) clone() Host { return Host{ owner: host.owner.clone() } }

pub fn (host &'a Host) backend['a]() &'a Backend { return host.owner.get() }

@[markused]
pub fn (mut host Host) drop() { host.owner.drop() }

fn release_strings(mut values []string) {
	for values.len > 0 {
		value := values.pop()
		drop_owned(value)
	}
	unsafe { values.free() }
}

fn release_objects(mut values []Object) {
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	unsafe { values.free() }
}

fn take_native_operation(mut values []NativeOperation) NativeOperation { return values.pop() }

fn take_template_entry(mut values []TemplateEntry) TemplateEntry { return values.pop() }

fn take_state(mut values []State) State { return values.pop() }

fn take_template(mut values []DevContainerTemplate) DevContainerTemplate { return values.pop() }

fn take_feature(mut values []DevContainerFeature) DevContainerFeature { return values.pop() }

fn int_min(left int, right int) int { return if left < right { left } else { right } }

fn int_max(left int, right int) int { return if left > right { left } else { right } }

fn take_dev_error(mut values []DevContainerError) DevContainerError { return values.pop() }

fn take_string(mut values []string) string { return values.pop() }
