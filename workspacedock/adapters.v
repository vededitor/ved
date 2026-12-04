// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

// These boundaries replace only sibling GPUI/workspace/database implementations.
// The dock state machine, event handlers, resizing, menus and render plans are local.
pub struct WorkspaceApi {
pub:
	serialize                        fn (&NativeResource)                                   = missing_workspace_void
	set_zoom                         fn (&NativeResource, ?u64, ?DockPosition)              = missing_set_zoom
	set_zoom_position                fn (&NativeResource, DockPosition)                     = missing_workspace_position
	zoomed_position                  fn (&NativeResource) ?DockPosition                     = missing_zoomed_position
	emit_zoom_changed                fn (&NativeResource)                                   = missing_workspace_void
	dismiss_zoomed_items_to_reveal   fn (&NativeResource, DockPosition)                     = missing_workspace_position
	update_active_view_for_followers fn (&NativeResource)                                   = missing_workspace_void
	persist_panel_size_state         fn (&NativeResource, &string, PanelSizeState)          = missing_persist
	database_id                      fn (&NativeResource) ?i64                              = missing_database_id
	session_id                       fn (&NativeResource) ?string                           = missing_session_id
	read_persisted                   fn (&NativeResource, &string, &string) !PersistedValue = missing_read_persisted
	dock                             fn (&NativeResource, DockPosition) ?DockHandle         = missing_workspace_dock
	toggle_panel_flexible            fn (&NativeResource, &DockHandle, &PanelHandle)        = missing_toggle_panel
	hide_button                      fn (&NativeResource, &HideStatusItem)                  = missing_hide_button
}

fn missing_workspace_void(_ &NativeResource) {
	panic('workspacedock: Workspace adapter is not installed')
}

fn missing_set_zoom(_ &NativeResource, _ ?u64, _ ?DockPosition) {
	panic('workspacedock: Workspace.set_zoom adapter is not installed')
}

fn missing_workspace_position(_ &NativeResource, _ DockPosition) {
	panic('workspacedock: Workspace position adapter is not installed')
}

fn missing_zoomed_position(_ &NativeResource) ?DockPosition {
	panic('workspacedock: Workspace.zoomed_position adapter is not installed')
}

fn missing_persist(_ &NativeResource, _ &string, _ PanelSizeState) {
	panic('workspacedock: Workspace persistence adapter is not installed')
}

fn missing_database_id(_ &NativeResource) ?i64 {
	panic('workspacedock: Workspace.database_id adapter is not installed')
}

fn missing_session_id(_ &NativeResource) ?string {
	panic('workspacedock: Workspace.session_id adapter is not installed')
}

fn missing_read_persisted(_ &NativeResource, _ &string, _ &string) !PersistedValue {
	return error('workspacedock: KeyValueStore adapter is not installed')
}

fn missing_workspace_dock(_ &NativeResource, _ DockPosition) ?DockHandle {
	panic('workspacedock: Workspace dock lookup adapter is not installed')
}

fn missing_toggle_panel(_ &NativeResource, _ &DockHandle, _ &PanelHandle) {
	panic('workspacedock: Workspace flexible panel adapter is not installed')
}

fn missing_hide_button(_ &NativeResource, _ &HideStatusItem) {
	panic('workspacedock: status bar hide adapter is not installed')
}

pub struct HostApi {
pub:
	entity_id        fn (&NativeResource) u64                                   = missing_entity_id
	focus_handle     fn (&NativeResource) FocusHandle                           = missing_focus_handle
	notify           fn (&NativeResource)                                       = missing_host_void
	focus            fn (&NativeResource, FocusHandle)                          = missing_focus
	contains_focused fn (&NativeResource, FocusHandle) bool                     = missing_contains_focus
	settings         fn (&NativeResource) WorkspaceSettings                     = missing_settings
	modal_active     fn (&NativeResource, u64) bool                             = missing_modal_active
	subscribe        fn (&NativeResource, SubscriptionKind, u64) NativeResource = missing_subscribe
	bind_dock        fn (&NativeResource, DockListeners)                        = missing_bind_dock
	detach           fn (&NativeResource, Subscription)                         = missing_detach
	defer_persist    fn (&NativeResource, PersistTask)     = missing_defer_persist
	dispatch_action  fn (&NativeResource, &Action)         = missing_dispatch_action
	log_error        fn (&NativeResource, &string)         = missing_log_error
	hide_button      fn (&NativeResource, &HideStatusItem) = missing_hide_button
	platform_os      fn (&NativeResource) string           = missing_platform_os
}

fn missing_entity_id(_ &NativeResource) u64 {
	panic('workspacedock: GPUI entity adapter is not installed')
}

fn missing_focus_handle(_ &NativeResource) FocusHandle {
	panic('workspacedock: GPUI focus adapter is not installed')
}

fn missing_host_void(_ &NativeResource) {
	panic('workspacedock: GPUI notification adapter is not installed')
}

fn missing_focus(_ &NativeResource, _ FocusHandle) {
	panic('workspacedock: GPUI focus adapter is not installed')
}

fn missing_contains_focus(_ &NativeResource, _ FocusHandle) bool {
	panic('workspacedock: GPUI containment adapter is not installed')
}

fn missing_settings(_ &NativeResource) WorkspaceSettings {
	panic('workspacedock: SettingsStore adapter is not installed')
}

fn missing_modal_active(_ &NativeResource, _ u64) bool {
	panic('workspacedock: ModalLayer adapter is not installed')
}

fn missing_subscribe(_ &NativeResource, _ SubscriptionKind, _ u64) NativeResource {
	panic('workspacedock: GPUI subscription adapter is not installed')
}

fn missing_bind_dock(_ &NativeResource, _ DockListeners) {
	panic('workspacedock: GPUI weak listener adapter is not installed')
}

fn missing_detach(_ &NativeResource, _ Subscription) {
	panic('workspacedock: GPUI detached subscription adapter is not installed')
}

fn missing_defer_persist(_ &NativeResource, _ PersistTask) {
	panic('workspacedock: GPUI deferred task adapter is not installed')
}

fn missing_dispatch_action(_ &NativeResource, _ &Action) {
	panic('workspacedock: GPUI action adapter is not installed')
}

fn missing_log_error(_ &NativeResource, _ &string) {
	panic('workspacedock: error log adapter is not installed')
}

fn missing_platform_os(_ &NativeResource) string {
	panic('workspacedock: GPUI platform info adapter is not installed')
}

pub struct PersistEntry implements Owned {
pub:
	key   string
	state PanelSizeState
}

pub struct PersistTask implements Owned, Drop {
mut:
	workspace WeakWorkspace
	entries   []PersistEntry
}

pub fn (task &PersistTask) run() {
	mut workspace := task.workspace.upgrade() or { return }
	defer { workspace.drop() }
	state := workspace.owner.get()
	for entry in task.entries {
		state.api.persist_panel_size_state(&state.resource, &entry.key, entry.state)
	}
}

@[markused]
fn (mut task PersistTask) drop() {
	task.workspace.drop()
	for task.entries.len > 0 {
		entry := task.entries.pop()
		_ = entry
	}
	unsafe { task.entries.free() }
}

pub struct PersistedValue implements Owned {
pub:
	values []string
}
