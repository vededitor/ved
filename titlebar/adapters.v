// SPDX-License-Identifier: GPL-3.0-or-later
module titlebar

import sync.arc

pub struct Host {
pub:
	platform_init              fn ()          = missing_platform_init
	platform                   fn () Platform = missing_platform
	cross_platform_menu        fn () bool     = missing_cross_platform_menu
	disable_ai                 fn () bool     = missing_disable_ai
	filter_layout_actions      fn (bool)      = missing_filter_layout_actions
	observe                    fn (ObserveKind, &Resource, &Window) Resource = missing_observe
	detach                     fn (Resource)                              = missing_detach
	register_action            fn (&Resource, ActionKind)                 = missing_register_action
	new_window_tabs            fn () arc.Arc[titlebar.Resource]           = missing_new_window_tabs
	set_window_tabs            fn (&Resource, arc.Arc[titlebar.Resource]) = missing_set_window_tabs
	titlebar_visible           fn (&Window) bool                                      = missing_titlebar_visible
	clear_titlebar             fn (&Resource, &Window)                                = missing_clear_titlebar
	titlebar_item              fn (&Resource) ?arc.Arc[titlebar.Resource]             = missing_titlebar_item
	set_titlebar               fn (&Resource, TitleBar, &Window)                      = missing_set_titlebar
	update_titlebar_action     fn (&Resource, &RegisteredAction, &Window)             = missing_update_titlebar_action
	native_titlebar_visibility fn (&Window, bool)                                     = missing_native_titlebar_visibility
	global_fs                  fn () arc.Arc[titlebar.Resource]                       = missing_global_fs
	set_layout                 fn (WindowLayout, arc.Arc[titlebar.Resource]) Resource = missing_set_layout
	new_owner                  fn () arc.Arc[titlebar.Resource]                       = missing_new_owner
	workspace_data             fn (&Resource) WorkspaceData            = missing_workspace_data
	new_application_menu       fn (&Window) arc.Arc[titlebar.Resource] = missing_new_application_menu
	active_call                fn () arc.Arc[titlebar.Resource]        = missing_active_call
	trusted_worktrees          fn () ?arc.Arc[titlebar.Resource]       = missing_trusted_worktrees
	new_update_version         fn () arc.Arc[titlebar.Resource]        = missing_new_update_version
	new_platform_titlebar      fn (&string, &[]arc.Weak[titlebar.Resource]) arc.Arc[titlebar.Resource] = missing_new_platform_titlebar
	new_popover_handle         fn () Resource                    = missing_new_popover_handle
	diagnostics                fn () ?arc.Arc[titlebar.Resource] = missing_diagnostics
	notify                     fn ()          = missing_notify
	update_simulation          fn (&Resource) = missing_update_simulation
	application_menu_action    fn (&Resource, ActionKind, &string, &Window)      = missing_application_menu_action
	project_snapshot           fn (&Resource) ProjectSnapshot                    = missing_project_snapshot
	repository_snapshot        fn (&Resource) Repository                         = missing_repository_snapshot
	worktree_snapshot          fn (&Resource) Worktree                           = missing_worktree_snapshot
	native_starts_with         fn (&string, &string) bool                        = missing_native_starts_with
	path_starts_with           fn (&string, &string, PathStyle) bool             = missing_path_starts_with
	path_file_name             fn (&string, PathStyle) OptionalText              = missing_path_file_name
	path_file_stem             fn (&string, PathStyle) OptionalText              = missing_path_file_stem
	path_extension             fn (&string, PathStyle) OptionalText              = missing_path_extension
	path_strip_prefix          fn (&string, &string, PathStyle) OptionalText     = missing_path_strip_prefix
	path_separator             fn (PathStyle) string                             = missing_path_separator
	repo_identity_path         fn (&string, PathStyle) string                    = missing_repo_identity_path
	linked_short_name          fn (&Repository, PathStyle) OptionalText          = missing_linked_short_name
	delta_clone                fn (&WorktreePaths, &string) ?DeltaClone          = missing_delta_clone
	delta_short_name           fn (&DeltaClone, &string, PathStyle) OptionalText = missing_delta_short_name
	truncate_text              fn (&string, int) string                    = missing_truncate_text
	settings                   fn () Settings                              = missing_settings
	git_enabled                fn () bool                                  = missing_git_enabled
	show_menus                 fn () bool                                  = missing_show_menus
	all_menus_shown            fn (&Resource) bool                         = missing_all_menus_shown
	accessible_mode            fn () bool                                  = missing_accessible_mode
	workspace_multi            fn (&Resource) ?arc.Weak[titlebar.Resource] = missing_workspace_multi
	platform_set_multi         fn (&Resource, arc.Weak[titlebar.Resource]) = missing_platform_set_multi
	multi_snapshot             fn (&Resource) MultiWorkspaceSnapshot       = missing_multi_snapshot
	multi_enabled              fn () bool = missing_multi_enabled
	workspace_focus            fn (&Resource) arc.Arc[titlebar.Resource] = missing_workspace_focus
	new_focus                  fn () arc.Arc[titlebar.Resource]          = missing_new_focus
	workspace_creation         fn (&Resource) CreationSnapshot           = missing_workspace_creation
	render_collaborators       fn (&TitleBar, &Window) Element           = missing_render_collaborators
	render_call_controls       fn (&TitleBar, &Window) Element           = missing_render_call_controls
	client_status              fn (&Resource) ClientStatus               = missing_client_status
	users                      fn (&Resource) UserSnapshot               = missing_users
	cached_user                fn (&Resource, u64) ?User                 = missing_cached_user
	participant_index          fn (&Resource, u64) ?int                  = missing_participant_index
	platform_set_children      fn (&Resource, int, []Element)            = missing_platform_set_children
	platform_color             fn (&Resource, &Window) Color             = missing_platform_color
	platform_height            fn (&Window) f32 = missing_platform_height
	tahoe_spacing              fn () bool       = missing_tahoe_spacing
	remote_popover             fn (arc.Arc[titlebar.Resource], arc.Weak[titlebar.Resource], &Window) Element = missing_remote_popover
	workspace_fs               fn (&Resource) arc.Arc[titlebar.Resource] = missing_workspace_fs
	recent_popover             fn (arc.Weak[titlebar.Resource], []string, arc.Arc[titlebar.Resource], &Window) Element = missing_recent_popover
	worktree_popover           fn (arc.Arc[titlebar.Resource], arc.Weak[titlebar.Resource], &Window) Element           = missing_worktree_popover
	branch_popover             fn (arc.Weak[titlebar.Resource], arc.Arc[titlebar.Resource], &Window) ?Element          = missing_branch_popover
	security_modal             fn (&Resource, bool, &Window)                       = missing_security_modal
	follow                     fn (&Resource, u64, &Window)                        = missing_follow
	log_error                  fn (&string)                                        = missing_log_error
	share                      fn (&Resource, arc.Arc[titlebar.Resource]) Resource = missing_share
	unshare                    fn (&Resource, arc.Arc[titlebar.Resource]) !        = missing_unshare
	spawn_native               fn (NativeJob)   = missing_spawn_native
	await_unit                 fn (&Resource) ! = missing_await_unit
	notify_workspace_error     fn (&arc.Weak[titlebar.Resource], &string) = missing_notify_workspace_error
	auto_update_status         fn () UpdateStatus                         = missing_auto_update_status
	reload                     fn ()                                 = missing_reload
	check_update               fn (&Window)                          = missing_check_update
	spawn_sign_in              fn (SignInJob, &Window)               = missing_spawn_sign_in
	sign_in                    fn (&Resource, bool) !                = missing_sign_in
	show_update_in_menu        fn (&Resource) bool                   = missing_show_update_in_menu
	current_layout             fn () WindowLayout                    = missing_current_layout
	account_url                fn () string                          = missing_account_url
	open_url                   fn (&string)                          = missing_open_url
	set_organization           fn (&Resource, Organization) Resource = missing_set_organization
	dispatch_action            fn (ExternalAction, &Window)          = missing_dispatch_action
	stop_propagation           fn () = missing_stop_propagation
}

