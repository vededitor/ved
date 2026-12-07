// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

const project_menu_row_height = 28
const project_menu_padding = 4

struct ProjectMenuItem {
	command EditorCommand
	label   string
}

const project_menu_items = [
	ProjectMenuItem{ .new_project_file, 'New File…' },
	ProjectMenuItem{ .new_project_folder, 'New Folder…' },
	ProjectMenuItem{ .rename_project_entry, 'Rename…' },
	ProjectMenuItem{ .move_project_entry, 'Move…' },
	ProjectMenuItem{ .copy_path, 'Copy Path' },
	ProjectMenuItem{ .copy_relative_path, 'Copy Relative Path' },
]

struct ProjectMenu implements Copy {
mut:
	x         f64
	y         f64
	selected  int
	on_entry  bool
}

fn project_secondary_click(event &editorplatform.Event) bool {
	$if macos {
		if event.button == 1 && event.modifiers & editorplatform.mod_control != 0 { return true }
	}
	return event.button == 3
}

fn (mut editor Editor) open_project_menu(x f64, y f64, entry ?int) {
	editor.focus_project()
	if index := entry { editor.project.selected = index }
	editor.project_menu = ProjectMenu{ x: x, y: y, on_entry: entry != none }
	editor.begin_prompt(.project_menu, ''.to_owned())
}

fn (mut editor Editor) open_project_menu_from_keyboard() {
	editor.reveal_project_selection()
	index := editor.project.selected
	y := tab_bar_height + (index - editor.project.scroll + 1) * project_row_height
	entry := if index < editor.project.tree.entries.len { ?int(index) } else { none }
	editor.open_project_menu(12, y, entry)
}

fn (editor &Editor) project_menu_count() int {
	return if editor.project_menu.on_entry { project_menu_items.len } else { 2 }
}

fn (editor &Editor) project_menu_bounds() editorplatform.Rect {
	width := fmin(180, f64(editor.width))
	height := f64(project_menu_padding * 2 + editor.project_menu_count() * project_menu_row_height)
	return editorplatform.Rect{
		x: fmax(0, fmin(editor.project_menu.x, f64(editor.width) - width))
		y: fmax(0, fmin(editor.project_menu.y, f64(editor.height) - height))
		width: width
		height: height
	}
}

fn project_menu_row(bounds editorplatform.Rect, index int) editorplatform.Rect {
	return editorplatform.Rect{
		x: bounds.x + project_menu_padding
		y: bounds.y + project_menu_padding + index * project_menu_row_height
		width: fmax(1, bounds.width - 2 * project_menu_padding)
		height: project_menu_row_height
	}
}

fn (mut editor Editor) draw_project_menu() ! {
	bounds := editor.project_menu_bounds()
	editor.window.fill_rect(bounds, accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x + 1, y: bounds.y + 1,
		width: fmax(1, bounds.width - 2), height: bounds.height - 2 }, panel)!
	editor.window.push_clip(bounds)!
	for index in 0 .. editor.project_menu_count() {
		row := project_menu_row(bounds, index)
		if index == editor.project_menu.selected { editor.window.fill_rect(row, selection)! }
		label := project_menu_items[index].label.clone()
		defer { drop_owned(label) }
		editor.window.draw_text(&label, row.x + 8, row.y + 5, 13, foreground)!
	}
	editor.window.pop_clip()!
}

fn (mut editor Editor) click_project_menu(x f64, y f64) ! {
	bounds := editor.project_menu_bounds()
	for index in 0 .. editor.project_menu_count() {
		if contains_point(project_menu_row(bounds, index), x, y) {
			editor.run_project_menu_item(index)!
			return
		}
	}
	if !contains_point(bounds, x, y) { editor.cancel_prompt() }
}

fn (mut editor Editor) project_menu_key(key u64) ! {
	last := editor.project_menu_count() - 1
	match key {
		editorplatform.key_enter { editor.run_project_menu_item(editor.project_menu.selected)! }
		editorplatform.key_up { editor.project_menu.selected = imax(0, editor.project_menu.selected - 1) }
		editorplatform.key_down { editor.project_menu.selected = imin(last, editor.project_menu.selected + 1) }
		editorplatform.key_home { editor.project_menu.selected = 0 }
		editorplatform.key_end { editor.project_menu.selected = last }
		else { return }
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) run_project_menu_item(index int) ! {
	command := project_menu_items[index].command
	editor.dismiss_prompt()
	editor.status = ''
	if editor.project_menu.on_entry {
		editor.run_command(command)!
	} else {
		editor.begin_project_create(command == .new_project_folder, false)
	}
}
