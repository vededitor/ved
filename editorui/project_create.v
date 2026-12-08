// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import os

fn (editor &Editor) project_creation_prefix() string {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len { return ''.to_owned() }
	entry := &editor.project.tree.entries[index]
	parent := if entry.folder { entry.path.clone() } else { os.dir(entry.path) }
	defer { drop_owned(parent) }
	root := &editor.project.tree.root
	if parent == *root { return ''.to_owned() }
	prefix_length := root.len + if root.ends_with('/') { 0 } else { 1 }
	return parent[prefix_length..] + '/'
}

fn (mut editor Editor) begin_project_create(folder bool, use_selection bool) {
	if editor.project.tree.root.len == 0 {
		editor.report('Open a project folder first.')
		return
	}
	prefix := if use_selection { editor.project_creation_prefix() } else { ''.to_owned() }
	editor.begin_prompt(if folder { .new_project_folder } else { .new_project_file }, prefix)
	editor.prompt_selection_end = 0
}

fn (mut editor Editor) create_project_entry(relative &string, folder bool) {
	target := editor.project.tree.entry_target(relative) or {
		editor.report(err.msg())
		return
	}
	defer { drop_owned(target) }
	if _ := editor.tab_for_path(&target.path) {
		editor.report('A tab already uses this path.')
		return
	}
	target.create(folder) or {
		editor.report(err.msg())
		return
	}
	editor.dismiss_prompt()
	editor.project.visible = true
	editor.focus_project()
	if index := editor.project.tree.reveal_entry(&target) {
		editor.project.selected = index
	}
	editor.rebuild_project_rows()
	editor.reveal_project_selection()
	if folder {
		editor.report('Created folder ' + target.path)
	} else {
	editor.open_file(target.path.clone(), false, none) or {
			editor.report('Created file but could not open it. ${err.msg()}')
		}
	}
}