fn missing_platform_init() { panic('titlebar: implement PlatformTitleBar::init') }

fn missing_platform() Platform { panic('titlebar: implement PlatformStyle::platform') }

fn missing_cross_platform_menu() bool {
	panic('titlebar: implement compile-time ZED_USE_CROSS_PLATFORM_MENU presence')
}

fn missing_disable_ai() bool { panic('titlebar: implement DisableAiSettings::disable_ai') }

fn missing_filter_layout_actions(_ bool) {
	panic('titlebar: implement CommandPaletteFilter hide/show Classic and Agentic action types')
}

fn missing_observe(_ ObserveKind, _ &Resource, _ &Window) Resource {
	panic('titlebar: implement typed observation/subscription registration, routing to local callbacks')
}

fn missing_detach(_ Resource) { panic('titlebar: implement Subscription::detach') }

fn missing_register_action(_ &Resource, _ ActionKind) {
	panic('titlebar: implement Workspace action registration')
}

fn missing_new_window_tabs() arc.Arc[titlebar.Resource] {
	panic('titlebar: implement SystemWindowTabs::new')
}

fn missing_set_window_tabs(_ &Resource, _ arc.Arc[titlebar.Resource]) {
	panic('titlebar: implement Workspace::set_window_tabs_item')
}

fn missing_titlebar_visible(_ &Window) bool {
	panic('titlebar: implement TitleBarSettings::is_title_bar_visible')
}

