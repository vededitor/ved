// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math

// Zed 1.31.0's ContextMenu: an elevated surface at least 200 points wide
// inside its border, with 4 points of padding around inset rows 22.5 points
// tall. Labels are 14 points, 11 points in from the menu's edges, and
// keybindings end as far in, at least 16 points after their label.
// Separators take 13 points: a 1-point line with 6 points on each side.
// Disabled rows use text.disabled. GPUI keeps the menu 8 points inside the
// window and its list at most three quarters of the window tall.
const zed_menu_min_width = 200.0
const zed_menu_row_height = 22.5
const zed_menu_padding = 4.0
const zed_menu_inset = 11.0
const zed_menu_separator_height = 13.0
const zed_menu_key_gap = 16.0
const zed_menu_window_margin = 8.0

// When an entry is shown.
enum ZedMenuCondition {
	always
	selection
	markdown
	// The tab's buffer has a file.
	file
	// The tab's file is inside the project.
	project_file
	// The project panel's entry is the root, which Zed also targets below
	// the last entry, or another entry.
	project_root
	project_entry
	project_folder
	project_subfolder
	project_markdown
	project_unfoldable
	project_foldable
}

// When a shown entry is enabled.
enum ZedMenuEnable {
	always
	file
	never
	other_tabs
	tabs_left
	tabs_right
	clean_tabs
	project_paste
	project_undo
	project_redo
	selection
}

struct ZedMenuEntry {
	item      ContextMenuItem
	shortcut  string
	// A separator comes before the entry.
	separator bool
	condition ZedMenuCondition
	enable    ZedMenuEnable
	// A toggleable entry's check.
	check     ZedMenuCheck
}

// Whether a toggleable entry shows its check: Zed's defaults for the
// settings zed.v doesn't have yet, or zed.v's own state.
enum ZedMenuCheck {
	none
	off
	on
	line_numbers
	selection_menu
}

fn zed_unavailable(label string) ContextMenuItem {
	return ContextMenuItem{ .unavailable_action, label }
}

// The editor's menu from Zed's mouse_context_menu.rs, without the debugger's
// entries, which need a session. Reveal in Finder and Open in Terminal need
// the buffer's file. zed.v has no Git integration, so Git's entries stay
// disabled.
const zed_document_menu = [
	ZedMenuEntry{ item: zed_unavailable('Go to Definition'), shortcut: 'F12' },
	ZedMenuEntry{ item: zed_unavailable('Go to Declaration'), shortcut: 'Ctrl+F12' },
	ZedMenuEntry{ item: zed_unavailable('Go to Type Definition'), shortcut: 'Cmd+F12' },
	ZedMenuEntry{ item: zed_unavailable('Go to Implementation'), shortcut: 'Shift+F12' },
	ZedMenuEntry{ item: zed_unavailable('Find All References'), shortcut: 'Alt+Shift+F12' },
	ZedMenuEntry{ item: zed_unavailable('Show Incoming Calls'), shortcut: 'Cmd+K Cmd+H' },
	ZedMenuEntry{ item: zed_unavailable('Show Outgoing Calls') },
	ZedMenuEntry{ item: zed_unavailable('Rename Symbol'), shortcut: 'F2', separator: true },
	ZedMenuEntry{ item: zed_unavailable('Format Buffer'), shortcut: 'Cmd+Shift+I' },
	ZedMenuEntry{ item: zed_unavailable('Show Code Actions'), shortcut: 'Cmd+.' },
	ZedMenuEntry{ item: zed_unavailable('Add to Agent Thread'), shortcut: 'Cmd+>', condition: .selection },
	ZedMenuEntry{ item: ContextMenuItem{ .cut, 'Cut' }, shortcut: 'Cmd+X', separator: true },
	ZedMenuEntry{ item: ContextMenuItem{ .copy, 'Copy' }, shortcut: 'Cmd+C' },
	ZedMenuEntry{ item: ContextMenuItem{ .copy_and_trim, 'Copy and Trim' } },
	ZedMenuEntry{ item: ContextMenuItem{ .paste, 'Paste' }, shortcut: 'Cmd+V' },
	ZedMenuEntry{ item: finder_menu_item, shortcut: 'Cmd+K R', separator: true, enable: .file },
	ZedMenuEntry{ item: zed_unavailable('Open Markdown Preview'), shortcut: 'Cmd+Shift+V', condition: .markdown },
	ZedMenuEntry{ item: zed_unavailable('Open in Terminal'), enable: .file },
	ZedMenuEntry{ item: zed_unavailable('Copy Permalink to Line'), enable: .never },
	ZedMenuEntry{ item: zed_unavailable('View File History'), enable: .never },
]

