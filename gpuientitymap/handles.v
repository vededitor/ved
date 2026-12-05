// SPDX-License-Identifier: Apache-2.0
module gpuientitymap

import sync.arc

/// A strong, well-typed reference to a struct which is managed
/// by GPUI
fn new_entity[T](id EntityId, owner arc.Weak[SharedRefCounts]) Entity[T] {
	return Entity[T]{ any_entity: new_any_entity(id, type_id[T](), owner, T.name) }
}

/// Returns the id associated with this entity.
pub fn (entity &AnyEntity) entity_id() EntityId { return entity.id }

/// Returns the [TypeId] associated with this entity.
pub fn (entity &AnyEntity) entity_type() TypeId { return entity.kind }

/// Converts this entity handle into a weak variant, which does not prevent it from being released.
pub fn (entity &AnyEntity) downgrade() AnyWeakEntity {
	return AnyWeakEntity{ id: entity.id, kind: entity.kind, owners: [entity.entity_map.clone()] }
}

/// Converts this entity handle into a strongly-typed entity handle of the given type.
/// If this entity handle is not of the specified type, returns itself as an error variant.
pub fn (entity AnyEntity) downcast[T]() Downcast[T] {
	if entity.kind == type_id[T]() {
		return Downcast[T]{ typed: [Entity[T]{ any_entity: entity }] }
	}
	return Downcast[T]{ rejected: [entity] }
}

pub fn any_entity_from[T](entity Entity[T]) AnyEntity { return entity.into_any() }

pub fn (entity &AnyEntity) hash(mut state Hasher) { state.write_entity_id(entity.id) }

pub fn (entity &AnyEntity) equals(other &AnyEntity) bool { return entity.id == other.id }

fn id_cmp(a EntityId, b EntityId) int {
	if u32(a.value) < u32(b.value) { return -1 }
	if u32(a.value) > u32(b.value) { return 1 }
	return if u32(a.value >> 32) < u32(b.value >> 32) {
		-1
	} else if u32(a.value >> 32) > u32(b.value >> 32) {
		1
	} else {
		0
	}
}

pub fn (entity &AnyEntity) cmp(other &AnyEntity) int { return id_cmp(entity.id, other.id) }

pub fn (entity &AnyEntity) partial_cmp(other &AnyEntity) ?int { return entity.cmp(other) }

pub fn (entity &AnyEntity) debug() string { return 'AnyEntity { entity_id: ${entity.id.value} }' }

/// Get the entity ID associated with this entity
pub fn (entity &Entity[T]) entity_id() EntityId { return entity.any_entity.id }

pub fn (entity &Entity[T]) entity_type() TypeId { return entity.any_entity.kind }

/// Downgrade this entity pointer to a non-retaining weak pointer
pub fn (entity &Entity[T]) downgrade() WeakEntity[T] {
	return WeakEntity[T]{ any_entity: entity.any_entity.downgrade() }
}

/// Convert this into a dynamically typed entity.
pub fn (entity Entity[T]) into_any() AnyEntity { return entity.any_entity }

/// Grab a reference to this entity from the context.
pub fn (entity &Entity[T]) read['a](entities &'a EntityMap) &'a T {
	return entities.read[T](entity)
}

pub fn (entity &Entity[T]) clone() Entity[T] {
	return Entity[T]{ any_entity: entity.any_entity.clone() }
}

pub fn (mut entity Entity[T]) release() { entity.any_entity.release() }

pub fn (entity &Entity[T]) debug() string {
	return 'Entity { entity_id: ${entity.entity_id().value}, entity_type: "${T.name}" }'
}

pub fn (entity &Entity[T]) hash(mut state Hasher) { entity.any_entity.hash(mut state) }

pub fn (entity &Entity[T]) equals(other &Entity[T]) bool {
	return entity.any_entity.equals(&other.any_entity)
}

pub fn (entity &Entity[T]) equals_weak(other &WeakEntity[T]) bool {
	return entity.entity_id() == other.entity_id()
}

pub fn (entity &Entity[T]) cmp(other &Entity[T]) int {
	return id_cmp(entity.entity_id(), other.entity_id())
}

pub fn (entity &Entity[T]) partial_cmp(other &Entity[T]) ?int { return entity.cmp(other) }

// C is the typed adapter for the missing AppContext/VisualContext modules.
// These generic forwarding methods preserve the caller's callback/result types.
/// Read the entity referenced by this handle with the given function.
pub fn (entity &Entity[T]) read_with[C, R](cx &C, read fn (&T, &App) R) R {
	return cx.read_entity[T, R](entity, read)
}

/// Updates the entity referenced by this handle with the given function.
pub fn (entity &Entity[T]) update[C, R](mut cx C, update fn (mut T, mut Context[T]) R) R {
	return cx.update_entity[T, R](entity, update)
}

/// Updates the entity referenced by this handle with the given function.
pub fn (entity &Entity[T]) as_mut[C, 'a](mut cx C) GpuiBorrow[T, 'a] { return cx.as_mut[T](entity) }

