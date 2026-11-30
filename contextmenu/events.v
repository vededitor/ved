// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenu

pub fn deliver(entity &MenuRef, event &Event, mut host Host) ! {
	mut core := entity.core.get()
	lock core.state {
		deliver_state(mut core.state.values[0], event, mut host)!
	}
}

fn deliver_state(mut menu ContextMenu, event &Event, mut host Host) ! {
	match event.kind {
		.select_first { menu_select_first(mut menu, mut host)! }
		.select_last { menu_handle_select_last(mut menu, mut host)! }
		.select_next { menu_select_next(mut menu, mut host)! }
		.select_previous { menu_select_previous(mut menu, mut host)! }
		.select_submenu_child { menu_select_submenu_child(mut menu, mut host)! }
		.select_submenu_parent { menu_select_submenu_parent(mut menu, mut host)! }
		.confirm { menu_confirm(mut menu, mut host)! }
		.secondary_confirm { menu_secondary_confirm(mut menu, mut host)! }
		.cancel { menu_cancel(mut menu, mut host)! }
		.end_slot { menu_end_slot(mut menu, mut host)! }
		.action_dispatch {
			if event.action.len > 0 {
				menu_on_action_dispatch(mut menu, &event.action[0], mut host)!
			}
		}
		.blur { on_blur(mut menu, mut host)! }
		.focus_in { on_focus_in(mut menu, mut host)! }
		.dismiss { on_submenu_dismiss(mut menu, mut host)! }
		else {}
	}
}

fn on_blur(mut menu ContextMenu, mut host Host) ! {
	if menu.main_menu.len > 0 { return }
	if deadline := menu.ignore_blur_until {
		if host.now_ms < deadline { return }
		menu.ignore_blur_until = none
	}
	if menu.submenu_state.len > 0 {
		core := menu.submenu_state[0].entity.core.get()
		rlock core.state {
			if host.contains_focus(core.state.values[0].focus_handle[0].id, host.focused) { return }
		}
	}
	menu_cancel(mut menu, mut host)!
}

fn on_focus_in(mut menu ContextMenu, mut host Host) ! {
	if !host.a11y_enabled || menu.main_menu.len > 0 { return }
	if menu.selected_index == none && !menu.suppress_focus_selection {
		menu_select_toggled_or_first(mut menu, mut host)!
	}
	menu.suppress_focus_selection = false
}

fn on_submenu_dismiss(mut menu ContextMenu, mut host Host) ! {
	if menu.submenu_state.len == 0 { return }
	core := menu.submenu_state[0].entity.core.get()
	mut clicked := false
	rlock core.state {
		clicked = core.state.values[0].clicked
	}
	menu_close_submenu(mut menu, false, mut host)!
	if clicked { emit_dismiss(menu, mut host)! }
}

pub fn run_due_tasks(mut host Host) ! {
	// Drain only the already queued work. Tasks enqueued by rebuild run next turn.
	mut pending := []DeferredTask{}
	for host.tasks.len > 0 { pending << host.tasks.pop() }
	for pending.len > 0 {
		task := pending.pop()
		if task.due_ms > host.now_ms {
			host.tasks << task
			continue
		}
		run_task(task, mut host)!
	}
}

fn run_task(task DeferredTask, mut host Host) ! {
	run_task_owners(upgrade_menu(&task.menu), &task, mut host)!
}

fn run_task_owners(owners []MenuRef, task &DeferredTask, mut host Host) ! {
	defer { drop_owned(owners) }
	if owners.len == 0 { return }
	mut core := owners[0].core.get()
	lock core.state {
		run_task_state(mut core.state.values[0], task, mut host)!
	}
}

fn run_task_state(mut menu ContextMenu, task &DeferredTask, mut host Host) ! {
	match task.kind {
		.dispatch_after_cancel {
			menu_cancel(mut menu, mut host)!
			if task.action.len > 0 {
				host.effect(Effect{ kind: .dispatch, action: [clone_action(&task.action[0])] })!
			}
		}
		.rebuild_parent {
			if menu.submenu_state.len > 0 && menu.submenu_state[0].entity.id == task.child_id {
				menu_rebuild(mut menu, mut host)!
			}
		}
		.leave_empty_submenu {
			if !any_selectable(menu) { menu_select_submenu_parent(mut menu, mut host)! }
		}
	}
}