// The toolbar's Selection Controls menu from Zed's quick_action_bar.rs.
// zed.v has no syntax-tree selections, diagnostics or Git hunks yet, and no
// agent, whose entry Zed disables without a selection.
const zed_selections_menu = [
	ZedMenuEntry{ item: ContextMenuItem{ .select_all, 'Select All' }, shortcut: 'Cmd+A' },
	ZedMenuEntry{ item: ContextMenuItem{ .select_next_occurrence, 'Select Next Occurrence' }, shortcut: 'Cmd+D' },
	ZedMenuEntry{ item: zed_unavailable('Expand Selection'), shortcut: 'Ctrl+Shift+Right' },
	ZedMenuEntry{ item: zed_unavailable('Shrink Selection'), shortcut: 'Ctrl+Shift+Left' },
	ZedMenuEntry{ item: ContextMenuItem{ .add_cursor_above, 'Add Cursor Above' }, shortcut: 'Alt+Cmd+Up' },
	ZedMenuEntry{ item: ContextMenuItem{ .add_cursor_below, 'Add Cursor Below' }, shortcut: 'Alt+Cmd+Down' },
	ZedMenuEntry{ item: zed_unavailable('Add to Agent Thread'), shortcut: 'Cmd+>', separator: true, enable: .selection },
	ZedMenuEntry{ item: ContextMenuItem{ .go_to_file_symbol, 'Go to Symbol' }, shortcut: 'Cmd+Shift+O', separator: true },
	ZedMenuEntry{ item: ContextMenuItem{ .go_to_line, 'Go to Line/Column' }, shortcut: 'Ctrl+G' },
	ZedMenuEntry{ item: zed_unavailable('Next Problem'), shortcut: 'F8', separator: true },
	ZedMenuEntry{ item: zed_unavailable('Previous Problem'), shortcut: 'Shift+F8' },
	ZedMenuEntry{ item: zed_unavailable('Next Hunk'), shortcut: 'Cmd+F8', separator: true, enable: .never },
	ZedMenuEntry{ item: zed_unavailable('Previous Hunk'), shortcut: 'Cmd+Shift+F8', enable: .never },
	ZedMenuEntry{ item: ContextMenuItem{ .move_lines_up, 'Move Line Up' }, shortcut: 'Alt+Up', separator: true },
	ZedMenuEntry{ item: ContextMenuItem{ .move_lines_down, 'Move Line Down' }, shortcut: 'Alt+Down' },
	ZedMenuEntry{ item: ContextMenuItem{ .duplicate_selection, 'Duplicate Selection' } },
]

// The toolbar's Editor Controls menu from Zed's quick_action_bar.rs as it
// shows without language servers. zed.v has Line Numbers, per tab as in
// Zed, and the Selection Menu setting; the other entries show Zed's
// defaults and report that they are not available yet.
const zed_editor_controls_menu = [
	ZedMenuEntry{ item: zed_unavailable('Minimap'), check: .off },
	ZedMenuEntry{ item: zed_unavailable('Edit Predictions'), shortcut: 'Ctrl+Cmd+E', check: .on },
	ZedMenuEntry{ item: zed_unavailable('Diagnostics'), separator: true, check: .on },
	ZedMenuEntry{ item: zed_unavailable('Inline Diagnostics'), check: .off },
	ZedMenuEntry{ item: ContextMenuItem{ .toggle_line_numbers, 'Line Numbers' }, shortcut: 'Cmd+;', separator: true,
		check: .line_numbers },
	ZedMenuEntry{ item: ContextMenuItem{ .toggle_selection_menu, 'Selection Menu' }, check: .selection_menu },
	ZedMenuEntry{ item: zed_unavailable('Auto Signature Help'), check: .off },
	ZedMenuEntry{ item: zed_unavailable('Inline Git Blame'), separator: true, check: .on },
	ZedMenuEntry{ item: zed_unavailable('Column Git Blame'), shortcut: 'Alt+Cmd+G B', check: .off },
	ZedMenuEntry{ item: zed_unavailable('Diff Against Default Branch'), check: .off },
	ZedMenuEntry{ item: zed_unavailable('Vim Mode'), separator: true, check: .off },
	ZedMenuEntry{ item: zed_unavailable('Helix Mode'), check: .off },
]

