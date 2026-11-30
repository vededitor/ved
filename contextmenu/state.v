// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

import sync.arc

fn allocate_menu(mut host Host) MenuRef {
	id := host.next_entity_id
	host.next_entity_id++
	return MenuRef{ id: id, core: arc.new(MenuCore{ state: MenuStorage{} }) }
}

pub fn menu_new(entity &MenuRef, builder Builder, mut host Host) !ContextMenu {
	return builder.callback(menu_new_inner(entity, mut host)!, &builder, mut host)
}

pub fn menu_build(builder Builder, mut host Host) !MenuRef {
	entity := allocate_menu(mut host)
	state := menu_new(&entity, builder, mut host)!
	install_menu(&entity, state)
	return entity
}

pub fn menu_build_persistent(builder Builder, mut host Host) !MenuRef {
	entity := allocate_menu(mut host)
	mut base := menu_new_inner(&entity, mut host)!
	base.keep_open_on_confirm = true
	base.builder = [clone_builder(&builder)]
	install_menu(&entity, builder.callback(base, &builder, mut host)!)
	return entity
}

fn install_menu(entity &MenuRef, state ContextMenu) {
	mut core := entity.core.get()
	lock core.state {
		core.state.values << state
	}
}

pub fn menu_new_inner(entity &MenuRef, mut host Host) !ContextMenu {
	focus := host.create(.focus)!
	subscription := host.subscribe(SubscriptionRequest{ kind: .blur, target: focus.id, menu: downgrade_menu(entity) })!
	host.effect(Effect{ kind: .refresh })!
	if host.a11y_enabled {
		host.detached_subscriptions << host.subscribe(SubscriptionRequest{ kind: .focus_in, target: focus.id, menu: downgrade_menu(entity) })!
	}
	return ContextMenu{ focus_handle: [focus], on_blur_subscription: [subscription], suppress_focus_selection: !host.a11y_enabled, identity: [downgrade_menu(entity)], geometry: [new_geometry()] }
}

fn fresh_rebuild_base(menu &ContextMenu, builder &Builder, host &Host) ContextMenu {
	return ContextMenu{ builder: [clone_builder(builder)], focus_handle: menu.focus_handle.clone(), keep_open_on_confirm: menu.keep_open_on_confirm, rebuild_parent_on_confirm: menu.rebuild_parent_on_confirm, spacing: menu.spacing, main_menu: menu.main_menu.clone(), submenu_depth: menu.submenu_depth, suppress_focus_selection: !host.a11y_enabled, identity: menu.identity.clone(), geometry: [new_geometry()] }
}

pub fn menu_rebuild(mut menu ContextMenu, mut host Host) ! {
	if menu.builder.len == 0 { return }
	retained_builder := clone_builder(&menu.builder[0])
	rebuilt := retained_builder.callback(fresh_rebuild_base(menu, &retained_builder, &host), &retained_builder, mut host)!
	old_selected := menu.selected_index
	mut old_index := -1
	mut replacement := -1
	if menu.submenu_state.len > 0 {
		old_index = menu.submenu_state[0].item_index
		if old_index >= 0 && old_index < menu.items.len && menu.items[old_index].kind == .submenu && menu.items[old_index].submenu.has_id {
			for i, item in rebuilt.items {
				if item.kind == .submenu && item.submenu.has_id && item.submenu.id == menu.items[old_index].submenu.id {
					replacement = i
					break
				}
			}
		}
	}
	menu.items = rebuilt.items.clone()
	menu.action_context = rebuilt.action_context.clone()
	menu.end_slot_action = rebuilt.end_slot_action.clone()
	menu.key_context = rebuilt.key_context.clone()
	menu.keep_open_on_confirm = rebuilt.keep_open_on_confirm
	menu.rebuild_parent_on_confirm = rebuilt.rebuild_parent_on_confirm
	menu.fixed_width = rebuilt.fixed_width
	menu.spacing = rebuilt.spacing
	menu.content_focus_handle = rebuilt.content_focus_handle.clone()
	menu.documentation_aside.clear()
	clear_aside_bounds(menu)
	menu.selected_index = none
	if index := old_selected { menu_select_nearest(mut menu, index) }
	if old_index >= 0 {
		if replacement >= 0 && !menu.items[replacement].submenu.disabled {
			menu.submenu_state[0].item_index = replacement
			if index := old_selected {
				if index == old_index { menu_select_index(mut menu, replacement) }
			}
			remap_trigger_bounds(menu, old_index, replacement)
			rebuild_child(&menu.submenu_state[0].entity, clone_builder(&menu.items[replacement].submenu.builder), mut host)!
		} else {
			menu_close_submenu(mut menu, false, mut host)!
			menu_select_nearest(mut menu, if replacement >= 0 { replacement } else { old_index })
			host_focus(menu.focus_handle[0].id, mut host)!
			clear_trigger_bounds(menu)
		}
	} else {
		clear_trigger_bounds(menu)
	}
	if menu.main_menu.len > 0 && !any_selectable(menu) {
		host.tasks << DeferredTask{ kind: .leave_empty_submenu, due_ms: host.now_ms, menu: clone_weak_menu(&menu.identity[0]) }
	}
	notify(menu, mut host)!
}

