// SPDX-License-Identifier: GPL-3.0-or-later
// Compileable placeholders for untranslated external modules.
module diffmultibuffer

import modules.project.lsplogstore as native

pub struct Adapter {}

pub fn (mut adapter Adapter) create_focus() native.Entity {
	panic('unlinked diffmultibuffer host: create_focus')
}

pub fn (mut adapter Adapter) create_multibuffer(capability Capability) native.Entity {
	panic('unlinked diffmultibuffer host: create_multibuffer')
}

pub fn (mut adapter Adapter) expand_all_hunks(buffer &native.Entity) {
	panic('unlinked diffmultibuffer host: expand_all_hunks')
}

pub fn (mut adapter Adapter) editor_style() string {
	panic('unlinked diffmultibuffer host: editor_style')
}

pub fn (mut adapter Adapter) create_editor(style string, buffer native.Entity, project native.Entity, workspace native.Entity) native.Entity {
	panic('unlinked diffmultibuffer host: create_editor')
}

pub fn (mut adapter Adapter) configure(editor &native.Entity, configuration native.Entity) {
	panic('unlinked diffmultibuffer host: configure')
}

pub fn (mut adapter Adapter) show_review_button(editor &native.Entity, show bool) {
	panic('unlinked diffmultibuffer host: show_review_button')
}

pub fn (mut adapter Adapter) primary_editor(editor &native.Entity) native.Entity {
	panic('unlinked diffmultibuffer host: primary_editor')
}

pub fn (mut adapter Adapter) bind(binding Binding) native.Entity {
	panic('unlinked diffmultibuffer host: bind')
}

pub fn (mut adapter Adapter) bind_buffer(binding BufferBinding) native.Entity {
	panic('unlinked diffmultibuffer host: bind_buffer')
}

pub fn (mut adapter Adapter) join_subscriptions(subscriptions []native.Entity) native.Entity {
	panic('unlinked diffmultibuffer host: join_subscriptions')
}

pub fn (mut adapter Adapter) detach(subscription native.Entity) {
	panic('unlinked diffmultibuffer host: detach')
}

pub fn (mut adapter Adapter) settings() Settings {
	panic('unlinked diffmultibuffer host: settings')
}

pub fn (mut adapter Adapter) spawn(work Work) native.Entity {
	panic('unlinked diffmultibuffer host: spawn')
}

pub fn (mut adapter Adapter) diff_base(branch &native.Entity) DiffBaseView {
	panic('unlinked diffmultibuffer host: diff_base')
}

pub fn (mut adapter Adapter) repository(branch &native.Entity) ?native.Entity {
	panic('unlinked diffmultibuffer host: repository')
}

pub fn (mut adapter Adapter) set_repository(branch &native.Entity, repo []native.Entity) {
	panic('unlinked diffmultibuffer host: set_repository')
}

pub fn (mut adapter Adapter) buffer_state(buffer &native.Entity) BufferState {
	panic('unlinked diffmultibuffer host: buffer_state')
}

pub fn (mut adapter Adapter) project_to_repo(repo &native.Entity, path &ProjectPath) ?string {
	panic('unlinked diffmultibuffer host: project_to_repo')
}

pub fn (mut adapter Adapter) status_for_path(repo &native.Entity, path &string) ?FileStatus {
	panic('unlinked diffmultibuffer host: status_for_path')
}

pub fn (mut adapter Adapter) had_conflict(repo &native.Entity, path &string) bool {
	panic('unlinked diffmultibuffer host: had_conflict')
}

pub fn (mut adapter Adapter) location(buffer &native.Entity, path &PathKey) ?MultiAnchor {
	panic('unlinked diffmultibuffer host: location')
}

pub fn (mut adapter Adapter) select(editor &native.Entity, ranges []MultiRange, effect ScrollEffect) {
	panic('unlinked diffmultibuffer host: select')
}

pub fn (mut adapter Adapter) autoscroll_fit(editor &native.Entity) {
	panic('unlinked diffmultibuffer host: autoscroll_fit')
}