// The tab's menu from Zed's pane.rs. Close shows no keybinding because its
// action closes pinned tabs too, unlike Cmd+W's. zed.v has no pinned tabs
// or terminal yet, and no Git integration for the permalink entries.
const zed_tab_menu = [
	ZedMenuEntry{ item: ContextMenuItem{ .close_tab, 'Close' } },
	ZedMenuEntry{ item: ContextMenuItem{ .close_other_tabs, 'Close Others' }, shortcut: 'Alt+Cmd+T', enable: .other_tabs },
	ZedMenuEntry{ item: ContextMenuItem{ .close_tabs_to_left, 'Close Left' }, shortcut: 'Cmd+K E', separator: true,
		enable: .tabs_left },
	ZedMenuEntry{ item: ContextMenuItem{ .close_tabs_to_right, 'Close Right' }, shortcut: 'Cmd+K T', enable: .tabs_right },
	ZedMenuEntry{ item: ContextMenuItem{ .close_clean_tabs, 'Close Clean' }, shortcut: 'Cmd+K U', separator: true,
		enable: .clean_tabs },
	ZedMenuEntry{ item: ContextMenuItem{ .close_all_tabs, 'Close All' }, shortcut: 'Cmd+K W' },
	ZedMenuEntry{ item: ContextMenuItem{ .toggle_read_only, 'Make Tab Read-Only' }, separator: true },
	ZedMenuEntry{ item: copy_path_menu_item, shortcut: 'Cmd+K P', separator: true, condition: .file },
	ZedMenuEntry{ item: copy_relative_path_menu_item, condition: .project_file },
	ZedMenuEntry{ item: finder_menu_item, shortcut: 'Cmd+K R', separator: true, condition: .file },
	ZedMenuEntry{ item: zed_unavailable('Pin Tab'), shortcut: 'Cmd+K Shift+Enter', separator: true },
	ZedMenuEntry{ item: ContextMenuItem{ .reveal_project_file, 'Reveal In Project Panel' }, shortcut: 'Cmd+Shift+E',
		condition: .project_file },
	ZedMenuEntry{ item: zed_unavailable('Open in Terminal'), condition: .file },
]

