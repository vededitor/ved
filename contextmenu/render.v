// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

fn event_binding(menu &ContextMenu, kind CallbackKind, event EventKind, index int) EventBinding {
	return EventBinding{ kind: kind, event: event, index: index, menu: menu.identity.clone() }
}

fn measurement(menu &ContextMenu, kind CallbackKind, index int) Element {
	return Element{ kind: .canvas, style: Style{ full_size: true, absolute: true, top: f32(0), left: f32(0) }, bindings: [EventBinding{ kind: kind, event: .layout, index: index, geometry: menu.geometry.clone() }] }
}

fn icon_element(name string, source string, color Color, size IconSize) Element {
	return Element{ kind: .icon, text: name, icon_source: source, style: Style{ color: color, icon_size: size } }
}

fn label_element(label string, color Color, truncate bool) Element {
	return Element{ kind: .label, text: label, style: Style{ color: color, truncate: truncate } }
}

fn selected(menu &ContextMenu, index int) bool { return menu.selected_index == ?int(index) }

pub fn render_menu_item(menu &ContextMenu, index int, item &ContextMenuItem, mut host Host) !Element {
	// Real focus remains on the menu container; selection is its active descendant.
	match item.kind {
		.separator { return Element{ kind: .separator } }
		.embedded_view { return Element{ kind: .native_view, native: item.view.clone() } }
		.header {
			return Element{ kind: .sub_header, text: item.text.clone(), style: Style{ inset: true } }
		}
		.label {
			return Element{ kind: .list_item, index: index, style: Style{ inset: true, spacing: menu.spacing, disabled: true }, children: [label_element(item.text.clone(), .default_color, false)] }
		}
		.entry {
			return render_menu_entry(menu, index, &item.entry, selected(menu, index), mut host)
		}
		.custom_entry { return render_custom_entry(menu, index, item, mut host) }
		.submenu {
			return render_submenu_item_trigger(menu, index, &item.submenu, !item.submenu.disabled && selected(menu, index), mut host)
		}
	}
}

fn documentation_wrapper(menu &ContextMenu, index int, documentation &[]DocumentationAside) Element {
	mut wrapper := Element{ kind: .div, id: 'context-menu-child', index: index }
	if documentation.len > 0 {
		wrapper.style.occlude = true
		wrapper.bindings << EventBinding{ kind: .documentation_hover, event: .hover, index: index, menu: menu.identity.clone(), aside: documentation.clone() }
		wrapper.children << measurement(menu, .measure_aside, index)
	}
	return wrapper
}

fn render_custom_entry(menu &ContextMenu, index int, item &ContextMenuItem, mut host Host) !Element {
	mut wrapper := documentation_wrapper(menu, index, &item.documentation_aside)
	mut row := Element{
		kind:  .list_item
		index: index
		style: Style{
			inset:             true
			spacing:           menu.spacing
			role:              if item.selectable {
				Role.menu_item
			} else {
				Role.none
			}
			active_descendant: item.selectable && selected(menu, index)
			selected:          selected(menu, index)
			selectable:        item.selectable
		}
	}
	if item.selectable {
		row.bindings << EventBinding{ kind: .custom_click, event: .click, index: index, menu: menu.identity.clone(), handler: [clone_handler(&item.handler)], context: menu.action_context.clone() }
	}
	row.children << invoke_renderer(&item.entry_render, mut host)!
	append_child(mut wrapper, row)
	return wrapper
}

pub fn render_submenu_item_trigger(menu &ContextMenu, index int, submenu &ContextMenuSubmenu, active bool, mut host Host) !Element {
	open_here := menu.submenu_state.len > 0 && menu.submenu_state[0].item_index == index
	mut wrapper := Element{ kind: .div, id: 'context-menu-submenu-trigger', index: index, style: Style{ relative: true, input_modality_independent: true } }
	wrapper.bindings << event_binding(menu, .submenu_mouse_down, .mouse_down, index)
	wrapper.bindings << event_binding(menu, .submenu_mouse_up, .mouse_up, index)
	wrapper.bindings << EventBinding{ kind: .submenu_trigger_hover, event: .hover, index: index, menu: menu.identity.clone(), disabled: submenu.disabled }
	wrapper.children << measurement(menu, .measure_trigger, index)
	mut row := Element{ kind: .list_item, index: index, style: Style{ inset: true, spacing: menu.spacing, disabled: submenu.disabled, role: .menu_item, active_descendant: active, aria_label: submenu.label.clone(), selected: selected(menu, index) || open_here }, bindings: [EventBinding{ kind: .submenu_trigger_click, event: .click, index: index, menu: menu.identity.clone(), disabled: submenu.disabled }] }
	if submenu.trigger_render.len > 0 {
		row.children << invoke_renderer(&submenu.trigger_render[0], mut host)!
	} else {
		row.children << default_submenu_trigger(submenu)
	}
	append_child(mut wrapper, row)
	if open_here {
		if bounds := trigger_bounds(menu, index) {
			append_child(mut wrapper, render_submenu_container(menu, index, clone_menu(&menu.submenu_state[0].entity), bounds.size))
		}
	}
	return wrapper
}

