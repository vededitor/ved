// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

const context_menu_row_height = 28
const context_menu_padding = 4

struct ContextMenuItem {
	command EditorCommand
	label   string
}

const copy_path_menu_item = ContextMenuItem{ .copy_path, 'Copy Path' }
const copy_relative_path_menu_item = ContextMenuItem{ .copy_relative_path, 'Copy Relative Path' }
const paste_project_menu_item = ContextMenuItem{ .paste_project_entry, 'Paste' }
const trash_project_menu_item = ContextMenuItem{ .trash_project_entry, 'Trash' }

const project_menu_items = [
	ContextMenuItem{ .new_project_file, 'New File…' },
	ContextMenuItem{ .new_project_folder, 'New Folder…' },
	ContextMenuItem{ .rename_project_entry, 'Rename…' },
	ContextMenuItem{ .move_project_entry, 'Move…' },
	ContextMenuItem{ .duplicate_project_entry, 'Duplicate' },
	ContextMenuItem{ .cut_project_entry, 'Cut' },
	ContextMenuItem{ .copy_project_entry, 'Copy' },
	paste_project_menu_item,
	copy_path_menu_item,
	copy_relative_path_menu_item,
]

const project_branch_menu_items = [
	ContextMenuItem{ .expand_project_tree, 'Expand All' },
	ContextMenuItem{ .collapse_project_tree, 'Collapse All' },
]

const find_in_folder_menu_item = ContextMenuItem{ .find_in_folder, 'Find in Folder…' }
const find_file_in_folder_menu_item = ContextMenuItem{ .find_file_in_folder, 'Find File in Folder…' }
const unfold_directory_menu_item = ContextMenuItem{ .unfold_project_directory, 'Unfold Directory' }
const fold_directory_menu_item = ContextMenuItem{ .fold_project_directory, 'Fold Directory' }

const tab_menu_items = [
	ContextMenuItem{ .keep_preview_tab, 'Keep Preview Tab' },
	ContextMenuItem{ .close_tab, 'Close Tab' },
	ContextMenuItem{ .close_other_tabs, 'Close Other Tabs' },
	ContextMenuItem{ .close_tabs_to_right, 'Close Tabs to the Right' },
	ContextMenuItem{ .close_tabs_to_left, 'Close Tabs to the Left' },
	ContextMenuItem{ .close_all_tabs, 'Close All Tabs' },
	ContextMenuItem{ .move_tab_left, 'Move Tab Left' },
	ContextMenuItem{ .move_tab_right, 'Move Tab Right' },
	ContextMenuItem{ .reopen_tab, 'Reopen Closed Tab' },
]

const document_menu_items = [
	ContextMenuItem{ .cut, 'Cut' },
	ContextMenuItem{ .copy, 'Copy' },
	ContextMenuItem{ .paste, 'Paste' },
	ContextMenuItem{ .select_all, 'Select All' },
]

const finder_menu_item = ContextMenuItem{ .reveal_in_finder, 'Reveal in Finder' }
const default_app_menu_item = ContextMenuItem{ .open_in_default_app, 'Open in Default App' }

struct ContextMenu implements Copy {
mut:
	x          f64
	y          f64
	selected   int
	target     int
	first      int
	path_items int
	// The macOS menu's list scroll, in points.
	scroll     f64
}

struct ContextMenuLayout implements Copy {
	bounds editorplatform.Rect
	first  int
	rows   int
	count  int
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
	// Zed's menu opens without a selection.
	$if macos { editor.context_menu.selected = -1 }
}

fn (mut editor Editor) open_project_menu_from_keyboard() {
	editor.reveal_project_selection()
	index := editor.project.selected
	y := project_rows_top + (editor.project_visible_row(index) - editor.project.scroll + 1) * project_row_height
	entry := if index < editor.project.tree.entries.len { ?int(index) } else { none }
	editor.open_project_menu(editor.project_left() + 12, y, entry)
}

