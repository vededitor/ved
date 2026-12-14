// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer

pub fn (editor &SplittableEditor) tab_content_text(detail int) !string {
	return editor.host.request(&editor.rhs, HostCall{kind: .tab_content_text, integer: detail}, .text)!.text
}

pub fn (editor &SplittableEditor) tab_tooltip_text() !OptionalText {
	return OptionalText{value: editor.host.request(&editor.rhs, HostCall{kind: .tab_tooltip_text}, .optional_text)!.optional_text}
}

pub struct OptionalText { pub: value ?string }
pub struct OptionalIcon { pub: value ?Icon }
pub struct OptionalPath { pub: value ?ProjectPath }
pub struct OptionalBreadcrumbs { pub: value ?Breadcrumbs }
pub struct OptionalPixelPoint { pub: value ?PixelPoint }

pub fn (editor &SplittableEditor) tab_icon() !OptionalIcon {
	return OptionalIcon{value: editor.host.request(&editor.rhs, HostCall{kind: .tab_icon}, .optional_icon)!.icon}
}

pub fn (editor &SplittableEditor) tab_content(params TabContentParams) !UiElement {
	return editor.host.request(&editor.rhs, HostCall{kind: .tab_content, tab_params: params}, .element)!.element
}

pub fn (editor &SplittableEditor) to_item_events(event &EditorEvent, emit fn (ItemEvent)) ! {
	reply := editor.host.request(&editor.rhs, HostCall{kind: .to_item_events, editor_event: event.clone()}, .item_events)!
	for item in reply.item_events { emit(item) }
}

pub fn (editor &SplittableEditor) for_each_project_item(visit fn (&ProjectItem)) ! {
	reply := editor.host.request(&editor.rhs, HostCall{kind: .project_items}, .project_items)!
	for index in 0 .. reply.project_items.len { visit(&reply.project_items[index]) }
}

pub fn (editor &SplittableEditor) buffer_kind() !ItemBufferKind {
	return editor.host.request(&editor.rhs, HostCall{kind: .buffer_kind}, .buffer_kind)!.buffer_kind
}

pub fn (editor &SplittableEditor) active_project_path() !OptionalPath {
	return OptionalPath{value: editor.host.request(&editor.rhs, HostCall{kind: .active_project_path}, .path)!.path}
}

pub fn (editor &SplittableEditor) is_dirty() !bool { return editor.host.request(&editor.rhs, HostCall{kind: .is_dirty}, .boolean)!.boolean }
pub fn (editor &SplittableEditor) has_conflict() !bool { return editor.host.request(&editor.rhs, HostCall{kind: .has_conflict}, .boolean)!.boolean }
pub fn (editor &SplittableEditor) has_deleted_file() !bool { return editor.host.request(&editor.rhs, HostCall{kind: .has_deleted_file}, .boolean)!.boolean }
pub fn (editor &SplittableEditor) capability() !multibuffer.Capability { return editor.host.request(&editor.rhs, HostCall{kind: .capability}, .capability)!.capability }
pub fn (editor &SplittableEditor) can_save() !bool { return editor.host.request(&editor.rhs, HostCall{kind: .can_save}, .boolean)!.boolean }
pub fn (editor &SplittableEditor) can_save_as() !bool { return editor.host.request(&editor.rhs, HostCall{kind: .can_save_as}, .boolean)!.boolean }

pub fn (editor &SplittableEditor) save(options SaveOptions, project &NativeHandle) !NativeHandle {
	return editor.host.handle(&editor.rhs, HostCall{kind: .save, save_options: options, related: [project.clone()]})
}

pub fn (editor &SplittableEditor) save_as(project &NativeHandle, path ProjectPath) !NativeHandle {
	return editor.host.handle(&editor.rhs, HostCall{kind: .save_as, project_path: path, related: [project.clone()]})
}

pub fn (editor &SplittableEditor) reload(project &NativeHandle) !NativeHandle {
	return editor.host.handle(&editor.rhs, HostCall{kind: .reload, related: [project.clone()]})
}

pub fn (editor &SplittableEditor) navigate(data NativeHandle) !bool {
	return editor.host.request(editor.focused_handle(), HostCall{kind: .navigate, related: [data]}, .boolean)!.boolean
}

pub fn (editor &SplittableEditor) deactivated() ! {
	editor.host.command(editor.focused_handle(), HostCall{kind: .deactivated})!
}

pub fn (mut editor SplittableEditor) added_to_workspace(workspace &NativeHandle) ! {
	editor.workspace = workspace.downgrade()
	editor.host.command(&editor.rhs, HostCall{kind: .added_to_workspace, related: [workspace.clone()]})!
	if editor.lhs.len > 0 { editor.host.command(&editor.lhs[0].editor, HostCall{kind: .added_to_workspace, related: [workspace.clone()]})! }
}

pub fn (editor &SplittableEditor) as_searchable() !NativeHandle { return editor.owner.upgrade() or { return error('split entity has been released') } }

pub fn (editor &SplittableEditor) breadcrumb_location() !ToolbarLocation {
	return editor.host.request(&editor.rhs, HostCall{kind: .breadcrumb_location}, .toolbar)!.toolbar
}

pub fn (editor &SplittableEditor) breadcrumbs() !OptionalBreadcrumbs {
	return OptionalBreadcrumbs{value: editor.host.request(&editor.rhs, HostCall{kind: .breadcrumbs}, .breadcrumbs)!.breadcrumbs}
}

pub fn (editor &SplittableEditor) pixel_position_of_cursor() !OptionalPixelPoint {
	return OptionalPixelPoint{value: editor.host.request(editor.focused_handle(), HostCall{kind: .pixel_position}, .optional_point)!.pixel_point}
}

pub fn (editor &SplittableEditor) act_as_type(kind EntityType) ?NativeHandle {
	return match kind {
		.splittable_editor { editor.owner.upgrade() }
		.editor { editor.rhs.clone() }
		.other { none }
	}
}

pub fn (editor &SplittableEditor) focus_handle() !NativeHandle {
	return editor.host.handle(editor.focused_handle(), HostCall{kind: .focus_handle})
}
