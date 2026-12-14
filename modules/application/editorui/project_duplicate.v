// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import os

pub fn (editor &Editor) project_duplicate_pending() bool {
	return editor.project_duplicates.len > 0
}

pub fn (editor &Editor) project_duplicate_progress() string {
	return match editor.project_duplicates.len {
		0 { ''.to_owned() }
		1 { 'Copying project entry…'.to_owned() }
		else { 'Copying ${editor.project_duplicates.len} project entries…' }
	}
}

fn (mut editor Editor) duplicate_project_entry() ! {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len {
		return error('Select a project file or folder to duplicate.')
	}
	editor.cancel_project_expansion()
	reserved_paths := editor.project_copy_reserved_paths()
	defer { drop_owned(reserved_paths) }
	job := editor.project.tree.begin_duplicate_entry(index, &reserved_paths)!
	editor.queue_project_copy(job)
}

fn (mut editor Editor) copy_project_entry(cut bool) ! {
	if !editor.project.focused { return error('Select a file or folder in the project sidebar first.') }
	source := editor.project.tree.copy_entry_source(editor.project.selected)!
	if !editor.window.is_headless() {
		editor.window.set_clipboard(&source.entry.path) or {
			drop_owned(source)
			return err
		}
	}
	editor.project_copy_source = source
	editor.project_cut_pending = cut
	editor.report(if cut { 'Cut ' + editor.project_copy_source.entry.path } else { 'Copied ' + editor.project_copy_source.entry.path })
}

fn (mut editor Editor) paste_project_entry(index int) ! {
	if !editor.project.focused { return error('Select a destination in the project sidebar first.') }
	editor.cancel_project_expansion()
	reserved_paths := editor.project_copy_reserved_paths()
	defer { drop_owned(reserved_paths) }
	if editor.project_cut_pending {
		editor.paste_cut_project_entry(index, &reserved_paths)!
		return
	}
	job := editor.project.tree.begin_paste_entry(&editor.project_copy_source, index, &reserved_paths)!
	editor.queue_project_copy(job)
}

fn (mut editor Editor) paste_cut_project_entry(index int, reserved_paths &[]string) ! {
	move := editor.project.tree.paste_entry_move(&editor.project_copy_source, index, reserved_paths)!
	source_index := editor.project_index_for_path(&move.source.path)
	destination := editor.apply_project_entry_move(source_index, &move)!
	defer { drop_owned(destination) }
	editor.project_cut_pending = false
	editor.reveal_project_selection()
	old_name := os.file_name(move.source.path.clone())
	defer { drop_owned(old_name) }
	new_name := os.file_name(destination.clone())
	defer { drop_owned(new_name) }
	if old_name != new_name && editor.project.selected < editor.project.tree.entries.len
		&& editor.project.tree.entries[editor.project.selected].path == destination {
		editor.begin_project_move(false)
	} else {
		editor.report('Moved to ' + destination)
	}
	$if macos { editor.record_project_move(move, &destination) }
}

fn (editor &Editor) project_copy_reserved_paths() []string {
	mut reserved_paths := []string{cap: editor.tabs.len}
	for tab in 0 .. editor.tabs.len {
		path := &editor.tabs[tab].document.path
		if path.len > 0 { reserved_paths << path.clone() }
	}
	return reserved_paths
}

fn (mut editor Editor) queue_project_copy(job editorapp.ProjectDuplicate) {
	editor.project_duplicates << job
	editor.follow_project_duplicate = editor.project_duplicates.len - 1
	editor.needs_redraw = true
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
	editor.needs_redraw = true
}

fn (mut editor Editor) complete_project_duplicate(job_index int) bool {
	same_project := editor.project_duplicates[job_index].root == editor.project.tree.root
	index := editor.project.selected
	selection := editor.project_entry_path(index)
	defer { drop_owned(selection) }
	followed := editor.follow_project_duplicate or { -1 }
	show_copy := followed == job_index && same_project && editor.project.focused
		&& editor.prompt == .none && editor.pending == .none
		&& selection == editor.project_duplicates[job_index].selection_path
	folder := editor.project_duplicates[job_index].folder
	pasted := editor.project_duplicates[job_index].pasted
	target := editor.project_duplicates[job_index].result() or {
		editor.remove_project_duplicate(job_index)
		editor.show_project_copy_error(err.msg())
		return false
	}
	defer { drop_owned(target) }
	rename := if pasted {
		source_name := os.file_name(editor.project_duplicates[job_index].source_path)
		defer { drop_owned(source_name) }
		copy_name := os.file_name(target.path)
		defer { drop_owned(copy_name) }
		source_name != copy_name
	} else {
		true
	}
	editor.remove_project_duplicate(job_index)
	in_project := if relative := editor.project.tree.relative_path(&target.path) {
		drop_owned(relative)
		true
	} else {
		false
	}
	if in_project {
		editor.search_project_copy(&target.path, folder)
		$if macos {
			editor.record_project_creation(&target, folder) or {
				editor.show_project_copy_error('Created the copy but could not record Undo. ${err.msg()}')
			}
		}
	}
	if !show_copy || !in_project || (!folder && editor.tab_for_path(&target.path) != none) {
		if editor.prompt == .none && !editor.project_duplicate_pending() {
			editor.report('Created copy ' + target.path)
		}
		return same_project || in_project
	}
	if folder && !pasted && !editor.project.tree.entries[index].expanded {
		editor.project.tree.toggle(index) or {}
	}
	editor.present_project_copy(&target, folder, rename) or { editor.show_project_copy_error(err.msg()) }
	return false
}

fn (mut editor Editor) present_project_copy(target &editorapp.ProjectEntryTarget, folder bool, rename bool) ! {
	mut open_error := ''.to_owned()
	if !folder {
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
	if rename {
		editor.begin_project_move(false)
	} else if !folder {
		editor.focus_document()
	}
	if open_error.len > 0 { editor.show_project_copy_error(open_error) }
}
