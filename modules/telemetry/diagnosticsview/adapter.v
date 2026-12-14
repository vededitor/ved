// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit compileable placeholders for untranslated external modules.
// Override these methods in a native host; no source-local behavior lives here.
module diagnosticsview

import modules.project.lsplogstore as native

pub struct Adapter {}

pub fn (mut adapter Adapter) install_renderer() {
	panic('unlinked diagnosticsview host: install_renderer')
}

pub fn (mut adapter Adapter) observe_new(kind string) {
	panic('unlinked diagnosticsview host: observe_new')
}

pub fn (mut adapter Adapter) register_action(action Action) {
	panic('unlinked diagnosticsview host: register_action')
}

pub fn (mut adapter Adapter) create(kind CreateKind, owners []native.Entity, options CreateOptions) native.Entity {
	panic('unlinked diagnosticsview host: create')
}

pub fn (mut adapter Adapter) bind(binding Binding) native.Entity {
	panic('unlinked diagnosticsview host: bind')
}

pub fn (mut adapter Adapter) detach(token native.Entity) {
	panic('unlinked diagnosticsview host: detach')
}

pub fn (mut adapter Adapter) project_state(project &native.Entity) ProjectState {
	panic('unlinked diagnosticsview host: project_state')
}

pub fn (mut adapter Adapter) editor_state(editor &native.Entity, multibuffer &native.Entity, focus &native.Entity) EditorState {
	panic('unlinked diagnosticsview host: editor_state')
}

pub fn (mut adapter Adapter) buffer_for_id(multibuffer &native.Entity, id u64) ?native.Entity {
	panic('unlinked diagnosticsview host: buffer_for_id')
}

pub fn (mut adapter Adapter) buffer_dirty(buffer &native.Entity) bool {
	panic('unlinked diagnosticsview host: buffer_dirty')
}

pub fn (mut adapter Adapter) buffer_snapshot(buffer &native.Entity) BufferSnapshot {
	panic('unlinked diagnosticsview host: buffer_snapshot')
}

pub fn (mut adapter Adapter) path_key(buffer &native.Entity) ProjectPath {
	panic('unlinked diagnosticsview host: path_key')
}

pub fn (mut adapter Adapter) clip_point(snapshot &BufferSnapshot, point Point, bias Bias) Point {
	panic('unlinked diagnosticsview host: clip_point')
}

pub fn (mut adapter Adapter) outline_range(snapshot &BufferSnapshot, range PointRange) ?PointRange {
	panic('unlinked diagnosticsview host: outline_range')
}

pub fn (mut adapter Adapter) syntax_ancestor(snapshot &BufferSnapshot, range PointRange) ?u64 {
	panic('unlinked diagnosticsview host: syntax_ancestor')
}

pub fn (mut adapter Adapter) syntax_node(snapshot &BufferSnapshot, id u64) SyntaxNode {
	panic('unlinked diagnosticsview host: syntax_node')
}

pub fn (mut adapter Adapter) line_indent(snapshot &BufferSnapshot, row u32) LineIndent {
	panic('unlinked diagnosticsview host: line_indent')
}

pub fn (mut adapter Adapter) tab_size(snapshot &BufferSnapshot, point Point) u32 {
	panic('unlinked diagnosticsview host: tab_size')
}

pub fn (mut adapter Adapter) row_count(snapshot &BufferSnapshot) u32 {
	panic('unlinked diagnosticsview host: row_count')
}

pub fn (mut adapter Adapter) anchor(snapshot &BufferSnapshot, point Point, bias Bias) Anchor {
	panic('unlinked diagnosticsview host: anchor')
}

pub fn (mut adapter Adapter) point(snapshot &BufferSnapshot, anchor Anchor) Point {
	panic('unlinked diagnosticsview host: point')
}

pub fn (mut adapter Adapter) offset(snapshot &BufferSnapshot, anchor Anchor) u64 {
	panic('unlinked diagnosticsview host: offset')
}

