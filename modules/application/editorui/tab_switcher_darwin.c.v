// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import math
import os

// Zed 1.31.0's tab switcher: a Picker 28 rems wide in the modal layer
// without a query field, listing the pane's tabs by recent use in sparse
// 30.5-point rows, the selected one with a close button. Ctrl+Tab opens it
// on the previous tab and moves on while Control is held; releasing it
// activates the selection.
const zed_switcher_width = 448.0
const zed_switcher_row_height = 30.5

fn (mut editor Editor) begin_tab_switcher(select_last bool, modifiers u32) {
	// The active tab first, then the others by their last activation.
	mut order := []int{cap: editor.tabs.len}
	for tab in 0 .. editor.tabs.len {
		mut at := order.len
		for at > 0 && editor.switcher_before(tab, order[at - 1]) { at-- }
		order.insert(at, tab)
	}
	selected := if select_last { order.len - 1 } else if order.len > 1 { 1 } else { 0 }
	original := editor.active_tab
	editor.begin_prompt(.tab_switcher, ''.to_owned())
	editor.tab_switcher = TabSwitcher{ order: order, selected: selected, held: modifiers, original: original }
	editor.preview_switcher_selection()
}

// preview_switcher_selection shows the selected tab in the pane without
// activating it, as Zed's show_file_preview does.
fn (mut editor Editor) preview_switcher_selection() {
	selected := editor.tab_switcher.selected
	if selected < editor.tab_switcher.order.len {
		editor.active_tab = editor.tab_switcher.order[selected]
		// The project panel follows the shown tab, as Zed's does.
		editor.reveal_activated_project_file()
	}
	editor.needs_redraw = true
}

// dismiss_tab_switcher closes the switcher on the tab that was active.
fn (mut editor Editor) dismiss_tab_switcher() {
	if editor.tab_switcher.original < editor.tabs.len {
		editor.active_tab = editor.tab_switcher.original
		editor.reveal_activated_project_file()
	}
	editor.cancel_prompt()
}

fn (editor &Editor) switcher_before(a int, b int) bool {
	if a == editor.active_tab { return true }
	if b == editor.active_tab { return false }
	return editor.tabs[a].last_activation > editor.tabs[b].last_activation
}

fn (mut editor Editor) tab_switcher_key(key u64, modifiers u32) {
	count := editor.tab_switcher.order.len
	match key {
		editorplatform.key_tab, editorplatform.key_down, editorplatform.key_up {
			backwards := key == editorplatform.key_up || (key == editorplatform.key_tab
				&& modifiers & editorplatform.mod_shift != 0)
			if count > 0 { editor.tab_switcher.selected = (editor.tab_switcher.selected + if backwards { count - 1 } else { 1 }) % count }
			editor.preview_switcher_selection()
		}
		editorplatform.key_enter { editor.confirm_tab_switcher() }
		editorplatform.key_escape { editor.dismiss_tab_switcher() }
		else {}
	}
}

// tab_switcher_modifiers confirms the selection once a modifier that
// opened the switcher is released.
fn (mut editor Editor) tab_switcher_modifiers(modifiers u32) {
	held := editor.tab_switcher.held
	if held == 0 || modifiers & held == held { return }
	editor.confirm_tab_switcher()
}

fn (mut editor Editor) confirm_tab_switcher() {
	selected := editor.tab_switcher.selected
	target := if selected < editor.tab_switcher.order.len { editor.tab_switcher.order[selected] } else { -1 }
	if editor.tab_switcher.original < editor.tabs.len { editor.active_tab = editor.tab_switcher.original }
	editor.dismiss_prompt()
	if target >= 0 && target < editor.tabs.len {
		editor.activate_tab(target)
		editor.focus_document()
	}
	editor.needs_redraw = true
}

fn (editor &Editor) tab_switcher_rect() editorplatform.Rect {
	count := editor.tab_switcher.order.len
	width := fmin(zed_switcher_width, f64(editor.width) - 16)
	return editorplatform.Rect{
		x: math.round((editor.width - width) / 2)
		y: zed_modal_top - title_bar_band
		width: width
		height: 2 + 2 * zed_palette_list_padding + count * zed_switcher_row_height
	}
}

// tab_switcher_row is the row at a point, or -1.
fn (editor &Editor) tab_switcher_row(x f64, y f64) int {
	rect := editor.tab_switcher_rect()
	if !contains_point(rect, x, y) { return -1 }
	row := int(math.floor((y - rect.y - 1 - zed_palette_list_padding) / zed_switcher_row_height))
	return if row >= 0 && row < editor.tab_switcher.order.len { row } else { -1 }
}

fn (mut editor Editor) click_tab_switcher(x f64, y f64) {
	rect := editor.tab_switcher_rect()
	if !contains_point(rect, x, y) {
		editor.dismiss_tab_switcher()
		return
	}
	row := editor.tab_switcher_row(x, y)
	if row < 0 { return }
	// The selected row's close button closes its tab and keeps the list.
	close_left := rect.x + rect.width - 3 - 24.25
	if row == editor.tab_switcher.selected && x >= close_left - 4 && x < close_left + 18 {
		tab := editor.tab_switcher.order[row]
		original := editor.tab_switcher.original
		editor.active_tab = if original < editor.tabs.len { original } else { editor.active_tab }
		if editor.tabs.len <= 1 || editor.tab_dirty(tab) {
			editor.dismiss_prompt()
			editor.close_tab(tab)
			return
		}
		held := editor.tab_switcher.held
		editor.remove_tab(tab)
		editor.dismiss_prompt()
		editor.begin_tab_switcher(false, held)
		editor.tab_switcher.selected = imin(row, editor.tab_switcher.order.len - 1)
		editor.preview_switcher_selection()
		return
	}
	editor.tab_switcher.selected = row
	editor.confirm_tab_switcher()
}

fn (mut editor Editor) draw_tab_switcher() ! {
	rect := editor.tab_switcher_rect()
	theme := editor.theme
	editor.window.draw_modal_surface(rect, button_tooltip_radius, theme.panel, theme.border_variant,
		editor.window.prefers_dark_appearance())!
	editor.window.push_clip(rect)!
	row_left := rect.x + 1 + 4
	row_right := rect.x + rect.width - 3
	for index, tab in editor.tab_switcher.order {
		y := rect.y + 1 + zed_palette_list_padding + index * zed_switcher_row_height
		selected := index == editor.tab_switcher.selected
		if selected {
			starts := [row_left]
			ends := [row_right]
			editor.window.fill_selection(y, zed_switcher_row_height, 4, &starts, &ends, theme.selection)!
		}
		document := &editor.tabs[tab].document
		label := if document.path.len > 0 { os.file_name(document.path) } else { 'untitled' }
		metrics := editor.window.measure_ui_text(&label, zed_palette_text_size)!
		top := y + (zed_switcher_row_height - zed_label_line_height) / 2 + zed_text_offset(zed_label_line_height, metrics.height)
		if editor.tabs[tab].preview {
			editor.window.draw_ui_italic_text(&label, row_left + 6, top, zed_palette_text_size, theme.foreground)!
		} else {
			editor.window.draw_ui_text(&label, row_left + 6, top, zed_palette_text_size, theme.foreground)!
		}
		if selected {
			editor.window.draw_ui_icon(.close, row_right - 24.25, y + (zed_switcher_row_height - 14) / 2, 14,
				theme.foreground)!
		}
		drop_owned(label)
	}
	editor.window.pop_clip()!
}
