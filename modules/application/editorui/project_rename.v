// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform

fn (mut editor Editor) begin_project_move(relocate bool) {
	index := editor.project.selected
	if !editor.project.focused || index >= editor.project.tree.entries.len {
		editor.report('Select a file or folder in the project sidebar first.')
		return
	}
	editor.status = ''
	if relocate {
		path := editor.project.tree.relative_entry_path(index) or { return }
		editor.begin_prompt(.move_project_entry, path)
	} else {
		entry := &editor.project.tree.entries[index]
		stem_end := if entry.folder { -1 } else { entry.name.last_index_u8(`.`) }
		editor.begin_prompt(.rename_project_entry, entry.name.clone())
		$if macos {
			if stem_end > 0 {
				editor.prompt_selection_end = stem_end
				editor.prompt_cursor = stem_end
			}
			editor.reveal_project_selection()
		}
	}
}

fn (editor &Editor) is_inline_project_rename() bool {
	return $if macos { editor.prompt == .rename_project_entry } $else { false }
}

fn (editor &Editor) project_edit_bounds(row ProjectRow, y f64) editorplatform.Rect {
	right := f64(editor.project_left() + editor.project_width() - 4)
	x := fmax(editor.project_left() + 4, fmin(editor.project_label_x(row) - 2, right - 32))
	return editorplatform.Rect{ x: x, y: y + 1, width: fmax(1, right - x), height: project_row_height - 2 }
}

fn (mut editor Editor) draw_project_edit_field(row ProjectRow, y f64) ! {
	bounds := editor.project_edit_bounds(row, y)
	editor.window.fill_rect(bounds, editor.theme.background)!
	if editor.project_name_feedback != .none {
		color := editor.project_name_feedback_color()
		editor.window.fill_rect(editorplatform.Rect{ x: bounds.x, y: bounds.y, width: bounds.width, height: 1 }, color)!
		editor.window.fill_rect(editorplatform.Rect{ x: bounds.x, y: bounds.y + bounds.height - 1,
			width: bounds.width, height: 1 }, color)!
	}
	empty := ''
	editor.draw_prompt_input(bounds, project_label_size, &empty)!
}

fn (mut editor Editor) press_project_rename(x f64, y f64) !bool {
	hit := editor.project_row_at(y) or { return false }
	row := editor.project.rows[hit.index]
	if hit.sticky || editor.project.selected < row.first || editor.project.selected > row.last { return false }
	bounds := editor.project_edit_bounds(row, project_rows_top + hit.slot * project_row_height)
	if !contains_point(bounds, x, y) { return false }
	editor.press_prompt_input(bounds, project_label_size, x)!
	return true
}

fn (mut editor Editor) move_project_entry(text &string, relocate bool) ! {
	index := editor.project.selected
	move := if relocate {
		editor.project.tree.entry_move(index, text)!
	} else {
		editor.project.tree.entry_rename(index, text)!
	}
	if move.source.path == move.destination.path {
		editor.dismiss_prompt()
		editor.status = ''
		editor.needs_redraw = true
		return
	}
	destination := editor.apply_project_entry_move(index, &move)!
	defer { drop_owned(destination) }
	editor.dismiss_prompt()
	editor.reveal_project_selection()
	editor.report(if relocate { 'Moved to ' + destination } else { 'Renamed to ' + destination })
	$if macos { editor.record_project_move(move, &destination) }
}

fn (editor &Editor) project_index_for_path(path &string) int {
	for index, entry in editor.project.tree.entries {
		if entry.path == *path { return index }
	}
	return -1
}

fn (mut editor Editor) apply_project_entry_move(index int, move &editorapp.ProjectEntryMove) !string {
	mut destination := move.destination_path()
	if destination != move.source.path {
		for row in 0 .. editor.tabs.len {
			if move.destination_contains(&editor.tabs[row].document.path, &destination) {
				drop_owned(destination)
				return error('An open tab already uses the destination.')
			}
		}
		for i in 0 .. editor.project_search.buffers.len {
			buffer := &editor.project_search.buffers[i]
			if buffer.document.is_dirty() && move.destination_contains(&buffer.absolute_path, &destination) {
				drop_owned(destination)
				return error('Unsaved Project Search edits already use the destination.')
			}
		}
	}
	move.apply() or {
		drop_owned(destination)
		return err
	}
	selected_entry := if index >= 0 {
		editor.project.tree.reveal_moved_entry(index, move)
	} else {
		editor.project.tree.reveal_entry(&move.destination)
	}
	if selected := selected_entry {
		editor.project.selected = selected
		// Use the directory listing's spelling for subsequent project actions.
		destination = editor.project.tree.entries[selected].path.clone()
	}
	editor.move_unfolded_project_folders(move, &destination)
	editor.project_copy_source.retarget_move(move, &destination)
	editor.rebuild_project_rows()
	for row in 0 .. editor.tabs.len {
		if path := move.retarget(&editor.tabs[row].document.path, &destination) {
			if editor.tabs[row].saved_search.path == editor.tabs[row].document.path {
				editor.tabs[row].saved_search.path = path.clone()
			}
			editor.tabs[row].document.path = path
		}
	}
	editor.move_search_paths(move, &destination)
	for row in 0 .. editor.closed_tabs.len {
		if path := move.retarget(&editor.closed_tabs[row].path, &destination) {
			editor.closed_tabs[row].path = path
		}
	}
	for row := editor.recent_files.len - 1; row >= 0; row-- {
		if path := move.retarget(&editor.recent_files[row], &destination) {
			editor.recent_files[row] = path
		}
		// A destination that was opened earlier may already be in the list.
		for newer in row + 1 .. editor.recent_files.len {
			if editor.recent_files[row] == editor.recent_files[newer] {
				editor.recent_files.delete(row)
				break
			}
		}
	}
	move_navigation_paths(mut editor.navigation_back, move, &destination)
	move_navigation_paths(mut editor.navigation_forward, move, &destination)
	return destination
}
