// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

import sync.arc

// Rust Arc<str>/SharedString: cloning retains the allocation. Public accessors
// take a direct owner borrow and return a copy, never a nested raw Arc view.
pub struct SharedText implements IClone {
	owner arc.Arc[string]
}

pub fn shared_text(value string) SharedText {
	$if !ownership ? {
		$compile_error('threadmetadatastore requires V -ownership')
	}
	return SharedText{ owner: arc.new(value) }
}

pub fn (value &SharedText) clone() SharedText { return SharedText{ owner: value.owner.clone() } }

pub fn text_copy(value &SharedText) string { return value.owner.get().clone() }

pub fn text_owner_count(value &SharedText) u64 { return value.owner.strong_count() }

// Private zero-or-one storage preserves None versus Some("") and avoids the
// pinned compiler's owning Option projection cleanup defect.
pub struct OptionalText implements IClone {
	values []SharedText
}

pub fn some_text(value string) OptionalText { return OptionalText{ values: [shared_text(value)] } }

pub fn optional_shared_text(value SharedText) OptionalText {
	return OptionalText{ values: [value] }
}

pub fn has_text(value &OptionalText) bool { return value.values.len == 1 }

pub fn optional_text_copy(value &OptionalText) string {
	if value.values.len == 0 { return '' }
	return text_copy(&value.values[0])
}

pub fn text_is(value &OptionalText, expected &string) bool {
	return has_text(value) && optional_text_copy(value) == *expected
}

pub fn optional_text_equal(left &OptionalText, right &OptionalText) bool {
	return has_text(left) == has_text(right) && optional_text_copy(left) == optional_text_copy(right)
}

pub enum NativeKind {
	database
	store
	subscription
	archive_task
	cancel_sender
	operation_task
	native_thread_store
	filesystem
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut resource NativeResource) drop() { release_resource(mut resource) }

fn release_resource(mut resource NativeResource) { resource.release(resource.kind, resource.id) }

// GPUI Entity, database connection, Subscription and cancellation Sender are
// distinct native resources. The last strong owner releases exactly once.
pub struct NativeHandle implements IClone {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakHandle implements IClone {
	resource arc.Weak[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub fn native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn (owner &NativeHandle) clone() NativeHandle {
	return NativeHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.clone() }
}

pub fn native_owner_count(owner &NativeHandle) u64 { return owner.resource.strong_count() }

pub fn downgrade(owner &NativeHandle) WeakHandle {
	return WeakHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.downgrade() }
}

pub fn (owner &WeakHandle) clone() WeakHandle {
	return WeakHandle{ id: owner.id, kind: owner.kind, resource: owner.resource.clone() }
}

pub fn upgrade(owner &WeakHandle) []NativeHandle {
	if resource := owner.resource.upgrade() {
		return [NativeHandle{ id: owner.id, kind: owner.kind, resource: resource }]
	}
	return []NativeHandle{}
}

pub fn weak_alive(owner &WeakHandle) bool {
	owners := upgrade(owner)
	alive := owners.len > 0
	drop_owned(owners)
	return alive
}

pub enum TaskStatus {
	pending
	ready
	failed
	cancelled
}

// A shared reload task has one atomically shared completion and one retained
// native task lifetime. Polling never turns an unfinished operation into ready.
pub struct SharedTask implements IClone {
	state    arc.Atomic[int]
	resource NativeHandle
pub:
	id u64
}

pub fn shared_task(resource NativeHandle) SharedTask {
	return SharedTask{ id: resource.id, state: arc.new_atomic(0), resource: resource }
}

pub fn (task &SharedTask) clone() SharedTask {
	return SharedTask{ id: task.id, state: task.state.clone(), resource: task.resource.clone() }
}

pub fn task_status(task &SharedTask) TaskStatus {
	return match task.state.load() {
		1 { .ready }
		2 { .failed }
		3 { .cancelled }
		else { .pending }
	}
}

pub fn finish_task(task &SharedTask, status TaskStatus) {
	task.state.compare_and_swap(0, int(status))
}

struct WeakTask implements IClone {
	state    arc.Atomic[int]
	resource WeakHandle
	id       u64
}

fn weak_task(task &SharedTask) WeakTask {
	return WeakTask{ id: task.id, state: task.state.clone(), resource: downgrade(&task.resource) }
}

fn finish_weak_task(task &WeakTask, status TaskStatus) {
	task.state.compare_and_swap(0, int(status))
}

fn owned_optional[T](value ?T) ?T { return value }