pub fn dispatch_element_event(binding &EventBinding, event &Event, mut host Host) ! {
	if binding.event != event.kind { return }
	if binding.disabled && event.kind == .click { return }
	if binding.action.len > 0 && event.action.len > 0 && !action_equal(&binding.action[0], &event.action[0]) {
		return
	}
	if binding.kind in [.measure_menu, .measure_aside, .measure_trigger, .measure_submenu] {
		measure_geometry(binding, event.bounds)
		return
	}
	// Click callbacks own the handler independently of the weak menu update.
	if binding.kind in [.entry_click, .custom_click, .end_slot_click] {
		if binding.handler.len > 0 {
			invoke_handler(&binding.handler[0], &binding.context, mut host)!
		}
	}
	if binding.menu.len > 0 {
		dispatch_binding_owners(upgrade_menu(&binding.menu[0]), binding, event, mut host)!
	}
}

fn dispatch_binding_owners(owners []MenuRef, binding &EventBinding, event &Event, mut host Host) ! {
	defer { drop_owned(owners) }
	if owners.len == 0 { return }
	mut core := owners[0].core.get()
	lock core.state {
		dispatch_binding_state(mut core.state.values[0], binding, event, mut host)!
	}
}

fn dispatch_binding_state(mut menu ContextMenu, binding &EventBinding, event &Event, mut host Host) ! {
	match binding.kind {
		.menu_action { deliver_state(mut menu, event, mut host)! }
		.entry_click, .custom_click { menu_finish_confirm(mut menu, mut host)! }
		.end_slot_click {
			menu_rebuild(mut menu, mut host)!
			notify(menu, mut host)!
		}
		.documentation_hover {
			if event.hovered && binding.aside.len > 0 {
				menu.documentation_aside = [SelectedAside{ index: binding.index, aside: clone_documentation(&binding.aside[0]) }]
			} else if menu.documentation_aside.len > 0 && menu.documentation_aside[0].index == binding.index {
				menu.documentation_aside.clear()
			}
			notify(menu, mut host)!
		}
		.root_entry_hover {
			if event.hovered { root_entry_hover(mut menu, binding.index, mut host)! }
		}
		.child_entry_hover { child_entry_hover(mut menu, event.hovered, mut host)! }
		.submenu_trigger_hover {
			submenu_trigger_hover(mut menu, binding.index, binding.disabled, event.hovered, mut host)!
		}
		.submenu_trigger_click { submenu_trigger_click(mut menu, binding.index, mut host)! }
		.submenu_mouse_down {
			if event.left_button { menu.submenu_trigger_mouse_down = true }
		}
		.submenu_mouse_up {
			if event.left_button { menu.submenu_trigger_mouse_down = false }
		}
		.submenu_container_hover {
			if event.hovered { menu.hover_target = .submenu }
		}
		.menu_hover {
			if event.hovered {
				menu.hover_target = .main_menu
				if menu.main_menu.len > 0 {
					parent_hover_owners(upgrade_menu(&menu.main_menu[0]), true, false, host.mouse_position, mut host)!
				}
			}
		}
		.mouse_down_out { mouse_down_out(mut menu, event.position, mut host)! }
		else {}
	}
}

fn root_entry_hover(mut menu ContextMenu, index int, mut host Host) ! {
	menu_clear_selected(mut menu)
	menu.suppress_focus_selection = true
	host_focus(menu.focus_handle[0].id, mut host)!
	if menu.submenu_state.len > 0 && menu.submenu_state[0].item_index != index {
		menu_close_submenu(mut menu, false, mut host)!
	}
}

fn child_entry_hover(mut menu ContextMenu, hovered bool, mut host Host) ! {
	if hovered {
		menu_clear_selected(mut menu)
		notify(menu, mut host)!
	}
	if menu.main_menu.len > 0 {
		parent_hover_owners(upgrade_menu(&menu.main_menu[0]), hovered, true, host.mouse_position, mut host)!
	}
}

fn parent_hover_owners(parents []MenuRef, hovered bool, clear_selected bool, mouse Point, mut host Host) ! {
	defer { drop_owned(parents) }
	if parents.len == 0 { return }
	mut core := parents[0].core.get()
	lock core.state {
		parent_hover_state(mut core.state.values[0], hovered, clear_selected, mouse, mut host)!
	}
}