fn default_submenu_trigger(submenu &ContextMenuSubmenu) Element {
	mut label_row := Element{ kind: .h_flex, style: Style{ gap: 0.375 } }
	if submenu.icon != '' {
		color := if submenu.disabled {
			Color.disabled
		} else {
			submenu.icon_color or { Color.muted }
		}
		label_row.children << icon_element(submenu.icon.clone(), 'named', color, .small)
	}
	label_row.children << label_element(submenu.label.clone(), if submenu.disabled {
		Color.disabled
	} else {
		Color.default_color
	}, false)
	return Element{
		kind:     .h_flex
		style:    Style{ full_width: true, gap: 0.5, justify_between: true }
		children: [
			label_row,
			icon_element('ChevronRight', 'named', if submenu.disabled {
				Color.disabled
			} else {
				Color.muted
			}, .small),
		]
	}
}

pub fn render_submenu_container(menu &ContextMenu, index int, child MenuRef, trigger_size Size) Element {
	container := Element{
		kind:     .div
		id:       'submenu-container'
		index:    index
		style:    Style{ occlude: true }
		bindings: [event_binding(menu, .submenu_container_hover, .hover, index)]
		children: [
			measurement(menu, .measure_submenu, index),
			Element{ kind: .entity, menus: [child] },
		]
	}
	anchor := Element{ kind: .anchored, style: Style{ anchor_local: true, attach_top_right: true, anchor_top_left: true, attach_bounds: Bounds{ size: trigger_size }, offset: Point{ x: -2 }, window_margin: 8 }, children: [container] }
	deferred := Element{ kind: .deferred, style: Style{ priority: menu.submenu_depth + 2 }, children: [anchor] }
	// The zero-sized absolute child pins the anchor to the trigger's top-left.
	return Element{ kind: .div, style: Style{ absolute: true, top: f32(0), left: f32(0), width: f32(0), height: f32(0) }, children: [deferred] }
}

fn resolved_entry_icon_color(entry &ContextMenuEntry) Color {
	if entry.disabled { return .muted }
	if entry.toggle != none { return entry.icon_color or { Color.accent } }
	return entry.icon_color or { Color.default_color }
}

fn entry_label(entry &ContextMenuEntry, color Color) Element {
	label_color := if entry.disabled { Color.disabled } else { Color.default_color }
	mut source := ''
	mut icon := ''
	if entry.has_custom_icon_path {
		source = 'path'
		icon = entry.custom_icon_path.clone()
	} else if entry.has_custom_icon_svg {
		source = 'svg'
		icon = entry.custom_icon_svg.clone()
	} else if entry.icon != '' {
		source = 'named'
		icon = entry.icon.clone()
	}
	if source == '' { return label_element(entry.label.clone(), label_color, true) }
	mut row := Element{ kind: .h_flex, style: Style{ gap: 0.375 } }
	if entry.icon_position == .start && entry.toggle == none {
		row.children << icon_element(icon.clone(), source.clone(), color, entry.icon_size)
	}
	row.children << label_element(entry.label.clone(), label_color, true)
	if entry.icon_position == .end {
		row.children << icon_element(icon.clone(), source.clone(), color, entry.icon_size)
	}
	return row
}

