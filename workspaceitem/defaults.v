// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub fn default_tab_content(item &Item, params TabContentParams, _window &Window, cx &App) Element {
	return Element{ kind: 'label', text: item.tab_content_text(params.detail or { 0 }, cx), single_line: true, color: params.text_color() }
}

pub fn default_suggested_filename(item &Item, cx &App) string {
	return item.tab_content_text(0, cx)
}

pub fn default_tab_icon(_window &Window, _cx &App) []Icon { return []Icon{} }

pub fn default_tab_tooltip_text(_cx &App) []string { return []string{} }

pub fn default_tab_tooltip_content(item &Item, cx &App) []TabTooltipContent {
	text := item.tab_tooltip_text(cx)
	if text.len == 0 { return []TabTooltipContent{} }
	return [text_tooltip(text[0].clone())]
}

pub fn default_to_item_events(_event &Event, mut _visitor ItemEventVisitor) {}

pub fn default_deactivated(_window &Window, _cx &App) {}

pub fn default_discarded(project Entity, _window &Window, _cx &App) { drop_owned(project) }

pub fn default_on_removed(_cx &App) {}

pub fn default_workspace_deactivated(_window &Window, _cx &App) {}

pub fn default_pane_changed(_new_pane_id u64, _cx &App) {}

pub fn default_navigate(data Event, _window &Window, _cx &App) bool {
	drop_owned(data)
	return false
}

pub fn default_telemetry_event_text() []string { return []string{} }

pub fn default_for_each_project_item(_cx &App, mut _visitor ProjectItemVisitor) {}

pub fn default_buffer_kind(_cx &App) ItemBufferKind { return .none }

struct ActivePathCollector implements Drop {
mut:
	result []ProjectPath
}

@[markused]
fn (mut visitor ActivePathCollector) drop() { visitor.result = []ProjectPath{} }

fn (mut visitor ActivePathCollector) visit(_id u64, item &ProjectModel, cx &App) {
	visitor.result = item.project_path(cx)
}

pub fn default_active_project_path(item &Item, cx &App) []ProjectPath {
	if item.buffer_kind(cx) != .singleton { return []ProjectPath{} }
	mut visitors := [ActivePathCollector{}]
	item.for_each_project_item(cx, mut visitors[0])
	result := visitors[0].result.clone()
	visitors = []ActivePathCollector{}
	return result
}

pub fn default_set_nav_history(history Entity, _window &Window, _cx &App) { drop_owned(history) }

pub fn default_can_split() bool { return false }

pub fn default_clone_on_split(_workspace_id ?u64, _window &Window, _cx &App) Task {
	panic('clone_on_split() must be implemented if can_split() returns true')
}

pub fn default_is_dirty(_cx &App) bool { return false }

pub fn default_capability(_cx &App) Capability { return .read_write }

pub fn default_read_only_toggle_buffer(_cx &App) []Entity { return []Entity{} }

pub fn default_has_deleted_file(_cx &App) bool { return false }

pub fn default_has_conflict(_cx &App) bool { return false }

pub fn default_can_save(_cx &App) bool { return false }

pub fn default_can_save_as(_cx &App) bool { return false }

pub fn default_save(_options SaveOptions, _project Entity, _window &Window, _cx &App) Task {
	panic('save() must be implemented if can_save() returns true')
}

pub fn default_save_as(_project Entity, _path ProjectPath, _window &Window, _cx &App) Task {
	panic('save_as() must be implemented if can_save() returns true')
}

pub fn default_reload(_project Entity, _window &Window, _cx &App) Task {
	panic('reload() must be implemented if can_save() returns true')
}

pub fn default_act_as_type(type_id u64, handle &ItemHandle, _cx &App) []AnyEntity {
	if type_id == handle.type_id() { return [handle.to_any_entity()] }
	return []AnyEntity{}
}

pub fn default_as_searchable(_handle &ItemHandle, _cx &App) []Entity { return []Entity{} }

pub fn default_breadcrumb_location(_cx &App) ToolbarItemLocation { return ToolbarItemLocation{} }

pub fn default_breadcrumbs(_cx &App) []Breadcrumbs { return []Breadcrumbs{} }

pub fn default_breadcrumb_prefix(_window &Window, _cx &App) []Element { return []Element{} }

pub fn default_added_to_workspace(_workspace &Workspace, _window &Window, _cx &App) {}

pub fn default_show_toolbar() bool { return true }

pub fn default_pixel_position_of_cursor(_cx &App) ?Point { return none }

pub fn default_preserve_preview(_cx &App) bool { return false }

pub fn default_include_in_nav_history() bool { return true }

pub fn default_handle_drop(_pane &Entity, _dropped &Event, _window &Window, _cx &App) bool {
	return false
}

pub fn default_tab_extra_context_menu_actions(_window &Window, _cx &App) []MenuAction {
	return []MenuAction{}
}

pub fn default_project_item_kind() []ProjectItemKind { return []ProjectItemKind{} }

pub fn default_for_broken_project_item(_path &string, _local bool, _failure &IError, _window &Window, _cx &App) []Entity {
	return []Entity{}
}

pub fn default_update_agent_location(_location Anchor, _window &Window, _cx &App) {}