fn (mut editor Editor) open_tab_menu(x f64, y f64, index int) {
	path := &editor.tabs[index].document.path
	mut path_items := int(path.len > 0)
	if relative := editor.project.tree.relative_path(path) {
		drop_owned(relative)
		path_items++
	}
	editor.context_menu = ContextMenu{ x: x, y: y, target: index, path_items: path_items }
	editor.begin_prompt(.tab_menu, ''.to_owned())
	// Zed's menu opens without a selection.
	$if macos { editor.context_menu.selected = -1 }
}

fn (mut editor Editor) open_tab_menu_from_keyboard() {
	editor.measure_tabs()
	layout := editor.tab_layout()
	x := editor.editor_left() + editor.tab_left(layout, editor.active_tab)
	editor.open_tab_menu(x, tab_bar_height, editor.active_tab)
}

fn (mut editor Editor) open_document_menu(x f64, y f64) ! {
	editor.focus_document()
	// Zed pins the menu to the clicked text by an offset it measures from
	// the gutter's edge but lays out from the text's, which starts a
	// gutter margin, the buffer font's descent, later.
	menu_x := $if macos { x + editor.digits.descent } $else { x }
	active := editor.active_tab
	hit := editor.mouse_hit(x, y, .character, false)!
	offset := hit.range.start
	range := editor.tabs[active].document.selection_range()
	if range.start == range.end || offset < range.start || offset > range.end {
		editor.tabs[active].document.set_cursor(offset, false)
		editor.tabs[active].preferred_x = -1
		editor.tabs[active].caret_at_wrap_end = hit.at_wrap_end
		editor.changed()
		editor.follow_cursor = false
	}
	editor.begin_document_menu(menu_x, y)
}

fn (mut editor Editor) open_document_menu_at_caret() ! {
	editor.focus_document()
	editor.ensure_visible()!
	caret := editor.caret_display_line()!
	lines := editor.visible_display_lines()!
	defer { drop_owned(lines) }
	row := imax(0, lines.index(caret))
	text := editor.display_text(caret)
	defer { drop_owned(text) }
	document := &editor.tabs[editor.active_tab].document
	offset := document.cursor - document.line_start(caret.row) - caret.start
	x := editor.display_caret_x(&text, offset, editor.tabs[editor.active_tab].scroll_x)!
	top := editor.text_view_top() + f64(row) * editor.line_height
	below := top + editor.line_height
	$if macos {
		// Zed pins the menu an em right of the caret and a line below it,
		// and GPUI shifts it into the window. Zed also sets the selection
		// again, which refreshes the breadcrumbs' outline symbols.
		editor.tabs[editor.active_tab].symbols_ready = true
		editor.begin_document_menu(x + editor.digits.em_width, below)
		return
	}
	height := context_menu_height(document_menu_items.len)
	y := if below + height <= editor.height { below } else { top - height }
	editor.begin_document_menu(x, y)
}

fn (mut editor Editor) begin_document_menu(x f64, y f64) {
	editor.mouse_selection = MouseSelection{}
	editor.context_menu = ContextMenu{ x: x, y: y }
	editor.begin_prompt(.document_menu, ''.to_owned())
	// Zed's menu opens without a selection.
	$if macos {
		editor.context_menu.selected = -1
	} $else {
		editor.move_context_menu_selection(-1, 1)
	}
}

fn (editor &Editor) is_context_menu() bool {
	return editor.prompt in [.project_menu, .tab_menu, .document_menu, .selections_menu, .editor_controls_menu]
}

fn (editor &Editor) context_menu_count() int {
	$if macos {
		if editor.zed_menu_styled() { return editor.zed_menu_count() }
	}
	count := editor.context_menu_base_count()
	$if macos {
		if editor.prompt == .project_menu && editor.project.tree.root.len > 0 {
			return count + if editor.context_menu.target >= 0 { 3 } else { 1 }
		}
		if editor.prompt == .tab_menu && editor.tabs[editor.context_menu.target].document.has_saved_file() {
			return count + 1
		}
	}
	return count
}

