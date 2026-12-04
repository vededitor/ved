// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

pub struct TabContentParams implements IClone {
pub:
	detail     ?uint
	text_color string
	preview    bool
}

pub fn (editor &NotebookEditor) can_split() bool { return true }

pub fn (editor &NotebookEditor) clone_on_split() !NotebookEditor {
	return new_editor(editor.project().clone(), editor.notebook_item(), editor.host().clone())
}

pub fn (editor &NotebookEditor) buffer_kind() string { return 'Singleton' }

pub fn (editor &NotebookEditor) for_each_project_item(visitor fn (u64, &NotebookItem)) {
	item := editor.notebook_item()
	defer { drop_owned(item) }
	visitor(item.entity().id, &item)
}

pub fn (editor &NotebookEditor) tab_content_text(_ uint) !string {
	item := editor.notebook_item()
	defer { drop_owned(item) }
	path := item.path()
	host := editor.host()
	return host.path_file_name(host.resource.get(), &path.path)
}

pub fn (editor &NotebookEditor) tab_content(params &TabContentParams) !Node {
	mut node := Node{ kind: .label, text: editor.tab_content_text(params.detail or { uint(0) })!, color: params.text_color.clone(), styles: ['single_line'] }
	if params.preview { node.styles << 'italic' }
	result := node.clone()
	drop_owned(node)
	return result
}

pub fn (editor &NotebookEditor) tab_icon() ?string { return 'Book' }

pub fn (editor &NotebookEditor) show_toolbar() bool { return false }

// TODO: implement cursor pixel position.
pub fn (editor &NotebookEditor) pixel_position_of_cursor() ?Point { return none }

// TODO: implement searchable item access.
pub fn (editor &NotebookEditor) as_searchable() OptionalHandle { return optional_handle(none) }

pub fn (editor &NotebookEditor) set_nav_history(history Handle) {
	drop_owned(history) /* TODO */
}

pub fn (editor &NotebookEditor) can_save() bool { return true }

pub fn (editor &NotebookEditor) save(project Handle) !Handle {
	return editor.save_impl(SaveDestination{}, project)
}

pub fn (editor &NotebookEditor) save_as(project Handle, path ProjectPath) !Handle {
	return editor.save_impl(SaveDestination{ new_path: true, path: path }, project)
}

pub fn (editor &NotebookEditor) is_dirty() !bool {
	return editor.has_structural_changes() || editor.has_content_changes()!
}

pub fn for_project_item(project Handle, item NotebookItem, host Host) !NotebookEditor {
	return new_editor(project, item, host)
}
