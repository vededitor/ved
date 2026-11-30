// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

pub fn menu_clear_selected(mut menu ContextMenu) { menu.selected_index = none }

pub fn menu_select_index(mut menu ContextMenu, index int) ?int {
	menu.documentation_aside.clear()
	if index < 0 || index >= menu.items.len { return none }
	if item_is_selectable(&menu.items[index]) {
		menu.selected_index = index
		if menu.items[index].kind == .entry && menu.items[index].entry.documentation_aside.len > 0 {
			menu.documentation_aside << SelectedAside{ index: index, aside: clone_documentation(&menu.items[index].entry.documentation_aside[0]) }
		} else if menu.items[index].kind == .custom_entry && menu.items[index].documentation_aside.len > 0 {
			menu.documentation_aside << SelectedAside{ index: index, aside: clone_documentation(&menu.items[index].documentation_aside[0]) }
		}
	}
	return index
}

pub fn menu_select_nearest(mut menu ContextMenu, index int) {
	menu.selected_index = none
	menu.documentation_aside.clear()
	mut nearest := -1
	mut distance := max_int
	for i, item in menu.items {
		if !item_is_selectable(&item) { continue }
		d := if i > index { i - index } else { index - i }
		if d < distance {
			distance = d
			nearest = i
		}
	}
	if nearest >= 0 { menu_select_index(mut menu, nearest) }
}

pub fn menu_select_first(mut menu ContextMenu, mut host Host) ! {
	for i, item in menu.items {
		if item_is_selectable(&item) {
			menu_select_index(mut menu, i)
			break
		}
	}
	notify(menu, mut host)!
}

pub fn menu_select_toggled_or_first(mut menu ContextMenu, mut host Host) ! {
	for i, item in menu.items {
		if item.kind != .entry { continue }
		if toggle := item.entry.toggle {
			if toggle.checked {
				menu_select_index(mut menu, i)
				notify(menu, mut host)!
				return
			}
		}
	}
	menu_select_first(mut menu, mut host)!
}

pub fn menu_select_last(mut menu ContextMenu) ?int {
	for i := menu.items.len - 1; i >= 0; i-- {
		if item_is_selectable(&menu.items[i]) { return menu_select_index(mut menu, i) }
	}
	return none
}

pub fn menu_handle_select_last(mut menu ContextMenu, mut host Host) ! {
	if _ := menu_select_last(mut menu) { notify(menu, mut host)! }
}

pub fn menu_select_next(mut menu ContextMenu, mut host Host) ! {
	if selected := menu.selected_index {
		for i := selected + 1; i < menu.items.len; i++ {
			if item_is_selectable(&menu.items[i]) {
				menu_select_index(mut menu, i)
				notify(menu, mut host)!
				return
			}
		}
	}
	menu_select_first(mut menu, mut host)!
}

pub fn menu_select_previous(mut menu ContextMenu, mut host Host) ! {
	if selected := menu.selected_index {
		for i := selected - 1; i >= 0; i-- {
			if i < menu.items.len && item_is_selectable(&menu.items[i]) {
				menu_select_index(mut menu, i)
				notify(menu, mut host)!
				return
			}
		}
	}
	menu_handle_select_last(mut menu, mut host)!
}

pub fn menu_confirm(mut menu ContextMenu, mut host Host) ! {
	index := menu.selected_index or {
		emit_dismiss(menu, mut host)!
		return
	}
	if index >= 0 && index < menu.items.len {
		if menu.items[index].kind == .submenu {
			if menu.items[index].submenu.disabled { return }
			open_keyboard_submenu(mut menu, index, mut host)!
			return
		}
		if menu.items[index].kind == .entry && !menu.items[index].entry.disabled {
			invoke_handler(&menu.items[index].entry.handler, &menu.action_context, mut host)!
		}
		if menu.items[index].kind == .custom_entry {
			invoke_handler(&menu.items[index].handler, &menu.action_context, mut host)!
		}
	}
	menu_finish_confirm(mut menu, mut host)!
}

pub fn menu_secondary_confirm(mut menu ContextMenu, mut host Host) ! {
	index := menu.selected_index or { return }
	if index >= 0 && index < menu.items.len {
		if menu.items[index].kind == .submenu {
			if menu.items[index].submenu.disabled { return }
			open_keyboard_submenu(mut menu, index, mut host)!
			return
		}
		if menu.items[index].kind == .entry && !menu.items[index].entry.disabled {
			if menu.items[index].entry.secondary_handler.len > 0 {
				invoke_handler(&menu.items[index].entry.secondary_handler[0], &menu.action_context, mut host)!
			} else {
				invoke_handler(&menu.items[index].entry.handler, &menu.action_context, mut host)!
			}
		}
		if menu.items[index].kind == .custom_entry {
			invoke_handler(&menu.items[index].handler, &menu.action_context, mut host)!
		}
	}
	menu_finish_confirm(mut menu, mut host)!
}