fn rebuild_child(entity &MenuRef, builder Builder, mut host Host) ! {
	mut core := entity.core.get()
	lock core.state {
		core.state.values[0].builder = [builder]
		menu_rebuild(mut core.state.values[0], mut host)!
	}
}

pub fn rebuild(entity &MenuRef, mut host Host) ! {
	mut core := entity.core.get()
	lock core.state {
		menu_rebuild(mut core.state.values[0], mut host)!
	}
}

fn any_selectable(menu &ContextMenu) bool {
	for item in menu.items { if item_is_selectable(&item) { return true } }
	return false
}

pub fn menu_build_submenu(builder Builder, parent WeakMenu, parent_depth int, mut host Host) !MenuRef {
	entity := allocate_menu(mut host)
	focus := host.create(.focus)!
	// Submenu focus changes are handled by the containing menu; its blur subscription is inert.
	subscription := host.subscribe(SubscriptionRequest{ kind: .inert_blur, target: focus.id, menu: downgrade_menu(&entity) })!
	base := ContextMenu{ builder: [clone_builder(&builder)], focus_handle: [focus], on_blur_subscription: [subscription], main_menu: [parent], submenu_depth: parent_depth + 1, identity: [downgrade_menu(&entity)], geometry: [new_geometry()], suppress_focus_selection: !host.a11y_enabled }
	install_menu(&entity, builder.callback(base, &builder, mut host)!)
	return entity
}

fn menu_create_submenu(menu &ContextMenu, index int, builder Builder, mut host Host) !OpenSubmenu {
	child := menu_build_submenu(builder, clone_weak_menu(&menu.identity[0]), menu.submenu_depth, mut host)!
	subscription := host.subscribe(SubscriptionRequest{ kind: .submenu_dismiss, target: child.id, menu: clone_weak_menu(&menu.identity[0]) })!
	return OpenSubmenu{ item_index: index, entity: child, subscription: subscription }
}

pub fn menu_close_submenu(mut menu ContextMenu, clear_selected bool, mut host Host) ! {
	menu.submenu_state.clear()
	menu.hover_target = .main_menu
	set_submenu_bounds(menu, none)
	if clear_selected { menu.selected_index = none }
	notify(menu, mut host)!
}

pub fn menu_open_submenu(mut menu ContextMenu, index int, builder Builder, trigger SubmenuOpenTrigger, mut host Host) ! {
	if menu.submenu_state.len > 0 && menu.submenu_state[0].item_index == index { return }
	opened := menu_create_submenu(menu, index, builder, mut host)!
	set_submenu_bounds(menu, none)
	menu.hover_target = .main_menu
	if trigger == .keyboard { menu.ignore_blur_until = host.now_ms + 150 }
	menu.submenu_state = [opened]
	notify(menu, mut host)!
}

pub fn menu_padded_submenu_bounds(menu &ContextMenu) ?Bounds {
	core := menu.geometry[0].core.get()
	rlock core.state {
		bounds := core.state.submenu or { return none }
		return Bounds{ origin: Point{ x: bounds.origin.x - 50, y: bounds.origin.y - 50 }, size: Size{ width: bounds.size.width + 100, height: bounds.size.height + 100 } }
	}
}

fn set_submenu_bounds(menu &ContextMenu, bounds ?Bounds) {
	mut core := menu.geometry[0].core.get()
	lock core.state {
		core.state.submenu = bounds
	}
}

fn clear_aside_bounds(menu &ContextMenu) {
	mut core := menu.geometry[0].core.get()
	lock core.state {
		core.state.aside.clear()
	}
}

fn clear_trigger_bounds(menu &ContextMenu) {
	mut core := menu.geometry[0].core.get()
	lock core.state {
		core.state.triggers.clear()
	}
}

fn remap_trigger_bounds(menu &ContextMenu, old int, next int) {
	mut core := menu.geometry[0].core.get()
	lock core.state {
		bounds := core.state.triggers[old] or {
			core.state.triggers.clear()
			return
		}
		core.state.triggers.clear()
		core.state.triggers[next] = bounds
	}
}

fn trigger_bounds(menu &ContextMenu, index int) ?Bounds {
	core := menu.geometry[0].core.get()
	rlock core.state {
		if index !in core.state.triggers { return none }
		return core.state.triggers[index]
	}
}
