// SPDX-License-Identifier: Apache-2.0
module gpuientitymap

import sync.arc

const invalid_ids = arc.new_atomic(u64(-1))

fn (counts &EntityRefCounts) index(id EntityId) ?int {
	index := u32(id.value)
	if index == 0 || u64(index) >= u64(counts.slots.len) { return none }
	if !counts.slots[int(index)].occupied || counts.slots[int(index)].generation != u32(id.value >> 32) {
		return none
	}
	return int(index)
}

fn (mut counts EntityRefCounts) allocate() EntityId {
	index := if counts.free_slots.len > 0 {
		counts.free_slots.pop()
	} else {
		counts.slots << RefSlot{}
		u32(counts.slots.len - 1)
	}
	counts.slots[int(index)].occupied = true
	counts.slots[int(index)].count = 1
	return EntityId{ value: (u64(counts.slots[int(index)].generation) << 32) | u64(index) }
}

fn (mut counts EntityRefCounts) remove(id EntityId) {
	index := counts.index(id) or { panic('missing dropped entity') }
	assert counts.slots[index].count == 0, 'dropped an entity that was referenced'
	counts.slots[index].occupied = false
	counts.slots[index].generation += 2
	counts.slots[index].generation |= 1
	counts.free_slots << u32(index)
}

fn (mut owner SharedRefCounts) drop() {
	lock owner.state {
		owner.state.leak_detector.check_drop()
		owner.state.leak_detector.clear()
		owner.state.slots = []RefSlot{}
		owner.state.free_slots = []u32{}
		owner.state.dropped_entity_ids = []EntityId{}
	}
}

/// A dynamically typed reference to a entity, which can be downcast into a `Entity<T>`.
fn new_any_entity(id EntityId, kind TypeId, entity_map arc.Weak[SharedRefCounts], type_name string) AnyEntity {
	mut owner := entity_map.upgrade() or { panic('entity map was dropped while allocating an entity') }
	defer { owner.drop() }
	state := owner.get()
	mut handle_id := HandleId{}
	lock state.state {
		handle_id = state.state.leak_detector.handle_created(id, type_name)
	}
	return AnyEntity{ id: id, kind: kind, entity_map: entity_map, handle_id: handle_id }
}

pub fn (entity &AnyEntity) clone() AnyEntity {
	assert !entity.released, 'detected over-release of a entity'
	handle_id := clone_entity_count(entity)
	return AnyEntity{ id: entity.id, kind: entity.kind, entity_map: entity.entity_map.clone(), handle_id: handle_id }
}

fn clone_entity_count(entity &AnyEntity) HandleId {
	mut owner := entity.entity_map.upgrade() or { return HandleId{} }
	defer { owner.drop() }
	state := owner.get()
	lock state.state {
		index := state.state.index(entity.id) or { panic('detected over-release of a entity') }
		assert state.state.slots[index].count != 0, 'Detected over-release of a entity.'
		state.state.slots[index].count++
		return state.state.leak_detector.handle_created(entity.id, none)
	}
}

pub fn (mut entity AnyEntity) release() { entity.drop() }

// We were the last reference to this entity, so we can remove it.
fn (mut entity AnyEntity) drop() {
	if entity.released { return }
	entity.released = true
	release_entity_count(&entity)
	entity.entity_map.drop()
}

fn release_entity_count(entity &AnyEntity) {
	mut owner := entity.entity_map.upgrade() or { return }
	defer { owner.drop() }
	state := owner.get()
	lock state.state {
		index := state.state.index(entity.id) or { panic('detected over-release of a handle.') }
		assert state.state.slots[index].count != 0, 'Detected over-release of a entity.'
		state.state.slots[index].count--
		if state.state.slots[index].count == 0 {
			state.state.dropped_entity_ids << entity.id
		}
		state.state.leak_detector.handle_released(entity.id, entity.handle_id)
	}
}