pub fn menu_finish_confirm(mut menu ContextMenu, mut host Host) ! {
	menu.clicked = !menu.keep_open_on_confirm
	if !menu.keep_open_on_confirm {
		emit_dismiss(menu, mut host)!
		return
	}
	if menu.rebuild_parent_on_confirm && menu.main_menu.len > 0 {
		if defer_parent_rebuild(upgrade_menu(&menu.main_menu[0]), menu.identity[0].id, mut host)! {
			return
		}
	}
	menu_rebuild(mut menu, mut host)!
}

fn defer_parent_rebuild(parents []MenuRef, child_id u64, mut host Host) !bool {
	defer { drop_owned(parents) }
	if parents.len == 0 { return false }
	core := parents[0].core.get()
	rlock core.state {
		if core.state.values[0].builder.len == 0 { return false }
		host.tasks << DeferredTask{ kind: .rebuild_parent, due_ms: host.now_ms, menu: downgrade_menu(&parents[0]), child_id: child_id }
	}
	return true
}

pub fn menu_cancel(mut menu ContextMenu, mut host Host) ! {
	emit_dismiss(menu, mut host)!
	if menu.main_menu.len > 0 { cancel_to_parent(upgrade_menu(&menu.main_menu[0]), mut host)! }
}

fn cancel_to_parent(parents []MenuRef, mut host Host) ! {
	defer { drop_owned(parents) }
	if parents.len == 0 { return }
	mut core := parents[0].core.get()
	lock core.state {
		core.state.values[0].ignore_blur_until = host.now_ms + 200
		host_focus(core.state.values[0].focus_handle[0].id, mut host)!
	}
}

pub fn menu_end_slot(mut menu ContextMenu, mut host Host) ! {
	index := menu.selected_index or { return }
	if index < 0 || index >= menu.items.len || menu.items[index].kind != .entry || menu.items[index].entry.end_slot_handler.len == 0 {
		return
	}
	invoke_handler(&menu.items[index].entry.end_slot_handler[0], &[]NativeHandle{}, mut host)!
	menu_rebuild(mut menu, mut host)!
	notify(menu, mut host)!
}

pub fn menu_select_submenu_child(mut menu ContextMenu, mut host Host) ! {
	index := menu.selected_index or { return }
	if index < 0 || index >= menu.items.len || menu.items[index].kind != .submenu || menu.items[index].submenu.disabled {
		return
	}
	open_keyboard_submenu(mut menu, index, mut host)!
}

fn open_keyboard_submenu(mut menu ContextMenu, index int, mut host Host) ! {
	builder := clone_builder(&menu.items[index].submenu.builder)
	menu_open_submenu(mut menu, index, builder, .keyboard, mut host)!
	if menu.submenu_state.len > 0 {
		mut core := menu.submenu_state[0].entity.core.get()
		lock core.state {
			focus := menu_submenu_focus_target(&core.state.values[0])
			host_focus(focus.id, mut host)!
			menu_select_first(mut core.state.values[0], mut host)!
		}
	}
	notify(menu, mut host)!
}

pub fn menu_select_submenu_parent(mut menu ContextMenu, mut host Host) ! {
	if menu.main_menu.len == 0 { return }
	if select_parent_owners(upgrade_menu(&menu.main_menu[0]), menu.identity[0].id, mut host)! {
		emit_dismiss(menu, mut host)!
	}
}

fn select_parent_owners(parents []MenuRef, child_id u64, mut host Host) !bool {
	defer { drop_owned(parents) }
	if parents.len == 0 { return false }
	mut core := parents[0].core.get()
	lock core.state {
		select_parent_state(mut core.state.values[0], child_id, mut host)!
	}
	return true
}

fn select_parent_state(mut parent ContextMenu, child_id u64, mut host Host) ! {
	if parent.submenu_state.len == 0 || parent.submenu_state[0].entity.id != child_id { return }
	index := parent.submenu_state[0].item_index
	menu_close_submenu(mut parent, false, mut host)!
	menu_select_nearest(mut parent, index)
	host_focus(parent.focus_handle[0].id, mut host)!
}

pub fn menu_on_action_dispatch(mut menu ContextMenu, action &Action, mut host Host) ! {
	if menu.clicked {
		propagate(mut host)!
		return
	}
	mut found := -1
	for i, item in menu.items {
		if item.kind == .entry && !item.entry.disabled && item.entry.action.len > 0 && action_equal(&item.entry.action[0], action) {
			found = i
			break
		}
	}
	if found < 0 {
		propagate(mut host)!
		return
	}
	menu_select_index(mut menu, found)
	menu.delayed = true
	notify(menu, mut host)!
	host.tasks << DeferredTask{ kind: .dispatch_after_cancel, due_ms: host.now_ms + 50, menu: clone_weak_menu(&menu.identity[0]), action: [clone_action(action)] }
}
