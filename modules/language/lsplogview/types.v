// SPDX-License-Identifier: GPL-3.0-or-later
// crates/language_tools/src/lsp_log_view.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module lsplogview

import modules.project.lsplogstore
import sync.arc

pub const rpc_messages = 'RPC Messages'
pub const server_logs = 'Server Logs'
pub const server_trace = 'Server Trace'
pub const server_info = 'Server Info'

/// Opens the language server protocol logs viewer.
pub struct OpenLanguageServerLogs {}

pub struct ProjectInfo {
pub:
	local     bool
	lsp_store lsplogstore.Entity @[required]
}

pub struct ServerSnapshot implements IClone {
pub:
	key           lsplogstore.LanguageServerLogKey @[required]
	generation    u64
	name          ?string
	worktree_root ?string
	log_level     lsplogstore.MessageType = .log
	trace_level   lsplogstore.TraceValue  = .off
}

pub struct ServerStatus implements IClone {
pub:
	name               string
	version            ?string
	readable_version   ?string
	binary_debug       ?string
	configuration_json ?string
	workspace_folders  []string
	process_id         ?u32
	// Native LanguageServerStatus starts with no language/worktree or pending work.
	language_name                  ?string
	worktree                       ?u64
	pending_work                   []string
	progress_tokens                []string
	has_pending_diagnostic_updates bool
}

pub struct ServerInfo implements IClone {
pub:
	id                u64
	capabilities_json string
	status            ServerStatus
}

pub struct LogMenuItem implements IClone {
pub:
	key_value          lsplogstore.LanguageServerLogKey @[required]
	server_name        string
	worktree_root_name string
	rpc_trace_enabled  bool
	selected_entry     lsplogstore.LogKind
	trace_level        lsplogstore.TraceValue
}

pub fn (item &LogMenuItem) key() lsplogstore.LanguageServerLogKey {
	return item.key_value.clone()
}

pub struct EnabledLogStreams {
pub:
	key        lsplogstore.LanguageServerLogKey @[required]
	generation u64
pub mut:
	kinds []lsplogstore.LogKind
}

pub enum SubscriptionKind {
	store_changed
	new_entry
	focused
	editor_event
	search_event
	toolbar_view_changed
}

pub struct EditorConfig {
pub:
	content                string
	move_to_end            bool
	multiline              bool = true
	hide_minimap           bool = true
	git_diff_gutter        bool
	runnables              bool
	bookmarks              bool
	breakpoints            bool
	read_only              bool = true
	edit_predictions       bool
	soft_wrap_editor_width bool = true
}

pub struct EditorSnapshot {
pub:
	text                string
	newest_cursor_start int
}

pub struct TextRange {
pub:
	start int
	end   int
}

pub struct SearchQuery {
pub:
	text           string
	case_sensitive bool
	whole_word     bool
	regex          bool
}

pub enum Direction {
	forward
	backward
}

pub enum ItemType {
	log_view
	editor
	other
}

pub enum ToolbarLocation {
	hidden
	primary_left
}

pub struct EditorEvent {
pub:
	kind    string
	payload string
}

pub struct SearchOptions {
pub:
	case            bool = true
	word            bool = true
	regex           bool = true
	find_in_results bool
	replacement     bool
	selection       bool
	select_all      bool = true
}