// The project panel's menu from Zed's project_panel.rs for a writable local
// project. zed.v has no terminal, permanent deletion or multiple roots yet.
const zed_project_menu = [
	ZedMenuEntry{ item: ContextMenuItem{ .new_project_file, 'New File' }, shortcut: 'Cmd+N' },
	ZedMenuEntry{ item: ContextMenuItem{ .new_project_folder, 'New Folder' }, shortcut: 'Alt+Cmd+N' },
	ZedMenuEntry{ item: finder_menu_item, shortcut: 'Alt+Cmd+R', separator: true },
	ZedMenuEntry{ item: default_app_menu_item, shortcut: 'Ctrl+Shift+Enter' },
	ZedMenuEntry{ item: zed_unavailable('Open in Terminal') },
	ZedMenuEntry{ item: zed_unavailable('Open Markdown Preview'), condition: .project_markdown },
	ZedMenuEntry{ item: find_in_folder_menu_item, shortcut: 'Alt+Cmd+Shift+F', separator: true, condition: .project_folder },
	ZedMenuEntry{ item: unfold_directory_menu_item, condition: .project_unfoldable },
	ZedMenuEntry{ item: fold_directory_menu_item, condition: .project_foldable },
	ZedMenuEntry{ item: ContextMenuItem{ .cut_project_entry, 'Cut' }, shortcut: 'Cmd+X', separator: true },
	ZedMenuEntry{ item: ContextMenuItem{ .copy_project_entry, 'Copy' }, shortcut: 'Cmd+C' },
	ZedMenuEntry{ item: ContextMenuItem{ .duplicate_project_entry, 'Duplicate' }, shortcut: 'Cmd+D' },
	ZedMenuEntry{ item: paste_project_menu_item, shortcut: 'Cmd+V', enable: .project_paste },
	ZedMenuEntry{ item: ContextMenuItem{ .undo, 'Undo' }, shortcut: 'Cmd+Z', enable: .project_undo },
	ZedMenuEntry{ item: ContextMenuItem{ .redo, 'Redo' }, shortcut: 'Cmd+Shift+Z', enable: .project_redo },
	ZedMenuEntry{ item: copy_path_menu_item, shortcut: 'Alt+Cmd+C', separator: true },
	ZedMenuEntry{ item: copy_relative_path_menu_item, shortcut: 'Alt+Cmd+Shift+C' },
	ZedMenuEntry{ item: ContextMenuItem{ .rename_project_entry, 'Rename' }, shortcut: 'F2', separator: true },
	ZedMenuEntry{ item: trash_project_menu_item, shortcut: 'Delete', condition: .project_entry },
	ZedMenuEntry{ item: zed_unavailable('Delete'), shortcut: 'Alt+Cmd+Backspace', condition: .project_entry },
	ZedMenuEntry{ item: zed_unavailable('Add Folders to Project…'), separator: true, condition: .project_root },
	ZedMenuEntry{ item: zed_unavailable('Remove from Project'), condition: .project_root },
	ZedMenuEntry{ item: ContextMenuItem{ .expand_project_tree, 'Expand All' }, separator: true,
		condition: .project_subfolder },
	ZedMenuEntry{ item: ContextMenuItem{ .collapse_project_tree, 'Collapse All' }, condition: .project_subfolder },
	ZedMenuEntry{ item: ContextMenuItem{ .expand_project_tree, 'Expand All' }, shortcut: 'Cmd+Right', separator: true,
		condition: .project_root },
	ZedMenuEntry{ item: ContextMenuItem{ .collapse_project_tree, 'Collapse All' }, shortcut: 'Cmd+Left',
		condition: .project_root },
]

// zed_menu_styled is whether the open menu has Zed's entries and style.
fn (editor &Editor) zed_menu_styled() bool {
	return editor.prompt in [.document_menu, .tab_menu, .project_menu, .selections_menu, .editor_controls_menu]
}

fn (editor &Editor) zed_menu_table_len() int {
	return match editor.prompt {
		.tab_menu { zed_tab_menu.len }
		.project_menu { zed_project_menu.len }
		.selections_menu { zed_selections_menu.len }
		.editor_controls_menu { zed_editor_controls_menu.len }
		else { zed_document_menu.len }
	}
}

fn (editor &Editor) zed_menu_table_entry(at int) &ZedMenuEntry {
	return match editor.prompt {
		.tab_menu { &zed_tab_menu[at] }
		.project_menu { &zed_project_menu[at] }
		.selections_menu { &zed_selections_menu[at] }
		.editor_controls_menu { &zed_editor_controls_menu[at] }
		else { &zed_document_menu[at] }
	}
}

// zed_menu_project_entry is the project entry the menu acts on, or -1 for
// the root.
fn (editor &Editor) zed_menu_project_entry() int {
	target := editor.context_menu.target
	return if target >= 0 && target < editor.project.tree.entries.len { target } else { -1 }
}

fn (editor &Editor) zed_menu_project_folder() bool {
	entry := editor.zed_menu_project_entry()
	return entry < 0 || editor.project.tree.entries[entry].folder
}

// zed_menu_document is the buffer the menu acts on: the tab's or the
// active one.
fn (editor &Editor) zed_menu_document() &editorapp.Document {
	target := editor.context_menu.target
	index := if editor.prompt == .tab_menu && target >= 0 && target < editor.tabs.len { target } else { editor.active_tab }
	return &editor.tabs[index].document
}

