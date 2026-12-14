// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub fn (handle &ItemHandle) item_focus_handle(cx &App) Entity {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].focus_handle(cx)
}

pub fn (handle &ItemHandle) telemetry_event_text(_cx &App) []string {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].telemetry_event_text()
}

pub fn (handle &ItemHandle) tab_content(params TabContentParams, window &Window, cx &App) Element {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].tab_content(params, window, cx)
}

pub fn (handle &ItemHandle) tab_content_text(detail int, cx &App) string {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].tab_content_text(detail, cx)
}

pub fn (handle &ItemHandle) suggested_filename(cx &App) string {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].suggested_filename(cx)
}

pub fn (handle &ItemHandle) tab_icon(window &Window, cx &App) []Icon {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].tab_icon(window, cx)
}

pub fn (handle &ItemHandle) tab_tooltip_content(cx &App) []TabTooltipContent {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].tab_tooltip_content(cx)
}

pub fn (handle &ItemHandle) tab_tooltip_text(cx &App) []string {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].tab_tooltip_text(cx)
}

pub fn (handle &ItemHandle) project_path(cx &App) []ProjectPath {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].active_project_path(cx)
}

pub fn (handle &ItemHandle) buffer_kind(cx &App) ItemBufferKind {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].buffer_kind(cx)
}

pub fn (handle &ItemHandle) can_split(_cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].can_split()
}

pub fn (handle &ItemHandle) is_dirty(cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].is_dirty(cx)
}

pub fn (handle &ItemHandle) capability(cx &App) Capability {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].capability(cx)
}

pub fn (handle &ItemHandle) read_only_toggle_buffer(cx &App) []Entity {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].read_only_toggle_buffer(cx)
}

pub fn (handle &ItemHandle) has_deleted_file(cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].has_deleted_file(cx)
}

pub fn (handle &ItemHandle) has_conflict(cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].has_conflict(cx)
}

pub fn (handle &ItemHandle) can_save(cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].can_save(cx)
}

pub fn (handle &ItemHandle) can_save_as(cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].can_save_as(cx)
}

pub fn (handle &ItemHandle) act_as_type(type_id u64, cx &App) []AnyEntity {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].act_as_type(type_id, handle, cx)
}

pub fn (handle &ItemHandle) to_searchable_item_handle(cx &App) []Entity {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].as_searchable(handle, cx)
}

pub fn (handle &ItemHandle) breadcrumb_location(cx &App) ToolbarItemLocation {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].breadcrumb_location(cx)
}

pub fn (handle &ItemHandle) breadcrumbs(cx &App) []Breadcrumbs {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].breadcrumbs(cx)
}

pub fn (handle &ItemHandle) show_toolbar(_cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].show_toolbar()
}

pub fn (handle &ItemHandle) pixel_position_of_cursor(cx &App) ?Point {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].pixel_position_of_cursor(cx)
}

pub fn (handle &ItemHandle) preserve_preview(cx &App) bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].preserve_preview(cx)
}

pub fn (handle &ItemHandle) include_in_nav_history() bool {
	mut guard := read_recover(&handle.owner.get().value)
	defer { guard.drop() }
	return guard.get().values[0].include_in_nav_history()
}

pub fn (handle &ItemHandle) deactivated(window &Window, cx &App) {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	box.values[0].deactivated(window, &context)
}

pub fn (handle &ItemHandle) on_removed(cx &App) {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	box.values[0].on_removed(&context)
}

pub fn (handle &ItemHandle) workspace_deactivated(window &Window, cx &App) {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	box.values[0].workspace_deactivated(window, &context)
}

pub fn (handle &ItemHandle) navigate(data Event, window &Window, cx &App) bool {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].navigate(data, window, &context)
}

pub fn (handle &ItemHandle) save(options SaveOptions, project Entity, window &Window, cx &App) Task {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].save(options, project, window, &context)
}

pub fn (handle &ItemHandle) save_as(project Entity, path ProjectPath, window &Window, cx &App) Task {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].save_as(project, path, window, &context)
}

pub fn (handle &ItemHandle) reload(project Entity, window &Window, cx &App) Task {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].reload(project, window, &context)
}

pub fn (handle &ItemHandle) breadcrumb_prefix(window &Window, cx &App) []Element {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].breadcrumb_prefix(window, &context)
}

pub fn (handle &ItemHandle) handle_drop(active_pane &Entity, dropped &Event, window &Window, cx &App) bool {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].handle_drop(active_pane, dropped, window, &context)
}

pub fn (handle &ItemHandle) tab_extra_context_menu_actions(window &Window, cx &App) []MenuAction {
	mut guard := write_recover(&handle.owner.get().value)
	defer { guard.drop() }
	mut box := unsafe { guard.get() }
	mut context := cx.for_item(handle)
	defer { context.drop() }
	return box.values[0].tab_extra_context_menu_actions(window, &context)
}