pub fn (mut adapter Adapter) diagnostic_blocks(entries []PointDiagnosticEntry, snapshot &BufferSnapshot, toolbar Toolbar, project &native.Entity) []DiagnosticBlock {
	panic('unlinked diagnosticsview host: diagnostic_blocks')
}

pub fn (mut adapter Adapter) context_lines() u32 {
	panic('unlinked diagnosticsview host: context_lines')
}

pub fn (mut adapter Adapter) remove_blocks(editor &native.Entity, ids []u64) {
	panic('unlinked diagnosticsview host: remove_blocks')
}

pub fn (mut adapter Adapter) set_excerpt_ranges(multibuffer &native.Entity, path ProjectPath, buffer native.Entity, snapshot &BufferSnapshot, ranges []PointExcerptRange) {
	panic('unlinked diagnosticsview host: set_excerpt_ranges')
}

pub fn (mut adapter Adapter) anchor_in_multibuffer(multibuffer &native.Entity, anchor Anchor) ?MultiAnchor {
	panic('unlinked diagnosticsview host: anchor_in_multibuffer')
}

pub fn (mut adapter Adapter) insert_blocks(editor &native.Entity, blocks []EditorBlock) []u64 {
	panic('unlinked diagnosticsview host: insert_blocks')
}

pub fn (mut adapter Adapter) command(editor &native.Entity, command EditorCommand) CommandResult {
	panic('unlinked diagnosticsview host: command')
}

pub fn (mut adapter Adapter) spawn(work Work) native.Entity {
	panic('unlinked diagnosticsview host: spawn')
}

pub fn (mut adapter Adapter) timer(milliseconds u64) native.Entity {
	panic('unlinked diagnosticsview host: timer')
}

pub fn (mut adapter Adapter) open_buffer(project &native.Entity, path ProjectPath) native.Entity {
	panic('unlinked diagnosticsview host: open_buffer')
}

pub fn (mut adapter Adapter) poll_native(request &native.Entity) NativePoll {
	panic('unlinked diagnosticsview host: poll_native')
}

pub fn (mut adapter Adapter) global_warnings() ?bool {
	panic('unlinked diagnosticsview host: global_warnings')
}

pub fn (mut adapter Adapter) set_global_warnings(value bool) {
	panic('unlinked diagnosticsview host: set_global_warnings')
}

pub fn (mut adapter Adapter) workspace_state(workspace &native.Entity) WorkspaceState {
	panic('unlinked diagnosticsview host: workspace_state')
}

pub fn (mut adapter Adapter) activate_item(workspace &native.Entity, item native.Entity, focus bool, activate bool) {
	panic('unlinked diagnosticsview host: activate_item')
}

pub fn (mut adapter Adapter) add_view(workspace &native.Entity, identity native.Entity, view DiagnosticsView) {
	panic('unlinked diagnosticsview host: add_view')
}

pub fn (mut adapter Adapter) item_events(event &EditorEvent) []ItemEvent {
	panic('unlinked diagnosticsview host: item_events')
}

pub fn (mut adapter Adapter) project_items(editor &native.Entity) []native.Entity {
	panic('unlinked diagnosticsview host: project_items')
}

pub fn (mut adapter Adapter) active_project_path(editor &native.Entity) ?ProjectPath {
	panic('unlinked diagnosticsview host: active_project_path')
}

pub fn (mut adapter Adapter) emit(event EditorEvent) {
	panic('unlinked diagnosticsview host: emit')
}

pub fn (mut adapter Adapter) notify() { panic('unlinked diagnosticsview host: notify') }

pub fn (mut adapter Adapter) log_error(message string) {
	panic('unlinked diagnosticsview host: log_error')
}

pub fn (mut adapter Adapter) log_info(message string) {
	panic('unlinked diagnosticsview host: log_info')
}

pub fn (mut adapter Adapter) log_debug(message string) {
	panic('unlinked diagnosticsview host: log_debug')
}
