// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import os

fn (mut editor Editor) trash_project_entry(confirm bool) ! {
	if !editor.project.focused { return error('Select a file or folder in the project sidebar first.') }
	source := editor.project.tree.copy_entry_source(editor.project.selected)!
	if confirm {
		name := editor.project.tree.entries[editor.project.selected].name.clone()
		defer { drop_owned(name) }
		dirty := editor.has_unsaved_trash_tabs(&source)
		if !editor.confirm_project_trash(&name, dirty)! { return }
	}
	mut entry := editorapp.plan_project_trash(source)!
	entry.trash_path = editor.window.trash_file(&entry.source.entry.path)!
	clear_clipboard := entry.source.contains_path(&editor.project_copy_source.entry.path)
	editor.refresh_after_project_trash(&entry.source.entry.path, clear_clipboard)
	editor.record_project_change(ProjectChange{ kind: .trash, trash: entry })
}

fn (editor &Editor) has_unsaved_trash_tabs(source &editorapp.ProjectCopySource) bool {
	for index in 0 .. editor.tabs.len {
		document := &editor.tabs[index].document
		if document.is_dirty() && source.contains_path(&document.path) { return true }
	}
	return false
}

fn (mut editor Editor) confirm_project_trash(name &string, dirty bool) !bool {
	message := 'Move “${*name}” to Trash?'
	defer { drop_owned(message) }
	detail := if dirty { 'Unsaved changes will stay in their open tabs. Use Save As to keep them.' } else { '' }
	return editor.window.confirm_file_action(&message, &detail, 'Trash', '', true)! == .primary
}

fn (mut editor Editor) refresh_after_project_trash(path &string, clear_clipboard bool) {
	editor.cancel_project_expansion()
	if clear_clipboard {
		editor.project_copy_source = editorapp.ProjectCopySource{}
		editor.project_cut_pending = false
	}
	editor.check_disk_changes()
	editor.report('Moved to Trash: ' + *path)
}

fn (mut editor Editor) restore_project_trash(index int) ! {
	editor.project.changes[index].trash.restore()!
	editor.cancel_project_expansion()
	editor.check_disk_changes()
	if selected := editor.project.tree.reveal_entry(&editor.project.changes[index].trash.source.entry) {
		editor.project.selected = selected
		editor.rebuild_project_rows()
		editor.reveal_project_selection()
	}
	editor.report('Restored from Trash: ' + editor.project.changes[index].trash.source.entry.path)
}

fn (mut editor Editor) redo_project_trash(index int) !bool {
	path := editor.project.changes[index].trash.source.entry.path.clone()
	defer { drop_owned(path) }
	name := os.file_name(path.clone())
	defer { drop_owned(name) }
	dirty := editor.has_unsaved_trash_tabs(&editor.project.changes[index].trash.source)
	if !editor.confirm_project_trash(&name, dirty)! { return false }
	editor.project.changes[index].trash.validate_redo()!
	editor.project.changes[index].trash.trash_path = editor.window.trash_file(&path)!
	clear_clipboard := editor.project.changes[index].trash.source.contains_path(&editor.project_copy_source.entry.path)
	editor.refresh_after_project_trash(&path, clear_clipboard)
	return true
}