// The native context owns the actual App/window and implements interior mutation.
// Receivers are borrowed; returned snapshots are independent owned values. Entity
// and callback captures use the existing lsplogstore Arc/Weak handles.
pub interface Host {
	release()
	new_identity(kind string) lsplogstore.Entity
	project_info(project &lsplogstore.Entity) ProjectInfo
	project_for_workspace(workspace &lsplogstore.Entity) lsplogstore.Entity
	servers(store &lsplogstore.Entity) []ServerSnapshot
	server_generation(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?u64
	logs(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.LogMessage
	traces(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.TraceMessage
	rpc(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.RpcMessage
	retain_stream(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) ?u64
	release_stream(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind)
	set_log_level(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, level lsplogstore.MessageType)
	set_trace_level(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, level lsplogstore.TraceValue)
	server_for_key(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?lsplogstore.Entity
	server_for_id(project &lsplogstore.Entity, server_id u64) ?lsplogstore.Entity
	server_details(server &lsplogstore.Entity) ServerInfo
	cached_server_details(project &lsplogstore.Entity, server_id u64) ?ServerInfo
	notify_set_trace(server &lsplogstore.Entity, level lsplogstore.TraceValue) !
	copilot_server(project &lsplogstore.Entity) ?lsplogstore.Entity
	sync_copilot(store &lsplogstore.Entity, project &lsplogstore.WeakEntity, server ?lsplogstore.Entity)
	new_editor(config EditorConfig) lsplogstore.Entity
	observe(observer lsplogstore.WeakEntity, observed &lsplogstore.Entity, kind SubscriptionKind) lsplogstore.Entity
	editor_snapshot(editor &lsplogstore.Entity) EditorSnapshot
	set_editor_read_only(editor &lsplogstore.Entity, enabled bool)
	insert_editor(editor &lsplogstore.Entity, offset int, text string)
	fold_editor(editor &lsplogstore.Entity, range TextRange, inclusive bool)
	autoscroll_bottom(editor &lsplogstore.Entity)
	set_editor_text(editor &lsplogstore.Entity, text string, move_to_end bool)
	set_json_language(editor lsplogstore.Entity, project lsplogstore.Entity)
	focus_editor(editor &lsplogstore.Entity)
	focus_handle(handle &lsplogstore.Entity)
	notify(identity &lsplogstore.Entity)
	emit(identity &lsplogstore.Entity, event EditorEvent, search bool)
	editor_item_events(event &EditorEvent) []EditorEvent
	render_editor(editor &lsplogstore.Entity) Element
	clear_matches(editor &lsplogstore.Entity)
	update_matches(editor &lsplogstore.Entity, matches &[]TextRange, active ?int, token u64)
	query_suggestion(editor &lsplogstore.Entity, seed ?bool) string
	activate_match(editor &lsplogstore.Entity, index int, matches &[]TextRange, token u64)
	select_matches(editor &lsplogstore.Entity, matches &[]TextRange, token u64)
	find_matches(editor &lsplogstore.Entity, query arc.Arc[SearchQuery]) lsplogstore.Entity
	active_match_index(editor &lsplogstore.Entity, direction Direction, matches &[]TextRange, token u64) ?int
	spawn_open(request OpenRequest)
	open_tool(request ToolRequest)
	init_log_store(headless bool) lsplogstore.Entity
	observe_workspaces(handler InitHandler)
	add_project(store &lsplogstore.Entity, project &lsplogstore.Entity)
	register_open(workspace &lsplogstore.Entity, handler WorkspaceOpenHandler)
}

pub struct Bridge implements Drop {
pub:
	api Host @[required]
}

@[markused]
pub fn (mut bridge Bridge) drop() { bridge.api.release() }

pub fn new_bridge(api Host) arc.Arc[Bridge] { return arc.new(Bridge{ api: api }) }

@[noinit]
pub struct LspLogView implements Drop {
pub mut:
	bridge                  arc.Arc[Bridge]
	identity                lsplogstore.Entity
	editor                  lsplogstore.Entity
	editor_subscriptions    []lsplogstore.Entity
	log_store               lsplogstore.Entity
	current_server_key      []lsplogstore.LanguageServerLogKey
	active_entry_kind       lsplogstore.LogKind = .logs
	enabled_streams         []EnabledLogStreams
	project                 lsplogstore.Entity
	focus                   lsplogstore.Entity
	log_store_subscriptions []lsplogstore.Entity
}

pub struct LspLogToolbarItemView {
pub mut:
	log_view              []lsplogstore.Entity
	log_view_subscription []lsplogstore.Entity
}

pub enum ElementKind {
	div
	horizontal
	button
	popover
	menu
	entry
	checkbox
	editor
}

pub enum ActionKind {
	select_server
	show_kind
	toggle_rpc
	trace_level
	log_level
	clear
}

pub struct UiAction {
pub:
	kind             ActionKind
	view             lsplogstore.Entity @[required]
	toolbar          []lsplogstore.WeakEntity
	key              []lsplogstore.LanguageServerLogKey
	log_kind         lsplogstore.LogKind
	level            int
	enabled          bool
	stop_propagation bool
}

// The native renderer materializes the exact layout/menu descriptors and routes
// actions back to UiAction.apply. The descriptors own their callback captures.
pub struct Element {
pub:
	kind            ElementKind
	id              string
	text            string
	icon            string
	icon_small      bool
	icon_muted      bool
	anchor_top_left bool
	full_size       bool
	full_width      bool
	justify_between bool
	gap             f32
	selected        bool
	children        []Element
	actions         []UiAction
}

pub struct OpenRequest {
pub:
	bridge    arc.Arc[Bridge]        @[required]
	log_store lsplogstore.WeakEntity @[required]
	workspace lsplogstore.WeakEntity @[required]
	server    lsplogstore.ServerSelector
}

pub struct ToolRequest {
pub:
	bridge        arc.Arc[Bridge]    @[required]
	workspace     lsplogstore.Entity @[required]
	project       lsplogstore.Entity @[required]
	log_store     lsplogstore.Entity @[required]
	selected_key  []lsplogstore.LanguageServerLogKey
	split_right   bool = true
	get_or_create bool = true
}

pub struct InitHandler {
pub:
	bridge    arc.Arc[Bridge]    @[required]
	log_store lsplogstore.Entity @[required]
}

pub struct WorkspaceOpenHandler {
pub:
	bridge    arc.Arc[Bridge]    @[required]
	log_store lsplogstore.Entity @[required]
}
