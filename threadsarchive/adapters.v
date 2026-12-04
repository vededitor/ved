// SPDX-License-Identifier: GPL-3.0-or-later
module threadsarchive

import sync.arc

pub struct Host {
pub:
	new_owner                   fn () arc.Arc[threadsarchive.Resource]                 = missing_new_owner
	new_focus                   fn () arc.Arc[threadsarchive.Resource]                 = missing_new_focus
	new_filter_editor           fn (&Window, &string) arc.Arc[threadsarchive.Resource] = missing_new_filter_editor
	editor_focus                fn (&Resource) arc.Arc[threadsarchive.Resource]        = missing_editor_focus
	editor_text                 fn (&Resource) string                           = missing_editor_text
	set_editor_text             fn (&Resource, &string, &Window)                = missing_set_editor_text
	focus                       fn (&Resource, &Window)                         = missing_focus
	is_focused                  fn (&Resource, &Window) bool                    = missing_is_focused
	subscribe_filter_editor     fn (&Resource) Resource                         = missing_subscribe_filter_editor
	observe_metadata            fn () Resource                                  = missing_observe_metadata
	observe_focus               fn (&Resource, &Window, FocusObserver) Resource = missing_observe_focus
	detach_subscription         fn (Resource) = missing_detach_subscription
	new_list                    fn (int, f32) arc.Arc[threadsarchive.Resource] = missing_new_list
	list_scroll_top             fn (&Resource) ScrollTop                       = missing_list_scroll_top
	list_reset                  fn (&Resource, int)                          = missing_list_reset
	list_scroll_to              fn (&Resource, ScrollTop)                    = missing_list_scroll_to
	list_reveal                 fn (&Resource, int)                          = missing_list_reveal
	thread_entries              fn () []ThreadMetadata                       = missing_thread_entries
	trim_start                  fn (&string) string                          = missing_trim_start
	unicode_lowercase           fn (&string) string                          = missing_unicode_lowercase
	unicode_uppercase           fn (rune) bool                               = missing_unicode_uppercase
	now                         fn () Timestamp                              = missing_now
	local_date                  fn (Timestamp) LocalDate                     = missing_local_date
	file_name                   fn (&string) OptionalText                    = missing_file_name
	compact_path                fn (&string) string                          = missing_compact_path
	archive_metadata            fn (&string)                                 = missing_archive_metadata
	delete_metadata             fn (&string)                                 = missing_delete_metadata
	branch_names_task           fn () Resource                               = missing_branch_names_task
	await_branch_names          fn (&Resource) !map[string]map[string]string = missing_await_branch_names
	spawn_branch_names          fn (BranchNamesJob) Resource                 = missing_spawn_branch_names
	notify                      fn ()                                  = missing_notify
	emit                        fn (ArchiveEvent)                      = missing_emit
	log_error                   fn (&string)                           = missing_log_error
	workspace_context           fn (&Resource) WorkspaceContext        = missing_workspace_context
	show_project_picker         fn (&Resource, PickerRequest, &Window) = missing_show_project_picker
	global_fs                   fn () arc.Arc[threadsarchive.Resource] = missing_global_fs
	global_thread_store         fn () arc.Arc[threadsarchive.Resource] = missing_global_thread_store
	request_connection          fn (&Resource, &string, arc.Arc[threadsarchive.Resource], arc.Arc[threadsarchive.Resource]) Resource = missing_request_connection
	spawn_delete                fn (DeleteThreadJob) = missing_spawn_delete
	cleanup_archived_worktrees  fn (&string)         = missing_cleanup_archived_worktrees
	await_connection            fn (&Resource) !arc.Arc[threadsarchive.Resource] = missing_await_connection
	session_list                fn (&Resource) ?arc.Arc[threadsarchive.Resource] = missing_session_list
	supports_delete             fn (&Resource) bool                               = missing_supports_delete
	delete_session              fn (&Resource, &string) Resource                  = missing_delete_session
	await_unit                  fn (&Resource) !                                  = missing_await_unit
	agent_icon                  fn (&Resource, &string) OptionalText              = missing_agent_icon
	worktree_info               fn (&[]string, &map[string]string) []WorktreeInfo = missing_worktree_info
	zed_agent_id                fn () string                                    = missing_zed_agent_id
	stop_propagation            fn ()                                           = missing_stop_propagation
	sidebar_side                fn () Side                                      = missing_sidebar_side
	telemetry_opened            fn (&string, Side)                              = missing_telemetry_opened
	chrome                      fn (&Window, Side) SidebarChrome                = missing_chrome
	window_controls             fn (bool, &Window) ?Element                     = missing_window_controls
	new_picker                  fn (&Window) arc.Arc[threadsarchive.Resource]   = missing_new_picker
	picker_focus                fn (&Resource) arc.Arc[threadsarchive.Resource] = missing_picker_focus
	subscribe_picker_dismiss    fn (&Resource) Resource                         = missing_subscribe_picker_dismiss
	emit_dismiss                fn () = missing_emit_dismiss
	global_workspace_db         fn () arc.Arc[threadsarchive.Resource]                               = missing_global_workspace_db
	spawn_workspace_load        fn (WorkspaceLoadJob)                                                = missing_spawn_workspace_load
	picker_query                fn (&Resource) string                                                = missing_picker_query
	picker_matches_changed      fn (&Resource)                                                       = missing_picker_matches_changed
	recent_workspaces           fn (&Resource, &Resource) ![]RecentWorkspace                         = missing_recent_workspaces
	dedupe_workspaces           fn ([]RecentWorkspace) []RecentWorkspace                             = missing_dedupe_workspaces
	group_matches               fn (&GroupKey, &GroupKey) bool                                       = missing_group_matches
	match_strings               fn (&[]StringMatchCandidate, &string, bool, bool, int) []StringMatch = missing_match_strings
	update_working_directories  fn (&string, []string)             = missing_update_working_directories
	worktree_paths_from_folders fn (&[]string) []string            = missing_worktree_paths_from_folders
	spawn_activation            fn (ActivationJob)                 = missing_spawn_activation
	prompt_paths                fn (FolderPromptOptions) Resource  = missing_prompt_paths
	await_paths                 fn (&Resource) !FolderPromptResult = missing_await_paths
	spawn_folder_prompt         fn (FolderPromptJob)               = missing_spawn_folder_prompt
}

