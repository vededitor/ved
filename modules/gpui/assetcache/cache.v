// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/src/asset_cache.rs at 1ee5d079.
module assetcache

import sync.arc

// ui2's foreground executor owns notification routing. Callbacks are required,
// and their explicit owned context remains alive through the final clone.
pub struct NotifyApi implements Drop {
pub:
 id u64
 notify fn (u64, u64) @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut api NotifyApi) drop() { if api.dropped { return }; api.dropped = true; api.release(api.id) }
pub struct Notifier implements IClone, Drop {
 owner arc.Arc[NotifyApi]
mut:
 dropped bool
}
pub fn notifier(api NotifyApi) Notifier { return Notifier{owner: arc.new(api)} }
pub fn (value &Notifier) clone() Notifier { return Notifier{owner: value.owner.clone()} }
pub fn (mut value Notifier) drop() { if value.dropped { return }; value.dropped = true; value.owner.drop() }

// This is the external executor's owned cancellation token. The scheduled
// future is outside the cache state, preserving the Rust task-owner invariant.
pub struct Task implements Drop {
pub:
 id u64
 cancel fn (u64) @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut task Task) drop() {
 if task.dropped { return }; task.dropped = true
 task.cancel(task.id)
 task.release(task.id)
}

@[heap]
struct CachedValue[T] { value T }

@[heap]
struct CacheState[T] implements Drop {
mut:
 ready bool
 value &CachedValue[T] = unsafe { nil }
 subscribers []u64
 dropped bool
}
fn (mut state CacheState[T]) drop() {
 if state.dropped { return }; state.dropped = true
 if !isnil(state.value) {
  drop_owned(state.value.value)
  unsafe { free(state.value) }
  state.value = unsafe { nil }
 }
 drop_owned(state.subscribers)
}
struct StateOwner implements Drop {
mut:
 pointer voidptr
 release fn (voidptr) @[required]
}
fn (mut owner StateOwner) drop() {
 if isnil(owner.pointer) { return }
 owner.release(owner.pointer)
 owner.pointer = unsafe { nil }
}
fn release_state[T](pointer voidptr) {
 mut state := unsafe { &CacheState[T](pointer) }
 state.drop()
 unsafe { free(state) }
}
fn state_data[T](owner &arc.Arc[StateOwner]) &CacheState[T] {
 return unsafe { &CacheState[T](owner.get().pointer) }
}
pub struct CachedLoad[T] implements Drop {
 state arc.Arc[StateOwner]
 // Keep the owner outside the state so publishing a result cannot cancel its own task.
 task Task
mut:
 dropped bool
}
pub struct Completion[T] implements Drop {
 state arc.Weak[StateOwner]
 notifier Notifier
mut:
 dropped bool
}
// The host schedules its future with the returned Completion and retains the
// returned CachedLoad. Completion is a weak publisher, so abandonment discards
// a late result without reviving the dropped cache or notifying dead views.
pub fn new_cached_load[T](task Task, notify Notifier) (CachedLoad[T], Completion[T]) {
 state := arc.new(StateOwner{pointer: &CacheState[T]{}, release: release_state[T]})
 completion := Completion[T]{state: state.downgrade(), notifier: notify}
 return CachedLoad[T]{state: state, task: task}, completion
}
pub fn (mut cache CachedLoad[T]) drop() {
 if cache.dropped { return }; cache.dropped = true
 cache.task.drop()
 cache.state.drop()
}
pub fn (mut completion Completion[T]) drop() {
 if completion.dropped { return }; completion.dropped = true
 completion.state.drop()
 completion.notifier.drop()
}
fn clone_value[T](value &T) T {
 $if T is string { return value.clone() }
 $else $if T is $array { return value.clone() }
 $else $if T is $map { return value.clone() }
 $else $if T is $struct { return value.clone() }
 $else { return *value }
}
pub fn (cache &CachedLoad[T]) get() ?T {
 state := state_data[T](&cache.state)
 if !state.ready { return none }
 return clone_value[T](&state.value.value)
}
pub fn (cache &CachedLoad[T]) use_by(view u64) ?T {
 // Like Rc<RefCell>, state access and publish are serialized on ui2's UI
 // thread. No reference into the mutable cell escapes this operation.
 mut state := unsafe { state_data[T](&cache.state) }
 if state.ready { return clone_value[T](&state.value.value) }
 if view !in state.subscribers { state.subscribers << view }
 return none
}
pub fn (completion &Completion[T]) publish(result T) bool {
 return publish_result[T](completion, result)
}

fn publish_result[T](completion &Completion[T], result T) bool {
 mut owner := completion.state.upgrade() or { return false }
 defer { owner.drop() }
 mut state := unsafe { state_data[T](&owner) }
 assert !state.ready, 'a cached load completes only once'
 state.value = &CachedValue[T]{value: result}
 state.ready = true
 views := state.subscribers.clone()
 state.subscribers.clear()
 api := completion.notifier.owner.get()
 for view in views { api.notify(api.id, view) }
 return true
}

pub enum ResourceKind { uri path embedded }
pub struct Resource implements IClone {
pub:
 kind ResourceKind
 value arc.Arc[string]
}
pub fn from_uri(uri string) Resource { return Resource{kind: .uri, value: arc.new(uri)} }
pub fn from_path(path string) Resource { return Resource{kind: .path, value: arc.new(path)} }
pub fn from_shared_path(path arc.Arc[string]) Resource { return Resource{kind: .path, value: path} }
pub fn embedded(name string) Resource { return Resource{kind: .embedded, value: arc.new(name)} }
pub fn (resource &Resource) text() string { return resource.value.get().clone() }

// Asset::load remains the external typed future boundary. The caller supplies
// the sibling asset's actual loader; this dispatch does not invent asset data.
pub fn load[S, T](source S, start fn (S) !T) !T { return start(source) }
pub fn load_logged[S, T](source S, start fn (S) !T, log_error fn (string)) !T {
 return start(source) or {
  log_error('Failed to load asset: ${err}')
  return err
 }
}
// collections::FxBuildHasher is a dependency boundary: the supplied typed
// hasher implements the source type's Hash encoding and upstream Fx algorithm.
pub fn hash[T](data &T, hash_one fn (&T) u64) u64 { return hash_one(data) }