fn (editor &Editor) zed_menu_condition(condition ZedMenuCondition) bool {
	document := editor.zed_menu_document()
	return match condition {
		.always { true }
		.selection { document.has_selection() }
		.markdown { zed_language_name(&document.path) == 'Markdown' }
		.file { document.has_saved_file() }
		.project_file {
			if !document.has_saved_file() { return false }
			relative := editor.project.tree.relative_path(&document.path) or { return false }
			drop_owned(relative)
			true
		}
		.project_root { editor.zed_menu_project_entry() < 0 }
		.project_entry { editor.zed_menu_project_entry() >= 0 }
		.project_folder { editor.zed_menu_project_folder() }
		.project_subfolder { editor.zed_menu_project_entry() >= 0 && editor.zed_menu_project_folder() }
		.project_markdown {
			entry := editor.zed_menu_project_entry()
			entry >= 0 && !editor.project.tree.entries[entry].folder
				&& zed_language_name(&editor.project.tree.entries[entry].path) == 'Markdown'
		}
		.project_unfoldable, .project_foldable {
			entry := editor.zed_menu_project_entry()
			wanted := if condition == .project_unfoldable { EditorCommand.unfold_project_directory } else { .fold_project_directory }
			if entry < 0 { return false }
			folding := editor.project_folder_folding_command(entry) or { return false }
			folding == wanted
		}
	}
}

// zed_menu_entry is the index-th shown entry of the open menu.
fn (editor &Editor) zed_menu_entry(index int) &ZedMenuEntry {
	mut shown := -1
	for at in 0 .. editor.zed_menu_table_len() {
		entry := editor.zed_menu_table_entry(at)
		if editor.zed_menu_condition(entry.condition) {
			shown++
			if shown == index { return entry }
		}
	}
	return editor.zed_menu_table_entry(0)
}

fn (editor &Editor) zed_menu_count() int {
	mut count := 0
	for at in 0 .. editor.zed_menu_table_len() {
		if editor.zed_menu_condition(editor.zed_menu_table_entry(at).condition) { count++ }
	}
	return count
}

// zed_menu_item is an entry's command and label; the read-only entry names
// what it will do.
fn (editor &Editor) zed_menu_item(index int) ContextMenuItem {
	item := editor.zed_menu_entry(index).item
	if item.command == .toggle_read_only && editor.zed_menu_document().read_only {
		return ContextMenuItem{ .toggle_read_only, 'Make Tab Editable' }
	}
	return item
}

fn (editor &Editor) zed_menu_enabled(index int) bool {
	entry := editor.zed_menu_entry(index)
	target := editor.context_menu.target
	document := editor.zed_menu_document()
	enabled := match entry.enable {
		.always { true }
		.file { document.has_saved_file() }
		.never { false }
		.other_tabs { editor.tabs.len > 1 }
		.tabs_left { target > 0 }
		.tabs_right { target + 1 < editor.tabs.len }
		.clean_tabs { editor.has_clean_tab() }
		.project_paste { editor.project_copy_source.entry.path.len > 0 }
		.project_undo { editor.project.applied_changes > 0 }
		.project_redo { editor.project.applied_changes < editor.project.changes.len }
		.selection { document.has_selection() }
	}
	if !enabled { return false }
	return editor.prompt != .document_menu || !document.read_only || entry.item.command !in [.cut, .paste]
}

// zed_menu_checks is whether the open menu has toggleable entries, whose
// labels follow a check's column.
fn (editor &Editor) zed_menu_checks() bool {
	return editor.prompt == .editor_controls_menu
}

fn (editor &Editor) zed_menu_checked(index int) bool {
	return match editor.zed_menu_entry(index).check {
		.none, .off { false }
		.on { true }
		.line_numbers { !editor.tabs[editor.active_tab].hide_line_numbers }
		.selection_menu { !editor.selection_menu_hidden }
	}
}

fn (editor &Editor) zed_menu_shortcut(index int) string {
	return editor.zed_menu_entry(index).shortcut
}

