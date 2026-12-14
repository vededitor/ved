// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

pub fn new_running(session arc.Arc[debuggerrunning.Resource], project arc.Arc[debuggerrunning.Resource], workspace arc.Weak[debuggerrunning.Resource], parent_terminal []arc.Arc[debuggerrunning.Resource], serialized_layout []SerializedLayout, dock_axis Axis, window &Window, host &Host) RunningState {
	defer { drop_owned(project) }
	owner := host.new_owner()
	focus := host.new_focus()
	snapshot := host.session_snapshot(session.get())
	weak_project := project.downgrade()
	stack := host.new_child(ChildInit{ kind: .frames, session: session.clone(), workspace: [workspace.clone()], running: [owner.downgrade()] }, window)
	terminal := if parent_terminal.len > 0 {
		parent_terminal[0].clone()
	} else {
		host.new_terminal(empty_terminal(window, host))
	}
	drop_owned(parent_terminal)
	memory := host.new_child(ChildInit{ kind: .memory, session: session.clone(), workspace: [workspace.clone()], weak_dependencies: [stack.downgrade()] }, window)
	variables := host.new_child(ChildInit{
		kind:         .variables
		session:      session.clone()
		dependencies: [
			stack.clone(),
			memory.clone(),
		]
		running:      [owner.downgrade()]
	}, window)
	modules := host.new_child(ChildInit{ kind: .modules, session: session.clone(), workspace: [workspace.clone()] }, window)
	loaded := host.new_child(ChildInit{ kind: .loaded_sources, session: session.clone() }, window)
	console := host.new_child(ChildInit{
		kind:         .console
		session:      session.clone()
		dependencies: [
			stack.clone(),
			variables.clone(),
		]
	}, window)
	breakpoints := host.new_child(ChildInit{ kind: .breakpoints, session: session.clone(), workspace: [workspace.clone()], project: [project.clone()] }, window)
	subscriptions := [
		host.subscribe(Observer{ kind: .app_quit, running: owner.downgrade() }, window),
		host.subscribe(Observer{ kind: .module_change, running: owner.downgrade(), source: [modules.clone()] }, window),
		host.subscribe(Observer{ kind: .session, running: owner.downgrade(), source: [session.clone()] }, window),
		host.subscribe(Observer{ kind: .focus_out, running: owner.downgrade(), focus: [focus.clone()] }, window),
		host.subscribe(Observer{ kind: .session_state, running: owner.downgrade(), source: [session.clone()] }, window),
	]
	mut pane_subscriptions := []PaneSubscription{}
	mut roots := []arc.Arc[debuggerrunning.Resource]{}
	if serialized_layout.len > 0 {
		context := RestoreContext{
			workspace:   workspace.clone()
			running:     owner.downgrade()
			project:     project.clone()
			stack:       stack.clone()
			variables:   variables.clone()
			modules:     modules.clone()
			console:     console.clone()
			breakpoints: breakpoints.clone()
			sources:     loaded.clone()
			terminal:    terminal.clone()
			memory:      memory.clone()
		}
		result := host.deserialize_layout(serialized_layout[0].clone(), dock_axis != serialized_layout[0].dock_axis, &context, window, host)
		drop_owned(context)
		if result.restored {
			roots = result.groups
			pane_subscriptions = result.subscriptions
		}
	}
	if roots.len == 0 {
		pane_subscriptions = []PaneSubscription{}
		roots << default_pane_layout(project.clone(), &workspace, &stack, &variables, &console, &breakpoints, &terminal, dock_axis, mut pane_subscriptions, owner.downgrade(), window, host)
	}
	group := roots.pop()
	panes := host.group_panes(group.get())
	assert panes.len > 0
	active := panes[0].clone()
	drop_owned(panes)
	return RunningState{ owner: owner, session_owner: session, focus_owner: focus, workspace: workspace, project: weak_project, session_identifier: snapshot.session_id, variable_owner: variables, stack_frame_owner: stack, loaded_sources_owner: loaded, debug_terminal: terminal, module_owner: modules, console_owner: console, breakpoint_owner: breakpoints, memory_owner: memory, subscriptions: subscriptions, dock_axis: dock_axis, panes: group, active_pane_owner: active, pane_close_subscriptions: pane_subscriptions }
}

