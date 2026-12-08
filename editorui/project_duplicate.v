// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

fn (mut editor Editor) duplicate_project_entry() ! {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len {
		return error('Select a project file or folder to duplicate.')
	}
	editor.cancel_project_expansion()
	folder := editor.project.tree.entries[index].folder
	mut reserved_paths := []string{cap: editor.tabs.len}
	defer { drop_owned(reserved_paths) }
	for tab in 0 .. editor.tabs.len {
		path := &editor.tabs[tab].document.path
		if path.len > 0 { reserved_paths << path.clone() }
	}
	target := editor.project.tree.duplicate_entry(index, &reserved_paths)!
	defer { drop_owned(target) }
	mut open_error := ''.to_owned()
	if folder {
		if !editor.project.tree.entries[index].expanded { editor.project.tree.toggle(index) or {} }
	} else {
		editor.open_file(target.path.clone(), false, none) or {
			open_error = 'Created the copy but could not open it. ${err.msg()}'
		}
	}
	editor.focus_project()
	entry := editor.project.tree.reveal_entry(&target) or {
		editor.rebuild_project_rows()
		return error('Created the copy but could not reveal it in the project.')
	}
	editor.project.selected = entry
	editor.rebuild_project_rows()
	editor.reveal_project_selection()
	editor.begin_project_move(false)
	if open_error.len > 0 { editor.report(open_error) }
}