pub fn (weak &AnyWeakEntity) clone() AnyWeakEntity {
	mut owners := []arc.Weak[SharedRefCounts]{}
	for i in 0 .. weak.owners.len { owners << weak.owners[i].clone() }
	return AnyWeakEntity{ id: weak.id, kind: weak.kind, owners: owners }
}

/// Check if this weak handle can be upgraded, or if the entity has already been dropped
pub fn (weak &AnyWeakEntity) is_upgradable() bool {
	if weak.owners.len == 0 { return false }
	mut owner := weak.owners[0].upgrade() or { return false }
	defer { owner.drop() }
	state := owner.get()
	rlock state.state {
		index := state.state.index(weak.id) or { return false }
		return state.state.slots[index].count > 0
	}
}

/// Upgrade this weak entity reference to a strong reference.
// entity_id is in dropped_entity_ids
pub fn (weak &AnyWeakEntity) upgrade() ?AnyEntity {
	if weak.owners.len == 0 { return none }
	mut owner := weak.owners[0].upgrade() or { return none }
	defer { owner.drop() }
	state := owner.get()
	mut handle_id := HandleId{}
	lock state.state {
		index := state.state.index(weak.id) or { return none }
		if state.state.slots[index].count == 0 {
			return none
		}
		state.state.slots[index].count++
		handle_id = state.state.leak_detector.handle_created(weak.id, none)
	}
	return AnyEntity{ id: weak.id, kind: weak.kind, entity_map: weak.owners[0].clone(), handle_id: handle_id }
}

/// Creates a weak entity that can never be upgraded.
/// To hold the invariant that all ids are unique, and considering that slotmap
/// increases their IDs from `0`, we can decrease ours from `u64::MAX` so these
/// two will never conflict (u64 is way too large).
// Safety:
//   Docs say this is safe but can be unspecified if slotmap changes the representation
//   after `1.0.7`, that said, providing a valid entity_id here is not necessary as long
//   as we guarantee that `entity_id` is never used if `entity_ref_counts` equals
//   to `Weak::new()` (that is, it's unable to upgrade), that is the invariant that
//   actually needs to be hold true.
//
//   And there is no sane reason to read an entity slot if `entity_ref_counts` can't be
//   read in the first place, so we're good!
pub fn new_invalid_any_weak_entity() AnyWeakEntity {
	return AnyWeakEntity{ id: entity_id_from_u64(invalid_ids.sub(1)), kind: type_id[EmptyEntity]() }
}

struct EmptyEntity {}

pub fn (weak &AnyWeakEntity) release_error() ?string {
	if weak.owners.len == 0 { return none }
	mut owner := weak.owners[0].upgrade() or { return none }
	defer { owner.drop() }
	state := owner.get()
	lock state.state {
		if message := state.state.leak_detector.take_release_error(weak.id) { return message }
		if _ := state.state.index(weak.id) {
			return 'entity is still alive, or was recently dropped and its resources are retained until the end of the effect cycle. Build with GPUI_LEAK_DETECTION=1 to list its live handles.'
		}
	}
	return none
}

/// Asserts that the entity referenced by this weak handle has been fully released.
///
/// # Example
///
/// ```ignore
/// let entity = cx.new(|_| MyEntity::new());
/// let weak = entity.downgrade();
/// drop(entity);
///
/// // Verify the entity was released
/// weak.assert_released();
/// ```
///
/// # Debugging Leaks
///
/// With leak detection enabled (build with `GPUI_LEAK_DETECTION=1`), a failure
/// lists each leaked handle. Also set the `LEAK_BACKTRACE` environment variable
/// to see where they were allocated:
///
/// ```bash
/// GPUI_LEAK_DETECTION=1 LEAK_BACKTRACE=1 cargo test my_test
/// ```
///
/// # Panics
///
/// - Panics if any strong handles to the entity are still alive.
/// - Panics if the entity was recently dropped but cleanup hasn't completed yet
///   (resources are retained until the end of the effect cycle).
pub fn (weak &AnyWeakEntity) assert_released() {
	if message := weak.release_error() { panic(message) }
}
