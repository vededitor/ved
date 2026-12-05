// SPDX-License-Identifier: Apache-2.0
module gpuientitymap

import sync.arc

pub fn new_entity_map() EntityMap {
	mut enabled := false
	$if test {
		enabled = true
	}
	$if gpui_leak_detection ? {
		enabled = true
	}
	return new_entity_map_with_runtime(enabled, default_runtime())
}

pub fn new_entity_map_with_runtime(track_handles bool, runtime Runtime) EntityMap {
	owner := arc.new(SharedRefCounts{})
	state := owner.get()
	lock state.state {
		state.state.leak_detector = new_leak_detector(track_handles, runtime)
	}
	return EntityMap{ ref_counts: RefCountsHandle{ owner: owner } }
}

pub fn (entities &EntityMap) ref_counts_drop_handle() RefCountsHandle {
	return entities.ref_counts.clone()
}

/// Captures a snapshot of all entities that currently have alive handles.
///
/// The returned [`LeakDetectorSnapshot`] can later be passed to
/// [`assert_no_new_leaks`](Self::assert_no_new_leaks) to verify that no
/// entities created after the snapshot are still alive.
pub fn (entities &EntityMap) leak_detector_snapshot() LeakDetectorSnapshot {
	state := entities.ref_counts.owner.get()
	rlock state.state {
		return state.state.leak_detector.snapshot()
	}
}

/// Asserts that no entities created after `snapshot` still have alive handles.
///
/// See [`LeakDetector::assert_no_new_leaks`] for details.
pub fn (entities &EntityMap) assert_no_new_leaks(snapshot &LeakDetectorSnapshot) {
	state := entities.ref_counts.owner.get()
	rlock state.state {
		state.state.leak_detector.assert_no_new_leaks(snapshot)
	}
}

/// Reserve a slot for an entity, which you can subsequently use with `insert`.
pub fn (entities &EntityMap) reserve[T]() Slot[T] {
	state := entities.ref_counts.owner.get()
	mut id := EntityId{}
	lock state.state {
		id = state.state.allocate()
	}
	return Slot[T]{ entity: new_entity[T](id, entities.ref_counts.owner.downgrade()) }
}

/// Insert an entity into a slot obtained by calling `reserve`.
pub fn (mut entities EntityMap) insert[T](slot Slot[T], value T) Entity[T] {
	id := slot.entity.entity_id()
	entities.record_access(id)
	entities.end_lease_inner(id, Payload(EntityBox[T]{ value: value }))
	return slot.entity
}

pub fn (entities &EntityMap) assert_valid_context(entity &AnyEntity) {
	mut owner := entity.entity_map.upgrade() or { panic('used a entity with the wrong context') }
	defer { owner.drop() }
	assert arc.ptr_eq(&owner, &entities.ref_counts.owner), 'used a entity with the wrong context'
}

fn (entities &EntityMap) record_access(id EntityId) {
	lock entities.accessed {
		entities.accessed.record(id)
	}
}

/// Records entities accessed by a reused draw. Entities released since it
/// recorded them are skipped, because the window would otherwise subscribe
/// to them again after `App` has cleaned up their subscriptions, and
/// nothing would clean those up.
pub fn (mut entities EntityMap) extend_accessed(ids []EntityId) {
	state := entities.ref_counts.owner.get()
	mut valid := IdSet{}
	rlock state.state {
		for id in ids { if _ := state.state.index(id) { valid.insert(id) } }
	}
	lock entities.accessed {
		entities.accessed.extend(&valid)
	}
}

/// Clears the accessed entities and ends any scope left open.
pub fn (mut entities EntityMap) clear_accessed() {
	lock entities.accessed {
		entities.accessed.scopes = []IdSet{}
		entities.accessed.frame = IdSet{}
	}
}

pub fn (mut entities EntityMap) push_access_scope() {
	lock entities.accessed {
		entities.accessed.scopes << IdSet{}
	}
}

/// Ends the innermost scope, adds its accessed entities to the scope
/// around it, and returns them.
pub fn (mut entities EntityMap) pop_access_scope() IdSet {
	lock entities.accessed {
		if entities.accessed.scopes.len == 0 {
			$if test {
				assert false, "popped an access scope that wasn't pushed"
			}
			$if debug {
				assert false, "popped an access scope that wasn't pushed"
			}
			return IdSet{}
		}
		scope := entities.accessed.scopes.pop()
		entities.accessed.extend(&scope)
		return scope
	}
}

/// Takes every entity accessed during the draw, to be handed back with
/// [`Self::restore_accessed`].
pub fn (mut entities EntityMap) take_accessed() IdSet {
	lock entities.accessed {
		$if test {
			assert entities.accessed.scopes.len == 0, 'access scope left open'
		}
		$if debug {
			assert entities.accessed.scopes.len == 0, 'access scope left open'
		}
		result := entities.accessed.frame.clone()
		entities.accessed.frame = IdSet{}
		return result
	}
}

pub fn (mut entities EntityMap) restore_accessed(accessed IdSet) {
	lock entities.accessed {
		entities.accessed.frame = accessed
	}
}

