// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/toolchain_selector/src/active_toolchain.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module activetoolchain

import sync.arc

pub struct Toolchain implements IClone { pub: name string path string }
pub struct WorkspaceIdentity { pub: id u64 }
pub struct BufferIdentity { pub: id u64 }
pub enum ToolchainScope { global project directory }
pub struct ScopedToolchains { pub: scope ToolchainScope toolchains []Toolchain }
pub struct Toolchains { pub: toolchains []Toolchain root_path string user_toolchains []ScopedToolchains }
pub struct Metadata { pub: term string }
pub struct RootPath { pub: path ?string }
pub struct BufferFile { pub: worktree_id u64 parent ?string }
pub struct Subscription implements Owned, Drop {
 release fn (u64) = empty_release
mut:
 id u64
}
fn empty_release(_ u64) {}
pub fn subscription(id u64, release fn (u64)) Subscription { return Subscription{id:id,release:release} }
pub fn (mut s Subscription) drop() { if s.id != 0 { s.release(s.id); s.id=0 } }
pub struct ActiveBuffer {
pub:
 worktree_id u64
 buffer arc.Weak[BufferIdentity]
 subscription Subscription
}
pub struct TrackerTask {
pub:
 generation u64
 workspace arc.Weak[WorkspaceIdentity]
 buffer ?arc.Weak[BufferIdentity]
}
pub struct TrackerResult { pub: generation u64 term ?string toolchain ?Toolchain }
pub struct ActiveToolchain implements Drop {
pub:
 workspace arc.Weak[WorkspaceIdentity]
mut:
 active_toolchain ?Toolchain
 term string = 'Toolchain'
 active_buffer []ActiveBuffer
 generation u64
 update_task ?TrackerTask
}
// Native service calls are typed and borrowed. The UI2 host schedules tasks,
// delivers store/language-change events, and performs native entity lookups.
pub interface Host {
mut:
 subscribe_store(workspace_id u64)
 active_editor(workspace_id u64) ?u64
 editor_buffer(editor_id u64) ?arc.Arc[BufferIdentity]
 buffer_file(buffer_id u64) ?BufferFile
 subscribe_language_changed(buffer_id u64) Subscription
 buffer_language(buffer_id u64) ?string
 toolchain_metadata(workspace_id u64, language &string) ?Metadata
 database_id(workspace_id u64) ?u64
 selected_toolchain(workspace_id u64, worktree_id u64, path &string, language &string) ?Toolchain
 available_toolchains(workspace_id u64, worktree_id u64, path &string, language &string) ?Toolchains
 worktree_root(workspace_id u64, worktree_id u64) !RootPath
 save_toolchain(database_id u64, root ?string, relative &string, toolchain &Toolchain) !
 activate_toolchain(workspace_id u64, worktree_id u64, relative &string, toolchain &Toolchain)
 toggle_selector(workspace_id u64)
 notify()
}
pub fn new(workspace arc.Weak[WorkspaceIdentity], mut host Host) ActiveToolchain {
 if value := workspace.upgrade() { host.subscribe_store(value.get().id) }
 mut result := ActiveToolchain{workspace:workspace}
 result.spawn_tracker_task()
 return result
}
fn (mut active ActiveToolchain) release_buffer() {
 for active.active_buffer.len > 0 {
  mut value := active.active_buffer.pop()
  value.subscription.drop()
 }
}
pub fn (mut active ActiveToolchain) drop() { active.release_buffer() }
pub fn (mut active ActiveToolchain) spawn_tracker_task() {
 active.generation++
 mut buffer := ?arc.Weak[BufferIdentity](none)
 if active.active_buffer.len > 0 { buffer = active.active_buffer[0].buffer.clone() }
 active.update_task = TrackerTask{generation:active.generation, workspace:active.workspace.clone(), buffer:buffer}
}
pub fn (active &ActiveToolchain) pending_task() ?TrackerTask {
 task := active.update_task or { return none }
 mut buffer := ?arc.Weak[BufferIdentity](none)
 if weak := task.buffer { buffer = weak.clone() }
 return TrackerTask{generation:task.generation,workspace:task.workspace.clone(),buffer:buffer}
}
pub fn (mut active ActiveToolchain) update_lister(editor_id u64, mut host Host) {
 if buffer := host.editor_buffer(editor_id) {
  if file := host.buffer_file(buffer.get().id) {
   sub := host.subscribe_language_changed(buffer.get().id)
   active.release_buffer()
   active.active_buffer << ActiveBuffer{worktree_id:file.worktree_id, buffer:buffer.downgrade(), subscription:sub}
   active.spawn_tracker_task()
  }
 }
 host.notify()
}
pub fn (mut active ActiveToolchain) store_changed(mut host Host) {
 if workspace := active.workspace.upgrade() {
  if editor := host.active_editor(workspace.get().id) { active.update_lister(editor,mut host) }
 }
}
pub fn (mut active ActiveToolchain) language_changed() { active.spawn_tracker_task() }
pub fn (task &TrackerTask) run(mut host Host) TrackerResult {
 weak := task.buffer or { return TrackerResult{generation:task.generation} }
 buffer := weak.upgrade() or { return TrackerResult{generation:task.generation} }
 workspace := task.workspace.upgrade() or { return TrackerResult{generation:task.generation} }
 language := host.buffer_language(buffer.get().id) or { return TrackerResult{generation:task.generation} }
 metadata := host.toolchain_metadata(workspace.get().id,&language) or { return TrackerResult{generation:task.generation} }
 // Metadata is applied/notified before fetching a path or selecting a toolchain.
 file := host.buffer_file(buffer.get().id) or { return TrackerResult{generation:task.generation,term:metadata.term} }
 path := file.parent or { return TrackerResult{generation:task.generation,term:metadata.term} }
 chosen := active_toolchain(task.workspace.clone(), file.worktree_id, path, language, mut host)
 return TrackerResult{generation:task.generation,term:metadata.term,toolchain:chosen}
}
// Run the staged tracker while retaining its mutable UI owner. This entry point
// publishes metadata before querying/persisting the selected toolchain, keeping
// the original source's notification order even if the later service call fails.
pub fn (mut active ActiveToolchain) run_pending(mut host Host) bool {
 task := active.pending_task() or { return false }
 weak := task.buffer or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 buffer := weak.upgrade() or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 workspace := task.workspace.upgrade() or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 language := host.buffer_language(buffer.get().id) or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 metadata := host.toolchain_metadata(workspace.get().id,&language) or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 active.term=metadata.term
 host.notify()
 file := host.buffer_file(buffer.get().id) or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 path := file.parent or { return active.finish_tracker(TrackerResult{generation:task.generation},mut host) }
 chosen := active_toolchain(task.workspace.clone(),file.worktree_id,path,language,mut host)
 return active.finish_tracker(TrackerResult{generation:task.generation,toolchain:chosen},mut host)
}
pub fn (mut active ActiveToolchain) finish_tracker(result TrackerResult, mut host Host) bool {
 // Replacing the source Task cancels the previous request. A generation guard
 // prevents a late result from overwriting the current buffer's selection.
 if result.generation != active.generation { return false }
 if term := result.term { active.term=term; host.notify() }
 active.active_toolchain = result.toolchain
 active.update_task = none
 host.notify()
 return active.active_toolchain != none
}
pub fn active_toolchain(workspace arc.Weak[WorkspaceIdentity], worktree_id u64, path string, language string, mut host Host) ?Toolchain {
 owner := workspace.upgrade() or { return none }
 workspace_id := owner.get().id
 database_id := host.database_id(workspace_id) or { return none }
 if selected := host.selected_toolchain(workspace_id, worktree_id, &path, &language) { return selected }
 available := host.available_toolchains(workspace_id,worktree_id,&path,&language) or { return none }
 mut choice := ?Toolchain(none)
 // No selection exists: prefer a non-global user scope, then the detected list.
 for group in available.user_toolchains {
  // Ignore global toolchains for default selection; they are unlikely correct.
  if group.scope != .global && group.toolchains.len > 0 { choice=group.toolchains[0].clone();break }
 }
 if choice == none && available.toolchains.len > 0 { choice=available.toolchains[0].clone() }
 if value := choice {
  root := host.worktree_root(workspace_id,worktree_id) or { return none }
  host.save_toolchain(database_id,root.path,&available.root_path,&value) or { return none }
  host.activate_toolchain(workspace_id,worktree_id,&available.root_path,&value)
  return value
 }
 return none
}
pub struct Ui2Button { pub: hidden bool id string label string tooltip string label_size string tab_index int action string }
pub fn (active &ActiveToolchain) render() Ui2Button {
 value := active.active_toolchain or { return Ui2Button{hidden:true} }
 return Ui2Button{id:'change-toolchain',label:value.name.clone(),tooltip:'Select ${active.term}',label_size:'small',tab_index:0,action:'toggle_selector'}
}
pub fn (active &ActiveToolchain) click(mut host Host) {
 if workspace := active.workspace.upgrade() { host.toggle_selector(workspace.get().id) }
}
pub fn (mut active ActiveToolchain) set_active_pane_item(editor ?u64, mut host Host) {
 if value := editor { active.update_lister(value,mut host) }
 host.notify()
}
// The item appears only for active-buffer languages with toolchain support;
// there is no persistent status-item hide setting.
pub fn (active &ActiveToolchain) hide_setting() ?string { return none }

