// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync.arc

// Each callback is an imported GPUI/project/sysinfo/path operation. The adapter
// must retain subscriptions and route events to the executable V methods.
pub struct Host {
pub:
	decode_binary_status      fn (int) ?BinaryStatusKind = missing_decode_binary
	decode_health             fn (int) ?ServerHealth     = missing_decode_health
	now_ms                    fn () i64                  = missing_now
	new_system                fn () Resource             = missing_system
	refresh_processes         fn (&Resource, ProcessRefreshOptions) []ProcessInfo = missing_processes
	workspace_snapshot        fn (&Resource) WorkspaceSnapshot                    = missing_workspace
	local_path_style          fn () PathStyle = missing_path_style
	workspace_lsp_store       fn (&Resource) arc.Arc[lspbutton.Resource] = missing_workspace_store
	language_server_statuses  fn (&Resource) []NativeServerStatus        = missing_statuses
	global_log_store          fn () ?arc.Arc[lspbutton.Resource]         = missing_logs
	store_is_remote           fn (&Resource) bool                        = missing_is_remote
	has_server_logs           fn (&Resource, &LanguageServerSelector, &Resource, &arc.Weak[lspbutton.Resource]) bool = missing_has_logs
	file_name                 fn (&string, PathStyle) OptionalText                 = missing_file_name
	compact_normalized_path   fn (&string, PathStyle) string                       = missing_compact
	find_worktree             fn (&Resource, &string) ?arc.Arc[lspbutton.Resource] = missing_find_worktree
	worktree_for_id           fn (&Resource, u64) ?arc.Arc[lspbutton.Resource]     = missing_worktree_id
	worktree_snapshot         fn (&Resource) WorktreeSnapshot                      = missing_worktree
	editor_buffers            fn (&Resource) []EditorBuffer                        = missing_buffers
	editor_excerpt_buffer_ids fn (&Resource) []u64                                      = missing_excerpt_ids
	workspace_project         fn (&Resource) arc.Arc[lspbutton.Resource]                = missing_project
	project_path_style        fn (&Resource) PathStyle                                  = missing_project_style
	project_buffer_store      fn (&Resource) arc.Arc[lspbutton.Resource]                = missing_buffer_store
	strip_path_prefix         fn (&string, &string, PathStyle) OptionalText             = missing_strip
	relative_path             fn (&string, PathStyle) !string                           = missing_relative
	worktree_entry_for_path   fn (&Resource, &string) ?u64                              = missing_entry
	project_path_for_entry    fn (&Resource, u64) ?ProjectPath                          = missing_project_path
	buffer_for_path           fn (&Resource, &ProjectPath) ?arc.Arc[lspbutton.Resource] = missing_buffer
	log_error                 fn (&string)   = missing_log_error
	restart_all_servers       fn (&Resource) = missing_restart_all
	stop_all_servers          fn (&Resource) = missing_stop_all
	restart_servers           fn (&Resource, []arc.Arc[lspbutton.Resource], []LanguageServerSelector)          = missing_restart
	stop_servers              fn (&Resource, []arc.Arc[lspbutton.Resource], []LanguageServerSelector) Resource = missing_stop
	detach_and_log_error      fn (Resource)                               = missing_detach
	dispatch_toggle_security  fn (&Window)                                = missing_security
	create_buffer             fn (&Resource) Resource                     = missing_create_buffer
	await_buffer              fn (&Resource) !arc.Arc[lspbutton.Resource] = missing_await_buffer
	buffer_insert             fn (&Resource, u64, &string)                = missing_insert
	buffer_set_read_only      fn (&Resource) = missing_buffer_readonly
	editor_for_buffer         fn (arc.Arc[lspbutton.Resource], &Window) arc.Arc[lspbutton.Resource] = missing_editor
	editor_set_read_only      fn (&Resource, bool) = missing_editor_readonly
	add_item_to_active_pane   fn (&Resource, arc.Arc[lspbutton.Resource], &Window, bool) ! = missing_add_item
	spawn_message             fn (MessageJob) = missing_spawn_message
	open_logs                 fn (&Resource, arc.Weak[lspbutton.Resource], LanguageServerSelector, &Window) = missing_open_logs
	settings_button_enabled   fn () bool                           = missing_button_enabled
	observe_settings          fn (&Window) Resource                = missing_observe_settings
	subscribe_store           fn (&Resource, &Window) Resource     = missing_subscribe_store
	subscribe_editor          fn (&Resource, &Window) Resource     = missing_subscribe_editor
	schedule_refresh          fn (RefreshJob) Resource             = missing_schedule
	refresh_popover           fn (&Resource, &Window, MenuFactory) = missing_refresh_popover
	notify                    fn ()                  = missing_notify
	copilot_enabled           fn () bool             = missing_copilot
	telemetry                 fn (ToolbarMenuOpened) = missing_telemetry
}

fn missing_now() i64 { panic('lspbutton: implement monotonic Instant clock') }

fn missing_system() Resource { panic('lspbutton: implement sysinfo::System::new') }

fn missing_processes(_ &Resource, _ ProcessRefreshOptions) []ProcessInfo {
	panic('lspbutton: implement sysinfo memory-only process refresh')
}

fn missing_workspace(_ &Resource) WorkspaceSnapshot {
	panic('lspbutton: implement workspace settings snapshot')
}

fn missing_path_style() PathStyle { panic('lspbutton: implement PathStyle::local') }

fn missing_workspace_store(_ &Resource) arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement workspace project LspStore lookup')
}

fn missing_statuses(_ &Resource) []NativeServerStatus {
	panic('lspbutton: implement LspStore::language_server_statuses')
}

fn missing_logs() ?arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement GlobalLogStore lookup')
}

fn missing_is_remote(_ &Resource) bool { panic('lspbutton: implement LspStore::as_remote') }

