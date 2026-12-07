// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

const context_menu_row_height = 28
const context_menu_padding = 4

struct ContextMenuItem {
	command EditorCommand
	label   string
}

const project_menu_items = [
	ContextMenuItem{ .new_project_file, 'New File…' },
	ContextMenuItem{ .new_project_folder, 'New Folder…' },
	ContextMenuItem{ .rename_project_entry, 'Rename…' },
	ContextMenuItem{ .move_project_entry, 'Move…' },
	ContextMenuItem{ .copy_path, 'Copy Path' },
	ContextMenuItem{ .copy_relative_path, 'Copy Relative Path' },
]

const tab_menu_items = [
	ContextMenuItem{ .close_tab, 'Close Tab' },
	ContextMenuItem{ .close_other_tabs, 'Close Other Tabs' },
	ContextMenuItem{ .close_tabs_to_right, 'Close Tabs to the Right' },
	ContextMenuItem{ .close_tabs_to_left, 'Close Tabs to the Left' },
	ContextMenuItem{ .close_all_tabs, 'Close All Tabs' },
	ContextMenuItem{ .move_tab_left, 'Move Tab Left' },
	ContextMenuItem{ .move_tab_right, 'Move Tab Right' },
	ContextMenuItem{ .reopen_tab, 'Reopen Closed Tab' },
]

struct ContextMenu implements Copy {
mut:
	x         f64
	y         f64
	selected  int
	target    int
}

fn is_secondary_click(event &editorplatform.Event) bool {
	$if macos {
		if event.button == 1 && event.modifiers & editorplatform.mod_control != 0 { return true }
	}
	return event.button == 3
}

fn (mut editor Editor) open_project_menu(x f64, y f64, entry ?int) {
	editor.focus_project()
	if index := entry { editor.project.selected = index }
	editor.context_menu = ContextMenu{ x: x, y: y, target: entry or { -1 } }
	editor.begin_prompt(.project_menu, ''.to_owned())
}

fn (mut editor Editor) open_project_menu_from_keyboard() {
	editor.reveal_project_selection()
	index := editor.project.selected
	y := tab_bar_height + (index - editor.project.scroll + 1) * project_row_height
	entry := if index < editor.project.tree.entries.len { ?int(index) } else { none }
	editor.open_project_menu(12, y, entry)
}

fn (mut editor Editor) open_tab_menu(x f64, y f64, index int) {
	editor.context_menu = ContextMenu{ x: x, y: y, target: index }
	editor.begin_prompt(.tab_menu, ''.to_owned())
}

fn (mut editor Editor) open_tab_menu_from_keyboard() {
	layout := editor.tab_layout()
	x := editor.project_width() + (editor.active_tab - layout.first) * layout.width
	editor.open_tab_menu(x, tab_bar_height, editor.active_tab)
}

fn (editor &Editor) is_context_menu() bool {
	return editor.prompt in [.project_menu, .tab_menu]
}

fn (editor &Editor) context_menu_count() int {
	if editor.prompt == .tab_menu { return tab_menu_items.len }
	return if editor.context_menu.target >= 0 { project_menu_items.len } else { 2 }
}

fn (editor &Editor) context_menu_bounds() editorplatform.Rect {
	width := fmin(if editor.prompt == .tab_menu { 208.0 } else { 180.0 }, f64(editor.width))
	height := f64(context_menu_padding * 2 + editor.context_menu_count() * context_menu_row_height)
	return editorplatform.Rect{
		x: fmax(0, fmin(editor.context_menu.x, f64(editor.width) - width))
		y: fmax(0, fmin(editor.context_menu.y, f64(editor.height) - height))
		width: width
		height: height
	}
}

fn context_menu_row(bounds editorplatform.Rect, index int) editorplatform.Rect {
	return editorplatform.Rect{
		x: bounds.x + context_menu_padding
		y: bounds.y + context_menu_padding + index * context_menu_row_height
		width: fmax(1, bounds.width - 2 * context_menu_padding)
		height: context_menu_row_height
	}
}

fn (mut editor Editor) draw_context_menu() ! {
	bounds := editor.context_menu_bounds()
	editor.window.fill_rect(bounds, accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x + 1, y: bounds.y + 1,
		width: fmax(1, bounds.width - 2), height: bounds.height - 2 }, panel)!
	editor.window.push_clip(bounds)!
	for index in 0 .. editor.context_menu_count() {
		row := context_menu_row(bounds, index)
		if index == editor.context_menu.selected { editor.window.fill_rect(row, selection)! }
		label := if editor.prompt == .tab_menu {
			tab_menu_items[index].label.clone()
		} else {
			project_menu_items[index].label.clone()
		}
		defer { drop_owned(label) }
		editor.window.draw_text(&label, row.x + 8, row.y + 5, 13, foreground)!
	}
	editor.window.pop_clip()!
}

fn (mut editor Editor) click_context_menu(x f64, y f64) ! {
	bounds := editor.context_menu_bounds()
	for index in 0 .. editor.context_menu_count() {
		if contains_point(context_menu_row(bounds, index), x, y) {
			editor.run_context_menu_item(index)!
			return
		}
	}
	if !contains_point(bounds, x, y) { editor.cancel_prompt() }
}

fn (mut editor Editor) context_menu_key(key u64) ! {
	last := editor.context_menu_count() - 1
	match key {
		editorplatform.key_enter { editor.run_context_menu_item(editor.context_menu.selected)! }
		editorplatform.key_up { editor.context_menu.selected = imax(0, editor.context_menu.selected - 1) }
		editorplatform.key_down { editor.context_menu.selected = imin(last, editor.context_menu.selected + 1) }
		editorplatform.key_home { editor.context_menu.selected = 0 }
		editorplatform.key_end { editor.context_menu.selected = last }
		else { return }
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) run_context_menu_item(index int) ! {
	from_tab := editor.prompt == .tab_menu
	target := editor.context_menu.target
	editor.dismiss_prompt()
	editor.status = ''
	if from_tab {
		command := tab_menu_items[index].command
		match command {
			.close_tab { editor.close_tab(target) }
			.close_other_tabs { editor.close_other_tabs(target) }
			.close_tabs_to_right { editor.close_tabs_to_right(target) }
			.close_tabs_to_left { editor.close_tabs_to_left(target) }
			.move_tab_left, .move_tab_right { editor.move_tab(target, command == .move_tab_left) }
			else { editor.run_command(command)! }
		}
		return
	}
	command := project_menu_items[index].command
	if target >= 0 {
		editor.run_command(command)!
	} else {
		editor.begin_project_create(command == .new_project_folder, false)
	}
}
