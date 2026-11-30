// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

pub fn example_summary() string {
	mut menu := ContextMenu{}
	menu_push_item(mut menu, ContextMenuItem{ kind: .header, text: 'Editor' })
	menu_push_item(mut menu, item_from_entry(entry_new('Copy')))
	menu_push_item(mut menu, item_from_entry(entry_disabled(entry_new('Paste'), true)))
	menu_push_item(mut menu, item_from_entry(entry_new('Select All')))
	menu_select_nearest(mut menu, 2)
	selected_index := menu_selected_index(&menu) or { -1 }
	return 'contextmenu: ${menu.items.len} rows, nearest selectable row ${selected_index}, disabled rows skipped'
}