fn (editor &Editor) zed_menu_separator(index int) bool {
	return index > 0 && editor.zed_menu_entry(index).separator
}

// zed_menu_offset is where an entry starts below the list's top.
fn (editor &Editor) zed_menu_offset(index int) f64 {
	mut offset := zed_menu_padding + index * zed_menu_row_height
	for at in 1 .. index + 1 {
		if at < editor.context_menu_count() && editor.zed_menu_separator(at) { offset += zed_menu_separator_height }
	}
	return offset
}

struct ZedMenuLayout {
	rect     editorplatform.Rect
	// The list's scroll, in points.
	scroll   f64
	count    int
}

fn (mut editor Editor) zed_menu_layout() !ZedMenuLayout {
	count := editor.context_menu_count()
	mut content := 0.0
	for index in 0 .. count {
		item := editor.context_menu_item(index)
		mut width := layout_width(editor.window.measure_ui_text(&item.label, zed_palette_text_size)!.width)
		if editor.zed_menu_checks() { width += zed_menu_check_column }
		shortcut := editor.zed_menu_shortcut(index)
		if shortcut.len > 0 { width += zed_menu_key_gap + editor.zed_keystrokes_width(shortcut, zed_palette_key_size)! }
		content = fmax(content, width)
	}
	// The inset counts the border, which the minimum width leaves out.
	width := fmax(zed_menu_min_width, content + 2 * (zed_menu_inset - 1)) + 2
	list_height := editor.zed_menu_offset(count) + zed_menu_padding
	window_height := f64(editor.height) + title_bar_band
	height := fmin(list_height, window_height * 0.75) + 2
	mut x := 0.0
	mut y := 0.0
	if editor.prompt == .project_menu {
		// The project panel anchors its menu without a margin: GPUI moves
		// it to the pointer's other side when it would leave the window and
		// fits there, and otherwise pushes it back inside.
		top_limit := -f64(title_bar_band)
		x = editor.context_menu.x
		if x + width > editor.width && x - width >= 0 { x -= width }
		y = editor.context_menu.y
		if y + height > editor.height && y - height >= top_limit { y -= height }
		x = fmax(0, fmin(x, editor.width - width))
		y = fmax(top_limit, fmin(y, editor.height - height))
	} else if editor.prompt in [.selections_menu, .editor_controls_menu] {
		// The toolbar anchors the menu's top right corner below its button.
		x = fmax(zed_menu_window_margin, fmin(editor.context_menu.x - width, editor.width - zed_menu_window_margin - width))
		y = editor.context_menu.y
	} else {
		x = fmax(zed_menu_window_margin, fmin(editor.context_menu.x, editor.width - zed_menu_window_margin - width))
		y = fmax(zed_menu_window_margin - title_bar_band, fmin(editor.context_menu.y,
			editor.height - zed_menu_window_margin - height))
	}
	// Keep the selected entry in view.
	view := height - 2
	mut scroll := fmax(0, fmin(editor.context_menu.scroll, list_height - view))
	selected := editor.context_menu.selected
	if selected >= 0 && selected < count {
		top := editor.zed_menu_offset(selected)
		if top - zed_menu_padding < scroll { scroll = top - zed_menu_padding }
		if top + zed_menu_row_height + zed_menu_padding > scroll + view {
			scroll = top + zed_menu_row_height + zed_menu_padding - view
		}
	}
	// GPUI snaps a quad's edges to device pixels, rounding halves toward
	// zero.
	scale := editor.window.scale()
	left := gpui_snap(x, scale)
	top := gpui_snap(y, scale)
	return ZedMenuLayout{
		rect: editorplatform.Rect{ x: left, y: top, width: gpui_snap(x + width, scale) - left,
			height: gpui_snap(y + height, scale) - top }
		scroll: scroll
		count: count
	}
}

