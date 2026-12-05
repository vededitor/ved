// SPDX-License-Identifier: GPL-3.0-or-later
module imageviewer

pub fn to_item_events(_ ImageViewEvent) []ItemEvent { return [.update_tab, .update_breadcrumbs] }

pub fn (view &ImageView) for_each_project_item(mut visitor ProjectItemVisitor) {
	visitor.visit(view.image_item.id(), &view.image_item)
}

pub fn (view &ImageView) tab_tooltip_text(mut host Host) ?string {
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	if snapshot.absolute_path.len == 0 { return none }
	return compact_snapshot_path(&snapshot, mut host)
}

fn compact_snapshot_path(snapshot &ImageSnapshot, mut host Host) string {
	return host.compact_path(&snapshot.absolute_path[0])
}

pub fn (view &ImageView) tab_content(params TabParams, mut host Host) Node {
	mut settings := host.settings()
	defer { settings.drop() }
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	mut color := params.text_color.clone()
	if settings.git_status {
		status := host.git_status(&view.project, &snapshot.project_path)
		if entry := host.git_entry(&view.project, &snapshot.project_path) {
			color = host.git_label_color(status, entry.ignored, params.selected)
		}
	}
	mut properties := {
		'single_line': 'true'
		'color':       color
	}
	if params.preview { properties['italic'] = 'true' }
	return Node{ kind: .label, text: view.tab_content_text(params.detail or { 0 }, mut host), properties: properties }
}

pub fn (view &ImageView) tab_content_text(_ uint, mut host Host) string {
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	return snapshot.filename.clone()
}

pub fn (view &ImageView) tab_icon(mut host Host) ?Node {
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	if snapshot.absolute_path.len == 0 { return none }
	mut settings := host.settings()
	defer { settings.drop() }
	if !settings.file_icons { return none }
	return snapshot_icon(&snapshot, mut host)
}

fn snapshot_icon(snapshot &ImageSnapshot, mut host Host) ?Node {
	icon := host.file_icon(&snapshot.absolute_path[0]) or { return none }
	return Node{ kind: .icon, text: icon }
}

pub fn (view &ImageView) breadcrumb_location(mut host Host) Location {
	mut settings := host.settings()
	defer { settings.drop() }
	return if settings.breadcrumbs { .primary_left } else { .hidden }
}

pub fn (view &ImageView) breadcrumbs(mut host Host) ?Breadcrumbs {
	text := breadcrumbs_text_for_image(&view.project, &view.image_item, mut host)
	mut settings := host.settings()
	defer { settings.drop() }
	return Breadcrumbs{ text: text, font: settings.buffer_font.clone() }
}

pub fn (_ &ImageView) can_split() bool { return true }

pub fn (view &ImageView) clone_on_split(mut host Host) Entity {
	owner := host.allocate_view_identity()
	clone := ImageView{ identity: owner.downgrade(), image_item: view.image_item.clone(), project: view.project.clone(), focus: host.focus_handle(), zoom_level: view.zoom_level, pan_offset: view.pan_offset, image_size: view.image_size }
	return host.store_new_view(owner, clone)
}

pub fn (view &ImageView) has_deleted_file(mut host Host) bool {
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	return snapshot.deleted
}

pub fn (_ &ImageView) buffer_kind() string { return 'singleton' }

pub fn breadcrumbs_text_for_image(project &Entity, image_item &Entity, mut host Host) string {
	mut snapshot := host.image_snapshot(image_item)
	defer { snapshot.drop() }
	source := host.breadcrumb_source(project, &snapshot.project_path)
	mut file_path := snapshot.project_path.path.clone()
	if source.visible_worktrees > 1 && source.root_names.len > 0 {
		file_path = host.join_path(&source.root_names[0], &file_path)
	}
	return host.display_path(&file_path, source.path_style)
}

pub fn serialized_item_kind() string { return 'ImageView' }

pub fn (_ &ImageView) should_serialize(_ ImageViewEvent) bool { return false }

pub fn (view &ImageView) focus_handle() Entity { return view.focus.clone() }

pub fn for_project_item(identity &Entity, project Entity, image_item Entity, mut host Host) ImageView {
	return new_image_view(identity, image_item, project, mut host)
}

pub fn for_broken_project_item(path &FilePath, local bool, message string, mut host Host) ?InvalidItem {
	return InvalidItem{ native: host.invalid_item(path, local, message) }
}

pub fn init(mut host Host) {
	host.register_project_item('ImageView')
	host.register_serializable_item('ImageView')
}
