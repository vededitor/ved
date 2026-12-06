// SPDX-License-Identifier: GPL-3.0-or-later
module replstorecore

import sync.arc

pub struct ReplStore implements Drop {
 filesystem arc.Arc[Filesystem] @[required]
mut:
 closed bool
 enabled bool
 session_map map[u64]arc.Arc[Session]
 specifications SpecificationList
 kernelspecs_initialized bool
 selected map[u64]KernelSpecification
 by_worktree map[u64]SpecificationList
 active_python map[u64]string
 remote_worktrees map[u64]bool
 fetching_python map[u64]bool
 subscriptions []Subscription
}

pub fn (mut store ReplStore) drop() {
 if store.closed { return }
 store.closed = true
 store.filesystem.drop()
 store.specifications.drop()
 for key in store.session_map.keys() { store.session_map[key].drop(); store.session_map.delete(key) }
 for key in store.selected.keys() { store.selected[key].drop(); store.selected.delete(key) }
 for key in store.by_worktree.keys() { store.by_worktree[key].drop(); store.by_worktree.delete(key) }
 for store.subscriptions.len > 0 { mut value := store.subscriptions.pop(); value.drop() }
 unsafe {
  store.subscriptions.free()
  store.session_map.free()
  store.selected.free()
  store.by_worktree.free()
  store.active_python.free()
  store.remote_worktrees.free()
  store.fetching_python.free()
 }
}

pub fn init(filesystem arc.Arc[Filesystem], host &Host) ! {
 store := new_store(filesystem, host)!
 host.set_global_store(store)!
}
pub fn global(host &Host) !arc.Arc[ReplStore] { return host.global_store()! }
pub fn new_store(filesystem arc.Arc[Filesystem], host &Host) !arc.Arc[ReplStore] {
 enabled := host.jupyter_enabled()!
 store := arc.new(ReplStore{filesystem: filesystem, enabled: enabled})
 settings_subscription := host.observe_settings(SettingsChanged{store: store.downgrade()})!
 quit_subscription := host.on_app_quit(Quit{store: store.downgrade()})!
 mut state := unsafe { store.get() }
 state.subscriptions << settings_subscription
 state.subscriptions << quit_subscription
 on_enabled_changed(&store, host)!
 return store
}
pub fn (store &'a ReplStore) fs['a]() &'a arc.Arc[Filesystem] { return &store.filesystem }
pub fn (store &ReplStore) is_enabled() bool { return store.enabled }
pub fn (store &ReplStore) has_python_kernelspecs(worktree_id u64) bool { return worktree_id in store.by_worktree }

// A visitor consumes the same borrow as each item of the Rust iterator. It
// cannot retain a kernel/session reference after the callback returns.
pub interface KernelVisitor { mut: visit(spec &KernelSpecification) bool }
pub fn (store &ReplStore) kernel_specifications_for_worktree(worktree_id u64, mut visitor KernelVisitor) {
 if worktree_id in store.by_worktree {
  list := unsafe { &store.by_worktree[worktree_id] }
  for i in 0 .. list.values.len { if !visitor.visit(&list.values[i]) { return } }
 }
 if worktree_id !in store.remote_worktrees {
  for i in 0 .. store.specifications.values.len { if !visitor.visit(&store.specifications.values[i]) { return } }
 }
}
pub fn (store &ReplStore) pure_jupyter_kernel_specifications(mut visitor KernelVisitor) {
 for i in 0 .. store.specifications.values.len { if !visitor.visit(&store.specifications.values[i]) { return } }
}
pub interface SessionVisitor { mut: visit(session &arc.Arc[Session]) }
pub fn (store &ReplStore) sessions(mut visitor SessionVisitor) {
 for key in store.session_map.keys() { visitor.visit(unsafe { &store.session_map[key] }) }
}
pub fn set_enabled(store &arc.Arc[ReplStore], enabled bool, host &Host) ! {
 mut state := unsafe { store.get() }
 if state.enabled == enabled { return }
 state.enabled = enabled
 on_enabled_changed(store, host)!
}
pub fn on_enabled_changed(store &arc.Arc[ReplStore], host &Host) ! {
 if !store.get().enabled { host.hide_namespace(namespace)!; return }
 host.show_namespace(namespace)!
 host.notify(store)!
}
pub fn mark_ipykernel_installed(store &arc.Arc[ReplStore], spec &KernelSpecification, host &Host) ! {
 mut state := unsafe { store.get() }
 for key in state.by_worktree.keys() {
  for i in 0 .. state.by_worktree[key].values.len {
   if state.by_worktree[key].values[i].same_python_environment(spec) {
    state.by_worktree[key].values[i].installed = true
   }
  }
 }
 host.notify(store)!
}
pub fn (mut store ReplStore) set_active_kernelspec(worktree_id u64, spec KernelSpecification) {
 if worktree_id in store.selected { store.selected[worktree_id].drop(); store.selected.delete(worktree_id) }
 store.selected[worktree_id] = spec
}
pub fn (store &'a ReplStore) active_python_toolchain_path['a](worktree_id u64) ?&'a string {
 if worktree_id !in store.active_python { return none }
 return unsafe { &store.active_python[worktree_id] }
}
pub fn (store &'a ReplStore) selected_kernel['a](worktree_id u64) ?&'a KernelSpecification {
 if worktree_id !in store.selected { return none }
 return unsafe { &store.selected[worktree_id] }
}
pub fn (store &ReplStore) is_recommended_kernel(worktree_id u64, spec &KernelSpecification) bool {
 if active := store.active_python_toolchain_path(worktree_id) { return spec.data.get().path == *active }
 return false
}

