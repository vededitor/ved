// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogview

import modules.project.lsplogstore
import sync.arc

// Buildable native-service placeholder. Real integrations override every used
// operation; an unconnected service fails explicitly instead of inventing data.
pub struct PlaceholderHost {}

pub fn (host &PlaceholderHost) release() {}

pub fn (host &PlaceholderHost) new_identity(kind string) lsplogstore.Entity {
	panic('lsplogview.Host.new_identity is not connected')
}

pub fn (host &PlaceholderHost) project_info(project &lsplogstore.Entity) ProjectInfo {
	panic('lsplogview.Host.project_info is not connected')
}

pub fn (host &PlaceholderHost) project_for_workspace(workspace &lsplogstore.Entity) lsplogstore.Entity {
	panic('lsplogview.Host.project_for_workspace is not connected')
}

pub fn (host &PlaceholderHost) servers(store &lsplogstore.Entity) []ServerSnapshot {
	panic('lsplogview.Host.servers is not connected')
}

pub fn (host &PlaceholderHost) server_generation(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?u64 {
	panic('lsplogview.Host.server_generation is not connected')
}

pub fn (host &PlaceholderHost) logs(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.LogMessage {
	panic('lsplogview.Host.logs is not connected')
}

pub fn (host &PlaceholderHost) traces(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.TraceMessage {
	panic('lsplogview.Host.traces is not connected')
}

pub fn (host &PlaceholderHost) rpc(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.RpcMessage {
	panic('lsplogview.Host.rpc is not connected')
}

pub fn (host &PlaceholderHost) retain_stream(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) ?u64 {
	panic('lsplogview.Host.retain_stream is not connected')
}

pub fn (host &PlaceholderHost) release_stream(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) {
	panic('lsplogview.Host.release_stream is not connected')
}

pub fn (host &PlaceholderHost) set_log_level(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, level lsplogstore.MessageType) {
	panic('lsplogview.Host.set_log_level is not connected')
}

pub fn (host &PlaceholderHost) set_trace_level(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, level lsplogstore.TraceValue) {
	panic('lsplogview.Host.set_trace_level is not connected')
}

pub fn (host &PlaceholderHost) server_for_key(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?lsplogstore.Entity {
	panic('lsplogview.Host.server_for_key is not connected')
}

pub fn (host &PlaceholderHost) server_for_id(project &lsplogstore.Entity, server_id u64) ?lsplogstore.Entity {
	panic('lsplogview.Host.server_for_id is not connected')
}

pub fn (host &PlaceholderHost) server_details(server &lsplogstore.Entity) ServerInfo {
	panic('lsplogview.Host.server_details is not connected')
}

pub fn (host &PlaceholderHost) cached_server_details(project &lsplogstore.Entity, server_id u64) ?ServerInfo {
	panic('lsplogview.Host.cached_server_details is not connected')
}

pub fn (host &PlaceholderHost) notify_set_trace(server &lsplogstore.Entity, level lsplogstore.TraceValue) ! {
	panic('lsplogview.Host.notify_set_trace is not connected')
}

pub fn (host &PlaceholderHost) copilot_server(project &lsplogstore.Entity) ?lsplogstore.Entity {
	panic('lsplogview.Host.copilot_server is not connected')
}

pub fn (host &PlaceholderHost) sync_copilot(store &lsplogstore.Entity, project &lsplogstore.WeakEntity, server ?lsplogstore.Entity) {
	panic('lsplogview.Host.sync_copilot is not connected')
}

pub fn (host &PlaceholderHost) new_editor(config EditorConfig) lsplogstore.Entity {
	panic('lsplogview.Host.new_editor is not connected')
}

pub fn (host &PlaceholderHost) observe(observer lsplogstore.WeakEntity, observed &lsplogstore.Entity, kind SubscriptionKind) lsplogstore.Entity {
	panic('lsplogview.Host.observe is not connected')
}

pub fn (host &PlaceholderHost) editor_snapshot(editor &lsplogstore.Entity) EditorSnapshot {
	panic('lsplogview.Host.editor_snapshot is not connected')
}

pub fn (host &PlaceholderHost) set_editor_read_only(editor &lsplogstore.Entity, enabled bool) {
	panic('lsplogview.Host.set_editor_read_only is not connected')
}

pub fn (host &PlaceholderHost) insert_editor(editor &lsplogstore.Entity, offset int, text string) {
	panic('lsplogview.Host.insert_editor is not connected')
}

pub fn (host &PlaceholderHost) fold_editor(editor &lsplogstore.Entity, range TextRange, inclusive bool) {
	panic('lsplogview.Host.fold_editor is not connected')
}

pub fn (host &PlaceholderHost) autoscroll_bottom(editor &lsplogstore.Entity) {
	panic('lsplogview.Host.autoscroll_bottom is not connected')
}

pub fn (host &PlaceholderHost) set_editor_text(editor &lsplogstore.Entity, text string, move_to_end bool) {
	panic('lsplogview.Host.set_editor_text is not connected')
}

pub fn (host &PlaceholderHost) set_json_language(editor lsplogstore.Entity, project lsplogstore.Entity) {
	panic('lsplogview.Host.set_json_language is not connected')
}

pub fn (host &PlaceholderHost) focus_editor(editor &lsplogstore.Entity) {
	panic('lsplogview.Host.focus_editor is not connected')
}

pub fn (host &PlaceholderHost) focus_handle(handle &lsplogstore.Entity) {
	panic('lsplogview.Host.focus_handle is not connected')
}

pub fn (host &PlaceholderHost) notify(identity &lsplogstore.Entity) {
	panic('lsplogview.Host.notify is not connected')
}

pub fn (host &PlaceholderHost) emit(identity &lsplogstore.Entity, event EditorEvent, search bool) {
	panic('lsplogview.Host.emit is not connected')
}

pub fn (host &PlaceholderHost) editor_item_events(event &EditorEvent) []EditorEvent {
	panic('lsplogview.Host.editor_item_events is not connected')
}

pub fn (host &PlaceholderHost) render_editor(editor &lsplogstore.Entity) Element {
	panic('lsplogview.Host.render_editor is not connected')
}

pub fn (host &PlaceholderHost) clear_matches(editor &lsplogstore.Entity) {
	panic('lsplogview.Host.clear_matches is not connected')
}

pub fn (host &PlaceholderHost) update_matches(editor &lsplogstore.Entity, matches &[]TextRange, active ?int, token u64) {
	panic('lsplogview.Host.update_matches is not connected')
}

pub fn (host &PlaceholderHost) query_suggestion(editor &lsplogstore.Entity, seed ?bool) string {
	panic('lsplogview.Host.query_suggestion is not connected')
}

pub fn (host &PlaceholderHost) activate_match(editor &lsplogstore.Entity, index int, matches &[]TextRange, token u64) {
	panic('lsplogview.Host.activate_match is not connected')
}

pub fn (host &PlaceholderHost) select_matches(editor &lsplogstore.Entity, matches &[]TextRange, token u64) {
	panic('lsplogview.Host.select_matches is not connected')
}

pub fn (host &PlaceholderHost) find_matches(editor &lsplogstore.Entity, query arc.Arc[SearchQuery]) lsplogstore.Entity {
	panic('lsplogview.Host.find_matches is not connected')
}

pub fn (host &PlaceholderHost) active_match_index(editor &lsplogstore.Entity, direction Direction, matches &[]TextRange, token u64) ?int {
	panic('lsplogview.Host.active_match_index is not connected')
}

pub fn (host &PlaceholderHost) spawn_open(request OpenRequest) {
	panic('lsplogview.Host.spawn_open is not connected')
}

pub fn (host &PlaceholderHost) open_tool(request ToolRequest) {
	panic('lsplogview.Host.open_tool is not connected')
}

pub fn (host &PlaceholderHost) init_log_store(headless bool) lsplogstore.Entity {
	panic('lsplogview.Host.init_log_store is not connected')
}

pub fn (host &PlaceholderHost) observe_workspaces(handler InitHandler) {
	panic('lsplogview.Host.observe_workspaces is not connected')
}

pub fn (host &PlaceholderHost) add_project(store &lsplogstore.Entity, project &lsplogstore.Entity) {
	panic('lsplogview.Host.add_project is not connected')
}

pub fn (host &PlaceholderHost) register_open(workspace &lsplogstore.Entity, handler WorkspaceOpenHandler) {
	panic('lsplogview.Host.register_open is not connected')
}
