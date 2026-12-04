// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

pub fn (running &RunningState) create_sub_view(kind PaneKind, pane &arc.Arc[debuggerrunning.Resource], host &Host) arc.Arc[debuggerrunning.Resource] {
	weak := running.owner.downgrade()
	target := pane.downgrade()
	view := match kind {
		.console { console_subview(running.console_owner.clone(), weak, target, host) }
		.breakpoints { breakpoint_subview(running.breakpoint_owner.clone(), weak, target, host) }
		.variables {
			new_subview(host.focus_handle(running.variable_owner.get()), running.variable_owner.clone(), kind, weak, target)
		}
		.frames {
			new_subview(host.focus_handle(running.stack_frame_owner.get()), running.stack_frame_owner.clone(), kind, weak, target)
		}
		.modules {
			new_subview(host.focus_handle(running.module_owner.get()), running.module_owner.clone(), kind, weak, target)
		}
		.loaded_sources {
			new_subview(host.focus_handle(running.loaded_sources_owner.get()), running.loaded_sources_owner.clone(), kind, weak, target)
		}
		.terminal {
			new_subview(host.focus_handle(running.debug_terminal.get()), running.debug_terminal.clone(), kind, weak, target)
		}
		.memory {
			new_subview(host.focus_handle(running.memory_owner.get()), running.memory_owner.clone(), kind, weak, target)
		}
	}
	return host.new_subview(view)
}

pub fn (mut running RunningState) subscribe_pane(pane &arc.Arc[debuggerrunning.Resource], window &Window, host &Host) {
	insert_pane_subscription(mut running.pane_close_subscriptions, pane, running.owner.downgrade(), window, host)
}

fn insert_pane_subscription(mut subscriptions []PaneSubscription, pane &arc.Arc[debuggerrunning.Resource], running arc.Weak[debuggerrunning.Resource], window &Window, host &Host) {
	id := pane.get().id
	subscription := host.subscribe_pane(pane.get(), running, window)
	for i in 0 .. subscriptions.len {
		if subscriptions[i].pane_id == id {
			subscriptions[i] = PaneSubscription{ pane_id: id, handle: subscription }
			$if debug {
				assert false, 'Duplicate debugger pane subscription'
			}
			return
		}
	}
	subscriptions << PaneSubscription{ pane_id: id, handle: subscription }
}

pub fn default_pane_layout(project arc.Arc[debuggerrunning.Resource], workspace &arc.Weak[debuggerrunning.Resource], stack &arc.Arc[debuggerrunning.Resource], variables &arc.Arc[debuggerrunning.Resource], console &arc.Arc[debuggerrunning.Resource], breakpoints &arc.Arc[debuggerrunning.Resource], terminal &arc.Arc[debuggerrunning.Resource], axis Axis, mut subscriptions []PaneSubscription, running arc.Weak[debuggerrunning.Resource], window &Window, host &Host) arc.Arc[debuggerrunning.Resource] {
	defer {
		drop_owned(project)
		drop_owned(running)
	}
	left := new_debugger_pane(workspace.clone(), project.clone(), running.clone(), window, host)
	frames := host.new_subview(new_subview(host.focus_handle(stack.get()), stack.clone(), .frames, running.clone(), left.downgrade()))
	breakpoint_view := host.new_subview(breakpoint_subview(breakpoints.clone(), running.clone(), left.downgrade(), host))
	host.add_item(left.get(), frames, AddItemOptions{ activate: true }, window)
	host.add_item(left.get(), breakpoint_view, AddItemOptions{ activate: true }, window)
	host.activate_item(left.get(), 0, false, false, window)
	center := new_debugger_pane(workspace.clone(), project.clone(), running.clone(), window, host)
	console_view := host.new_subview(console_subview(console.clone(), running.clone(), center.downgrade(), host))
	variables_view := host.new_subview(new_subview(host.focus_handle(variables.get()), variables.clone(), .variables, running.clone(), center.downgrade()))
	host.add_item(center.get(), console_view, AddItemOptions{ activate: true }, window)
	host.add_item(center.get(), variables_view, AddItemOptions{ activate: true }, window)
	host.activate_item(center.get(), 0, false, false, window)
	right := new_debugger_pane(workspace.clone(), project.clone(), running.clone(), window, host)
	terminal_view := host.new_subview(new_subview(host.focus_handle(terminal.get()), terminal.clone(), .terminal, running.clone(), right.downgrade()))
	host.add_item(right.get(), terminal_view, AddItemOptions{}, window)
	insert_pane_subscription(mut subscriptions, &left, running.clone(), window, host)
	insert_pane_subscription(mut subscriptions, &center, running.clone(), window, host)
	insert_pane_subscription(mut subscriptions, &right, running.clone(), window, host)
	return host.new_group(axis.invert(), [left, center, right])
}

