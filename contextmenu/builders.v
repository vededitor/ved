// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

pub fn entry_new(label string) ContextMenuEntry { return ContextMenuEntry{ label: label } }

pub fn entry_toggleable(entry ContextMenuEntry, position IconPosition, toggled bool) ContextMenuEntry {
	mut result := entry
	result.toggle = Toggle{ position: position, checked: toggled }
	return result
}

pub fn entry_custom_icon_path(entry ContextMenuEntry, path string) ContextMenuEntry {
	mut result := entry
	result.custom_icon_path = path
	result.has_custom_icon_path = true
	result.has_custom_icon_svg = false
	result.custom_icon_svg = ''
	result.icon = ''
	return result
}

pub fn entry_custom_icon_svg(entry ContextMenuEntry, svg string) ContextMenuEntry {
	mut result := entry
	result.custom_icon_svg = svg
	result.has_custom_icon_svg = true
	result.has_custom_icon_path = false
	result.custom_icon_path = ''
	result.icon = ''
	return result
}

pub fn entry_toggle(entry ContextMenuEntry, position IconPosition, toggled bool) ContextMenuEntry {
	mut result := entry
	result.toggle = Toggle{ position: position, checked: toggled }
	return result
}

pub fn entry_documentation_aside(entry ContextMenuEntry, side DocumentationSide, render Renderer) ContextMenuEntry {
	mut result := entry
	result.documentation_aside = [documentation_aside_new(side, render)]
	return result
}

pub fn item_from_entry(entry ContextMenuEntry) ContextMenuItem {
	return ContextMenuItem{ kind: .entry, entry: entry }
}

pub fn submenu_new(label string, builder Builder) ContextMenuSubmenu {
	return ContextMenuSubmenu{ label: label, builder: builder }
}

pub fn submenu_id(submenu ContextMenuSubmenu, id string) ContextMenuSubmenu {
	mut result := submenu
	result.id = id
	result.has_id = true
	return result
}

pub fn item_from_submenu(submenu ContextMenuSubmenu) ContextMenuItem {
	return ContextMenuItem{ kind: .submenu, submenu: submenu }
}

pub fn documentation_aside_new(side DocumentationSide, render Renderer) DocumentationAside {
	return DocumentationAside{ side: side, render: render }
}

pub fn item_custom_entry(render Renderer, handler Handler, documentation []DocumentationAside) ContextMenuItem {
	return ContextMenuItem{ kind: .custom_entry, entry_render: render, handler: handler, selectable: true, documentation_aside: documentation }
}

pub fn menu_header(menu ContextMenu, text string) ContextMenu {
	mut result := menu
	result.items << ContextMenuItem{ kind: .header, text: text }
	return result
}

pub fn menu_separator(menu ContextMenu) ContextMenu {
	mut result := menu
	result.items << ContextMenuItem{ kind: .separator }
	return result
}

pub fn menu_extend(menu ContextMenu, items []ContextMenuItem) ContextMenu {
	mut result := menu
	result.items << items
	return result
}

pub fn menu_item(menu ContextMenu, item ContextMenuItem) ContextMenu {
	mut result := menu
	menu_push_item(mut result, item)
	return result
}

pub fn menu_push_item(mut menu ContextMenu, item ContextMenuItem) { menu.items << item }

pub fn menu_entry(menu ContextMenu, label string, action []Action, handler Handler) ContextMenu {
	return menu_item(menu, item_from_entry(ContextMenuEntry{ label: label, action: action, handler: handler, icon_position: .end }))
}

pub fn menu_entry_with_end_slot(menu ContextMenu, label string, action []Action, handler Handler, icon string, title string, end_handler Handler) ContextMenu {
	return menu_item(menu, item_from_entry(ContextMenuEntry{ label: label, action: action, handler: handler, icon_position: .end, end_slot_icon: icon, end_slot_title: title, end_slot_handler: [end_handler] }))
}