pub fn render_menu_entry(menu &ContextMenu, index int, entry &ContextMenuEntry, active bool, mut host Host) !Element {
	mut shortcut := ''
	if entry.action.len > 0 {
		shortcut = host.binding(&entry.action[0], focus_id(&menu.action_context))!
	}
	color := resolved_entry_icon_color(entry)
	mut wrapper := documentation_wrapper(menu, index, &entry.documentation_aside)
	mut row := Element{
		kind:  .list_item
		index: index
		style: Style{
			group:             'label_container'
			inset:             true
			spacing:           menu.spacing
			disabled:          entry.disabled
			role:              if entry.toggle != none {
				Role.menu_item_check_box
			} else {
				Role.menu_item
			}
			active_descendant: active
			aria_label:        entry.label.clone()
			keyboard_shortcut: shortcut
			selected:          selected(menu, index)
		}
	}
	if toggle := entry.toggle { row.style.aria_checked = toggle.checked }
	if menu.main_menu.len == 0 && !entry.disabled {
		row.bindings << event_binding(menu, .root_entry_hover, .hover, index)
	}
	if menu.main_menu.len > 0 {
		// The final primary click handler below replaces the source's earlier ListItem click handler.
		row.bindings << event_binding(menu, .child_entry_hover, .hover, index)
	}
	if toggle := entry.toggle { attach_toggle(mut row, entry, toggle, color) }
	row.children << render_entry_contents(menu, entry, color, mut host)!
	if entry.end_slot_icon != '' && menu.end_slot_action.len > 0 && entry.end_slot_handler.len > 0 {
		row.end_slot = [render_end_slot(menu, index, entry)]
	}
	row.bindings << EventBinding{ kind: .entry_click, event: .click, index: index, menu: menu.identity.clone(), handler: [clone_handler(&entry.handler)], context: menu.action_context.clone(), disabled: entry.disabled }
	append_child(mut wrapper, row)
	return wrapper
}

fn attach_toggle(mut row Element, entry &ContextMenuEntry, toggle Toggle, color Color) {
	contents := Element{
		kind:     .div
		style:    Style{ flex_none: true, invisible: !toggle.checked }
		children: [icon_element(if entry.icon != '' {
			entry.icon.clone()
		} else {
			'Check'
		}, 'named', color, entry.icon_size)]
	}
	if toggle.position == .start { row.start_slot = [contents] } else { row.end_slot = [contents] }
}

fn render_entry_contents(menu &ContextMenu, entry &ContextMenuEntry, color Color, mut host Host) !Element {
	mut contents := Element{ kind: .h_flex, style: Style{ full_width: true, justify_between: true, debug_selector: 'MENU_ITEM-${entry.label}' }, children: [entry_label(entry, color)] }
	if entry.action.len > 0 {
		binding := host.binding(&entry.action[0], focus_id(&menu.action_context))!
		contents.children << Element{ kind: .div, style: Style{ margin_left: 1, invisible: entry.disabled && entry.documentation_aside.len > 0 }, children: [Element{ kind: .key_binding, text: binding, style: Style{ disabled: entry.disabled } }] }
	}
	if entry.disabled && entry.documentation_aside.len > 0 {
		contents.children << icon_element('Info', 'named', .muted, .x_small)
	}
	return contents
}

fn render_end_slot(menu &ContextMenu, index int, entry &ContextMenuEntry) Element {
	button := Element{ kind: .icon_button, id: 'end-slot-icon', text: entry.end_slot_icon.clone(), style: Style{ button_square: true, button_subtle: true }, tooltip_title: entry.end_slot_title.clone(), tooltip_action: menu.end_slot_action.clone(), tooltip_context: menu.action_context.clone(), bindings: [EventBinding{ kind: .end_slot_click, event: .click, index: index, menu: menu.identity.clone(), handler: entry.end_slot_handler.clone() }] }
	if entry.show_end_slot_on_hover {
		return Element{ kind: .div, style: Style{ visible_on_hover: 'label_container' }, children: [button] }
	}
	return button
}

pub fn render(entity &MenuRef, mut host Host) !Element {
	mut core := entity.core.get()
	lock core.state {
		return menu_render(mut core.state.values[0], mut host)
	}
}

pub fn menu_render(mut menu ContextMenu, mut host Host) !Element {
	wide := host.viewport_size.width / host.rem_size > f32(800) / 16
	focus_open_submenu(menu, mut host)!
	mut root := Element{
		kind:  if wide { NodeKind.div } else { NodeKind.v_flex }
		style: Style{
			relative:    true
			full_width:  !wide
			gap:         if wide {
				f32(0)
			} else {
				f32(0.25)
			}
			justify_end: !wide
		}
	}
	if wide {
		root.children << render_menu_container(menu, mut host)!
		append_wide_aside(mut root, menu, mut host)!
	} else {
		if menu.documentation_aside.len > 0 {
			root.children << render_aside(&menu.documentation_aside[0].aside, false, mut host)!
		}
		root.children << render_menu_container(menu, mut host)!
	}
	return root
}