struct SelectKernel['a] implements Drop {
 language &'a Language
 has_recommended bool
 recommended_path string
 python_only bool
 has_legacy_name bool
 legacy_name string
mut:
 closed bool
 result []KernelSpecification
}
fn (mut visitor SelectKernel['a]) drop['a]() {
 if visitor.closed { return }
 visitor.closed = true
 for visitor.result.len > 0 { mut result := visitor.result.pop(); result.drop() }
 unsafe { visitor.result.free(); visitor.recommended_path.free(); visitor.legacy_name.free() }
}
fn (mut visitor SelectKernel['a]) visit['a](spec &KernelSpecification) bool {
 data := spec.data.get()
 if visitor.has_legacy_name {
  if data.kind != .jupyter || data.name.to_lower() != visitor.legacy_name.to_lower() { return true }
 } else {
  if !spec.has_ipykernel() || !visitor.language.matches_kernel_language(data.language.clone()) { return true }
  if visitor.python_only && data.kind != .python_env { return true }
  if visitor.has_recommended && data.path != visitor.recommended_path { return true }
 }
 visitor.result << spec.clone()
 return false
}
pub fn (store &ReplStore) active_kernelspec(worktree_id u64, language ?arc.Arc[Language], host &Host) ?KernelSpecification {
 mut owned_language := language or {
  if selected := store.selected_kernel(worktree_id) { return selected.clone() }
  return none
 }
 defer { owned_language.drop() }
 if selected := store.selected_kernel(worktree_id) { return selected.clone() }
 value := owned_language.get()
 // Prefer the recommended (active toolchain) kernel if it has ipykernel
 if path := store.active_python_toolchain_path(worktree_id) {
  mut recommended := SelectKernel{language: value, has_recommended: true, recommended_path: (*path).clone()}
  defer { recommended.drop() }
  store.kernel_specifications_for_worktree(worktree_id, mut recommended)
  if recommended.result.len > 0 { return recommended.result.pop() }
 }
 // Then try the first PythonEnv with ipykernel matching the language
 mut python := SelectKernel{language: value, python_only: true}
 defer { python.drop() }
 store.kernel_specifications_for_worktree(worktree_id, mut python)
 if python.result.len > 0 { return python.result.pop() }
 // Fall back to legacy name-based and language-based matching
 return store.kernelspec_legacy_by_lang_only(worktree_id, owned_language.clone(), host)
}
pub fn (store &ReplStore) kernelspec_legacy_by_lang_only(worktree_id u64, language arc.Arc[Language], host &Host) ?KernelSpecification {
 mut owned_language := language
 defer { owned_language.drop() }
 selections := host.kernel_selections() or { panic(err) }
 value := owned_language.get()
 if name := selections[value.code_fence_block_name()] {
  mut named := SelectKernel{language: value, has_legacy_name: true, legacy_name: name.clone()}
  defer { named.drop() }
  store.kernel_specifications_for_worktree(worktree_id, mut named)
  if named.result.len > 0 { return named.result.pop() }
 }
 mut matching := SelectKernel{language: value}
 defer { matching.drop() }
 store.kernel_specifications_for_worktree(worktree_id, mut matching)
 if matching.result.len > 0 { return matching.result.pop() }
 return none
}
pub fn (store &'a ReplStore) get_session['a](entity_id u64) ?&'a arc.Arc[Session] {
 if entity_id !in store.session_map { return none }
 return unsafe { &store.session_map[entity_id] }
}
pub fn (mut store ReplStore) insert_session(entity_id u64, session arc.Arc[Session]) {
 store.remove_session(entity_id)
 store.session_map[entity_id] = session
}
pub fn (mut store ReplStore) remove_session(entity_id u64) {
 if entity_id !in store.session_map { return }
 store.session_map[entity_id].drop()
 store.session_map.delete(entity_id)
}
pub fn (mut store ReplStore) shutdown_all_sessions() {
 for key in store.session_map.keys() {
  mut session := unsafe { store.session_map[key].get() }
  old_state := session.state
  session.state = .shutdown
  for session.resources.len > 0 {
   mut resource := session.resources.pop()
   if old_state == .running { resource.kill() }
   resource.close()
   drop_owned(resource)
  }
 }
 for key in store.session_map.keys() { store.remove_session(key) }
}

pub struct SettingsChanged implements Drop { store arc.Weak[ReplStore] }
pub fn (mut callback SettingsChanged) drop() { callback.store.drop() }
pub fn (callback &SettingsChanged) invoke(host &Host) !bool {
 mut store := callback.store.upgrade() or { return false }
 defer { store.drop() }
 set_enabled(&store, host.jupyter_enabled()!, host)!
 return true
}
pub struct Quit implements Drop { store arc.Weak[ReplStore] }
pub fn (mut callback Quit) drop() { callback.store.drop() }
pub fn (callback &Quit) invoke() bool {
 mut store := callback.store.upgrade() or { return false }
 defer { store.drop() }
 mut state := unsafe { store.get() }
 state.shutdown_all_sessions()
 return true
}