pub struct MissingHost {}
pub fn (mut _ MissingHost) subscribe_store(_ u64) {}
pub fn (mut _ MissingHost) active_editor(_ u64) ?u64 { return none }
pub fn (mut _ MissingHost) editor_buffer(_ u64) ?arc.Arc[BufferIdentity] { return none }
pub fn (mut _ MissingHost) buffer_file(_ u64) ?BufferFile { return none }
pub fn (mut _ MissingHost) subscribe_language_changed(_ u64) Subscription { return subscription(0,empty_release) }
pub fn (mut _ MissingHost) buffer_language(_ u64) ?string { return none }
pub fn (mut _ MissingHost) toolchain_metadata(_ u64, _ &string) ?Metadata { return none }
pub fn (mut _ MissingHost) database_id(_ u64) ?u64 { return none }
pub fn (mut _ MissingHost) selected_toolchain(_ u64, _ u64, _ &string, _ &string) ?Toolchain { return none }
pub fn (mut _ MissingHost) available_toolchains(_ u64, _ u64, _ &string, _ &string) ?Toolchains { return none }
pub fn (mut _ MissingHost) worktree_root(_ u64, _ u64) !RootPath { return error('worktree adapter is not attached') }
pub fn (mut _ MissingHost) save_toolchain(_ u64, _ ?string, _ &string, _ &Toolchain) ! { return error('toolchain database adapter is not attached') }
pub fn (mut _ MissingHost) activate_toolchain(_ u64, _ u64, _ &string, _ &Toolchain) {}
pub fn (mut _ MissingHost) toggle_selector(_ u64) {}
pub fn (mut _ MissingHost) notify() {}