pub fn (mut adapter Adapter) selections(editor &native.Entity, side Side) SelectionState {
	panic('unlinked diffmultibuffer host: selections')
}

pub fn (mut adapter Adapter) editor_buffer(editor &native.Entity, side Side) native.Entity {
	panic('unlinked diffmultibuffer host: editor_buffer')
}

pub fn (mut adapter Adapter) snapshot(buffer &native.Entity) Snapshot {
	panic('unlinked diffmultibuffer host: snapshot')
}

pub fn (mut adapter Adapter) excerpt_containing(snapshot &Snapshot, range MultiRange) ?TextRange {
	panic('unlinked diffmultibuffer host: excerpt_containing')
}

pub fn (mut adapter Adapter) anchor_in_buffer(snapshot &Snapshot, anchor TextAnchor) ?MultiAnchor {
	panic('unlinked diffmultibuffer host: anchor_in_buffer')
}

pub fn (mut adapter Adapter) anchor_to_buffer(snapshot &Snapshot, anchor MultiAnchor) ?TextAnchor {
	panic('unlinked diffmultibuffer host: anchor_to_buffer')
}

pub fn (mut adapter Adapter) path_for_buffer(snapshot &Snapshot, id u64) ?PathKey {
	panic('unlinked diffmultibuffer host: path_for_buffer')
}

pub fn (mut adapter Adapter) buffer_for_id(buffer &native.Entity, id u64) ?native.Entity {
	panic('unlinked diffmultibuffer host: buffer_for_id')
}

pub fn (mut adapter Adapter) file_path(buffer &native.Entity) ?ProjectPath {
	panic('unlinked diffmultibuffer host: file_path')
}

pub fn (mut adapter Adapter) stage_hunks(editor &native.Entity, stage bool, ranges []MultiRange) {
	panic('unlinked diffmultibuffer host: stage_hunks')
}

pub fn (mut adapter Adapter) restore_hunks(editor &native.Entity, ranges []MultiRange) []native.Entity {
	panic('unlinked diffmultibuffer host: restore_hunks')
}

pub fn (mut adapter Adapter) apply_restore(editor &native.Entity, hunks []native.Entity) {
	panic('unlinked diffmultibuffer host: apply_restore')
}

pub fn (mut adapter Adapter) go_to_hunk(editor &native.Entity) {
	panic('unlinked diffmultibuffer host: go_to_hunk')
}

pub fn (mut adapter Adapter) focus_state(editor &native.Entity, focus &native.Entity) FocusState {
	panic('unlinked diffmultibuffer host: focus_state')
}

pub fn (mut adapter Adapter) emit(event EditorEvent) {
	panic('unlinked diffmultibuffer host: emit')
}

pub fn (mut adapter Adapter) select_git_panel_entry(workspace &native.Entity, path ProjectPath) {
	panic('unlinked diffmultibuffer host: select_git_panel_entry')
}

pub fn (mut adapter Adapter) focus_handle(handle &native.Entity) {
	panic('unlinked diffmultibuffer host: focus_handle')
}

pub fn (mut adapter Adapter) editor_focus(editor &native.Entity) native.Entity {
	panic('unlinked diffmultibuffer host: editor_focus')
}

pub fn (mut adapter Adapter) buffer_snapshot(buffer &native.Entity) BufferSnapshot {
	panic('unlinked diffmultibuffer host: buffer_snapshot')
}

pub fn (mut adapter Adapter) diff_ranges(diff &native.Entity, snapshot &BufferSnapshot) []PointRange {
	panic('unlinked diffmultibuffer host: diff_ranges')
}

pub fn (mut adapter Adapter) conflict_ranges(conflicts &native.Entity, snapshot &BufferSnapshot) []PointRange {
	panic('unlinked diffmultibuffer host: conflict_ranges')
}

pub fn (mut adapter Adapter) context_lines() u32 {
	panic('unlinked diffmultibuffer host: context_lines')
}

