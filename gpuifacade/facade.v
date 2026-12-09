// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/src/gpui.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuifacade

// This module preserves the public context contracts and blanket-global logic.
// Rendering and native windows are provided by UI2. Rust's glob reexports are
// recorded as explicit V module imports, since V has no glob reexport syntax.

pub struct EntityId implements Copy { pub: value u64 }
pub struct WindowHandle implements Copy { pub: value u64 }
pub struct EntityHandle[T] implements Owned {
pub:
	id EntityId
	// The host retains this typed callback's storage; a handle's actual entity
	// allocation and reference counts are supplied by the entity-map adapter.
	read ?fn () T
}
pub struct Context[T] {
pub:
	entity_id EntityId
}
pub struct Ui2App { pub: id u64 }
pub struct Ui2Window { pub: id u64 }
pub struct AnyView implements Owned { pub: id u64 }

// Reserve an entity slot and obtain its ID before insertion. Ownership of the
// reservation transfers to insertion; it cannot be used for two insertions.
pub interface EntitySlot { entity_id() EntityId }
struct IdSlot { id EntityId }
fn (slot &IdSlot) entity_id() EntityId { return slot.id }
pub struct Reservation[T] implements Owned {
 slot EntitySlot
}
pub fn reserve[T](id EntityId) Reservation[T] { return reserve_slot[T](IdSlot{id: id}) }
// An attached entity-map slot can carry its own Drop/Arc lifetime in the payload.
pub fn reserve_slot[T](slot EntitySlot) Reservation[T] { return Reservation[T]{slot: slot} }
pub fn (reservation &Reservation[T]) entity_id() EntityId { return reservation.slot.entity_id() }

// Named lifetime ties a mutable host lease to the host's backing storage. The
// adapter must enforce the same exclusive lease as the original GpuiBorrow.
pub struct EntityBorrow['a, T] {
pub mut:
	value &'a T
}
pub struct EntityBuilder[T] implements Owned {
pub:
	build fn (mut Context[T]) T
}
pub struct WindowEntityBuilder[T] implements Owned {
pub:
	build fn (mut Ui2Window, mut Context[T]) T
}
pub struct EntityUpdate[T, R] implements Owned {
pub:
	update fn (mut T, mut Context[T]) R
}
pub struct EntityRead[T, R] implements Owned {
pub:
	read fn (&T, &Ui2App) R
}
pub struct WindowUpdate[R] implements Owned {
pub:
	update fn (AnyView, mut Ui2Window, mut Ui2App) R
}
pub struct CurrentWindowUpdate[R] implements Owned {
pub:
	update fn (mut Ui2Window, mut Ui2App) R
}
pub struct WindowRead[T, R] implements Owned {
pub:
	read fn (EntityHandle[T], &Ui2App) R
}
pub struct WindowEntityUpdate[T, R] implements Owned {
pub:
	update fn (mut T, mut Ui2Window, mut Context[T]) R
}
pub struct GlobalRead[G, R] implements Owned {
pub:
	read fn (&G, &Ui2App) R
}
pub struct BackgroundJob[R] implements Owned {
pub:
	run fn () R
}
pub struct BackgroundTask[R] implements Owned {
 pub: wait_fn fn () R
}
pub fn (task BackgroundTask[R]) wait() R { return task.wait_fn() }

