// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

fn (mut editor Editor) begin_project_move(relocate bool) {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len {
		editor.report('Select a file or folder in the project sidebar first.')
		return
	}
	editor.status = ''
	if relocate {
		path := editor.project.tree.relative_entry_path(index) or { return }
		editor.begin_prompt(.move_project_entry, path)
	} else {
		editor.begin_prompt(.rename_project_entry, editor.project.tree.entries[index].name.clone())
	}
}

fn (mut editor Editor) move_project_entry(text &string, relocate bool) ! {
	index := editor.project.selected
	move := if relocate {
		editor.project.tree.entry_move(index, text)!
	} else {
		editor.project.tree.entry_rename(index, text)!
	}
	defer { drop_owned(move) }
	if move.source.path == move.destination.path {
		editor.dismiss_prompt()
		editor.status = ''
		editor.needs_redraw = true
		return
	}
	mut destination := move.destination_path()
	defer { drop_owned(destination) }
	if destination != move.source.path {
		for row in 0 .. editor.tabs.len {
			if move.destination_contains(&editor.tabs[row].document.path, &destination) {
				return error('An open tab already uses the destination.')
			}
		}
	}
	move.apply()!
	if selected := editor.project.tree.reveal_moved_entry(index, &move) {
		editor.project.selected = selected
		// Use the directory listing's spelling for subsequent project actions.
		destination = editor.project.tree.entries[selected].path.clone()
	}
	editor.rebuild_project_rows()
	for row in 0 .. editor.tabs.len {
		if path := move.retarget(&editor.tabs[row].document.path, &destination) {
			editor.tabs[row].document.path = path
		}
	}
	for row in 0 .. editor.closed_tabs.len {
		if path := move.retarget(&editor.closed_tabs[row].path, &destination) {
			editor.closed_tabs[row].path = path
		}
	}
	for row := editor.recent_files.len - 1; row >= 0; row-- {
		if path := move.retarget(&editor.recent_files[row], &destination) {
			editor.recent_files[row] = path
		}
		// A destination that was opened earlier may already be in the list.
		for newer in row + 1 .. editor.recent_files.len {
			if editor.recent_files[row] == editor.recent_files[newer] {
				editor.recent_files.delete(row)
				break
			}
		}
	}
	move_navigation_paths(mut editor.navigation_back, &move, &destination)
	move_navigation_paths(mut editor.navigation_forward, &move, &destination)
	editor.dismiss_prompt()
	editor.reveal_project_selection()
	editor.report(if relocate { 'Moved to ' + destination } else { 'Renamed to ' + destination })
}