fn (editor &Editor) context_menu_base_count() int {
	if editor.prompt == .tab_menu {
		return tab_menu_items.len - editor.tab_menu_start(editor.context_menu.target) + editor.context_menu.path_items
	}
	if editor.prompt == .document_menu { return document_menu_items.len }
	target := editor.context_menu.target
	if target < 0 {
		paste := editor.project.tree.root.len > 0 && editor.project_copy_source.entry.path.len > 0
		return 2 + project_branch_menu_items.len + int(paste)
	}
	if !editor.project_menu_has_branch(target) { return project_menu_items.len }
	folding := editor.project_folder_folding_command(target) != none
	return project_menu_items.len + project_branch_menu_items.len + 2 + int(folding)
}

fn (editor &Editor) tab_menu_start(target int) int {
	return if editor.tabs[target].preview { 0 } else { 1 }
}

fn (editor &Editor) project_menu_has_branch(target int) bool {
	return target >= 0 && target < editor.project.tree.entries.len && editor.project.tree.entries[target].folder
}

fn (editor &Editor) project_menu_item(target int, index int) ContextMenuItem {
	if target < 0 {
		if index == 2 + project_branch_menu_items.len { return paste_project_menu_item }
		return if index < 2 { project_menu_items[index] } else { project_branch_menu_items[index - 2] }
	}
	if !editor.project_menu_has_branch(target) || index < 4 { return project_menu_items[index] }
	search := 4 + project_branch_menu_items.len
	if index < search { return project_branch_menu_items[index - 4] }
	if index == search { return find_in_folder_menu_item }
	if index == search + 1 { return find_file_in_folder_menu_item }
	if folding := editor.project_folder_folding_command(target) {
		if index == search + 2 {
			return if folding == .unfold_project_directory { unfold_directory_menu_item } else { fold_directory_menu_item }
		}
		return project_menu_items[index - project_branch_menu_items.len - 3]
	}
	return project_menu_items[index - project_branch_menu_items.len - 2]
}

fn (editor &Editor) context_menu_item(index int) ContextMenuItem {
	target := editor.context_menu.target
	$if macos {
		if editor.zed_menu_styled() { return editor.zed_menu_item(index) }
		if editor.prompt == .project_menu && target >= 0 && index >= 2 {
			if index == 2 { return finder_menu_item }
			if index == 3 { return default_app_menu_item }
			trash := editor.context_menu_base_count()
			if index == trash { return trash_project_menu_item }
			return editor.project_menu_item(target, index - 2 - int(index > trash))
		}
	}
	if index == editor.context_menu_base_count() { return finder_menu_item }
	return match editor.prompt {
		.tab_menu {
			item := editor.tab_menu_start(target) + index
			if item < tab_menu_items.len {
				tab_menu_items[item]
			} else if item == tab_menu_items.len {
				copy_path_menu_item
			} else {
				copy_relative_path_menu_item
			}
		}
		.document_menu { document_menu_items[index] }
		else { editor.project_menu_item(target, index) }
	}
}

fn (editor &Editor) context_menu_enabled(index int) bool {
	if index < 0 || index >= editor.context_menu_count() { return false }
	$if macos {
		if editor.zed_menu_styled() { return editor.zed_menu_enabled(index) }
	}
	if editor.prompt == .project_menu && editor.context_menu_item(index).command == .paste_project_entry {
		return editor.project_copy_source.entry.path.len > 0
	}
	return editor.prompt != .document_menu || !editor.tabs[editor.active_tab].document.read_only
		|| document_menu_items[index].command in [.copy, .select_all]
}

fn context_menu_height(count int) f64 {
	return f64(context_menu_padding * 2 + count * context_menu_row_height)
}