fn (mut editor Editor) draw_zed_context_menu() ! {
	layout := editor.zed_menu_layout()!
	rect := layout.rect
	theme := editor.theme
	editor.context_menu.scroll = layout.scroll
	editor.window.draw_elevated_surface(rect, button_tooltip_radius, theme.panel, theme.border_variant,
		editor.window.prefers_dark_appearance())!
	list := editorplatform.Rect{ x: rect.x + 1, y: rect.y + 1, width: rect.width - 2, height: rect.height - 2 }
	editor.window.push_clip(list)!
	left := list.x + zed_menu_padding
	right := list.x + list.width - zed_menu_padding
	for index in 0 .. layout.count {
		top := list.y + editor.zed_menu_offset(index) - layout.scroll
		if editor.zed_menu_separator(index) {
			editor.window.fill_rect(editorplatform.Rect{ x: list.x, y: top - zed_menu_separator_height + 6, width: list.width,
				height: 1 }, theme.border_variant)!
		}
		if top + zed_menu_row_height < list.y || top > list.y + list.height { continue }
		enabled := editor.context_menu_enabled(index)
		// ListItem fills the selected row, or an enabled one under the
		// pointer with ghost_element.hover.
		hovered := enabled && editor.pointer_x >= left && editor.pointer_x < right && editor.pointer_y >= top
			&& editor.pointer_y < top + zed_menu_row_height && editor.pointer_y >= list.y
			&& editor.pointer_y < list.y + list.height
		if index == editor.context_menu.selected || hovered {
			starts := [left]
			ends := [right]
			color := if index == editor.context_menu.selected { theme.selection } else { theme.project_hover }
			editor.window.fill_selection(top, zed_menu_row_height, 4, &starts, &ends, color)!
		}
		color := if enabled { theme.foreground } else { theme.text_placeholder }
		item := editor.context_menu_item(index)
		metrics := editor.window.measure_ui_text(&item.label, zed_palette_text_size)!
		mut label_x := rect.x + zed_menu_inset
		if editor.zed_menu_checks() {
			// A toggleable entry's check, or its empty column, comes first.
			if editor.zed_menu_checked(index) {
				editor.window.draw_ui_icon(.check, label_x + zed_menu_check_left, top + (zed_menu_row_height - 14) / 2, 14,
					theme.accent)!
			}
			label_x += zed_menu_check_column
		}
		editor.window.draw_ui_text(&item.label, label_x, top + zed_text_offset(zed_menu_row_height,
			metrics.height), zed_palette_text_size, color)!
		shortcut := editor.zed_menu_shortcut(index)
		if shortcut.len > 0 {
			editor.draw_zed_keystrokes(shortcut, rect.x + rect.width - zed_menu_inset, top + zed_menu_row_height / 2,
				zed_palette_key_size, if enabled { theme.muted } else { theme.text_placeholder })!
		}
	}
	editor.window.pop_clip()!
}

// zed_menu_entry_at is the enabled entry under a point, or -1.
fn (mut editor Editor) zed_menu_entry_at(x f64, y f64) !int {
	layout := editor.zed_menu_layout()!
	rect := layout.rect
	if !contains_point(rect, x, y) { return -2 }
	for index in 0 .. layout.count {
		top := rect.y + 1 + editor.zed_menu_offset(index) - layout.scroll
		if y >= top && y < top + zed_menu_row_height && x >= rect.x + 1 + zed_menu_padding
			&& x < rect.x + rect.width - 1 - zed_menu_padding {
			return index
		}
	}
	return -1
}

fn (mut editor Editor) click_zed_context_menu(x f64, y f64) ! {
	index := editor.zed_menu_entry_at(x, y)!
	if index == -2 {
		editor.cancel_prompt()
		return
	}
	if index >= 0 { editor.run_context_menu_item(index)! }
}

fn (mut editor Editor) scroll_zed_context_menu(event &editorplatform.Event) {
	layout := editor.zed_menu_layout() or { return }
	if !contains_point(layout.rect, event.x, event.y) { return }
	editor.context_menu.selected = -1
	editor.context_menu.scroll = fmax(0, layout.scroll + event.wheel_y * zed_menu_row_height)
	editor.needs_redraw = true
}