pub fn menu_entry_with_end_slot_on_hover(menu ContextMenu, label string, action []Action, handler Handler, icon string, title string, end_handler Handler) ContextMenu {
	return menu_item(menu, item_from_entry(ContextMenuEntry{ label: label, action: action, handler: handler, icon_position: .end, end_slot_icon: icon, end_slot_title: title, end_slot_handler: [end_handler], show_end_slot_on_hover: true }))
}

pub fn menu_toggleable_entry(menu ContextMenu, label string, toggled bool, position IconPosition, action []Action, handler Handler) ContextMenu {
	return menu_toggleable_entry_disabled_when(menu, false, label, toggled, position, action, handler)
}

pub fn menu_toggleable_entry_disabled_when(menu ContextMenu, disabled bool, label string, toggled bool, position IconPosition, action []Action, handler Handler) ContextMenu {
	return menu_item(menu, item_from_entry(ContextMenuEntry{ label: label, action: action, handler: handler, toggle: Toggle{ position: position, checked: toggled }, icon_position: position, disabled: disabled }))
}

pub fn menu_custom_row(menu ContextMenu, render Renderer) ContextMenu {
	return menu_item(menu, ContextMenuItem{ kind: .custom_entry, entry_render: render, selectable: false })
}

pub fn menu_custom_entry(menu ContextMenu, render Renderer, handler Handler) ContextMenu {
	return menu_item(menu, item_custom_entry(render, handler, []DocumentationAside{}))
}

pub fn menu_selectable(menu ContextMenu, selectable bool) ContextMenu {
	mut result := menu
	if result.items.len > 0 && result.items.last().kind == .custom_entry {
		result.items[result.items.len - 1].selectable = selectable
	}
	return result
}

pub fn menu_label(menu ContextMenu, text string) ContextMenu {
	return menu_item(menu, ContextMenuItem{ kind: .label, text: text })
}

pub fn menu_action(menu ContextMenu, label string, action Action) ContextMenu {
	return menu_action_checked(menu, label, action, false)
}

pub fn menu_action_checked(menu ContextMenu, label string, action Action, checked bool) ContextMenu {
	return menu_action_checked_with_disabled(menu, label, action, checked, false)
}

pub fn menu_action_checked_with_disabled(menu ContextMenu, label string, action Action, checked bool, disabled bool) ContextMenu {
	mut entry := ContextMenuEntry{ label: label, action: [clone_action(&action)], handler: Handler{ kind: .dispatch, actions: [action] }, icon_position: .end, disabled: disabled }
	if checked { entry.toggle = Toggle{ position: .start, checked: true } }
	return menu_item(menu, item_from_entry(entry))
}

pub fn menu_action_disabled_when(menu ContextMenu, disabled bool, label string, action Action) ContextMenu {
	return menu_item(menu, item_from_entry(ContextMenuEntry{ label: label, action: [clone_action(&action)], handler: Handler{ kind: .dispatch, actions: [action] }, icon_position: .end, disabled: disabled }))
}

pub fn menu_link(menu ContextMenu, label string, action Action) ContextMenu {
	return menu_link_with_handler(menu, label, action, Handler{})
}

pub fn menu_link_with_handler(menu ContextMenu, label string, action Action, handler Handler) ContextMenu {
	return menu_item(menu, item_from_entry(ContextMenuEntry{ label: label, action: [clone_action(&action)], handler: Handler{ kind: .link, callback: handler.callback, captures: handler.captures.clone(), actions: [action] }, icon: 'ArrowUpRight', icon_size: .x_small, icon_position: .end }))
}

pub fn menu_submenu(menu ContextMenu, label string, builder Builder) ContextMenu {
	return menu_item(menu, item_from_submenu(submenu_new(label, builder)))
}

pub fn menu_submenu_with_icon(menu ContextMenu, label string, icon string, builder Builder) ContextMenu {
	return menu_submenu_with_colored_icon(menu, label, icon, none, builder)
}

pub fn menu_submenu_with_colored_icon(menu ContextMenu, label string, icon string, color ?Color, builder Builder) ContextMenu {
	return menu_item(menu, item_from_submenu(ContextMenuSubmenu{ label: label, icon: icon, icon_color: color, builder: builder }))
}