// Generic interface instances replace Rust's generic trait methods. A host can
// instantiate the contract for each entity/result/global type it exposes.
pub struct AppContext['a, T, R, G] implements Owned {
pub:
 read_entity_fn fn (&EntityHandle[T], EntityRead[T, R]) R
 read_window_fn fn (WindowHandle, WindowRead[T, R]) !R
 background_spawn_fn fn (BackgroundJob[R]) BackgroundTask[R]
 read_global_fn fn (GlobalRead[G, R]) R
 new_entity_fn fn (EntityBuilder[T]) EntityHandle[T]
 reserve_entity_fn fn () Reservation[T]
 insert_entity_fn fn (Reservation[T], EntityBuilder[T]) EntityHandle[T]
 update_entity_fn fn (&EntityHandle[T], EntityUpdate[T, R]) R
 as_mut_fn fn (&EntityHandle[T]) EntityBorrow['a, T]
 update_window_fn fn (WindowHandle, WindowUpdate[R]) !R
 // None means the entity has no current window, or it is unavailable.
 with_window_fn fn (EntityId, CurrentWindowUpdate[R]) ?R
}

// Visual contexts require a UI2 window. V !T represents the source's associated
// Result<T> family. A record owns callback captures until the context is dropped.
pub struct VisualContext[T, R] implements Owned {
pub:
 window_handle_fn fn () WindowHandle
 update_window_entity_fn fn (&EntityHandle[T], WindowEntityUpdate[T, R]) !R
 new_window_entity_fn fn (WindowEntityBuilder[T]) !EntityHandle[T]
 replace_root_view_fn fn (WindowEntityBuilder[T]) !EntityHandle[T]
 focus_fn fn (&EntityHandle[T]) !
}

// Rust's zero-method EventEmitter<E> is a compile-time association. V uses this
// marker value at typed event-registration boundaries; it performs no emission.
pub struct EventEmitter[E] { pub: event_type ?fn (E) }

// The BorrowAppContext blanket trait is expressed by the generic free functions
// below: the concrete C type must provide set/lease/end/default operations.
// The global store owns one value. Pop transfers that owner into the callback's
// lease, and append returns it after the callback completes. During the callback
// the global is absent, preserving the source's reentrant lease restriction.
pub struct GlobalContext[G] {
mut:
	values []G
	leased bool
}
pub fn (context &GlobalContext[G]) has_global() bool { return context.values.len != 0 }
pub fn (mut context GlobalContext[G]) set_global(global G) {
	if context.leased { panic('cannot replace a leased global') }
	context.values.clear()
	context.values << global
}
pub fn (mut context GlobalContext[G]) lease_global() G {
	if context.leased || context.values.len == 0 { panic('global is unavailable or already leased') }
	context.leased = true
	return context.values.pop()
}
pub fn (mut context GlobalContext[G]) end_global_lease(global G) {
	if !context.leased { panic('no global lease is active') }
	context.values << global
	context.leased = false
}
pub fn (mut context GlobalContext[G]) default_global() {
	if context.leased { panic('cannot default a leased global') }
	if context.values.len == 0 { context.values << G{} }
}

pub fn set_global[G, C](mut context C, global G) { context.set_global(global) }
pub fn update_global[G, R, C](mut context C, callback fn (mut G, mut C) R) R {
	mut global := context.lease_global()
	result := callback(mut global, mut context)
	context.end_global_lease(global)
	return result
}
pub fn update_default_global[G, R, C](mut context C, callback fn (mut G, mut C) R) R {
	context.default_global()
	return update_global[G, R, C](mut context, callback)
}

// Information about the GPU UI2 is running on.
pub struct GpuSpecs implements IClone {
pub:
	// Whether the GPU is software emulated, for example llvmpipe on the CPU.
	is_software_emulated bool
	// Device name reported by Vulkan.
	device_name string
	// Driver name reported by Vulkan.
	driver_name string
	// Additional driver information reported by Vulkan.
	driver_info string
}

// Free-function adapters expose every generic context operation without
// requiring V's nongeneric interface methods to encode Rust's FnOnce syntax.
pub fn context_new['a, T, R, G](mut context AppContext['a, T, R, G], builder EntityBuilder[T]) EntityHandle[T] {
	return context.new_entity_fn(builder)
}
pub fn context_reserve_entity['a, T, R, G](mut context AppContext['a, T, R, G]) Reservation[T] {
	return context.reserve_entity_fn()
}
pub fn context_insert_entity['a, T, R, G](mut context AppContext['a, T, R, G], reservation Reservation[T], builder EntityBuilder[T]) EntityHandle[T] {
	return context.insert_entity_fn(reservation, builder)
}
pub fn context_update_entity['a, T, R, G](mut context AppContext['a, T, R, G], handle &EntityHandle[T], update EntityUpdate[T, R]) R {
	return context.update_entity_fn(handle, update)
}
pub fn context_as_mut['a, T, R, G](mut context AppContext['a, T, R, G], handle &EntityHandle[T]) EntityBorrow['a, T] {
	return context.as_mut_fn(handle)
}
pub fn context_read_entity['a, T, R, G](context &AppContext['a, T, R, G], handle &EntityHandle[T], read EntityRead[T, R]) R {
	return context.read_entity_fn(handle, read)
}
pub fn context_update_window['a, T, R, G](mut context AppContext['a, T, R, G], window WindowHandle, update WindowUpdate[R]) !R {
	return context.update_window_fn(window, update)
}
pub fn context_with_window['a, T, R, G](mut context AppContext['a, T, R, G], entity_id EntityId, update CurrentWindowUpdate[R]) ?R {
	return context.with_window_fn(entity_id, update)
}
pub fn context_read_window['a, T, R, G](context &AppContext['a, T, R, G], window WindowHandle, read WindowRead[T, R]) !R {
	return context.read_window_fn(window, read)
}
pub fn context_background_spawn['a, T, R, G](context &AppContext['a, T, R, G], job BackgroundJob[R]) BackgroundTask[R] {
	return context.background_spawn_fn(job)
}
pub fn context_read_global['a, T, R, G](context &AppContext['a, T, R, G], read GlobalRead[G, R]) R {
	return context.read_global_fn(read)
}
pub fn visual_window_handle[T, R](context &VisualContext[T, R]) WindowHandle { return context.window_handle_fn() }
pub fn visual_update_window_entity[T, R](mut context VisualContext[T, R], entity &EntityHandle[T], update WindowEntityUpdate[T, R]) !R {
	return context.update_window_entity_fn(entity, update)
}
pub fn visual_new_window_entity[T, R](mut context VisualContext[T, R], builder WindowEntityBuilder[T]) !EntityHandle[T] {
	return context.new_window_entity_fn(builder)
}
pub fn visual_replace_root_view[T, R](mut context VisualContext[T, R], builder WindowEntityBuilder[T]) !EntityHandle[T] {
	return context.replace_root_view_fn(builder)
}
pub fn visual_focus[T, R](mut context VisualContext[T, R], entity &EntityHandle[T]) ! {
	context.focus_fn(entity)!
}