pub fn (running &RunningState) thread_id() ?i64 { return running.selected_thread }

pub fn (running &'a RunningState) active_pane['a]() &'a arc.Arc[debuggerrunning.Resource] {
	return &running.active_pane_owner
}

pub fn (running &'a RunningState) session['a]() &'a arc.Arc[debuggerrunning.Resource] {
	return &running.session_owner
}

pub fn (running &RunningState) session_id() u64 { return running.session_identifier }

pub fn (running &'a RunningState) stack_frame_list['a]() &'a arc.Arc[debuggerrunning.Resource] {
	return &running.stack_frame_owner
}

pub fn (running &RunningState) focus_handle() arc.Arc[debuggerrunning.Resource] {
	return running.focus_owner.clone()
}

pub fn (running &RunningState) selected_stack_frame_id(host &Host) ?i64 {
	return host.opened_stack_frame(running.stack_frame_owner.get())
}

pub fn (running &RunningState) capabilities(host &Host) Capabilities {
	snapshot := host.session_snapshot(running.session_owner.get())
	return snapshot.caps
}

pub fn (running &RunningState) selected_thread_id() ?i64 { return running.selected_thread }

pub fn (running &RunningState) thread_status(host &Host) ?ThreadStatus {
	id := running.selected_thread or { return none }
	return host.thread_status(running.session_owner.get(), id)
}

pub fn (mut running RunningState) select_current_thread(threads &[]Thread, window &Window, host &Host) {
	if threads.len == 0 { return }
	mut index := 0
	if id := running.selected_thread {
		for i in 0 .. threads.len {
			if threads[i].id == id {
				index = i
				break
			}
		}
	}
	running.select_thread(threads[index].id, window, host)
}

pub fn (mut running RunningState) select_thread(id i64, window &Window, host &Host) {
	if current := running.selected_thread {
		if current == id { return }
	}
	running.selected_thread = id
	host.refresh_stack(running.stack_frame_owner.get(), true, window)
}

pub fn (running &RunningState) has_open_context_menu(host &Host) bool {
	return host.has_variable_menu(running.variable_owner.get())
}

pub fn (running &RunningState) go_to_selected_stack_frame(window &Window, host &Host) {
	if running.selected_thread == none { return }
	if frame := host.opened_stack_frame(running.stack_frame_owner.get()) {
		host.detach_task(host.go_to_stack_frame(running.stack_frame_owner.get(), frame, window), false)
	}
}

pub fn (running &RunningState) continue_program(host &Host) {
	running.thread_command(.continue_program, false, host)
}

pub fn (running &RunningState) continue_thread(host &Host) {
	running.thread_command(.continue_thread, false, host)
}

pub fn (running &RunningState) step_over(host &Host) {
	running.thread_command(.step_over, true, host)
}

pub fn (running &RunningState) step_in(host &Host) { running.thread_command(.step_in, true, host) }

pub fn (running &RunningState) step_out(host &Host) {
	running.thread_command(.step_out, true, host)
}

pub fn (running &RunningState) step_back(host &Host) {
	running.thread_command(.step_back, true, host)
}

pub fn (running &RunningState) pause_thread(host &Host) {
	running.thread_command(.pause, false, host)
}

fn (running &RunningState) thread_command(kind SessionCommandKind, stepping bool, host &Host) {
	id := running.selected_thread or { return }
	granularity := if stepping { host.stepping_granularity() } else { '' }
	host.session_command(running.session_owner.get(), SessionCommand{ kind: kind, thread_id: id, granularity: granularity })
}

pub fn (running &RunningState) restart_session(host &Host) {
	host.session_command(running.session_owner.get(), SessionCommand{ kind: .restart })
}

pub fn (running &RunningState) detach_client(host &Host) {
	host.session_command(running.session_owner.get(), SessionCommand{ kind: .disconnect })
}

pub fn (running &RunningState) toggle_ignore_breakpoints(host &Host) {
	host.detach_task(host.toggle_breakpoints(running.session_owner.get()), false)
}