pub fn (running &RunningState) remove_pane_item(kind PaneKind, window &Window, host &Host) {
	panes := host.group_panes(running.panes.get())
	defer { drop_owned(panes) }
	for i in 0 .. panes.len {
		snapshot := host.pane_snapshot(panes[i].get())
		for j in 0 .. snapshot.items.len {
			if snapshot.items[j].is_subview && snapshot.items[j].kind == kind {
				host.remove_item(panes[i].get(), snapshot.items[j].id, false, true, window)
				drop_owned(snapshot)
				return
			}
		}
		drop_owned(snapshot)
	}
}

pub fn (running &RunningState) has_pane_at_position(position Point, host &Host) bool {
	panes := host.group_at_position(running.panes.get(), position)
	result := panes.len > 0
	drop_owned(panes)
	return result
}

pub fn (running &RunningState) pane_items_status(host &Host) []PaneStatus {
	caps := running.capabilities(host)
	mut status := []PaneStatus{}
	for kind in all_pane_kinds() { if kind.supported(caps) { status << PaneStatus{ kind: kind } } }
	panes := host.group_panes(running.panes.get())
	defer { drop_owned(panes) }
	for i in 0 .. panes.len {
		snapshot := host.pane_snapshot(panes[i].get())
		for j in 0 .. snapshot.items.len {
			if !snapshot.items[j].is_subview { continue }
			kind := snapshot.items[j].kind
			mut found := false
			for k in 0 .. status.len {
				if status[k].kind == kind {
					status[k] = PaneStatus{ kind: kind, present: true }
					found = true
					break
				}
			}
			if !found { status << PaneStatus{ kind: kind, present: true } }
		}
		drop_owned(snapshot)
	}
	return status
}

pub fn (running &RunningState) ensure_pane_item(kind PaneKind, window &Window, host &Host) {
	status := running.pane_items_status(host)
	for item in status { if item.kind == kind && item.present { return } }
	panes := host.group_panes(running.panes.get())
	defer { drop_owned(panes) }
	assert panes.len > 0
	item := running.create_sub_view(kind, &panes[panes.len - 1], host)
	host.add_item(panes[panes.len - 1].get(), item, AddItemOptions{ use_inner: true }, window)
}

pub fn (running &RunningState) refresh_terminal_toolbars(window &Window, host &Host) {
	panes := host.group_panes(running.panes.get())
	defer { drop_owned(panes) }
	for i in 0 .. panes.len {
		snapshot := host.pane_snapshot(panes[i].get())
		index := snapshot.active_index or { -1 }
		if index >= 0 && index < snapshot.items.len && snapshot.items[index].is_subview && snapshot.items[index].kind == .terminal {
			toolbar := host.pane_toolbar(panes[i].get())
			host.set_toolbar_active(toolbar.get(), [snapshot.items[index].owner.clone()], window)
			drop_owned(toolbar)
		}
		drop_owned(snapshot)
	}
}