fn missing_clear_titlebar(_ &Resource, _ &Window) {
	panic('titlebar: implement Workspace::clear_titlebar_item')
}

fn missing_titlebar_item(_ &Resource) ?arc.Arc[titlebar.Resource] {
	panic('titlebar: implement Workspace titlebar_item downcast to TitleBar')
}

fn missing_set_titlebar(_ &Resource, _ TitleBar, _ &Window) {
	panic('titlebar: implement Workspace::set_titlebar_item taking ownership of local TitleBar')
}

fn missing_update_titlebar_action(_ &Resource, _ &RegisteredAction, _ &Window) {
	panic('titlebar: implement Entity::update routes to local TitleBar.on_registered_action')
}

fn missing_native_titlebar_visibility(_ &Window, _ bool) {
	panic('titlebar: implement Window native titlebar visibility')
}

fn missing_global_fs() arc.Arc[titlebar.Resource] { panic('titlebar: implement Fs::global') }

fn missing_set_layout(_ WindowLayout, _ arc.Arc[titlebar.Resource]) Resource {
	panic('titlebar: implement AgentSettings::set_layout')
}

fn missing_new_owner() arc.Arc[titlebar.Resource] {
	panic('titlebar: implement native entity lifetime owner')
}

fn missing_workspace_data(_ &Resource) WorkspaceData {
	panic('titlebar: implement Workspace project/app-state and Project git store snapshots')
}

fn missing_new_application_menu(_ &Window) arc.Arc[titlebar.Resource] {
	panic('titlebar: implement ApplicationMenu::new')
}

fn missing_active_call() arc.Arc[titlebar.Resource] {
	panic('titlebar: implement ActiveCall::global')
}

fn missing_trusted_worktrees() ?arc.Arc[titlebar.Resource] {
	panic('titlebar: implement TrustedWorktrees::try_get_global')
}

fn missing_new_update_version() arc.Arc[titlebar.Resource] {
	panic('titlebar: implement UpdateVersion::new')
}

fn missing_new_platform_titlebar(_ &string, _ &[]arc.Weak[titlebar.Resource]) arc.Arc[titlebar.Resource] {
	panic('titlebar: implement PlatformTitleBar::new without system window tabs, with optional multi-workspace')
}

fn missing_new_popover_handle() Resource { panic('titlebar: implement PopoverMenuHandle::default') }

fn missing_diagnostics() ?arc.Arc[titlebar.Resource] {
	panic('titlebar: implement ActiveCall room diagnostics')
}

fn missing_notify() { panic('titlebar: implement Context::notify') }

fn missing_update_simulation(_ &Resource) {
	panic('titlebar: implement UpdateVersion::update_simulation')
}

fn missing_application_menu_action(_ &Resource, _ ActionKind, _ &string, _ &Window) {
	panic('titlebar: implement ApplicationMenu open/navigate operation')
}

fn missing_project_snapshot(_ &Resource) ProjectSnapshot {
	panic('titlebar: implement Project visible worktrees/repositories/paths/remote/security snapshot')
}

