// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

fn (mut editor Editor) begin_project_rename() {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len {
		editor.report('Select a file or folder in the project sidebar first.')
		return
	}
	editor.status = ''
	editor.begin_prompt(.rename_project_entry, editor.project.tree.entries[index].name.clone())
}

fn (mut editor Editor) rename_project_entry(name &string) {
	index := editor.project.selected
	rename := editor.project.tree.entry_rename(index, name) or {
		editor.report(err.msg())
		return
	}
	defer { drop_owned(rename) }
	if rename.source == rename.destination.path {
		editor.dismiss_prompt()
		editor.needs_redraw = true
		return
	}
	for row in 0 .. editor.tabs.len {
		if rename.destination_contains(&editor.tabs[row].document.path) {
			editor.report('An open tab already uses the rename destination.')
			return
		}
	}
	rename.apply() or {
		editor.report(err.msg())
		return
	}
	for row in 0 .. editor.tabs.len {
		if path := rename.retarget(&editor.tabs[row].document.path) {
			editor.tabs[row].document.path = path
		}
	}
	for row in 0 .. editor.closed_tabs.len {
		if path := rename.retarget(&editor.closed_tabs[row].path) {
			editor.closed_tabs[row].path = path
		}
	}
	editor.dismiss_prompt()
	if selected := editor.project.tree.reveal_renamed_entry(index, &rename) {
		editor.project.selected = selected
	}
	editor.reveal_project_selection()
	editor.report('Renamed to ' + rename.destination.path)
}