// draw_zed_keystrokes draws a shortcut of one or more space-separated
// keystrokes, 4 points apart, ending at right.
fn (mut editor Editor) draw_zed_keystrokes(shortcut string, right f64, center f64, size f64, color editorplatform.Color) ! {
	strokes := shortcut.split(' ')
	defer { drop_owned(strokes) }
	mut end := right
	for index := strokes.len - 1; index >= 0; index-- {
		end = editor.draw_zed_keybinding(strokes[index], end, center, size, color)! - 4
	}
}

fn (mut editor Editor) zed_keystrokes_width(shortcut string, size f64) !f64 {
	strokes := shortcut.split(' ')
	defer { drop_owned(strokes) }
	mut width := 4.0 * (strokes.len - 1)
	for stroke in strokes { width += editor.zed_keybinding_width(stroke, size)! }
	return width
}

// gpui_snap rounds a coordinate to a device pixel as GPUI's
// round_to_device_pixel does, with halves toward zero.
fn gpui_snap(value f64, scale f64) f64 {
	if scale <= 0 { return value }
	scaled := value * scale
	return (if scaled >= 0 { math.ceil(scaled - 0.5) } else { math.floor(scaled + 0.5) }) / scale
}

// run_zed_project_command runs a project panel menu entry. The root has no
// entry to select, so the entries that act on it find its path themselves.
fn (mut editor Editor) run_zed_project_command(command EditorCommand, target int) ! {
	root := target < 0 || target >= editor.project.tree.entries.len
	match command {
		.new_project_file, .new_project_folder {
			if root { editor.begin_project_create(command == .new_project_folder, false) } else { editor.run_command(command)! }
		}
		.expand_project_tree, .collapse_project_tree {
			editor.change_project_branch(if root { -1 } else { target }, command == .expand_project_tree)
		}
		.paste_project_entry { editor.paste_project_entry(if root { -1 } else { target }) or { editor.report(err.msg()) } }
		.undo, .redo { editor.apply_project_history(command == .redo) or { editor.report(err.msg()) } }
		.copy_path, .copy_relative_path {
			path := editor.project_path_for_finder(if root { -1 } else { target })
			defer { drop_owned(path) }
			editor.copy_target_path(&path, command == .copy_relative_path) or { editor.report(err.msg()) }
		}
		.open_in_default_app {
			if root {
				editor.window.open_in_default_app(&editor.project.tree.root) or { editor.report(err.msg()) }
			} else {
				editor.run_command(command)!
			}
		}
		.find_in_folder { editor.run_command(if root { EditorCommand.find_project } else { command })! }
		.cut_project_entry, .copy_project_entry, .duplicate_project_entry, .rename_project_entry {
			if root {
				editor.report('This action is not available for the project root yet.')
			} else {
				editor.run_command(command)!
			}
		}
		else { editor.run_command(command)! }
	}
}

// hover_zed_context_menu follows the pointer over the menu: like Zed's,
// an enabled entry under it takes over from the keyboard's selection.
fn (mut editor Editor) hover_zed_context_menu() {
	index := editor.zed_menu_entry_at(editor.pointer_x, editor.pointer_y) or { return }
	if index >= 0 && editor.context_menu_enabled(index) { editor.context_menu.selected = -1 }
	editor.needs_redraw = true
}

// The toolbar's menus put their top right corner 10 points right of their
// button's bottom right corner, as Zed's popovers land.
const toolbar_menu_right = 10.0
// A toggleable entry's 14-point check sits a point into the row, 6
// points before its label.
const zed_menu_check_left = 1.0
const zed_menu_check_column = 21.0

// open_toolbar_menu opens Zed's Selection Controls or Editor Controls menu
// below its toolbar button, which shows it open.
fn (mut editor Editor) open_toolbar_menu(button ToolbarButton) {
	slot := editor.toolbar_slot(button)
	button_right := editor.toolbar_icon_x(slot) - 4 + 22
	button_bottom := editor.toolbar_top() + toolbar_icon_top - 4 + 22
	editor.mouse_selection = MouseSelection{}
	editor.context_menu = ContextMenu{ x: button_right + toolbar_menu_right, y: button_bottom, selected: -1 }
	editor.begin_prompt(if button == .settings { PromptKind.editor_controls_menu } else { .selections_menu }, ''.to_owned())
	editor.context_menu.selected = -1
}
