// SPDX-License-Identifier: Apache-2.0
// Typed adapters for the native GPUI App, window/entity storage and executors.
module asynccontext
import sync.arc

// NativeValue stands for a result/entity/global payload supplied by another GPUI
// module. These adapters own payload bytes; no native reference escapes a borrow.
pub struct NativeValue implements IClone { pub: text string integer i64 boolean bool }
pub struct AnyWindowHandle implements Copy { pub: id u64 generation u64 }
pub struct AnyView implements Copy { pub: entity_id u64 }
pub struct WindowOptions implements IClone { pub: title string }
pub struct Entity implements Drop { pub: id u64 release fn (u64) = release_entity_noop }
pub fn (mut entity Entity) drop() { if entity.id != 0 { entity.release(entity.id) } }
pub struct Reservation implements Owned { pub: id u64 }
pub enum Operation {
    new_entity reserve_entity insert_entity update_entity read_entity
    update update_window read_window with_window read_global update_global
    default_global refresh new_window_entity update_window_entity
    replace_root_view focus
}
pub struct NativeInvocation {
pub:
    entity_id u64
    window ?AnyWindowHandle
    root AnyView
    value NativeValue
}
// Consumed callbacks correspond to Rust FnOnce. A native execute call must invoke
// its callback exactly once synchronously, while the caller's BorrowGuard lives.
pub interface CallbackHandler { mut: call(invocation NativeInvocation) NativeValue }
pub struct EmptyCallback {}
pub fn (mut empty EmptyCallback) call(invocation NativeInvocation) NativeValue { return NativeValue{} }
pub struct Callback implements Owned { pub mut: handler CallbackHandler = EmptyCallback{} }
pub fn (callback Callback) invoke(invocation NativeInvocation) NativeValue {
    mut action := callback
    result := action.handler.call(invocation)
    drop_owned(action)
    return result
}
pub interface EventHandler { mut: emit(entity_id u64, event NativeValue) }
pub struct EmptyEventHandler {}
pub fn (mut handler EmptyEventHandler) emit(entity_id u64, event NativeValue) {}
pub struct EventCallback implements Owned { pub mut: handler EventHandler = EmptyEventHandler{} }
pub fn (mut callback EventCallback) emit(entity_id u64, event NativeValue) { callback.handler.emit(entity_id, event) }
pub struct NativeRequest {
pub:
    operation Operation
    entity_id u64
    window ?AnyWindowHandle
    root AnyView
    reservation ?Reservation
    global_key string
    default_value ?NativeValue
    flush_effects bool
}
pub struct NativeResult {
pub:
    value NativeValue
    entities []arc.Arc[Entity]
    reservation ?Reservation
}
pub struct WindowSnapshot { pub: handle AnyWindowHandle root AnyView }
pub struct NativeLease implements Drop {
pub:
    id u64
    release fn (u64, bool) = release_noop
mut:
    completed bool
    released bool
}
pub fn (mut lease NativeLease) drop() { if !lease.released && lease.id != 0 { lease.release(lease.id, lease.completed); lease.released = true } }
pub fn (mut lease NativeLease) finish() { lease.completed = true; lease.drop() }
pub struct ExecutorState {
pub:
    id u64
    is_test bool
    schedule fn (u64) NativeLease = empty_lease
}
pub struct Executor { pub: state arc.Arc[ExecutorState] }
pub fn new_executor(id u64, is_test bool, schedule fn (u64) NativeLease) Executor { return Executor{state: arc.new(ExecutorState{id: id, is_test: is_test, schedule: schedule})} }
pub fn (executor &Executor) clone() Executor { return Executor{state: executor.state.clone()} }
pub fn (executor &Executor) is_test() bool { return executor.state.get().is_test }
pub fn (executor &Executor) schedule() NativeLease { return executor.state.get().schedule(executor.state.get().id) }
pub enum PromptLevel { info warning critical }
pub struct PromptButton implements IClone { pub: label string }
pub struct PromptRequest { pub: window AnyWindowHandle level PromptLevel message string detail ?string answers []PromptButton }
pub struct PromptPoll implements Copy { pub: ready bool closed bool answer int }
pub struct PromptReceiver {
pub mut:
    lease NativeLease
pub:
    poll_answer fn (u64) PromptPoll = poll_closed
    disconnected bool
mut:
    finished bool
}
pub fn (mut receiver PromptReceiver) poll() PromptPoll {
    if receiver.finished { return PromptPoll{closed: true} }
    if receiver.disconnected { receiver.finished = true; return PromptPoll{closed: true} }
    result := receiver.poll_answer(receiver.lease.id)
    if result.ready || result.closed {
        receiver.finished = true
        if result.ready { receiver.lease.finish() } else { receiver.lease.drop() }
    }
    return result
}

pub interface NativeApp {
    try_borrow(exclusive bool) !
    release_borrow(exclusive bool)
    quitting() bool
    window(handle AnyWindowHandle) !WindowSnapshot
    find_window(entity_id u64) ?AnyWindowHandle
    execute(request NativeRequest, callback Callback) NativeResult
    has_global(key &string) bool
    subscribe(entity &Entity, callback EventCallback) NativeLease
    allocate_window(options WindowOptions) !AnyWindowHandle
    on_next_frame(window AnyWindowHandle, callback Callback)
    prompt(request PromptRequest) PromptReceiver
}
pub struct AppCell { pub: native NativeApp }
pub struct BorrowGuard implements Drop {
pub mut:
    owner arc.Arc[AppCell]
pub:
    exclusive bool
mut:
    active bool = true
}
pub fn (mut guard BorrowGuard) drop() {
    if guard.active { guard.owner.get().native.release_borrow(guard.exclusive); guard.active = false }
    guard.owner.drop()
}
fn borrow(owner arc.Arc[AppCell], exclusive bool) !BorrowGuard {
    mut held := owner
    held.get().native.try_borrow(exclusive) or { held.drop(); return err }
    return BorrowGuard{owner: held, exclusive: exclusive}
}
fn entity_result(result NativeResult) arc.Arc[Entity] {
    if result.entities.len == 0 { panic('native App did not return an entity') }
    entity := result.entities[0].clone()
    drop_owned(result)
    return entity
}
fn value_result(result NativeResult) NativeValue {
    value := result.value.clone()
    drop_owned(result)
    return value
}

fn release_entity_noop(_ u64) {}
fn empty_value(_ NativeInvocation) NativeValue { return NativeValue{} }
fn ignore_event(_ u64, _ NativeValue) {}
fn release_noop(_ u64, _ bool) {}
fn empty_lease(_ u64) NativeLease { return NativeLease{} }
fn poll_closed(_ u64) PromptPoll { return PromptPoll{closed: true} }