fn missing_new_owner() arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement GPUI entity lifetime registration')
}

fn missing_new_focus() arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement Context::focus_handle')
}

fn missing_new_filter_editor(_ &Window, _ &string) arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement Editor::single_line and placeholder')
}

fn missing_editor_focus(_ &Resource) arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement Editor::focus_handle')
}

fn missing_editor_text(_ &Resource) string { panic('threadsarchive: implement Editor::text') }

fn missing_set_editor_text(_ &Resource, _ &string, _ &Window) {
	panic('threadsarchive: implement Editor::set_text')
}

fn missing_focus(_ &Resource, _ &Window) { panic('threadsarchive: implement FocusHandle::focus') }

fn missing_is_focused(_ &Resource, _ &Window) bool {
	panic('threadsarchive: implement FocusHandle::is_focused')
}

fn missing_subscribe_filter_editor(_ &Resource) Resource {
	panic('threadsarchive: implement Editor BufferEdited subscription')
}

fn missing_observe_metadata() Resource {
	panic('threadsarchive: implement ThreadMetadataStore observation')
}

fn missing_observe_focus(_ &Resource, _ &Window, _ FocusObserver) Resource {
	panic('threadsarchive: implement focus-in/focus-out listener')
}

fn missing_detach_subscription(_ Resource) {
	panic('threadsarchive: implement Subscription::detach')
}