fn (editor &Editor) context_menu_layout() ContextMenuLayout {
	count := editor.context_menu_count()
	max_height := $if macos { editor.height * 3 / 4 } $else { editor.height }
	rows := imin(count, imax(1, (max_height - 2 * context_menu_padding) / context_menu_row_height))
	first := imin(editor.context_menu.first, count - rows)
	selected := editor.context_menu.selected
	visible_first := imin(selected, imax(first, selected - rows + 1))
	width := fmin(if editor.prompt == .tab_menu { 208.0 } else { 180.0 }, f64(editor.width))
	height := fmin(context_menu_height(rows), f64(editor.height))
	return ContextMenuLayout{
		bounds: editorplatform.Rect{
			x: fmax(0, fmin(editor.context_menu.x, f64(editor.width) - width))
			y: fmax(0, fmin(editor.context_menu.y, f64(editor.height) - height))
			width: width
			height: height
		}
		first: visible_first
		rows: rows
		count: count
	}
}

fn (layout ContextMenuLayout) row(index int) editorplatform.Rect {
	bounds := layout.bounds
	return editorplatform.Rect{
		x: bounds.x + context_menu_padding
		y: bounds.y + context_menu_padding + (index - layout.first) * context_menu_row_height
		width: fmax(1, bounds.width - 2 * context_menu_padding)
		height: context_menu_row_height
	}
}

fn (mut editor Editor) draw_context_menu() ! {
	// Zed's menu style comes with Zed's entries.
	$if macos {
		if editor.zed_menu_styled() {
			editor.draw_zed_context_menu()!
			return
		}
	}
	layout := editor.context_menu_layout()
	bounds := layout.bounds
	editor.window.fill_rect(bounds, editor.theme.accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x + 1, y: bounds.y + 1,
		width: fmax(1, bounds.width - 2), height: bounds.height - 2 }, editor.theme.panel)!
	editor.window.push_clip(bounds)!
	for index in layout.first .. layout.first + layout.rows {
		row := layout.row(index)
		if index == editor.context_menu.selected { editor.window.fill_rect(row, editor.theme.selection)! }
		item := editor.context_menu_item(index)
		color := if editor.context_menu_enabled(index) { editor.theme.foreground } else { editor.theme.muted }
		editor.window.draw_ui_text(&item.label, row.x + 8, row.y + 5, 13, color)!
	}
	if layout.rows < layout.count && bounds.height > 2 * context_menu_padding {
		track_height := bounds.height - 2 * context_menu_padding
		thumb := scrollbar_thumb_length(track_height, layout.rows, layout.count)
		editor.window.fill_rect(editorplatform.Rect{
			x: bounds.x + bounds.width - 3
			y: bounds.y + context_menu_padding + (track_height - thumb) * layout.first / (layout.count - layout.rows)
			width: 2
			height: thumb
		}, editor.theme.scrollbar)!
	}
	editor.window.pop_clip()!
}

fn (mut editor Editor) click_context_menu(x f64, y f64) ! {
	// Zed's menu style comes with Zed's entries, which the project panel's
	// menu doesn't have yet.
	$if macos {
		if editor.zed_menu_styled() {
			editor.click_zed_context_menu(x, y)!
			return
		}
	}
	layout := editor.context_menu_layout()
	if !contains_point(layout.bounds, x, y) {
		editor.cancel_prompt()
		return
	}
	for index in layout.first .. layout.first + layout.rows {
		if contains_point(layout.row(index), x, y) {
			editor.run_context_menu_item(index)!
			return
		}
	}
}

fn (mut editor Editor) scroll_context_menu(event &editorplatform.Event) {
	// Zed's menu style comes with Zed's entries, which the project panel's
	// menu doesn't have yet.
	$if macos {
		if editor.zed_menu_styled() {
			editor.scroll_zed_context_menu(event)
			return
		}
	}
	layout := editor.context_menu_layout()
	if !contains_point(layout.bounds, event.x, event.y) { return }
	first := imax(0, imin(layout.count - layout.rows, layout.first + int(event.wheel_y * 3)))
	if first == layout.first { return }
	editor.context_menu.first = first
	editor.context_menu.selected = imax(first, imin(editor.context_menu.selected, first + layout.rows - 1))
	editor.needs_redraw = true
}

