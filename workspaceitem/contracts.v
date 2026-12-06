// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub interface ProjectModel {
	entry_id(cx &App) ?u64
	project_path(cx &App) []ProjectPath
}

pub interface ProjectItemVisitor {
mut:
	visit(id u64, model &ProjectModel, cx &App)
}

pub interface ItemEventVisitor {
mut:
	emit(event ItemEvent)
}

pub interface ItemEventHandler {
	handle(event ItemEvent, window &Window, cx &App)
}

// V interfaces have no default bodies. The default_* functions below preserve
// every Rust default and can be called by concrete sibling item types. Dynamic
// Entity forwarding calls this real interface, including user overrides.
pub interface Item {
	focus_handle(cx &App) Entity
	render(window &Window, cx &App) Element
	tab_content(params TabContentParams, window &Window, cx &App) Element
	tab_content_text(detail int, cx &App) string
	suggested_filename(cx &App) string
	tab_icon(window &Window, cx &App) []Icon
	tab_tooltip_text(cx &App) []string
	tab_tooltip_content(cx &App) []TabTooltipContent
	to_item_events(event &Event, mut visitor ItemEventVisitor)
	discarded(project Entity, window &Window, cx &App)
	on_removed(cx &App)
	telemetry_event_text() []string
	for_each_project_item(cx &App, mut visitor ProjectItemVisitor)
	buffer_kind(cx &App) ItemBufferKind
	active_project_path(cx &App) []ProjectPath
	can_split() bool
	is_dirty(cx &App) bool
	capability(cx &App) Capability
	read_only_toggle_buffer(cx &App) []Entity
	has_deleted_file(cx &App) bool
	has_conflict(cx &App) bool
	can_save(cx &App) bool
	can_save_as(cx &App) bool
	act_as_type(type_id u64, self_handle &ItemHandle, cx &App) []AnyEntity
	as_searchable(self_handle &ItemHandle, cx &App) []Entity
	breadcrumb_location(cx &App) ToolbarItemLocation
	breadcrumbs(cx &App) []Breadcrumbs
	show_toolbar() bool
	pixel_position_of_cursor(cx &App) ?Point
	preserve_preview(cx &App) bool
	include_in_nav_history() bool
	handle_drop(active_pane &Entity, dropped &Event, window &Window, cx &App) bool
mut:
	deactivated(window &Window, cx &App)
	workspace_deactivated(window &Window, cx &App)
	pane_changed(new_pane_id u64, cx &App)
	navigate(data Event, window &Window, cx &App) bool
	set_nav_history(history Entity, window &Window, cx &App)
	clone_on_split(workspace_id ?u64, window &Window, cx &App) Task
	save(options SaveOptions, project Entity, window &Window, cx &App) Task
	save_as(project Entity, path ProjectPath, window &Window, cx &App) Task
	reload(project Entity, window &Window, cx &App) Task
	breadcrumb_prefix(window &Window, cx &App) []Element
	added_to_workspace(workspace &Workspace, window &Window, cx &App)
	tab_extra_context_menu_actions(window &Window, cx &App) []MenuAction
}

pub interface SerializableItem {
	serialized_item_kind() string
	should_serialize(event &Event) bool
mut:
	serialize(workspace &Workspace, item_id u64, closing bool, cx &App) []Task
}

pub interface SerializableFactory {
	serialized_item_kind() string
	cleanup(workspace_id u64, alive_items []u64, window &Window, cx &App) Task
	deserialize(project Entity, workspace WeakWorkspace, workspace_id u64, item_id u64, window &Window, cx &App) Task
}

pub interface ProjectItemFactory {
	project_item_kind() []ProjectItemKind
	for_project_item(project Entity, pane &[]Entity, item Entity, window &Window, cx &App) Item
	for_broken_project_item(abs_path &string, is_local bool, failure &IError, window &Window, cx &App) []Entity
}

pub struct ProjectItemKind implements IClone {
pub:
	value string
}

pub interface FollowableItem {
	remote_id() ?ViewId
	to_follow_event(event &Event) ?FollowEvent
	is_project_item(window &Window, cx &App) bool
	dedup(existing &Item, window &Window, cx &App) ?Dedup
mut:
	to_state_proto(window &Window, cx &App) []ProtocolValue
	add_event_to_update_proto(event &Event, mut update UpdateSlot, window &Window, cx &App) bool
	apply_update_proto(project &Entity, message ProtocolValue, window &Window, cx &App) Task
	set_leader_id(leader_id ?CollaboratorId, window &Window, cx &App)
	update_agent_location(location Anchor, window &Window, cx &App)
}

pub interface FollowableFactory {
	from_state_proto(workspace Entity, id ViewId, mut state UpdateSlot, window &Window, cx &App) []Task
}

pub struct UpdateSlot {
pub mut:
	value []ProtocolValue
}

pub fn serializable_cleanup(factory &SerializableFactory, workspace_id u64, alive []u64, window &Window, cx &App) Task {
	return factory.cleanup(workspace_id, alive, window, cx)
}

pub fn serializable_deserialize(factory &SerializableFactory, project Entity, workspace WeakWorkspace, workspace_id u64, item_id u64, window &Window, cx &App) Task {
	return factory.deserialize(project, workspace, workspace_id, item_id, window, cx)
}

pub fn for_project_item(factory &ProjectItemFactory, project Entity, pane &[]Entity, item Entity, window &Window, cx &App) Item {
	return factory.for_project_item(project, pane, item, window, cx)
}

pub fn followable_from_state_proto(factory &FollowableFactory, workspace Entity, id ViewId, mut state UpdateSlot, window &Window, cx &App) []Task {
	return factory.from_state_proto(workspace, id, mut state, window, cx)
}
