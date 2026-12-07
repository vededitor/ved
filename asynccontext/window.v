// SPDX-License-Identifier: Apache-2.0
module asynccontext
import sync.arc
pub struct AsyncWindowContext {
pub mut:
    app AsyncApp
pub:
    window AnyWindowHandle
}
pub fn new_context(app AsyncApp, window AnyWindowHandle) AsyncWindowContext { return AsyncWindowContext{app: app, window: window} }
pub fn (context &AsyncWindowContext) clone() AsyncWindowContext { return new_context(context.app.clone(), context.window) }
pub fn (context &AsyncWindowContext) window_handle() AnyWindowHandle { return context.window }
pub fn (mut context AsyncWindowContext) update(callback Callback) !NativeValue { return context.app.update_window(context.window, callback) }
pub fn (mut context AsyncWindowContext) update_root(callback Callback) !NativeValue { return context.app.update_window(context.window, callback) }
pub fn (mut context AsyncWindowContext) on_next_frame(callback Callback) {
    mut guard := context.app.window_guard(true) or { drop_owned(callback); return }
    defer { guard.drop() }
    guard.owner.get().native.window(context.window) or { drop_owned(callback); return }
    guard.owner.get().native.on_next_frame(context.window, callback)
}
pub fn (mut context AsyncWindowContext) read_global(key &string, read Callback) !NativeValue {
    mut guard := context.app.window_guard(true) or { drop_owned(read); return err }
    defer { guard.drop() }
    snapshot := guard.owner.get().native.window(context.window) or { drop_owned(read); return err }
    result := guard.owner.get().native.execute(NativeRequest{operation: .read_global, global_key: key.clone(), window: context.window, root: snapshot.root}, read)
    return value_result(result)
}
pub fn (mut context AsyncWindowContext) update_global(key &string, update Callback) !NativeValue {
    mut guard := context.app.window_guard(true) or { drop_owned(update); return err }
    defer { guard.drop() }
    snapshot := guard.owner.get().native.window(context.window) or { drop_owned(update); return err }
    result := guard.owner.get().native.execute(NativeRequest{operation: .update_global, global_key: key.clone(), window: context.window, root: snapshot.root}, update)
    return value_result(result)
}
pub fn (mut context AsyncWindowContext) prompt(level PromptLevel, message &string, detail ?&string, answers &[]PromptButton) PromptReceiver {
    mut guard := context.app.window_guard(true) or { return PromptReceiver{disconnected: true} }
    defer { guard.drop() }
    guard.owner.get().native.window(context.window) or { return PromptReceiver{disconnected: true} }
    return guard.owner.get().native.prompt(PromptRequest{window: context.window, level: level, message: message.clone(), detail: if value := detail { ?string(value.clone()) } else { none }, answers: answers.clone()})
}
pub fn (mut context AsyncWindowContext) new_entity(build Callback) arc.Arc[Entity] {
    // Validate the window before taking the one-shot builder. A failed update
    // leaves it owned here for exactly one invocation in the app fallback.
    if mut guard := context.app.window_guard(true) {
        defer { guard.drop() }
        if snapshot := guard.owner.get().native.window(context.window) {
            result := guard.owner.get().native.execute(NativeRequest{operation: .new_entity, window: context.window, root: snapshot.root}, build)
            return entity_result(result)
        }
        // Release the window attempt before the fallback takes a new App borrow.
        guard.drop()
    }
    return context.app.new_entity(build)
}
pub fn (mut context AsyncWindowContext) reserve_entity() Reservation { return context.app.reserve_entity() }
pub fn (mut context AsyncWindowContext) insert_entity(reservation Reservation, build Callback) arc.Arc[Entity] {
    if mut guard := context.app.window_guard(true) {
        defer { guard.drop() }
        if snapshot := guard.owner.get().native.window(context.window) {
            result := guard.owner.get().native.execute(NativeRequest{operation: .insert_entity, reservation: reservation, window: context.window, root: snapshot.root}, build)
            return entity_result(result)
        }
        // Release the window attempt before the fallback takes a new App borrow.
        guard.drop()
    }
    return context.app.insert_entity(reservation, build)
}
pub fn (mut context AsyncWindowContext) update_entity(handle &arc.Arc[Entity], update Callback) NativeValue { return context.app.update_entity(handle, update) }
pub fn (mut context AsyncWindowContext) as_mut(handle &arc.Arc[Entity]) NativeValue { panic('Cannot use as_mut() from an async context, call `update`') }
pub fn (context &AsyncWindowContext) read_entity(handle &arc.Arc[Entity], read Callback) NativeValue { return context.app.read_entity(handle, read) }
pub fn (mut context AsyncWindowContext) update_window(window AnyWindowHandle, update Callback) !NativeValue { return context.app.update_window(window, update) }
pub fn (mut context AsyncWindowContext) with_window(entity_id u64, callback Callback) ?NativeValue { return context.app.with_window(entity_id, callback) }
pub fn (context &AsyncWindowContext) read_window(window &AnyWindowHandle, read Callback) !NativeValue { return context.app.read_window(window, read) }
pub fn (context &AsyncWindowContext) read_global_context(key &string, callback Callback) NativeValue { return context.app.read_global(key, callback) }
pub fn (mut context AsyncWindowContext) new_window_entity(build Callback) !arc.Arc[Entity] {
    mut guard := context.app.window_guard(true) or { drop_owned(build); return err }
    defer { guard.drop() }
    snapshot := guard.owner.get().native.window(context.window) or { drop_owned(build); return err }
    result := guard.owner.get().native.execute(NativeRequest{operation: .new_window_entity, window: context.window, root: snapshot.root}, build)
    return entity_result(result)
}
pub fn (mut context AsyncWindowContext) update_window_entity(view &arc.Arc[Entity], update Callback) !NativeValue {
    mut retained := view.clone()
    defer { retained.drop() }
    mut guard := context.app.window_guard(true) or { drop_owned(update); return error('entity has no current window') }
    defer { guard.drop() }
    window := guard.owner.get().native.find_window(retained.get().id) or { drop_owned(update); return error('entity has no current window') }
    snapshot := guard.owner.get().native.window(window) or { drop_owned(update); return error('entity has no current window') }
    result := guard.owner.get().native.execute(NativeRequest{operation: .update_window_entity, entity_id: retained.get().id, window: window, root: snapshot.root}, update)
    return value_result(result)
}
pub fn (mut context AsyncWindowContext) replace_root_view(build Callback) !arc.Arc[Entity] {
    mut guard := context.app.window_guard(true) or { drop_owned(build); return err }
    defer { guard.drop() }
    snapshot := guard.owner.get().native.window(context.window) or { drop_owned(build); return err }
    result := guard.owner.get().native.execute(NativeRequest{operation: .replace_root_view, window: context.window, root: snapshot.root}, build)
    return entity_result(result)
}
pub fn (mut context AsyncWindowContext) focus(view &arc.Arc[Entity]) ! {
    mut guard := context.app.window_guard(true)!
    defer { guard.drop() }
    snapshot := guard.owner.get().native.window(context.window)!
    guard.owner.get().native.execute(NativeRequest{operation: .focus, entity_id: view.get().id, window: context.window, root: snapshot.root}, Callback{})
}
