// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

fn (editor &Editor) project_creation_parent(use_selection bool) int {
	index := editor.project.selected
	if !use_selection || !editor.project.focused || index >= editor.project.tree.entries.len { return -1 }
	entry := &editor.project.tree.entries[index]
	if entry.folder { return index }
	if entry.depth == 0 { return -1 }
	for parent := index - 1; parent >= 0; parent-- {
		if editor.project.tree.entries[parent].depth < entry.depth { return parent }
	}
	return -1
}

fn (editor &Editor) project_creation_prefix(parent int) string {
	if parent < 0 { return ''.to_owned() }
	path := editor.project.tree.relative_path(&editor.project.tree.entries[parent].path) or { return ''.to_owned() }
	defer { drop_owned(path) }
	return path + '/'
}

fn (mut editor Editor) begin_project_create(folder bool, use_selection bool) {
	if editor.project.tree.root.len == 0 {
		editor.report('Open a project folder first.')
		return
	}
	parent := editor.project_creation_parent(use_selection)
	kind := if folder { PromptKind.new_project_folder } else { PromptKind.new_project_file }
	$if macos {
		editor.cancel_project_expansion()
		if parent >= 0 && !editor.project.tree.entries[parent].expanded {
			editor.project.tree.toggle(parent) or {
				editor.report(err.msg())
				return
			}
		}
		editor.project.creation_parent = parent
		editor.project.rows_revision = none
		editor.rebuild_project_rows()
		editor.project.visible = true
		editor.focus_project()
		editor.status = ''
		editor.begin_prompt(kind, ''.to_owned())
		editor.reveal_project_creation()
	} $else {
		editor.begin_prompt(kind, editor.project_creation_prefix(parent))
		editor.prompt_selection_end = 0
	}
}

fn (editor &Editor) project_creation_index(parent int) int {
	return if parent < 0 { 0 } else { editor.project_visible_row(parent) + 1 }
}

fn (mut editor Editor) reveal_project_creation() {
	parent := editor.project.creation_parent or { return }
	index := editor.project_creation_index(parent)
	rows := editor.project_rows()
	// Leave room for the destination row above the field when it fits.
	top := if parent >= 0 && rows > 1 { index - 1 } else { index }
	editor.project.scroll = imax(index - rows + 1, imin(editor.project.scroll, top))
	editor.scroll_project(0)
}

fn (editor &Editor) project_creation_slot(parent int, sticky ProjectStickyRows) int {
	return imax(sticky.count, editor.project_creation_index(parent) - editor.project.scroll)
}

fn (editor &Editor) project_creation_row(parent int) ProjectRow {
	return ProjectRow{ depth: if parent < 0 { 0 } else { editor.project.rows[editor.project_visible_row(parent)].depth + 1 } }
}

fn (mut editor Editor) draw_project_creation(parent int, y f64) ! {
	row := editor.project_creation_row(parent)
	$if macos {
		folder := editor.project_creation_targets_folder(&editor.prompt_text)
		editor.window.draw_project_icon(&editor.prompt_text, folder, false,
			editor.project_icon_x(row), y + (project_row_height - 16) / 2, editor.theme.muted)!
	}
	editor.draw_project_edit_field(row, y)!
}

fn (mut editor Editor) press_project_creation(parent int, x f64, y f64) !bool {
	slot := editor.project_creation_slot(parent, editor.project_sticky_rows())
	bounds := editor.project_edit_bounds(editor.project_creation_row(parent), project_rows_top + slot * project_row_height)
	if !editor.project_contains(x, y) || !contains_point(bounds, x, y) { return false }
	editor.press_prompt_input(bounds, project_label_size, x)!
	return true
}

fn (editor &Editor) project_creation_targets_folder(text &string) bool {
	return editor.prompt == .new_project_folder || (editor.project.creation_parent != none && text.ends_with('/'))
}

fn (editor &Editor) project_creation_target(text &string) !editorapp.ProjectEntryTarget {
	relative := if parent := editor.project.creation_parent {
		end := if text.ends_with('/') { text.len - 1 } else { text.len }
		editor.project_creation_prefix(parent) + (*text)[..end]
	} else {
		text.clone()
	}
	defer { drop_owned(relative) }
	return editor.project.tree.entry_target(&relative)
}

fn (mut editor Editor) create_project_entry(text &string) {
	folder := editor.project_creation_targets_folder(text)
	target := editor.project_creation_target(text) or {
		editor.report_project_name_error(err.msg())
		return
	}
	defer { drop_owned(target) }
	if _ := editor.tab_for_path(&target.path) {
		editor.report_project_name_error('A tab already uses this path.')
		return
	}
	target.create(folder) or {
		editor.report_project_name_error(err.msg())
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
	$if macos {
		editor.record_project_creation(&target, folder) or {
			editor.report('Created the entry but could not record Undo. ${err.msg()}')
		}
	}
}