fn missing_new_list(_ int, _ f32) arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement ListState::new with top alignment')
}

fn missing_list_scroll_top(_ &Resource) ScrollTop {
	panic('threadsarchive: implement ListState::logical_scroll_top')
}

fn missing_list_reset(_ &Resource, _ int) { panic('threadsarchive: implement ListState::reset') }

fn missing_list_scroll_to(_ &Resource, _ ScrollTop) {
	panic('threadsarchive: implement ListState::scroll_to')
}

fn missing_list_reveal(_ &Resource, _ int) {
	panic('threadsarchive: implement ListState::scroll_to_reveal_item')
}

fn missing_thread_entries() []ThreadMetadata {
	panic('threadsarchive: implement ThreadMetadataStore::entries snapshots')
}

fn missing_trim_start(_ &string) string {
	panic('threadsarchive: implement Unicode str::trim_start')
}

fn missing_unicode_lowercase(_ &string) string {
	panic('threadsarchive: implement Unicode str::to_lowercase')
}

fn missing_unicode_uppercase(_ rune) bool {
	panic('threadsarchive: implement Unicode char::is_uppercase')
}

fn missing_now() Timestamp { panic('threadsarchive: implement Utc::now') }

fn missing_local_date(_ Timestamp) LocalDate {
	panic('threadsarchive: implement Chrono Local timezone civil date')
}

fn missing_file_name(_ &string) OptionalText {
	panic('threadsarchive: implement Path::file_name and UTF-8 conversion')
}

fn missing_compact_path(_ &string) string {
	panic('threadsarchive: implement PathExt::compact and lossy display')
}

fn missing_archive_metadata(_ &string) {
	panic('threadsarchive: implement ThreadMetadataStore::archive with no extra value')
}

fn missing_delete_metadata(_ &string) {
	panic('threadsarchive: implement ThreadMetadataStore::delete')
}

fn missing_branch_names_task() Resource {
	panic('threadsarchive: implement get_all_archived_branch_names')
}

fn missing_await_branch_names(_ &Resource) !map[string]map[string]string {
	panic('threadsarchive: implement archived branch-name task await')
}

fn missing_spawn_branch_names(_ BranchNamesJob) Resource {
	panic('threadsarchive: implement cancellable branch-name continuation')
}

fn missing_notify() { panic('threadsarchive: implement Context::notify') }

fn missing_emit(_ ArchiveEvent) {
	panic('threadsarchive: implement ThreadsArchiveViewEvent emission')
}

fn missing_log_error(_ &string) { panic('threadsarchive: implement ResultExt::log_err') }

fn missing_workspace_context(_ &Resource) WorkspaceContext {
	panic('threadsarchive: implement workspace fs, database ID, and sibling workspace IDs')
}

fn missing_show_project_picker(_ &Resource, _ PickerRequest, _ &Window) {
	panic('threadsarchive: implement workspace toggle_modal calling ProjectPickerModal constructor')
}

fn missing_global_fs() arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement Fs::global')
}

fn missing_global_thread_store() arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement ThreadStore::global')
}

fn missing_request_connection(_ &Resource, _ &string, _ arc.Arc[threadsarchive.Resource], _ arc.Arc[threadsarchive.Resource]) Resource {
	panic('threadsarchive: implement Agent conversion/server construction and wait_for_connection')
}

fn missing_spawn_delete(_ DeleteThreadJob) {
	panic('threadsarchive: implement detached deletion task with error logging')
}

fn missing_cleanup_archived_worktrees(_ &string) {
	panic('threadsarchive: implement cleanup_thread_archived_worktrees await')
}

fn missing_await_connection(_ &Resource) !arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement wait_for_connection await')
}

fn missing_session_list(_ &Resource) ?arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement agent connection session_list')
}

fn missing_supports_delete(_ &Resource) bool {
	panic('threadsarchive: implement session list supports_delete')
}