/// Updates the entity referenced by this handle with the given function.
pub fn (entity &Entity[T]) write[C](mut cx C, value T) {
	entity.update[C, bool](mut cx, fn [value] [T](mut old T, mut context Context[T]) bool {
		old = value
		context.notify()
		return true
	})
}

/// Updates the entity referenced by this handle with the given function if
/// the referenced entity still exists, within a visual context that has a window.
/// Returns an error if the window has been closed.
pub fn (entity &Entity[T]) update_in[C, R](mut cx C, update fn (mut T, mut Window, mut Context[T]) R) !R {
	return cx.update_window_entity[T, R](entity, update)
}

/// A type erased, weak reference to a entity.
/// Get the entity ID associated with this weak reference.
pub fn (weak &AnyWeakEntity) entity_id() EntityId { return weak.id }

pub fn (weak &AnyWeakEntity) entity_type() TypeId { return weak.kind }

pub fn (weak &AnyWeakEntity) debug() string {
	return 'AnyWeakEntity { entity_id: ${weak.id.value}, entity_type: ${weak.kind.value} }'
}

pub fn any_weak_entity_from[T](weak WeakEntity[T]) AnyWeakEntity { return weak.any_entity }

pub fn (weak &AnyWeakEntity) hash(mut state Hasher) { state.write_entity_id(weak.id) }

pub fn (weak &AnyWeakEntity) equals(other &AnyWeakEntity) bool { return weak.id == other.id }

pub fn (weak &AnyWeakEntity) cmp(other &AnyWeakEntity) int { return id_cmp(weak.id, other.id) }

pub fn (weak &AnyWeakEntity) partial_cmp(other &AnyWeakEntity) ?int { return weak.cmp(other) }

pub fn (weak &WeakEntity[T]) entity_id() EntityId { return weak.any_entity.id }

/// A weak reference to a entity of the given type.
pub fn (weak &WeakEntity[T]) debug() string {
	return 'WeakEntity { entity_id: ${weak.entity_id().value}, entity_type: "${T.name}" }'
}

pub fn (weak &WeakEntity[T]) clone() WeakEntity[T] {
	return WeakEntity[T]{ any_entity: weak.any_entity.clone() }
}

/// Upgrade this weak entity reference into a strong entity reference
pub fn (weak &WeakEntity[T]) upgrade() ?Entity[T] {
	return Entity[T]{ any_entity: weak.any_entity.upgrade() or { return none } }
}

pub fn (weak &WeakEntity[T]) is_upgradable() bool { return weak.any_entity.is_upgradable() }

pub fn (weak &WeakEntity[T]) assert_released() { weak.any_entity.assert_released() }

pub fn (weak &WeakEntity[T]) release_error() ?string { return weak.any_entity.release_error() }

/// Create a new weak entity that can never be upgraded.
pub fn new_invalid_weak_entity[T]() WeakEntity[T] {
	return WeakEntity[T]{ any_entity: new_invalid_any_weak_entity() }
}

pub fn (weak &WeakEntity[T]) hash(mut state Hasher) { weak.any_entity.hash(mut state) }

pub fn (weak &WeakEntity[T]) equals(other &WeakEntity[T]) bool {
	return weak.any_entity.equals(&other.any_entity)
}

pub fn (weak &WeakEntity[T]) equals_strong(other &Entity[T]) bool {
	return weak.entity_id() == other.entity_id()
}

pub fn (weak &WeakEntity[T]) cmp(other &WeakEntity[T]) int {
	return id_cmp(weak.entity_id(), other.entity_id())
}

pub fn (weak &WeakEntity[T]) partial_cmp(other &WeakEntity[T]) ?int { return weak.cmp(other) }

/// Updates the entity referenced by this handle with the given function if
/// the referenced entity still exists. Returns an error if the entity has
/// been released.
pub fn (weak &WeakEntity[T]) update[C, R](mut cx C, update fn (mut T, mut Context[T]) R) !R {
	mut entity := weak.upgrade() or { return error('entity released') }
	result := cx.update_entity[T, R](&entity, update)
	entity.release()
	return result
}

/// Updates the entity referenced by this handle with the given function if
/// the referenced entity still exists, within a visual context that has a window.
/// Returns an error if the entity has been released.
pub fn (weak &WeakEntity[T]) update_in[C, R](mut cx C, update fn (mut T, mut Window, mut Context[T]) R) !R {
	mut entity := weak.upgrade() or { return error('entity released') }
	result := cx.with_window_entity[T, R](&entity, update) or {
		entity.release()
		return error('entity has no current window: ${err}')
	}
	entity.release()
	return result
}

/// Reads the entity referenced by this handle with the given function if
/// the referenced entity still exists. Returns an error if the entity has
/// been released.
pub fn (weak &WeakEntity[T]) read_with[C, R](cx &C, read fn (&T, &App) R) !R {
	mut entity := weak.upgrade() or { return error('entity released') }
	result := cx.read_entity[T, R](&entity, read)
	entity.release()
	return result
}
