// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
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
	editor.record_project_change(ProjectChange{ kind: .trash, entry: entry })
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
	editor.refresh_trashed_search_paths(path)
	editor.report('Moved to Trash: ' + *path)
}

// Closed disk results disappear with the entry. Open tabs and unsaved
// replacements still supply searchable text while the entry is in Trash.
fn (mut editor Editor) refresh_trashed_search_paths(path &string) {
	if editor.project_search.searched.len == 0 { return }
	prefix := *path + '/'
	defer { drop_owned(prefix) }
	mut stale := map[string]bool{}
	defer { drop_owned(stale) }
	for result in editor.project_search.matches {
		if result.path in stale { continue }
		absolute := os.join_path(editor.project_search.files.root, result.path)
		defer { drop_owned(absolute) }
		if absolute != *path && !absolute.starts_with(prefix) { continue }
		if editor.tab_for_exact_path(&absolute) != none || editor.unsaved_search_buffer(&absolute) != none {
			continue
		}
		stale[result.path.clone()] = true
	}
	for relative, _ in stale { editor.project_search.seen.delete(relative.clone()) }
	editor.project_search.remove_search_results(&stale)
	editor.rescan_project_paths(editor.project_search.files.root.clone())
}

fn (mut editor Editor) restore_project_trash(index int) ! {
	editor.project.changes[index].entry.restore()!
	editor.cancel_project_expansion()
	editor.check_disk_changes()
	if editor.project_search.searched.len > 0 {
		editor.rescan_project_paths(editor.project_search.files.root.clone())
	}
	if selected := editor.project.tree.reveal_entry(&editor.project.changes[index].entry.source.entry) {
		editor.project.selected = selected
		editor.rebuild_project_rows()
		editor.reveal_project_selection()
	}
	editor.report('Restored from Trash: ' + editor.project.changes[index].entry.source.entry.path)
}

fn (mut editor Editor) trash_project_history_entry(index int) !bool {
	path := editor.project.changes[index].entry.source.entry.path.clone()
	defer { drop_owned(path) }
	name := os.file_name(path.clone())
	defer { drop_owned(name) }
	dirty := editor.has_unsaved_trash_tabs(&editor.project.changes[index].entry.source)
	if !editor.confirm_project_trash(&name, dirty)! { return false }
	editor.project.changes[index].entry.validate_trash()!
	editor.project.changes[index].entry.trash_path = editor.window.trash_file(&path)!
	clear_clipboard := editor.project.changes[index].entry.source.contains_path(&editor.project_copy_source.entry.path)
	editor.refresh_after_project_trash(&path, clear_clipboard)
	return true
}