// If the EntityId was allocated with `Context::reserve`,
// the entity may not have been inserted.
pub fn (mut entities EntityMap) take_dropped() DroppedEntities {
	state := entities.ref_counts.owner.get()
	mut ids := []EntityId{}
	lock state.state {
		ids = state.state.dropped_entity_ids.clone()
		state.state.dropped_entity_ids = []EntityId{}
		for id in ids { state.state.remove(id) }
	}
	mut dropped := []DroppedEntity{}
	for id in ids {
		lock entities.accessed {
			entities.accessed.frame.remove(id)
			for i in 0 .. entities.accessed.scopes.len { entities.accessed.scopes[i].remove(id) }
		}
		if value := entities.lease_inner(id) { dropped << DroppedEntity{ id: id, values: [value] } }
		// Removal must not be re-recorded as a draw access.
		lock entities.accessed {
			entities.accessed.frame.remove(id)
			for i in 0 .. entities.accessed.scopes.len { entities.accessed.scopes[i].remove(id) }
		}
	}
	return DroppedEntities{ entries: dropped }
}

fn (entities &'a EntityMap) read_inner['a](id EntityId) ?&'a Payload {
	entities.record_access(id)
	for i in 0 .. entities.entities.len {
		if entities.entities[i].id == id { return &entities.entities[i].values[0] }
	}
	return none
}

pub fn (entities &'a EntityMap) read[T, 'a](entity &Entity[T]) &'a T {
	entities.assert_valid_context(&entity.any_entity)
	value := entities.read_inner(entity.entity_id()) or {
		double_lease_panic('read', T.name)
		panic('unreachable')
	}
	if value is EntityBox[T] { return &value.value }
	double_lease_panic('read', T.name)
	panic('unreachable')
}

fn (mut entities EntityMap) lease_inner(id EntityId) ?Payload {
	entities.record_access(id)
	for _ in 0 .. entities.entities.len {
		mut entry := entities.entities.pop_left()
		if entry.id == id { return entry.values.pop() }
		entities.entities << entry
	}
	return none
}

fn (mut entities EntityMap) end_lease_inner(id EntityId, value Payload) {
	for i in 0 .. entities.entities.len {
		if entities.entities[i].id == id {
			entities.entities[i].values = [value]
			return
		}
	}
	entities.entities << StoredEntity{ id: id, values: [value] }
}

pub fn (mut entities EntityMap) lease_erased(entity &AnyEntity, entity_type string) LeaseInner {
	entities.assert_valid_context(entity)
	value := entities.lease_inner(entity.id) or {
		double_lease_panic('update', entity_type)
		panic('unreachable')
	}
	return LeaseInner{ values: [value] }
}

fn (mut entities EntityMap) drain_lease(id EntityId, mut lease LeaseInner) {
	assert lease.values.len == 1
	entities.end_lease_inner(id, lease.values.pop())
}

pub fn (mut entities EntityMap) end_lease_erased(id EntityId, lease LeaseInner) {
	mut owned := lease
	entities.drain_lease(id, mut owned)
}

/// Move an entity to the stack.
pub fn (mut entities EntityMap) lease[T](entity &Entity[T]) Lease[T] {
	return Lease[T]{ id: entity.entity_id(), inner: entities.lease_erased(&entity.any_entity, T.name) }
}

/// Returns an entity after moving it to the stack.
pub fn (mut entities EntityMap) end_lease[T](lease Lease[T]) {
	mut owned := lease
	entities.drain_lease(owned.id, mut owned.inner)
}

pub fn (lease &'a Lease[T]) get['a]() &'a T {
	assert lease.inner.values.len == 1
	if lease.inner.values[0] is EntityBox[T] { return &lease.inner.values[0].value }
	panic('lease type mismatch')
}

pub fn (mut lease Lease[T]) get_mut() &T {
	assert lease.inner.values.len == 1
	if mut lease.inner.values[0] is EntityBox[T] { return &lease.inner.values[0].value }
	panic('lease type mismatch')
}

pub fn (mut lease Lease[T]) with_mut[R](action fn (mut T) R) R {
	assert lease.inner.values.len == 1
	if mut lease.inner.values[0] is EntityBox[T] { return action(mut lease.inner.values[0].value) }
	panic('lease type mismatch')
}

pub fn (mut lease Lease[T]) update[R](mut cx Context[T], action fn (mut T, mut Context[T]) R) R {
	assert lease.inner.values.len == 1
	if mut lease.inner.values[0] is EntityBox[T] {
		return action(mut lease.inner.values[0].value, mut cx)
	}
	panic('lease type mismatch')
}

pub fn (mut lease Lease[T]) update_in[R](mut window Window, mut cx Context[T], action fn (mut T, mut Window, mut Context[T]) R) R {
	assert lease.inner.values.len == 1
	if mut lease.inner.values[0] is EntityBox[T] {
		return action(mut lease.inner.values[0].value, mut window, mut cx)
	}
	panic('lease type mismatch')
}

pub fn (mut lease LeaseInner) finish() {
	assert lease.values.len == 0
}

fn (mut lease LeaseInner) drop() {
	if lease.values.len > 0 && !lease.panicking() {
		panic('Leases must be ended with EntityMap::end_lease')
	}
	lease.values = []Payload{}
}