fn (mut editor Editor) context_menu_key(key u64) ! {
	match key {
		editorplatform.key_enter { editor.run_context_menu_item(editor.context_menu.selected)! }
		editorplatform.key_up {
			// Without a selection, Up selects the last entry.
			start := if editor.context_menu.selected < 0 { editor.context_menu_count() } else { editor.context_menu.selected }
			editor.move_context_menu_selection(start, -1)
		}
		editorplatform.key_down { editor.move_context_menu_selection(editor.context_menu.selected, 1) }
		editorplatform.key_home { editor.move_context_menu_selection(-1, 1) }
		editorplatform.key_end { editor.move_context_menu_selection(editor.context_menu_count(), -1) }
		else { return }
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) move_context_menu_selection(start int, step int) {
	count := editor.context_menu_count()
	for index := start + step; index >= 0 && index < count; index += step {
		if editor.context_menu_enabled(index) {
			editor.context_menu.selected = index
			if $if macos { !editor.zed_menu_styled() } $else { true } {
				editor.context_menu.first = editor.context_menu_layout().first
			}
			return
		}
	}
}

fn (mut editor Editor) run_context_menu_item(index int) ! {
	if !editor.context_menu_enabled(index) { return }
	kind := editor.prompt
	target := editor.context_menu.target
	item := editor.context_menu_item(index)
	command := item.command
	editor.dismiss_prompt()
	editor.status = ''
	if command == .unavailable_action {
		editor.report('${item.label} is not available yet.')
		return
	}
	$if macos {
		if kind == .project_menu && command != .reveal_in_finder {
			editor.run_zed_project_command(command, target)!
			return
		}
	}
	if command == .paste_project_entry {
		editor.paste_project_entry(target) or { editor.report(err.msg()) }
		return
	}
	if command == .reveal_in_finder {
		path := if kind == .tab_menu {
			editor.tabs[target].document.path.clone()
		} else if kind == .document_menu {
			editor.tabs[editor.active_tab].document.path.clone()
		} else {
			editor.project_path_for_finder(target)
		}
		defer { drop_owned(path) }
		editor.reveal_in_finder(&path)
		return
	}
	if kind in [.document_menu, .selections_menu, .editor_controls_menu] {
		editor.run_command(command)!
		return
	}
	if kind == .tab_menu {
		match command {
			.keep_preview_tab { editor.promote_preview_tab(target) }
			.close_tab { editor.close_tab(target) }
			.close_other_tabs { editor.close_other_tabs(target) }
			.close_tabs_to_right { editor.close_tabs_to_right(target) }
			.close_tabs_to_left { editor.close_tabs_to_left(target) }
			.move_tab_left, .move_tab_right { editor.move_tab(target, command == .move_tab_left) }
			.close_clean_tabs { editor.close_clean_tabs() }
			.toggle_read_only {
				read_only := editor.tabs[target].document.toggle_read_only()
				editor.report(if read_only { 'Read-only mode on.' } else { 'Read-only mode off.' })
			}
			.reveal_project_file { editor.reveal_tab_file_in_project(target) or { editor.report(err.msg()) } }
			.copy_path, .copy_relative_path {
				path := editor.tabs[target].document.path.clone()
				defer { drop_owned(path) }
				editor.copy_target_path(&path, command == .copy_relative_path) or { editor.report(err.msg()) }
			}
			else { editor.run_command(command)! }
		}
		return
	}
	if command in [.expand_project_tree, .collapse_project_tree] {
		editor.change_project_branch(target, command == .expand_project_tree)
	} else if target >= 0 {
		editor.run_command(command)!
	} else {
		editor.begin_project_create(command == .new_project_folder, false)
	}
}
