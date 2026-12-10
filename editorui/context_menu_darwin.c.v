// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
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
}

struct ZedMenuEntry {
	item      ContextMenuItem
	shortcut  string
	// A separator comes before the entry.
	separator bool
	condition ZedMenuCondition
	enable    ZedMenuEnable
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

// zed_menu_styled is whether the open menu has Zed's entries and style.
fn (editor &Editor) zed_menu_styled() bool {
	return editor.prompt in [.document_menu, .tab_menu]
}

fn (editor &Editor) zed_menu_table_len() int {
	return if editor.prompt == .tab_menu { zed_tab_menu.len } else { zed_document_menu.len }
}

fn (editor &Editor) zed_menu_table_entry(at int) &ZedMenuEntry {
	return if editor.prompt == .tab_menu { &zed_tab_menu[at] } else { &zed_document_menu[at] }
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
		.clean_tabs { editor.tabs.any(!it.document.is_dirty()) }
	}
	if !enabled { return false }
	return editor.prompt != .document_menu || !document.read_only || entry.item.command !in [.cut, .paste]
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
		shortcut := editor.zed_menu_shortcut(index)
		if shortcut.len > 0 { width += zed_menu_key_gap + editor.zed_keystrokes_width(shortcut, zed_palette_key_size)! }
		content = fmax(content, width)
	}
	// The inset counts the border, which the minimum width leaves out.
	width := fmax(zed_menu_min_width, content + 2 * (zed_menu_inset - 1)) + 2
	list_height := editor.zed_menu_offset(count) + zed_menu_padding
	window_height := f64(editor.height) + title_bar_band
	height := fmin(list_height, window_height * 0.75) + 2
	x := fmax(zed_menu_window_margin, fmin(editor.context_menu.x, editor.width - zed_menu_window_margin - width))
	y := fmax(zed_menu_window_margin - title_bar_band, fmin(editor.context_menu.y,
		editor.height - zed_menu_window_margin - height))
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
		if index == editor.context_menu.selected {
			starts := [left]
			ends := [right]
			editor.window.fill_selection(top, zed_menu_row_height, 4, &starts, &ends, theme.selection)!
		}
		enabled := editor.context_menu_enabled(index)
		color := if enabled { theme.foreground } else { theme.text_placeholder }
		item := editor.context_menu_item(index)
		metrics := editor.window.measure_ui_text(&item.label, zed_palette_text_size)!
		editor.window.draw_ui_text(&item.label, rect.x + zed_menu_inset, top + zed_text_offset(zed_menu_row_height,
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
	editor.context_menu.scroll = fmax(0, layout.scroll - event.wheel_y * zed_menu_row_height)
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
