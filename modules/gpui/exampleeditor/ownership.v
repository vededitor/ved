// SPDX-License-Identifier: Apache-2.0
module exampleeditor

import sync
import sync.arc

struct MutexOwner implements Drop {
mut:
 mutex &sync.Mutex = sync.new_mutex()
}
fn (mut owner MutexOwner) drop() {
 owner.mutex.destroy()
 unsafe { free(owner.mutex) }
}
struct TextObserver {
 id u64
 editor arc.Weak[EditorState]
}
struct TextCell {
mut:
 guard MutexOwner
 content string
 next_observer u64
 observers []TextObserver
}
// Entity<String> is a shared allocation, not a snapshot. Its observer list only
// keeps weak editor handles, so editor -> value -> observer cannot form a cycle.
pub struct SharedText implements IClone { cell arc.Arc[TextCell] }
pub fn new_text(text string) SharedText { return SharedText{cell:arc.new(TextCell{content:text})} }
pub fn (value &SharedText) clone() SharedText { return SharedText{cell:value.cell.clone()} }
pub fn (value &SharedText) read() string {
 mut cell := unsafe { value.cell.get() }
 cell.guard.mutex.lock()
 defer { cell.guard.mutex.unlock() }
 return cell.content.clone()
}
pub fn (value &SharedText) set(text string) {
 mut cell := unsafe { value.cell.get() }
 cell.guard.mutex.lock()
 cell.content = text
 mut observers := []arc.Weak[EditorState]{}
 for i in 0..cell.observers.len { observers << cell.observers[i].editor.clone() }
 cell.guard.mutex.unlock()
 // No text-cell lock is held while an observer reads the value or notifies GPUI.
 for i in 0..observers.len {
  if owner := observers[i].upgrade() { editor := Editor{state:owner}; editor.value_changed(); drop_owned(editor) }
 }
 drop_owned(observers)
}
fn (value &SharedText) observe(editor arc.Weak[EditorState]) u64 {
 mut cell := unsafe { value.cell.get() }
 cell.guard.mutex.lock()
 defer { cell.guard.mutex.unlock() }
 cell.next_observer++
 cell.observers << TextObserver{id:cell.next_observer,editor:editor}
 return cell.next_observer
}
fn (value &SharedText) unobserve(id u64) {
 mut cell := unsafe { value.cell.get() }
 cell.guard.mutex.lock()
 defer { cell.guard.mutex.unlock() }
 for i in 0..cell.observers.len { if cell.observers[i].id == id { cell.observers.delete(i); break } }
}

// The GPUI adapter owns native focus/subscription/timer resources. Calls are
// serialized on the UI executor, as for Rust Entity::update. Cancellation must
// not invoke a callback synchronously while destroying that callback's task.
pub interface UiRuntime {
 create_focus() u64
 release_focus(id u64)
 subscribe_focus(id u64, focused bool, callback FocusCallback) u64
 unsubscribe(id u64)
 start_timer(interval_ms u64, callback BlinkCallback) u64
 cancel_timer(id u64)
 notify(id u64)
 is_focused(id u64) bool
}
pub struct Runtime { pub: host UiRuntime }
struct FocusLease implements Drop { id u64 runtime arc.Arc[Runtime] }
fn (mut lease FocusLease) drop() { lease.runtime.get().host.release_focus(lease.id); lease.runtime.drop() }
pub struct FocusHandle implements IClone { lease arc.Arc[FocusLease] }
pub fn (focus &FocusHandle) clone() FocusHandle { return FocusHandle{lease:focus.lease.clone()} }
pub fn (focus &FocusHandle) id() u64 { return focus.lease.get().id }
pub fn (focus &FocusHandle) is_focused() bool { lease:=focus.lease.get();return lease.runtime.get().host.is_focused(lease.id) }
struct FocusSubscription implements Drop { id u64 runtime arc.Arc[Runtime] }
fn (mut subscription FocusSubscription) drop() { subscription.runtime.get().host.unsubscribe(subscription.id); subscription.runtime.drop() }
struct BlinkTask implements Drop { id u64 runtime arc.Arc[Runtime] }
fn (mut task BlinkTask) drop() { task.runtime.get().host.cancel_timer(task.id); task.runtime.drop() }

struct EditorState implements Drop {
 value SharedText
 runtime arc.Arc[Runtime]
 focus FocusHandle
mut:
 guard MutexOwner
 cursor int
 visible bool
 generation u64
 observer_id u64
 blink_tasks []BlinkTask
 subscriptions []FocusSubscription
}
fn (mut state EditorState) drop() {
 state.value.unobserve(state.observer_id)
 for state.blink_tasks.len > 0 { drop_owned(state.blink_tasks.pop()) }
 for state.subscriptions.len > 0 { drop_owned(state.subscriptions.pop()) }
 unsafe { state.blink_tasks.free(); state.subscriptions.free() }
 state.focus.lease.drop()
 state.value.cell.drop()
 state.runtime.drop()
 state.guard.drop()
}
pub struct Editor implements IClone { state arc.Arc[EditorState] }
pub fn (editor &Editor) clone() Editor { return Editor{state:editor.state.clone()} }
pub fn (editor &'a Editor) value['a]() &'a SharedText { return &editor.state.get().value }
pub struct FocusCallback { editor arc.Weak[EditorState] }
pub fn (callback &FocusCallback) call(focused bool) bool {
 if state := callback.editor.upgrade() {
  editor:=Editor{state:state}
  if focused { editor.start_blink() } else { editor.stop_blink() }
  drop_owned(editor)
  return true
 }
 return false
}
pub struct BlinkCallback { editor arc.Weak[EditorState] generation u64 }
// The host repeats this callback after each 500ms timer and stops on false.
// A weak upgrade failure has the same loop-termination meaning as Rust update's
// error when the entity has been released.
pub fn (callback &BlinkCallback) tick() bool {
 if owner := callback.editor.upgrade() {
  editor:=Editor{state:owner}
  defer {drop_owned(editor)}
  mut state:=unsafe {editor.state.get()}
  state.guard.mutex.lock()
  if state.generation != callback.generation { state.guard.mutex.unlock();return false }
  state.visible=!state.visible
  state.guard.mutex.unlock()
  editor.notify()
  return true
 }
 return false
}
fn (editor &Editor) notify() { state:=editor.state.get();state.runtime.get().host.notify(state.focus.id()) }
pub struct EditorStatus { pub: cursor int cursor_visible bool }
pub fn (editor &Editor) status() EditorStatus {
 mut state:=unsafe {editor.state.get()}
 state.guard.mutex.lock()
 defer {state.guard.mutex.unlock()}
 return EditorStatus{cursor:state.cursor,cursor_visible:state.visible}
}
fn (editor &Editor) set_cursor(cursor int) {
 mut state:=unsafe {editor.state.get()}
 state.guard.mutex.lock()
 state.cursor=cursor
 state.guard.mutex.unlock()
}