pub fn menu_embedded_view(menu ContextMenu, view NativeHandle) ContextMenu {
	return menu_item(menu, ContextMenuItem{ kind: .embedded_view, view: [view] })
}

pub fn menu_selected_index(menu &ContextMenu) ?int { return menu.selected_index }

pub fn menu_focus_handle(menu &ContextMenu) NativeHandle {
	return clone_native(&menu.focus_handle[0])
}

pub fn menu_submenu_focus_target(menu &ContextMenu) NativeHandle {
	if menu.content_focus_handle.len > 0 { return clone_native(&menu.content_focus_handle[0]) }
	return clone_native(&menu.focus_handle[0])
}

pub fn menu_on_blur_subscription(mut menu ContextMenu, subscription NativeHandle) {
	menu.on_blur_subscription = [subscription]
}

pub fn item_is_selectable(item &ContextMenuItem) bool {
	return match item.kind {
		.entry { !item.entry.disabled }
		.custom_entry { item.selectable }
		.submenu { !item.submenu.disabled }
		else { false }
	}
}

pub fn entry_icon(original ContextMenuEntry, value string) ContextMenuEntry {
	mut result := original
	result.icon = value
	return result
}

pub fn entry_icon_position(original ContextMenuEntry, value IconPosition) ContextMenuEntry {
	mut result := original
	result.icon_position = value
	return result
}

pub fn entry_icon_size(original ContextMenuEntry, value IconSize) ContextMenuEntry {
	mut result := original
	result.icon_size = value
	return result
}

pub fn entry_icon_color(original ContextMenuEntry, value Color) ContextMenuEntry {
	mut result := original
	result.icon_color = value
	return result
}

pub fn entry_action(original ContextMenuEntry, value Action) ContextMenuEntry {
	mut result := original
	result.action = [value]
	return result
}

pub fn entry_handler(original ContextMenuEntry, value Handler) ContextMenuEntry {
	mut result := original
	result.handler = value
	return result
}

pub fn entry_secondary_handler(original ContextMenuEntry, value Handler) ContextMenuEntry {
	mut result := original
	result.secondary_handler = [value]
	return result
}

pub fn entry_disabled(original ContextMenuEntry, value bool) ContextMenuEntry {
	mut result := original
	result.disabled = value
	return result
}

pub fn submenu_disabled(original ContextMenuSubmenu, value bool) ContextMenuSubmenu {
	mut result := original
	result.disabled = value
	return result
}

pub fn submenu_icon(original ContextMenuSubmenu, value string) ContextMenuSubmenu {
	mut result := original
	result.icon = value
	return result
}

pub fn submenu_icon_color(original ContextMenuSubmenu, value Color) ContextMenuSubmenu {
	mut result := original
	result.icon_color = value
	return result
}

pub fn submenu_custom_trigger(original ContextMenuSubmenu, value Renderer) ContextMenuSubmenu {
	mut result := original
	result.trigger_render = [value]
	return result
}

pub fn menu_context(original ContextMenu, value NativeHandle) ContextMenu {
	mut result := original
	result.action_context = [value]
	return result
}

pub fn menu_keep_open_on_confirm(original ContextMenu, value bool) ContextMenu {
	mut result := original
	result.keep_open_on_confirm = value
	return result
}

pub fn menu_rebuild_parent_on_confirm(original ContextMenu, value bool) ContextMenu {
	mut result := original
	result.rebuild_parent_on_confirm = value
	return result
}

pub fn menu_focus_content(original ContextMenu, value NativeHandle) ContextMenu {
	mut result := original
	result.content_focus_handle = [value]
	return result
}

pub fn menu_fixed_width(original ContextMenu, value DefiniteLength) ContextMenu {
	mut result := original
	result.fixed_width = value
	return result
}

pub fn menu_spacing(original ContextMenu, value Spacing) ContextMenu {
	mut result := original
	result.spacing = value
	return result
}

pub fn menu_end_slot_action(original ContextMenu, value Action) ContextMenu {
	mut result := original
	result.end_slot_action = [value]
	return result
}

pub fn menu_key_context(original ContextMenu, value string) ContextMenu {
	mut result := original
	result.key_context = value
	return result
}