pub fn (running &RunningState) add_pane_item(kind PaneKind, position Point, window &Window, host &Host) {
	$if debug {
		assert kind.supported(running.capabilities(host)), 'We should only allow adding supported item kinds'
	}
	panes := host.group_at_position(running.panes.get(), position)
	if panes.len > 0 {
		host.add_item(panes[0].get(), running.create_sub_view(kind, &panes[0], host), AddItemOptions{}, window)
	}
	drop_owned(panes)
}

pub fn (running &RunningState) activate_item(kind PaneKind, window &Window, host &Host) {
	running.ensure_pane_item(kind, window, host)
	panes := host.group_panes(running.panes.get())
	defer { drop_owned(panes) }
	for i in 0 .. panes.len {
		snapshot := host.pane_snapshot(panes[i].get())
		mut position := 0
		for j in 0 .. snapshot.items.len {
			if snapshot.items[j].is_subview {
				if snapshot.items[j].kind == kind {
					host.activate_item(panes[i].get(), position, true, true, window)
					drop_owned(snapshot)
					return
				}
				position++
			}
		}
		drop_owned(snapshot)
	}
	panic('Debugger pane item missing after ensure_pane_item')
}

pub fn (mut running RunningState) handle_pane_event(source &arc.Arc[debuggerrunning.Resource], event &PaneEvent, window &Window, host &Host) {
	running.serialize_layout(window, host)
	match event.kind {
		.add_item {
			if event.is_subview && event.item.len > 0 {
				host.set_subview_host(event.item[0].get(), source.downgrade())
			}
		}
		.remove {
			found := host.group_remove(running.panes.get(), source.get())
			$if debug {
				assert found
			}
			host.notify()
		}
		.focus { running.active_pane_owner = source.clone() }
		else {}
	}
}

pub fn (running &RunningState) activate_pane_in_direction(direction Direction, window &Window, host &Host) {
	panes := host.group_in_direction(running.panes.get(), running.active_pane_owner.get(), direction)
	if panes.len > 0 {
		host.focus_active_item(panes[0].get(), window)
	} else if workspace := running.workspace.upgrade() {
		host.workspace_direction(workspace.get(), direction, window)
		drop_owned(workspace)
	}
	drop_owned(panes)
}

pub fn (mut running RunningState) invert_axies(host &Host) {
	running.dock_axis = running.dock_axis.invert()
	host.group_invert(running.panes.get())
}

pub fn (mut running RunningState) serialize_layout(window &Window, host &Host) {
	if running.scheduled_serialization.len == 0 {
		running.scheduled_serialization = [host.schedule_serialization(SerializeJob{ running: running.owner.downgrade() }, window)]
	}
}

pub fn (running &RunningState) serialization_input(host &Host) SerializationInput {
	session := host.session_snapshot(running.session_owner.get())
	return SerializationInput{ adapter: session.adapter.clone(), layout: host.build_layout(running.panes.get(), running.dock_axis) }
}

pub fn (job SerializeJob) run(window &Window, host &Host) {
	defer { drop_owned(job) }
	host.wait_millis(job.delay_millis)
	input := host.read_serialization(&job.running, host) or { return }
	mut live := false
	if owner := job.running.upgrade() {
		live = true
		drop_owned(owner)
	}
	if live {
		stores := host.global_kvp()
		if stores.len > 0 {
			host.write_layout(&input.adapter, input.layout.clone(), stores[0].get()) or {
				message := err.msg()
				host.log_error(&message)
			}
		}
		drop_owned(stores)
	}
	host.running_update(&job.running, RunningUpdate{ kind: .finish_serialization }, window, host) or {}
}

pub fn (update RunningUpdate) apply(mut running RunningState, window &Window, host &Host) {
	defer { drop_owned(update) }
	match update.kind {
		.install_terminal {
			assert update.terminal.len > 0
			running.ensure_pane_item(.terminal, window, host)
			host.set_terminal_view(running.debug_terminal.get(), update.terminal[0].clone())
			running.refresh_terminal_toolbars(window, host)
		}
		.finish_serialization { running.scheduled_serialization = []Resource{} }
	}
}
