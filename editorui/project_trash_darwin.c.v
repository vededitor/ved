// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

fn (mut editor Editor) trash_project_entry(confirm bool) ! {
	if !editor.project.focused { return error('Select a file or folder in the project sidebar first.') }
	source := editor.project.tree.copy_entry_source(editor.project.selected)!
	defer { drop_owned(source) }
	if confirm {
		message := 'Move “${editor.project.tree.entries[editor.project.selected].name}” to Trash?'
		defer { drop_owned(message) }
		mut detail := ''
		for index in 0 .. editor.tabs.len {
			tab := &editor.tabs[index]
			if tab.document.is_dirty() && source.contains_path(&tab.document.path) {
				detail = 'Unsaved changes will stay in their open tabs. Use Save As to keep them.'
				break
			}
		}
		if editor.window.confirm_file_action(&message, &detail, 'Trash', '', true)! != .primary { return }
	}
	source.validate_trash()!
	editor.window.trash_file(&source.entry.path)!
	editor.cancel_project_expansion()
	if source.contains_path(&editor.project_copy_source.entry.path) {
		editor.project_copy_source = editorapp.ProjectCopySource{}
		editor.project_cut_pending = false
	}
	editor.check_disk_changes()
	editor.report('Moved to Trash: ' + source.entry.path)
}
