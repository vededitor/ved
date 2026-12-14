// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/src/app/entity_map.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuientitymap

import sync.arc
import modules.project.lsplogstore as native

pub struct EntityId {
pub:
	value u64
}

// slotmap 1.0.7 FFI keys contain an odd generation above the slot index.
/// A unique identifier for a entity across the application.
pub fn entity_id_from_u64(value u64) EntityId { return EntityId{ value: value | (u64(1) << 32) } }

/// Converts this entity id to a [NonZeroU64]
pub fn (id EntityId) as_non_zero_u64() u64 {
	assert id.value != 0
	return id.value
}

/// Converts this entity id to a [u64]
pub fn (id EntityId) as_u64() u64 { return id.value }

pub fn (id EntityId) str() string { return id.value.str() }

pub struct TypeId {
pub:
	value int
}

pub fn type_id[T]() TypeId { return TypeId{ value: int(T.idx) } }

pub struct HandleId {
pub:
	value u64
}

pub struct IdSet implements IClone {
pub mut:
	values map[u64]bool
}

pub fn (mut set IdSet) insert(id EntityId) { set.values[id.value] = true }

pub fn (set &IdSet) contains(id EntityId) bool { return id.value in set.values }

pub fn (mut set IdSet) remove(id EntityId) { set.values.delete(id.value) }

pub fn (set &IdSet) ids() []EntityId {
	mut ids := []EntityId{}
	for key, _ in set.values { ids << EntityId{ value: key } }
	return ids
}

pub fn (mut set IdSet) extend(other &IdSet) {
	for key, _ in other.values { set.values[key] = true }
}

pub interface Payload {
	kind() TypeId
}

pub struct EntityBox[T] {
pub mut:
	value T
}

pub fn (box &EntityBox[T]) kind() TypeId { return type_id[T]() }

pub struct StoredEntity {
pub:
	id EntityId
pub mut:
	values []Payload
}

pub struct DroppedEntity implements Owned, Drop {
pub:
	id EntityId
pub mut:
	values []Payload
}

fn (mut entity DroppedEntity) drop() {
	entity.values = []Payload{}
}

// Owns the source Vec<(EntityId, Box<dyn Any>)> across the effect boundary.
// A concrete Drop owner keeps erased payload destruction explicit.
pub struct DroppedEntities implements Owned, Drop {
mut:
	entries []DroppedEntity
}

pub fn (entities &DroppedEntities) len() int { return entities.entries.len }

pub fn (entities &'a DroppedEntities) at['a](index int) &'a DroppedEntity {
	return &entities.entries[index]
}

pub fn (mut entities DroppedEntities) pop() DroppedEntity {
	assert entities.entries.len > 0
	return entities.entries.pop()
}

fn (mut entities DroppedEntities) drop() {
	entities.entries = []DroppedEntity{}
}

struct AccessedEntities {
mut:
	frame  IdSet
	scopes []IdSet
}

/// The entities accessed during the current draw. An access is recorded only
/// in the innermost open scope, or in `frame` outside any scope, and a scope's
/// accesses are added to the one around it when it ends. Each scope therefore
/// collects exactly what was accessed inside it, without copying what the
/// draw accessed before it began, and `frame` ends up with every access.
/// Every entity accessed during the draw: the window subscribes to
/// exactly this set when the draw ends. Accesses outside any scope land
/// here directly, and a scope's accesses reach it when the outermost open
/// scope ends. It is the innermost set only while no scope is open, and
/// unlike a scope it is never ended.
/// The scopes currently recording, innermost last.
fn (access &AccessedEntities) innermost() int { return access.scopes.len - 1 }

fn (mut access AccessedEntities) record(id EntityId) {
	index := access.innermost()
	if index < 0 { access.frame.insert(id) } else { access.scopes[index].insert(id) }
}

fn (mut access AccessedEntities) extend(ids &IdSet) {
	index := access.innermost()
	if index < 0 { access.frame.extend(ids) } else { access.scopes[index].extend(ids) }
}

struct RefSlot {
mut:
	generation u32 = 1
	count      u64
	occupied   bool
}

struct EntityRefCounts {
mut:
	slots              []RefSlot = [RefSlot{ generation: 0 }]
	free_slots         []u32
	dropped_entity_ids []EntityId
	leak_detector      LeakDetector
}

struct SharedRefCounts implements Drop {
mut:
	state shared EntityRefCounts
}

pub struct RefCountsHandle implements IClone {
	owner arc.Arc[SharedRefCounts] @[required]
}

pub fn (counts &RefCountsHandle) clone() RefCountsHandle {
	return RefCountsHandle{ owner: counts.owner.clone() }
}

pub fn (counts &RefCountsHandle) count(id EntityId) ?u64 {
	state := counts.owner.get()
	rlock state.state {
		index := state.state.index(id) or { return none }
		return state.state.slots[index].count
	}
}

pub struct EntityMap {
mut:
	entities   []StoredEntity
	accessed   shared AccessedEntities
	ref_counts RefCountsHandle @[required]
}

pub struct AnyEntity implements IClone, Drop {
	id        EntityId
	kind      TypeId
	handle_id HandleId
mut:
	entity_map arc.Weak[SharedRefCounts] @[required]
	released   bool
}

pub struct Entity[T] implements IClone {
mut:
	any_entity AnyEntity @[required]
}

pub struct Slot[T] {
pub:
	entity Entity[T] @[required]
}

pub struct AnyWeakEntity implements IClone {
	id     EntityId
	kind   TypeId
	owners []arc.Weak[SharedRefCounts]
}

pub struct WeakEntity[T] implements IClone {
	any_entity AnyWeakEntity
}

pub struct LeaseInner implements Drop {
mut:
	values    []Payload
	panicking fn () bool = not_panicking
}

pub struct Lease[T] {
pub:
	id EntityId
pub mut:
	inner LeaseInner
}

pub struct Context[T] {
pub:
	id             EntityId
	notify_handler fn (EntityId) @[required]
}

pub fn (cx &Context[T]) notify() { cx.notify_handler(cx.id) }

pub struct Window {
pub:
	native_owner native.Entity @[required]
}

pub struct App {
pub:
	native_owner native.Entity @[required]
}

// The missing AppContext supplies the native guard that restores its leased
// entity on final release. The value reference cannot outlive the context.
pub struct GpuiBorrow[T, 'a] {
pub:
	native_owner native.Entity @[required]
pub mut:
	value &'a T
}

pub interface Hasher {
mut:
	write_entity_id(EntityId)
}

pub struct Downcast[T] {
pub mut:
	typed    []Entity[T]
	rejected []AnyEntity
}

fn not_panicking() bool { return false }

fn double_lease_panic(operation string, entity_type string) {
	panic('cannot ${operation} ${entity_type} while it is already being updated')
}
