// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

fn (editor &Editor) project_folder_folding_command(index int) ?EditorCommand {
	$if macos {
		if !editor.project_menu_has_branch(index) || editor.project.rows.len == 0 { return none }
		if editor.project.tree.entries[index].path in editor.project.unfolded_folders {
			return .fold_project_directory
		}
		row := editor.project.rows[editor.project_visible_row(index)]
		if row.first != row.last { return .unfold_project_directory }
	}
	return none
}

fn (mut editor Editor) change_project_folder_folding(command EditorCommand) {
	index := editor.project.selected
	available := editor.project_folder_folding_command(index) or { return }
	if !editor.project.focused || available != command { return }
	view := editor.project_view()
	defer { drop_owned(view) }
	if command == .unfold_project_directory {
		row := editor.project.rows[editor.project_visible_row(index)]
		for parent in row.first .. row.last {
			path := &editor.project.tree.entries[parent].path
			editor.project.unfolded_folders[path.clone()] = true
		}
	} else {
		// Read the chain even when a directory is collapsed in the sidebar.
		mut path := editor.project_entry_path(index)
		defer { drop_owned(path) }
		for {
			editor.project.unfolded_folders.delete(path.clone())
			if editor.project.unfolded_folders.len == 0 { break }
			path = editorapp.project_only_folder_child(&path) or { break }
		}
	}
	editor.project.rows_revision = none
	editor.restore_project_view(&view)
	editor.needs_redraw = true
}

fn (mut editor Editor) move_unfolded_project_folders(move &editorapp.ProjectEntryMove, destination &string) {
	if editor.project.unfolded_folders.len == 0 { return }
	mut unfolded := map[string]bool{}
	for path, _ in editor.project.unfolded_folders {
		updated := move.retarget(&path, destination) or { path.clone() }
		unfolded[updated] = true
	}
	editor.project.unfolded_folders = unfolded
}
