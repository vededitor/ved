// SPDX-License-Identifier: Apache-2.0
// Port of crates/gpui/src/app/async_context.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module asynccontext
import sync.arc

pub struct AsyncApp {
pub:
    app_handle arc.Weak[AppCell]
    background Executor
    foreground Executor
}
pub fn new_async_app(owner &arc.Arc[AppCell], background Executor, foreground Executor) AsyncApp {
    return AsyncApp{app_handle: owner.downgrade(), background: background, foreground: foreground}
}
pub fn (context &AsyncApp) clone() AsyncApp { return AsyncApp{app_handle: context.app_handle.clone(), background: context.background.clone(), foreground: context.foreground.clone()} }
pub fn (context &AsyncApp) app() arc.Arc[AppCell] {
    return context.app_handle.upgrade() or { panic('app was released before async operation completed') }
}
fn (context &AsyncApp) is_alive() bool {
    mut owner := context.app_handle.upgrade() or { return false }
    owner.drop()
    return true
}
fn (context &AsyncApp) guard(exclusive bool) BorrowGuard {
    return borrow(context.app(), exclusive) or { panic(err) }
}
fn (context &AsyncApp) window_guard(exclusive bool) !BorrowGuard {
    owner := context.app_handle.upgrade() or { return error('app was released') }
    mut guard := borrow(owner, exclusive)!
    if guard.owner.get().native.quitting() { guard.drop(); return error('app is quitting') }
    return guard
}
fn (context &AsyncApp) execute(request NativeRequest, callback Callback, exclusive bool) NativeResult {
    mut guard := context.guard(exclusive)
    defer { guard.drop() }
    return guard.owner.get().native.execute(request, callback)
}
pub fn (mut context AsyncApp) new_entity(build Callback) arc.Arc[Entity] {
    result := context.execute(NativeRequest{operation: .new_entity}, build, true)
    return entity_result(result)
}
pub fn (mut context AsyncApp) reserve_entity() Reservation {
    result := context.execute(NativeRequest{operation: .reserve_entity}, Callback{}, true)
    return result.reservation or { panic('native App did not return a reservation') }
}
pub fn (mut context AsyncApp) insert_entity(reservation Reservation, build Callback) arc.Arc[Entity] {
    result := context.execute(NativeRequest{operation: .insert_entity, reservation: reservation}, build, true)
    return entity_result(result)
}
pub fn (mut context AsyncApp) update_entity(handle &arc.Arc[Entity], update Callback) NativeValue {
    result := context.execute(NativeRequest{operation: .update_entity, entity_id: handle.get().id}, update, true)
    return value_result(result)
}
pub fn (mut context AsyncApp) as_mut(handle &arc.Arc[Entity]) NativeValue {
    panic('Cannot as_mut with an async context. Try calling update() first')
}
pub fn (context &AsyncApp) read_entity(handle &arc.Arc[Entity], read Callback) NativeValue {
    result := context.execute(NativeRequest{operation: .read_entity, entity_id: handle.get().id}, read, false)
    return value_result(result)
}
pub fn (mut context AsyncApp) update_window(window AnyWindowHandle, update Callback) !NativeValue {
    mut guard := context.window_guard(true) or { drop_owned(update); return err }
    defer { guard.drop() }
    snapshot := guard.owner.get().native.window(window) or { drop_owned(update); return err }
    result := guard.owner.get().native.execute(NativeRequest{operation: .update_window, window: window, root: snapshot.root}, update)
    return value_result(result)
}
pub fn (mut context AsyncApp) with_window(entity_id u64, callback Callback) ?NativeValue {
    mut guard := context.window_guard(true) or { drop_owned(callback); return none }
    defer { guard.drop() }
    window := guard.owner.get().native.find_window(entity_id) or { drop_owned(callback); return none }
    snapshot := guard.owner.get().native.window(window) or { drop_owned(callback); return none }
    result := guard.owner.get().native.execute(NativeRequest{operation: .with_window, entity_id: entity_id, window: window, root: snapshot.root}, callback)
    return value_result(result)
}
pub fn (context &AsyncApp) read_window(window &AnyWindowHandle, read Callback) !NativeValue {
    owner := context.app_handle.upgrade() or { drop_owned(read); return error('app was released') }
    mut guard := borrow(owner, false) or { panic(err) }
    defer { guard.drop() }
    if guard.owner.get().native.quitting() { drop_owned(read); return error('app is quitting') }
    snapshot := guard.owner.get().native.window(*window) or { drop_owned(read); return err }
    result := guard.owner.get().native.execute(NativeRequest{operation: .read_window, window: *window, root: snapshot.root}, read)
    return value_result(result)
}
pub fn (context &AsyncApp) read_global_context(key &string, read Callback) NativeValue {
    result := context.execute(NativeRequest{operation: .read_global, global_key: key.clone(), flush_effects: true}, read, true)
    return value_result(result)
}
pub fn (context &AsyncApp) refresh() {
    // A direct call would leave the refresh effect queued, which cannot wake
    // a platform render loop that has already parked.
    context.execute(NativeRequest{operation: .refresh, flush_effects: true}, Callback{}, true)
}
pub fn (context &'a AsyncApp) background_executor['a]() &'a Executor { return &context.background }
pub fn (context &AsyncApp) is_test() bool { return context.background.is_test() }
pub fn (context &'a AsyncApp) foreground_executor['a]() &'a Executor { return &context.foreground }
pub fn (context &AsyncApp) update(callback Callback) NativeValue {
    result := context.execute(NativeRequest{operation: .update, flush_effects: true}, callback, true)
    return value_result(result)
}
pub fn (mut context AsyncApp) subscribe(entity &arc.Arc[Entity], callback EventCallback) NativeLease {
    mut guard := context.guard(true)
    defer { guard.drop() }
    return guard.owner.get().native.subscribe(entity.get(), callback)
}
pub fn (context &AsyncApp) open_window(options WindowOptions, build Callback) !AnyWindowHandle {
    mut guard := context.guard(true)
    defer { guard.drop() }
    if guard.owner.get().native.quitting() { drop_owned(build); return error('app is quitting') }
    window := guard.owner.get().native.allocate_window(options) or { drop_owned(build); return err }
    guard.owner.get().native.execute(NativeRequest{operation: .replace_root_view, window: window}, build)
    return window
}
pub fn (context &AsyncApp) has_global(key &string) bool {
    mut guard := context.guard(true)
    defer { guard.drop() }
    return guard.owner.get().native.has_global(key)
}
pub fn (context &AsyncApp) read_global(key &string, read Callback) NativeValue {
    result := context.execute(NativeRequest{operation: .read_global, global_key: key.clone()}, read, true)
    return value_result(result)
}
pub fn (context &AsyncApp) try_read_global(key &string, read Callback) ?NativeValue {
    mut guard := context.guard(true)
    defer { guard.drop() }
    if guard.owner.get().native.quitting() || !guard.owner.get().native.has_global(key) { drop_owned(read); return none }
    result := guard.owner.get().native.execute(NativeRequest{operation: .read_global, global_key: key.clone()}, read)
    return value_result(result)
}
pub fn (context &AsyncApp) read_default_global(key &string, default_value NativeValue, read Callback) NativeValue {
    mut guard := context.guard(true)
    defer { guard.drop() }
    guard.owner.get().native.execute(NativeRequest{operation: .default_global, global_key: key.clone(), default_value: default_value, flush_effects: true}, Callback{})
    result := guard.owner.get().native.execute(NativeRequest{operation: .read_global, global_key: key.clone()}, read)
    return value_result(result)
}
pub fn (context &AsyncApp) update_global(key &string, update Callback) NativeValue {
    result := context.execute(NativeRequest{operation: .update_global, global_key: key.clone(), flush_effects: true}, update, true)
    return value_result(result)
}
pub struct Deferred implements Drop {
mut:
    entity arc.Weak[Entity]
    context AsyncApp
    callbacks []Callback
}
pub fn (mut deferred Deferred) drop() {
    if deferred.callbacks.len == 0 { return }
    callback := deferred.callbacks.pop()
    mut entity := deferred.entity.upgrade() or { drop_owned(callback); return }
    defer { entity.drop() }
    owner := deferred.context.app_handle.upgrade() or { drop_owned(callback); return }
    mut guard := borrow(owner, true) or { drop_owned(callback); return }
    defer { guard.drop() }
    guard.owner.get().native.execute(NativeRequest{operation: .update_entity, entity_id: entity.get().id}, callback)
}
pub fn (context &AsyncApp) on_drop(entity &arc.Weak[Entity], callback Callback) Deferred {
    return Deferred{entity: entity.clone(), context: context.clone(), callbacks: [callback]}
}