fn missing_delete_session(_ &Resource, _ &string) Resource {
	panic('threadsarchive: implement session list delete_session')
}

fn missing_await_unit(_ &Resource) ! { panic('threadsarchive: implement unit task completion') }

fn missing_agent_icon(_ &Resource, _ &string) OptionalText {
	panic('threadsarchive: implement AgentServerStore::agent_icon')
}

fn missing_worktree_info(_ &[]string, _ &map[string]string) []WorktreeInfo {
	panic('threadsarchive: implement worktree_info_from_thread_paths')
}

fn missing_zed_agent_id() string { panic('threadsarchive: implement agent::ZED_AGENT_ID') }

fn missing_stop_propagation() { panic('threadsarchive: implement Context::stop_propagation') }

fn missing_sidebar_side() Side { panic('threadsarchive: implement AgentSettings sidebar_side') }

fn missing_telemetry_opened(_ &string, _ Side) {
	panic('threadsarchive: implement Archived Thread Opened telemetry')
}

fn missing_chrome(_ &Window, _ Side) SidebarChrome {
	panic('threadsarchive: implement SidebarWindowControls, TitleBarSettings and native dimensions')
}

fn missing_window_controls(_ bool, _ &Window) ?Element {
	panic('threadsarchive: implement platform title-bar window controls with CloseWindow')
}

fn missing_new_picker(_ &Window) arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement Picker::list with list_measure_all and embedded')
}

fn missing_picker_focus(_ &Resource) arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement Picker::focus_handle')
}

fn missing_subscribe_picker_dismiss(_ &Resource) Resource {
	panic('threadsarchive: implement Picker DismissEvent subscription')
}

fn missing_emit_dismiss() { panic('threadsarchive: implement DismissEvent emission') }

fn missing_global_workspace_db() arc.Arc[threadsarchive.Resource] {
	panic('threadsarchive: implement WorkspaceDb::global')
}

fn missing_spawn_workspace_load(_ WorkspaceLoadJob) {
	panic('threadsarchive: implement detached workspace loading continuation')
}

fn missing_picker_query(_ &Resource) string { panic('threadsarchive: implement Picker::query') }

fn missing_picker_matches_changed(_ &Resource) {
	panic('threadsarchive: implement Picker::update_matches completion')
}

fn missing_recent_workspaces(_ &Resource, _ &Resource) ![]RecentWorkspace {
	panic('threadsarchive: implement WorkspaceDb recent_project_workspaces_ungrouped await')
}

fn missing_dedupe_workspaces(_ []RecentWorkspace) []RecentWorkspace {
	panic('threadsarchive: implement dedupe_recent_workspaces')
}

fn missing_group_matches(_ &GroupKey, _ &GroupKey) bool {
	panic('threadsarchive: implement ProjectGroupKey::matches_identity')
}

fn missing_match_strings(_ &[]StringMatchCandidate, _ &string, _ bool, _ bool, _ int) []StringMatch {
	panic('threadsarchive: implement fuzzy::match_strings awaited with default cancel flag')
}

fn missing_update_working_directories(_ &string, _ []string) {
	panic('threadsarchive: implement ThreadMetadataStore::update_working_directories')
}

fn missing_worktree_paths_from_folders(_ &[]string) []string {
	panic('threadsarchive: implement WorktreePaths::from_folder_paths')
}

fn missing_spawn_activation(_ ActivationJob) {
	panic('threadsarchive: implement weak archive-view update calling ActivationJob.apply')
}

fn missing_prompt_paths(_ FolderPromptOptions) Resource {
	panic('threadsarchive: implement App::prompt_for_paths')
}

fn missing_await_paths(_ &Resource) !FolderPromptResult {
	panic('threadsarchive: implement nested path-prompt result await')
}

fn missing_spawn_folder_prompt(_ FolderPromptJob) {
	panic('threadsarchive: implement detached path-prompt continuation')
}
