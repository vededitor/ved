// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

// Typed boundaries for unavailable GPUI, Workspace, DiffMultibuffer, GitPanel,
// settings, telemetry and database modules. Borrowed inputs cannot be retained
// by a callback without cloning; owned inputs transfer to the adapter.
pub struct Host {
pub:
	create_diff_buffer_list fn (&NativeHandle, DiffBase) !NativeHandle = missing_create_list
	create_diff fn (CreateDiffSpec) !NativeHandle = missing_create_diff
	create_item fn (&NativeHandle, &NativeHandle, &NativeHandle) !NativeHandle = missing_create_item
	subscribe fn (&NativeHandle, &WeakHandle, SubscriptionKind) !NativeHandle = missing_subscribe
	diff_resource fn (&NativeHandle, NativeKind) !NativeHandle = missing_resource
	diff_base fn (&NativeHandle) !DiffBase = missing_diff_base
	repository_id fn (&NativeHandle) !u64 = missing_repository_id
	diff_repo fn (&NativeHandle) ![]NativeHandle = missing_repo
	set_diff_repo fn (&NativeHandle, []NativeHandle) ! = missing_set_repo
	diff_snapshot fn (&NativeHandle) !DiffSnapshot = missing_snapshot
	diff_operation fn (&NativeHandle, DiffOperation) ! = missing_operation
	navigate fn (&NativeHandle, NativeHandle) !bool = missing_navigate
	project_items fn (&NativeHandle) ![]ProjectItem = missing_project_items
	active_project_path fn (&NativeHandle) ![]ProjectPath = missing_active_path
	save fn (&NativeHandle, SaveOptions, NativeHandle) !Task = missing_save
	reload fn (&NativeHandle, NativeHandle) !Task = missing_reload
	to_item_events fn (&EditorEvent) ![]ItemEvent = missing_item_events
	emit_editor_event fn (&NativeHandle, EditorEvent) ! = missing_emit
	notify fn (&NativeHandle) ! = missing_notify
	diff_base_setting fn (&NativeHandle) !DiffBaseSetting = missing_setting
	update_diff_base_setting fn (&NativeHandle, fn (DiffBaseSetting) DiffBaseSetting) ! = missing_update_setting
	active_repository fn (&NativeHandle) ![]NativeHandle = missing_active_repo
	activate_item fn (&NativeHandle, &NativeHandle, bool, bool) ! = missing_activate
	add_item fn (&NativeHandle, &NativeHandle, bool) ! = missing_add_item
	register_actions fn (&NativeHandle, []Action) ! = missing_register_actions
	register_serializable fn (&string) ! = missing_register_serializable
	deploy_sibling fn (&NativeHandle, Action) ! = missing_deploy_sibling
	telemetry fn (&string, &string) ! = missing_telemetry
	panel_state fn (&NativeHandle) !PanelState = missing_panel
	panel_action fn (&NativeHandle, Action) ! = missing_panel_action
	focus fn (&NativeHandle) ! = missing_focus
	defer_action fn (Action) ! = missing_defer
	database_write fn (&string, u64, u64, &string) ! = missing_database_write
	database_read fn (&string, u64, u64) ![]string = missing_database_read
}

fn missing_create_list(_ &NativeHandle, _ DiffBase) !NativeHandle { return error('missing DiffBufferList::new adapter') }
fn missing_create_diff(_ CreateDiffSpec) !NativeHandle { return error('missing DiffMultibuffer::new adapter') }
fn missing_create_item(_ &NativeHandle, _ &NativeHandle, _ &NativeHandle) !NativeHandle { return error('missing GPUI ProjectDiff entity constructor') }
fn missing_subscribe(_ &NativeHandle, _ &WeakHandle, _ SubscriptionKind) !NativeHandle { return error('missing GPUI subscription adapter') }
fn missing_resource(_ &NativeHandle, _ NativeKind) !NativeHandle { return error('missing DiffMultibuffer resource adapter') }
fn missing_repo(_ &NativeHandle) ![]NativeHandle { return error('missing DiffMultibuffer::repo adapter') }
fn missing_set_repo(_ &NativeHandle, _ []NativeHandle) ! { return error('missing DiffMultibuffer::set_repo adapter') }
fn missing_snapshot(_ &NativeHandle) !DiffSnapshot { return error('missing DiffMultibuffer snapshot adapter') }
fn missing_operation(_ &NativeHandle, _ DiffOperation) ! { return error('missing DiffMultibuffer operation adapter') }
fn missing_navigate(_ &NativeHandle, _ NativeHandle) !bool { return error('missing DiffMultibuffer::navigate adapter') }
fn missing_project_items(_ &NativeHandle) ![]ProjectItem { return error('missing DiffMultibuffer::for_each_project_item adapter') }
fn missing_active_path(_ &NativeHandle) ![]ProjectPath { return error('missing DiffMultibuffer::active_project_path adapter') }
fn missing_save(_ &NativeHandle, _ SaveOptions, _ NativeHandle) !Task { return error('missing DiffMultibuffer::save adapter') }
fn missing_reload(_ &NativeHandle, _ NativeHandle) !Task { return error('missing DiffMultibuffer::reload adapter') }
fn missing_item_events(_ &EditorEvent) ![]ItemEvent { return error('missing Editor::to_item_events adapter') }
fn missing_emit(_ &NativeHandle, _ EditorEvent) ! { return error('missing GPUI editor event adapter') }
fn missing_notify(_ &NativeHandle) ! { return error('missing GPUI notify adapter') }
fn missing_setting(_ &NativeHandle) !DiffBaseSetting { return error('missing GitStore::diff_base adapter') }
fn missing_update_setting(_ &NativeHandle, _ fn (DiffBaseSetting) DiffBaseSetting) ! { return error('missing settings::update_settings_file adapter') }
fn missing_active_repo(_ &NativeHandle) ![]NativeHandle { return error('missing Project::active_repository adapter') }
fn missing_activate(_ &NativeHandle, _ &NativeHandle, _ bool, _ bool) ! { return error('missing Workspace::activate_item adapter') }
fn missing_add_item(_ &NativeHandle, _ &NativeHandle, _ bool) ! { return error('missing Workspace::add_item_to_active_pane adapter') }
fn missing_register_actions(_ &NativeHandle, _ []Action) ! { return error('missing Workspace::register_action adapter') }
fn missing_register_serializable(_ &string) ! { return error('missing Workspace::register_serializable_item adapter') }
fn missing_deploy_sibling(_ &NativeHandle, _ Action) ! { return error('missing BranchDiff/StagedDiff/UnstagedDiff deployment adapter') }
fn missing_telemetry(_ &string, _ &string) ! { return error('missing telemetry::event adapter') }
fn missing_panel(_ &NativeHandle) !PanelState { return error('missing Workspace::panel<GitPanel> adapter') }
fn missing_panel_action(_ &NativeHandle, _ Action) ! { return error('missing GitPanel stage/unstage adapter') }
fn missing_focus(_ &NativeHandle) ! { return error('missing FocusHandle::focus adapter') }
fn missing_defer(_ Action) ! { return error('missing GPUI deferred action dispatch adapter') }
fn missing_database_write(_ &string, _ u64, _ u64, _ &string) ! { return error('missing ProjectDiffDb write adapter') }
fn missing_database_read(_ &string, _ u64, _ u64) ![]string { return error('missing ProjectDiffDb select-row adapter') }

fn missing_diff_base(_ &NativeHandle) !DiffBase { return error('missing DiffMultibuffer::diff_base adapter') }

fn missing_repository_id(_ &NativeHandle) !u64 { return error('missing Repository::id adapter') }