fn focus_open_submenu(menu &ContextMenu, mut host Host) ! {
	if menu.submenu_state.len == 0 { return }
	index := menu.submenu_state[0].item_index
	if _ := trigger_bounds(menu, index) {
		core := menu.submenu_state[0].entity.core.get()
		rlock core.state {
			focus := core.state.values[0].focus_handle[0].id
			if !host.contains_focus(focus, host.focused) || focus == host.focused {
				target := menu_submenu_focus_target(&core.state.values[0])
				host_focus(target.id, mut host)!
			}
		}
	}
}

fn render_aside(aside &DocumentationAside, wide bool, mut host Host) !Element {
	return Element{
		kind:     .with_rem_size
		style:    Style{
			font_size:       host.ui_font_size
			occlude:         true
			font_family:     host.ui_font_family.clone()
			line_height:     host.comfortable_line_height
			elevation:       2
			full_width:      true
			padding:         0.5
			overflow_hidden: true
			max_width_rem:   if wide {
				f32(24)
			} else {
				f32(12)
			}
		}
		children: [invoke_renderer(&aside.render, mut host)!]
	}
}

fn append_wide_aside(mut root Element, menu &ContextMenu, mut host Host) ! {
	if menu.documentation_aside.len == 0 { return }
	index := menu.documentation_aside[0].index
	core := menu.geometry[0].core.get()
	mut top := f32(0)
	mut height := f32(0)
	rlock core.state {
		menu_bounds := core.state.menu or { return }
		trigger := core.state.aside[index] or { return }
		top = trigger.origin.y - menu_bounds.origin.y
		height = trigger.size.height
	}
	left := menu.documentation_aside[0].aside.side == .left
	root.children << Element{
		kind:     .h_flex
		style:    Style{
			absolute:     true
			right_full:   left
			left_full:    !left
			margin_right: if left {
				f32(0.25)
			} else {
				f32(0)
			}
			margin_left:  if left { f32(0) } else { f32(0.25) }
			top:          top
			height:       height
		}
		children: [render_aside(&menu.documentation_aside[0].aside, true, mut host)!]
	}
}

fn render_menu_container(menu &ContextMenu, mut host Host) !Element {
	mut body := Element{ kind: .v_flex, id: 'context-menu', style: Style{ role: .menu, max_height: host.viewport_size.height * 0.75, shrink_zero: true, overflow_y_scroll: true, key_context: menu.key_context.clone() }, native: menu.focus_handle.clone(), children: [measurement(menu, .measure_menu, 0)] }
	if width := menu.fixed_width {
		body.style.definite_width = width
		body.style.overflow_x_hidden = true
	} else {
		body.style.min_width = context_menu_min_width
		body.style.flex_one = true
	}
	for event in [EventKind.select_first, .select_last, .select_next, .select_previous,
		.select_submenu_child, .select_submenu_parent, .confirm, .secondary_confirm, .cancel] {
		body.bindings << event_binding(menu, .menu_action, event, 0)
	}
	body.bindings << event_binding(menu, .menu_hover, .hover, 0)
	body.bindings << event_binding(menu, .mouse_down_out, .mouse_down_out, 0)
	if menu.end_slot_action.len > 0 {
		body.bindings << EventBinding{ kind: .menu_action, event: .end_slot, menu: menu.identity.clone(), action: menu.end_slot_action.clone() }
	}
	if !menu.delayed {
		for item in menu.items {
			if item.kind == .entry && !item.entry.disabled && item.entry.action.len > 0 {
				body.bindings << EventBinding{ kind: .menu_action, event: .action_dispatch, menu: menu.identity.clone(), action: item.entry.action.clone() }
			}
		}
	}
	mut only_embedded := menu.items.len > 0
	for item in menu.items {
		if item.kind != .embedded_view {
			only_embedded = false
			break
		}
	}
	mut list := Element{ kind: .list }
	for i, item in menu.items {
		if only_embedded {
			body.children << render_menu_item(menu, i, &item, mut host)!
		} else {
			list.children << render_menu_item(menu, i, &item, mut host)!
		}
	}
	if !only_embedded { body.children << list }
	return Element{ kind: .with_rem_size, style: Style{ font_size: host.ui_font_size, occlude: true, font_family: host.ui_font_family.clone(), line_height: host.comfortable_line_height, elevation: 2, flex_row: true, shrink_zero: true }, children: [body] }
}

fn append_child(mut parent Element, child Element) { parent.children << child }