fn missing_repository_snapshot(_ &Resource) Repository {
	panic('titlebar: implement Repository read snapshot')
}

fn missing_worktree_snapshot(_ &Resource) Worktree {
	panic('titlebar: implement Worktree read snapshot')
}

fn missing_native_starts_with(_ &string, _ &string) bool {
	panic('titlebar: implement std Path::starts_with')
}

fn missing_path_starts_with(_ &string, _ &string, _ PathStyle) bool {
	panic('titlebar: implement PathStyle::starts_with')
}

fn missing_path_file_name(_ &string, _ PathStyle) OptionalText {
	panic('titlebar: implement PathStyle::file_name with UTF-8 conversion')
}

fn missing_path_file_stem(_ &string, _ PathStyle) OptionalText {
	panic('titlebar: implement PathStyle::file_stem with UTF-8 conversion')
}

fn missing_path_extension(_ &string, _ PathStyle) OptionalText {
	panic('titlebar: implement PathStyle::extension')
}

fn missing_path_strip_prefix(_ &string, _ &string, _ PathStyle) OptionalText {
	panic('titlebar: implement PathStyle::strip_prefix with display conversion')
}

fn missing_path_separator(_ PathStyle) string {
	panic('titlebar: implement PathStyle::primary_separator')
}

fn missing_repo_identity_path(_ &string, _ PathStyle) string {
	panic('titlebar: implement project::repo_identity_path')
}

fn missing_linked_short_name(_ &Repository, _ PathStyle) OptionalText {
	panic('titlebar: implement linked_worktree_short_name')
}

fn missing_delta_clone(_ &WorktreePaths, _ &string) ?DeltaClone {
	panic('titlebar: implement WorktreePaths::delta_clone')
}

fn missing_delta_short_name(_ &DeltaClone, _ &string, _ PathStyle) OptionalText {
	panic('titlebar: implement delta_checkout_short_name')
}

fn missing_truncate_text(_ &string, _ int) string {
	panic('titlebar: implement util::truncate_and_trailoff')
}

fn missing_settings() Settings { panic('titlebar: implement TitleBarSettings::get_global') }

fn missing_git_enabled() bool { panic('titlebar: implement ProjectSettings git enabled status') }

fn missing_show_menus() bool { panic('titlebar: implement application_menu::show_menus') }

fn missing_all_menus_shown(_ &Resource) bool {
	panic('titlebar: implement ApplicationMenu::all_menus_shown')
}

fn missing_accessible_mode() bool { panic('titlebar: implement AccessibleMode::accessible_mode') }

fn missing_workspace_multi(_ &Resource) ?arc.Weak[titlebar.Resource] {
	panic('titlebar: implement Workspace::multi_workspace')
}

fn missing_platform_set_multi(_ &Resource, _ arc.Weak[titlebar.Resource]) {
	panic('titlebar: implement PlatformTitleBar::set_multi_workspace')
}

fn missing_multi_snapshot(_ &Resource) MultiWorkspaceSnapshot {
	panic('titlebar: implement MultiWorkspace sidebar, thread-list and group-key snapshot')
}

fn missing_multi_enabled() bool {
	panic('titlebar: implement PlatformTitleBar::is_multi_workspace_enabled')
}

fn missing_workspace_focus(_ &Resource) arc.Arc[titlebar.Resource] {
	panic('titlebar: implement Workspace::focus_handle')
}

fn missing_new_focus() arc.Arc[titlebar.Resource] {
	panic('titlebar: implement Context::focus_handle')
}

fn missing_workspace_creation(_ &Resource) CreationSnapshot {
	panic('titlebar: implement Workspace::active_worktree_creation')
}

fn missing_render_collaborators(_ &TitleBar, _ &Window) Element {
	panic('titlebar: implement imported collab::TitleBar::render_collaborator_list')
}

fn missing_render_call_controls(_ &TitleBar, _ &Window) Element {
	panic('titlebar: implement imported collab::TitleBar::render_call_controls')
}

fn missing_client_status(_ &Resource) ClientStatus { panic('titlebar: implement Client::status') }

fn missing_users(_ &Resource) UserSnapshot {
	panic('titlebar: implement UserStore current user and organizations/plans snapshot')
}