fn missing_has_logs(_ &Resource, _ &LanguageServerSelector, _ &Resource, _ &arc.Weak[lspbutton.Resource]) bool {
	panic('lspbutton: implement GlobalLogStore::has_server_logs')
}

fn missing_file_name(_ &string, _ PathStyle) OptionalText {
	panic('lspbutton: implement PathStyle::file_name')
}

fn missing_compact(_ &string, _ PathStyle) string {
	panic('lspbutton: implement PathExt::compact and lexical normalization')
}

fn missing_find_worktree(_ &Resource, _ &string) ?arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement project find_worktree')
}

fn missing_worktree_id(_ &Resource, _ u64) ?arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement worktree_for_id')
}

fn missing_worktree(_ &Resource) WorktreeSnapshot {
	panic('lspbutton: implement worktree snapshot')
}

fn missing_buffers(_ &Resource) []EditorBuffer {
	panic('lspbutton: implement editor all_buffers and project file downcast')
}

fn missing_excerpt_ids(_ &Resource) []u64 {
	panic('lspbutton: implement editor excerpt buffer IDs')
}

fn missing_project(_ &Resource) arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement workspace project lookup')
}

fn missing_project_style(_ &Resource) PathStyle { panic('lspbutton: implement project path style') }

fn missing_buffer_store(_ &Resource) arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement project buffer store lookup')
}

fn missing_strip(_ &string, _ &string, _ PathStyle) OptionalText {
	panic('lspbutton: implement Path::strip_prefix')
}

fn missing_relative(_ &string, _ PathStyle) !string {
	return error('lspbutton: implement RelPath::new')
}

fn missing_entry(_ &Resource, _ &string) ?u64 {
	panic('lspbutton: implement worktree entry_for_path')
}

fn missing_project_path(_ &Resource, _ u64) ?ProjectPath {
	panic('lspbutton: implement project path_for_entry')
}

fn missing_buffer(_ &Resource, _ &ProjectPath) ?arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement BufferStore::get_by_path')
}

fn missing_log_error(_ &string) { panic('lspbutton: implement ResultExt::log_err') }

fn missing_restart_all(_ &Resource) { panic('lspbutton: implement restart_all_language_servers') }

fn missing_stop_all(_ &Resource) { panic('lspbutton: implement stop_all_language_servers') }

fn missing_restart(_ &Resource, _ []arc.Arc[lspbutton.Resource], _ []LanguageServerSelector) {
	panic('lspbutton: implement restart_language_servers_for_buffers')
}

fn missing_stop(_ &Resource, _ []arc.Arc[lspbutton.Resource], _ []LanguageServerSelector) Resource {
	panic('lspbutton: implement stop_language_servers_for_buffers')
}

fn missing_detach(_ Resource) { panic('lspbutton: implement Task::detach_and_log_err') }

fn missing_security(_ &Window) { panic('lspbutton: implement ToggleWorktreeSecurity dispatch') }

fn missing_create_buffer(_ &Resource) Resource {
	panic('lspbutton: implement project create_buffer(None, false)')
}

fn missing_await_buffer(_ &Resource) !arc.Arc[lspbutton.Resource] {
	return error('lspbutton: implement create_buffer task completion')
}

fn missing_insert(_ &Resource, _ u64, _ &string) {
	panic('lspbutton: implement Buffer::edit insertion without transaction ID')
}

fn missing_buffer_readonly(_ &Resource) {
	panic('lspbutton: implement Buffer::set_capability ReadOnly')
}

fn missing_editor(_ arc.Arc[lspbutton.Resource], _ &Window) arc.Arc[lspbutton.Resource] {
	panic('lspbutton: implement Editor::for_buffer')
}

fn missing_editor_readonly(_ &Resource, _ bool) {
	panic('lspbutton: implement Editor::set_read_only')
}

fn missing_add_item(_ &Resource, _ arc.Arc[lspbutton.Resource], _ &Window, _ bool) ! {
	return error('lspbutton: implement active-pane add item and window update')
}

fn missing_spawn_message(_ MessageJob) {
	panic('lspbutton: implement detached async message task, calling MessageJob.run')
}

fn missing_open_logs(_ &Resource, _ arc.Weak[lspbutton.Resource], _ LanguageServerSelector, _ &Window) {
	panic('lspbutton: implement lsp_log_view::open')
}

fn missing_button_enabled() bool {
	panic('lspbutton: implement ProjectSettings global LSP button setting')
}

fn missing_observe_settings(_ &Window) Resource {
	panic('lspbutton: implement SettingsStore observation')
}

fn missing_subscribe_store(_ &Resource, _ &Window) Resource {
	panic('lspbutton: implement LspStore subscription')
}

fn missing_subscribe_editor(_ &Resource, _ &Window) Resource {
	panic('lspbutton: implement EditorEvent subscription')
}

fn missing_schedule(_ RefreshJob) Resource {
	panic('lspbutton: implement cancellable 30ms timer then RefreshJob.complete')
}

fn missing_refresh_popover(_ &Resource, _ &Window, _ MenuFactory) {
	panic('lspbutton: implement PopoverMenuHandle::refresh_menu')
}

fn missing_notify() { panic('lspbutton: implement Context::notify') }

fn missing_copilot() bool {
	panic('lspbutton: implement all_language_settings edit prediction provider check')
}

fn missing_telemetry(_ ToolbarMenuOpened) { panic('lspbutton: implement toolbar telemetry event') }

fn missing_decode_binary(_ int) ?BinaryStatusKind {
	panic('lspbutton: implement proto::ServerBinaryStatus::try_from')
}

fn missing_decode_health(_ int) ?ServerHealth {
	panic('lspbutton: implement proto::ServerHealth::try_from')
}