fn parent_hover_state(mut parent ContextMenu, hovered bool, clear_selected bool, mouse Point, mut host Host) ! {
	if hovered {
		if clear_selected { menu_clear_selected(mut parent) }
		parent.hover_target = .submenu
	} else if parent.submenu_state.len > 0 {
		if bounds := menu_padded_submenu_bounds(parent) {
			if bounds_contains(bounds, mouse) { return }
		}
		menu_close_submenu(mut parent, true, mut host)!
	}
}

fn submenu_trigger_hover(mut menu ContextMenu, index int, disabled bool, hovered bool, mut host Host) ! {
	if disabled { return }
	if hovered {
		menu_clear_selected(mut menu)
		menu.suppress_focus_selection = true
		host_focus(menu.focus_handle[0].id, mut host)!
		menu.hover_target = .main_menu
		if index >= 0 && index < menu.items.len && menu.items[index].kind == .submenu && !menu.items[index].submenu.disabled {
			builder := clone_builder(&menu.items[index].submenu.builder)
			menu_open_submenu(mut menu, index, builder, .pointer, mut host)!
		}
		notify(menu, mut host)!
		return
	}
	if menu.submenu_trigger_mouse_down { return }
	if menu.submenu_state.len == 0 || menu.submenu_state[0].item_index != index || menu.hover_target == .submenu {
		return
	}
	if bounds := menu_padded_submenu_bounds(menu) {
		if bounds_contains(bounds, host.mouse_position) { return }
	}
	menu_close_submenu(mut menu, false, mut host)!
	menu_clear_selected(mut menu)
	menu.suppress_focus_selection = true
	host_focus(menu.focus_handle[0].id, mut host)!
	notify(menu, mut host)!
}

fn submenu_trigger_click(mut menu ContextMenu, index int, mut host Host) ! {
	if menu.submenu_state.len > 0 && menu.submenu_state[0].item_index == index { return }
	if index < 0 || index >= menu.items.len || menu.items[index].kind != .submenu || menu.items[index].submenu.disabled {
		return
	}
	builder := clone_builder(&menu.items[index].submenu.builder)
	menu_open_submenu(mut menu, index, builder, .pointer, mut host)!
}

fn mouse_down_out(mut menu ContextMenu, position Point, mut host Host) ! {
	if menu.submenu_state.len > 0 {
		if bounds := menu_padded_submenu_bounds(menu) {
			if bounds_contains(bounds, position) { return }
		}
	}
	if menu.main_menu.len > 0 {
		if parent_trigger_contains(upgrade_menu(&menu.main_menu[0]), position) { return }
	}
	menu_cancel(mut menu, mut host)!
}

fn parent_trigger_contains(parents []MenuRef, position Point) bool {
	defer { drop_owned(parents) }
	if parents.len == 0 { return false }
	core := parents[0].core.get()
	rlock core.state {
		if core.state.values[0].submenu_state.len == 0 { return false }
		index := core.state.values[0].submenu_state[0].item_index
		if bounds := trigger_bounds(&core.state.values[0], index) {
			return bounds_contains(bounds, position)
		}
	}
	return false
}

fn measure_geometry(binding &EventBinding, bounds Bounds) {
	if binding.geometry.len == 0 { return }
	mut core := binding.geometry[0].core.get()
	lock core.state {
		match binding.kind {
			.measure_menu { core.state.menu = bounds }
			.measure_aside { core.state.aside[binding.index] = bounds }
			.measure_trigger { core.state.triggers[binding.index] = bounds }
			.measure_submenu { core.state.submenu = bounds }
			else {}
		}
	}
}

// The earlier submenu-specific ListItem click callback is replaced by the final
// primary click callback in render_menu_entry, exactly as ListItem::on_click does.
fn replaced_submenu_entry_click(mut menu ContextMenu, index int, mut host Host) ! {
	if menu.submenu_state.len > 0 && menu.submenu_state[0].item_index == index { return }
	if index < 0 || index >= menu.items.len || menu.items[index].kind != .submenu { return }
	builder := clone_builder(&menu.items[index].submenu.builder)
	menu_open_submenu(mut menu, index, builder, .pointer, mut host)!
}