pub fn (mut running RunningState) rerun_session(window &Window, host &Host) {
	scenarios := running.scenario
	running.scenario = []DebugScenario{}
	contexts := running.scenario_context
	running.scenario_context = []DebugScenarioContext{}
	defer {
		drop_owned(scenarios)
		drop_owned(contexts)
	}
	if scenarios.len > 0 && contexts.len > 0 && scenarios[0].build.len > 0 {
		if workspace := running.workspace.upgrade() {
			mut buffers := []arc.Arc[debuggerrunning.Resource]{}
			if contexts[0].active_buffer.len > 0 {
				if buffer := contexts[0].active_buffer[0].upgrade() { buffers << buffer }
			}
			host.start_session(workspace.get(), StartSession{ scenario: scenarios[0].clone(), context: contexts[0].task_context.clone(), buffer: buffers, worktree_id: contexts[0].worktree_id }, window)
			drop_owned(workspace)
		}
	} else {
		running.restart_session(host)
	}
}

fn (running &RunningState) clear_active_position(host &Host) {
	if workspace := running.workspace.upgrade() {
		host.remove_active_position(workspace.get(), running.session_identifier)
		drop_owned(workspace)
	} else {
		message := 'Debugger workspace has been dropped'
		host.log_error(&message)
	}
}

pub fn (running &RunningState) shutdown(host &Host) {
	running.clear_active_position(host)
	host.detach_task(host.shutdown_session(running.session_owner.get()), false)
	snapshot := host.session_snapshot(running.session_owner.get())
	if snapshot.is_booting {
		terminal := host.terminal_view(running.debug_terminal.get())
		if terminal.len > 0 { host.kill_terminal_task(terminal[0].get()) }
		drop_owned(terminal)
	}
}

pub fn (running &RunningState) stop_thread(host &Host) {
	id := running.selected_thread or { return }
	running.clear_active_position(host)
	host.session_command(running.session_owner.get(), SessionCommand{ kind: .terminate_threads, thread_id: id })
}

pub fn (running &RunningState) on_app_quit(host &Host) QuitJob {
	return QuitJob{ shutdown: host.quit_session(running.session_owner.get()), terminal: running.debug_terminal.clone() }
}

pub fn (job QuitJob) run(host &Host) {
	host.await_shutdown(job.shutdown.get())
	drop_owned(job)
}

pub fn (running &RunningState) on_module_changed(host &Host) { host.notify() }

pub fn (mut running RunningState) on_focus_out(window &Window, host &Host) {
	running.serialize_layout(window, host)
}

pub fn (running &RunningState) on_session_state(event SessionStateEvent, host &Host) {
	if event == .shutdown && host.session_snapshot(running.session_owner.get()).is_building {
		running.shutdown(host)
	}
}

pub fn (mut running RunningState) on_session_event(event &SessionEvent, window &Window, host &Host) {
	match event.kind {
		.stopped {
			mut panels := []arc.Arc[debuggerrunning.Resource]{}
			if workspace := running.workspace.upgrade() {
				panels = host.open_debug_panel(workspace.get(), window)
				drop_owned(workspace)
			} else {
				message := 'Debugger workspace has been dropped'
				host.log_error(&message)
			}
			if thread := event.thread_id { running.select_thread(thread, window, host) }
			if panels.len > 0 {
				host.defer_panel(ActivatePanelJob{ panel: panels[0].clone(), session_id: running.session_identifier }, window)
			}
			drop_owned(panels)
		}
		.threads {
			snapshot := host.session_snapshot(running.session_owner.get())
			running.select_current_thread(&snapshot.threads, window, host)
		}
		.capabilities_loaded {
			caps := running.capabilities(host)
			if !caps.modules { running.remove_pane_item(.modules, window, host) }
			if !caps.loaded_sources { running.remove_pane_item(.loaded_sources, window, host) }
		}
		.run_in_terminal {
			assert event.sender.len > 0
			job := running.handle_run_in_terminal(&event.request, event.sender[0].clone(), window, host)
			host.detach_task(host.spawn_terminal(job, window), true)
		}
		else {}
	}
	host.notify()
}

pub fn (job ActivatePanelJob) run(window &Window, host &Host) {
	host.activate_debug_session(job.panel.get(), job.session_id, window)
	drop_owned(job)
}
