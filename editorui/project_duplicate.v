// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

pub fn (editor &Editor) project_duplicate_pending() bool {
	return editor.project_duplicates.len > 0
}

fn (mut editor Editor) duplicate_project_entry() ! {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len {
		return error('Select a project file or folder to duplicate.')
	}
	editor.cancel_project_expansion()
	mut reserved_paths := []string{cap: editor.tabs.len}
	defer { drop_owned(reserved_paths) }
	for tab in 0 .. editor.tabs.len {
		path := &editor.tabs[tab].document.path
		if path.len > 0 { reserved_paths << path.clone() }
	}
	job := editor.project.tree.begin_duplicate_entry(index, &reserved_paths)!
	editor.project_duplicates << job
	count := editor.project_duplicates.len
	editor.follow_project_duplicate = count - 1
	editor.report(if count == 1 { 'Copying project entry…' } else { 'Copying ${count} project entries…' })
}

fn (mut editor Editor) advance_project_duplicates() {
	mut refresh := false
	for index := editor.project_duplicates.len - 1; index >= 0; index-- {
		if !editor.project_duplicates[index].ready() { continue }
		if editor.complete_project_duplicate(index) { refresh = true }
	}
	if refresh && editor.prompt == .none { editor.check_project_changes() }
}

fn (mut editor Editor) remove_project_duplicate(job_index int) {
	if followed := editor.follow_project_duplicate {
		if followed == job_index {
			editor.follow_project_duplicate = none
		} else if followed > job_index {
			editor.follow_project_duplicate = followed - 1
		}
	}
	editor.project_duplicates.delete(job_index)
}

fn (mut editor Editor) complete_project_duplicate(job_index int) bool {
	same_project := editor.project_duplicates[job_index].root == editor.project.tree.root
	index := editor.project.selected
	followed := editor.follow_project_duplicate or { -1 }
	show_copy := followed == job_index && same_project && editor.project.focused
		&& editor.prompt == .none && editor.pending == .none && index < editor.project.tree.entries.len
		&& editor.project.tree.entries[index].path == editor.project_duplicates[job_index].source_path
	folder := editor.project_duplicates[job_index].folder
	target := editor.project_duplicates[job_index].result() or {
		editor.remove_project_duplicate(job_index)
		if editor.prompt == .none { editor.report(err.msg()) }
		return false
	}
	defer { drop_owned(target) }
	editor.remove_project_duplicate(job_index)
	if !show_copy || (!folder && editor.tab_for_path(&target.path) != none) {
		if editor.prompt == .none { editor.report('Created copy ' + target.path) }
		return same_project
	}
	editor.present_project_duplicate(&target, index, folder) or { editor.report(err.msg()) }
	return false
}

fn (mut editor Editor) present_project_duplicate(target &editorapp.ProjectEntryTarget, index int, folder bool) ! {
	mut open_error := ''.to_owned()
	if folder {
		if !editor.project.tree.entries[index].expanded { editor.project.tree.toggle(index) or {} }
	} else {
		editor.open_file(target.path.clone(), false, none) or {
			open_error = 'Created the copy but could not open it. ${err.msg()}'
		}
	}
	editor.focus_project()
	entry := editor.project.tree.reveal_entry(target) or {
		editor.rebuild_project_rows()
		return error('Created the copy but could not reveal it in the project.')
	}
	editor.project.selected = entry
	editor.rebuild_project_rows()
	editor.reveal_project_selection()
	editor.begin_project_move(false)
	if open_error.len > 0 { editor.report(open_error) }
}
