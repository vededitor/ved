// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

pub fn (editor &Editor) project_duplicate_pending() bool {
	return editor.project_duplicate.source_path.len > 0
}

fn (mut editor Editor) duplicate_project_entry() ! {
	editor.advance_project_duplicate()
	if editor.project_duplicate_pending() { return error('A project copy is already running.') }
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
	editor.project_duplicate = editor.project.tree.begin_duplicate_entry(index, &reserved_paths)!
	editor.follow_project_duplicate = true
	editor.report('Copying project entry…')
}

fn (mut editor Editor) advance_project_duplicate() {
	if !editor.project_duplicate.ready() { return }
	same_project := editor.project_duplicate.root == editor.project.tree.root
	index := editor.project.selected
	show_copy := editor.follow_project_duplicate && same_project && editor.project.focused
		&& editor.prompt == .none && editor.pending == .none && index < editor.project.tree.entries.len
		&& editor.project.tree.entries[index].path == editor.project_duplicate.source_path
	folder := editor.project_duplicate.folder
	target := editor.project_duplicate.result() or {
		editor.project_duplicate = editorapp.ProjectDuplicate{}
		if editor.prompt == .none { editor.report(err.msg()) }
		return
	}
	defer { drop_owned(target) }
	editor.project_duplicate = editorapp.ProjectDuplicate{}
	if editor.prompt == .none && same_project && !show_copy {
		editor.check_project_changes()
	}
	if !show_copy || (!folder && editor.tab_for_path(&target.path) != none) {
		if editor.prompt == .none { editor.report('Created copy ' + target.path) }
		return
	}
	editor.present_project_duplicate(&target, index, folder) or { editor.report(err.msg()) }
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