fn missing_cached_user(_ &Resource, _ u64) ?User {
	panic('titlebar: implement UserStore::get_cached_user')
}

fn missing_participant_index(_ &Resource, _ u64) ?int {
	panic('titlebar: implement UserStore participant_indices lookup')
}

fn missing_platform_set_children(_ &Resource, _ int, _ []Element) {
	panic('titlebar: implement PlatformTitleBar button layout and children update')
}

fn missing_platform_color(_ &Resource, _ &Window) Color {
	panic('titlebar: implement PlatformTitleBar::title_bar_color')
}

fn missing_platform_height(_ &Window) f32 { panic('titlebar: implement platform_title_bar_height') }

fn missing_tahoe_spacing() bool { panic('titlebar: implement MACOS_SDK_26_OR_LATER') }

fn missing_remote_popover(_ arc.Arc[titlebar.Resource], _ arc.Weak[titlebar.Resource], _ &Window) Element {
	panic('titlebar: implement RemoteServerProjects::popover without selected server')
}

fn missing_workspace_fs(_ &Resource) arc.Arc[titlebar.Resource] {
	panic('titlebar: implement Workspace project filesystem clone')
}

fn missing_recent_popover(_ arc.Weak[titlebar.Resource], _ []string, _ arc.Arc[titlebar.Resource], _ &Window) Element {
	panic('titlebar: implement RecentProjects::popover without selected project')
}

fn missing_worktree_popover(_ arc.Arc[titlebar.Resource], _ arc.Weak[titlebar.Resource], _ &Window) Element {
	panic('titlebar: implement WorktreePicker::new')
}

fn missing_branch_popover(_ arc.Weak[titlebar.Resource], _ arc.Arc[titlebar.Resource], _ &Window) ?Element {
	panic('titlebar: implement git_ui_core::build_branch_picker')
}

fn missing_security_modal(_ &Resource, _ bool, _ &Window) {
	panic('titlebar: implement Workspace::show_worktree_trust_security_modal')
}

fn missing_follow(_ &Resource, _ u64, _ &Window) { panic('titlebar: implement Workspace::follow') }

fn missing_log_error(_ &string) { panic('titlebar: implement ResultExt::log_err') }

fn missing_share(_ &Resource, _ arc.Arc[titlebar.Resource]) Resource {
	panic('titlebar: implement ActiveCall::share_project')
}

fn missing_unshare(_ &Resource, _ arc.Arc[titlebar.Resource]) ! {
	panic('titlebar: implement ActiveCall::unshare_project')
}

fn missing_spawn_native(_ NativeJob) {
	panic('titlebar: implement detached native async task scheduler')
}

fn missing_await_unit(_ &Resource) ! { panic('titlebar: implement native unit future completion') }

fn missing_notify_workspace_error(_ &arc.Weak[titlebar.Resource], _ &string) {
	panic('titlebar: implement NotifyResultExt workspace error notification')
}

fn missing_auto_update_status() UpdateStatus {
	panic('titlebar: implement AutoUpdater::get and status')
}

fn missing_reload() { panic('titlebar: implement workspace::reload') }

fn missing_check_update(_ &Window) {
	panic('titlebar: implement auto_update::check with default action')
}

fn missing_spawn_sign_in(_ SignInJob, _ &Window) {
	panic('titlebar: implement Window::spawn detached sign-in continuation')
}

fn missing_sign_in(_ &Resource, _ bool) ! {
	panic('titlebar: implement Client::sign_in_with_optional_connect awaited')
}

fn missing_show_update_in_menu(_ &Resource) bool {
	panic('titlebar: implement UpdateVersion::show_update_in_menu_bar')
}

fn missing_current_layout() WindowLayout { panic('titlebar: implement AgentSettings::get_layout') }

fn missing_account_url() string { panic('titlebar: implement zed_urls::account_url') }

fn missing_open_url(_ &string) { panic('titlebar: implement App::open_url') }

fn missing_set_organization(_ &Resource, _ Organization) Resource {
	panic('titlebar: implement UserStore::set_current_organization')
}

fn missing_dispatch_action(_ ExternalAction, _ &Window) {
	panic('titlebar: implement Window::dispatch_action')
}

fn missing_stop_propagation() { panic('titlebar: implement Context::stop_propagation') }