pub fn (mut adapter Adapter) update_excerpts(editor &native.Entity, path PathKey, buffer native.Entity, ranges []PointRange, context_lines u32, diff native.Entity) bool {
	panic('unlinked diffmultibuffer host: update_excerpts')
}

pub fn (mut adapter Adapter) conflict_ranges_updated(editor &native.Entity, conflicts native.Entity) {
	panic('unlinked diffmultibuffer host: conflict_ranges_updated')
}

pub fn (mut adapter Adapter) remove_conflict_buffers(editor &native.Entity, ids []u64) {
	panic('unlinked diffmultibuffer host: remove_conflict_buffers')
}

pub fn (mut adapter Adapter) remove_excerpts(editor &native.Entity, path PathKey) {
	panic('unlinked diffmultibuffer host: remove_excerpts')
}

pub fn (mut adapter Adapter) remote_id(buffer &native.Entity) u64 {
	panic('unlinked diffmultibuffer host: remote_id')
}

pub fn (mut adapter Adapter) load_buffers(branch &native.Entity) LoadBatch {
	panic('unlinked diffmultibuffer host: load_buffers')
}

pub fn (mut adapter Adapter) poll_load(load &native.Entity) LoadPoll {
	panic('unlinked diffmultibuffer host: poll_load')
}

pub fn (mut adapter Adapter) yield_now() native.Entity {
	panic('unlinked diffmultibuffer host: yield_now')
}

pub fn (mut adapter Adapter) poll_yield(task &native.Entity) PollState {
	panic('unlinked diffmultibuffer host: poll_yield')
}

pub fn (mut adapter Adapter) window_available() bool {
	panic('unlinked diffmultibuffer host: window_available')
}

pub fn (mut adapter Adapter) fold_buffers(editor &native.Entity, ids []u64) {
	panic('unlinked diffmultibuffer host: fold_buffers')
}

pub fn (mut adapter Adapter) notify() {
	panic('unlinked diffmultibuffer host: notify')
}

pub fn (mut adapter Adapter) log_error(message string) {
	panic('unlinked diffmultibuffer host: log_error')
}

pub fn (mut adapter Adapter) added_to_workspace(editor &native.Entity, workspace &native.Entity) {
	panic('unlinked diffmultibuffer host: added_to_workspace')
}

pub fn (mut adapter Adapter) deactivate(editor &native.Entity) {
	panic('unlinked diffmultibuffer host: deactivate')
}

pub fn (mut adapter Adapter) navigate(editor &native.Entity, data native.Entity) bool {
	panic('unlinked diffmultibuffer host: navigate')
}

pub fn (mut adapter Adapter) set_nav_history(editor &native.Entity, history native.Entity) {
	panic('unlinked diffmultibuffer host: set_nav_history')
}

pub fn (mut adapter Adapter) project_items(editor &native.Entity) []ProjectItem {
	panic('unlinked diffmultibuffer host: project_items')
}

pub fn (mut adapter Adapter) save(editor &native.Entity, options SaveOptions, project native.Entity) native.Entity {
	panic('unlinked diffmultibuffer host: save')
}

pub fn (mut adapter Adapter) reload(editor &native.Entity, project native.Entity) native.Entity {
	panic('unlinked diffmultibuffer host: reload')
}

pub fn (mut adapter Adapter) base_loading(branch &native.Entity) bool {
	panic('unlinked diffmultibuffer host: base_loading')
}

pub fn (mut adapter Adapter) task_ready(task &native.Entity) bool {
	panic('unlinked diffmultibuffer host: task_ready')
}

pub fn (mut adapter Adapter) remote_button(workspace &native.Entity) ?RenderPlan {
	panic('unlinked diffmultibuffer host: remote_button')
}

pub fn (mut adapter Adapter) close_keybinding(focus &native.Entity) string {
	panic('unlinked diffmultibuffer host: close_keybinding')
}

pub fn (mut adapter Adapter) dispatch_close() {
	panic('unlinked diffmultibuffer host: dispatch_close')
}
