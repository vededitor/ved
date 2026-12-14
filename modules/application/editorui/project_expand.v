// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

const project_expansion_status = 'Expanding project folders…'

fn (editor &Editor) project_expansion_pending() bool {
	return editor.project.expansion.path.len > 0
}

fn (mut editor Editor) cancel_project_expansion() {
	if !editor.project_expansion_pending() { return }
	editor.project.expansion = editorapp.ProjectExpansion{}
	if editor.status == project_expansion_status { editor.status = '' }
}

fn (mut editor Editor) change_project_branch(index int, expand bool) {
	editor.cancel_project_expansion()
	if editor.project.tree.root.len == 0 {
		editor.report('Open a folder before changing the project tree.')
		return
	}
	editor.project.visible = true
	editor.focus_project()
	if expand {
		editor.project.expansion = editor.project.tree.begin_branch_expansion(index) or {
			editor.report(err.msg())
			return
		}
		editor.report(project_expansion_status)
	} else {
		view := editor.project_view()
		defer { drop_owned(view) }
		editor.project.tree.collapse_branch(index)
		editor.restore_project_view(&view)
	}
}

fn (mut editor Editor) advance_project_expansion() {
	if !editor.project_expansion_pending() || !editor.project.expansion.advance() { return }
	view := editor.project_view()
	defer { drop_owned(view) }
	editor.project.tree.apply_branch_expansion(&editor.project.expansion) or {
		editor.cancel_project_expansion()
		editor.report(err.msg())
		return
	}
	editor.cancel_project_expansion()
	editor.restore_project_view(&view)
}
