// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

pub fn prepare_task_for_spawn(task &SpawnTask, shell &Shell, is_windows bool, host &Host) !SpawnTask {
	built := host.shell_build(host.context_id, task, shell, is_windows)!
	mut prepared := task.clone()
	prepared.command_label = built.command_label.clone()
	prepared.command = [built.command.clone()]
	prepared.args = built.args.clone()
	return prepared
}

pub fn terminals_for_task(panel &TerminalPanel, label &string) !TerminalMatches {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	ws := workspace_snapshot(&host, &state.workspace[0]) or { return TerminalMatches{} }
	dock := panes(panel)!
	mut all := dock.values.clone()
	for pane in ws.center_panes { all << clone_native(&pane) }
	mut values := []TerminalMatch{}
	for pane in all {
		view := pane_snapshot(&host, &pane)!
		for index, item in view.items {
			if (item.is_terminal || item.acts_as_terminal) && item.full_label.len == 1 && item.full_label[0] == *label && item.view.len == 1 && item.terminal.len == 1 {
				values << TerminalMatch{ index: index, pane: clone_native(&pane), view: clone_native(&item.view[0]), terminal: clone_native(&item.terminal[0]) }
			}
		}
	}
	values.sort(a.view.id < b.view.id)
	return TerminalMatches{ values: values }
}

pub fn spawn_task(panel &TerminalPanel, task &SpawnTask, mut runtime Runtime) !Task {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	ws := workspace_snapshot(&host, &state.workspace[0]) or { return failed_task('failed to read workspace', mut runtime) }
	project := project_snapshot(&host, &ws.project[0])!
	if project.via_collab { return failed_task('cannot spawn tasks as a guest', mut runtime) }
	mut shell := task.shell.clone()
	if project.remote_shell.len == 1 && task.shell.kind == .system {
		shell = Shell{ kind: .program, program: project.remote_shell[0].clone() }
	}
	prepared := prepare_task_for_spawn(task, &shell, project.is_windows, &host)!
	if prepared.allow_concurrent_runs && prepared.use_new_terminal {
		return spawn_in_new_terminal(panel, prepared.clone(), mut runtime)
	}
	mut matches := terminals_for_task(panel, &prepared.full_label)!
	if matches.values.len == 0 {
		return spawn_in_new_terminal(panel, prepared.clone(), mut runtime)
	}
	existing := matches.values.pop()
	if prepared.allow_concurrent_runs {
		return replace_terminal(panel, prepared.clone(), &existing.pane, existing.index, &existing.view, mut runtime)
	}
	channel := new_channel()
	deferred := new_task(TaskState{
		kind:       .deferred_spawn
		target:     [downgrade_panel(panel)]
		host:       host.clone()
		task:       prepared.clone()
		matches:    matches.values.clone()
		captures:   [
			clone_native(&existing.pane),
			clone_native(&existing.view),
		]
		item_index: existing.index
		senders:    [clone_sender(&channel.sender)]
	}, mut runtime)
	// HashMap::insert drops the former same-ID Task, cancelling its continuation.
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].deferred_tasks[prepared.id.clone()] = clone_task(&deferred)
	}
	return new_task(TaskState{ kind: .await_task, host: host.clone(), deliveries: [clone_delivery(&channel.receiver)] }, mut runtime)
}

pub fn spawn_in_new_terminal(panel &TerminalPanel, task SpawnTask, mut runtime Runtime) !Task {
	if task.reveal_target == .center {
		state := panel_snapshot(panel)
		host := panel_host(panel)
		return add_center_terminal(&state.workspace[0], &host, Factory{ kind: .task, task: task.clone() }, mut runtime)
	}
	return add_terminal_task(panel, task.clone(), task.reveal, mut runtime)
}

pub fn open_terminal(panel &TerminalPanel, local bool, cwd string, mut runtime Runtime) ! {
	task := add_terminal_shell(panel, local, Texts{ values: [cwd] }, .always, mut runtime)!
	detach(task, mut runtime)
}

pub fn new_terminal(panel &TerminalPanel, local bool, mut runtime Runtime) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	panels := Panels{ values: [clone_panel(panel)] }
	workspace_new_terminal(&state.workspace[0], &host, &panels, local, mut runtime)!
}

pub fn workspace_new_terminal(workspace &WeakNative, host &Host, panels &Panels, local bool, mut runtime Runtime) ! {
	ws := workspace_snapshot(host, workspace)!
	if ws.active_pane.len == 1 {
		active := pane_snapshot(host, &ws.active_pane[0])!
		if active.has_focus {
			if index := active.active_index {
				if index >= 0 && index < active.items.len && active.items[index].is_terminal {
					task := add_center_terminal(workspace, host, Factory{
						kind: if local {
							FactoryKind.local
						} else {
							FactoryKind.shell
						}
						cwd:  ws.default_cwd.clone()
					}, mut runtime)!
					detach(task, mut runtime)
					return
				}
			}
		}
	}
	if panels.values.len == 0 { return }
	task := add_terminal_shell(&panels.values[0], local, Texts{ values: ws.default_cwd.clone() }, .always, mut runtime)!
	detach(task, mut runtime)
}

pub fn workspace_open_terminal(panels &Panels, local bool, cwd &string, mut runtime Runtime) ! {
	if panels.values.len == 1 { open_terminal(&panels.values[0], local, cwd.clone(), mut runtime)! }
}

pub fn add_center_terminal(workspace &WeakNative, host &Host, factory Factory, mut runtime Runtime) !Task {
	require_host(host)!
	if !is_enabled_in_workspace(host, workspace)! {
		return failed_task('terminal not yet supported for remote projects', mut runtime)
	}
	ws := workspace_snapshot(host, workspace)!
	return new_task(TaskState{ kind: .add_center, workspace: [clone_weak_native(workspace)], project_weak: [downgrade_native(&ws.project[0])], host: host.clone(), factory: factory.clone() }, mut runtime)
}

pub fn add_terminal_task(panel &TerminalPanel, task SpawnTask, reveal RevealStrategy, mut runtime Runtime) !Task {
	return spawn_pending_terminal(panel, Factory{ kind: .task, task: task.clone() }, reveal, false, mut runtime)
}

pub fn add_terminal_shell(panel &TerminalPanel, force_local bool, cwd Texts, reveal RevealStrategy, mut runtime Runtime) !Task {
	return spawn_pending_terminal(panel, Factory{
		kind: if force_local {
			FactoryKind.local
		} else {
			FactoryKind.shell
		}
		cwd:  cwd.values.clone()
	}, reveal, true, mut runtime)
}

pub fn spawn_pending_terminal(panel &TerminalPanel, factory Factory, reveal RevealStrategy, shell bool, mut runtime Runtime) !Task {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].pending_terminals_to_add++
	}
	result := new_task(TaskState{
		kind:      if shell {
			TaskKind.add_dock_shell
		} else {
			TaskKind.add_dock_task
		}
		target:    [downgrade_panel(panel)]
		workspace: state.workspace.clone()
		host:      host.clone()
		factory:   factory.clone()
		reveal:    reveal
		counted:   true
	}, mut runtime)
	notify(panel)!
	return result
}

pub fn replace_terminal(panel &TerminalPanel, task SpawnTask, pane &Native, index int, view &Native, mut runtime Runtime) !Task {
	state := panel_snapshot(panel)
	return new_task(TaskState{
		kind:       .replace
		target:     [downgrade_panel(panel)]
		workspace:  state.workspace.clone()
		host:       panel_host(panel)
		factory:    Factory{ kind: .task, task: task.clone() }
		reveal:     task.reveal
		captures:   [
			clone_native(pane),
			clone_native(view),
		]
		item_index: index
	}, mut runtime)
}

pub fn new_pane_with_active_terminal(panel &TerminalPanel, clone bool, mut runtime Runtime) !Task {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	ws := workspace_snapshot(&host, &state.workspace[0]) or { return ready_task(Outcome{ kind: .absent }, mut runtime) }
	active := pane_snapshot(&host, &state.active_pane[0])!
	mut factory := Factory{ kind: .shell, cwd: ws.default_cwd.clone() }
	mut captures := []Native{}
	if clone {
		if index := active.active_index {
			if index >= 0 && index < active.items.len && active.items[index].is_terminal {
				item := active.items[index].clone()
				factory.kind = .clone_terminal
				captures = item.view.clone()
				if item.cwd.len == 1 { factory.cwd = item.cwd.clone() }
			}
		}
	}
	return new_task(TaskState{ kind: .create_pane, target: [downgrade_panel(panel)], workspace: state.workspace.clone(), project: ws.project.clone(), captures: captures, host: host.clone(), factory: factory.clone(), database_id: ws.database_id, zoomed: clone && active.zoomed }, mut runtime)
}

pub fn wait_for_terminals_tasks(matches &TerminalMatches, host &Host) !Waits {
	mut pending := []Pending{}
	for terminal in matches.values {
		reply := call(host, Request{ op: .wait_terminal_task, handles: [clone_native(&terminal.terminal)] })!
		pending << pending_from_reply(&reply)!
	}
	return Waits{ values: pending }
}

pub fn provider_spawn(provider &TerminalProvider, task SpawnTask, mut runtime Runtime) Task {
	return new_task(TaskState{ kind: .provider, task: task.clone(), provider_panel: [clone_panel(&provider.panel)], host: panel_host(&provider.panel) }, mut runtime)
}

fn failed_task(message string, mut runtime Runtime) Task {
	return ready_task(Outcome{ kind: .failed, error_text: message }, mut runtime)
}

fn begin_factory(mut state TaskState) ! {
	if state.kind == .add_center {
		owners := upgrade_native(&state.project_weak[0])
		if owners.values.len != 1 { return error('project has been released') }
		state.project = owners.values.clone()
	} else if state.kind != .create_pane {
		if state.kind == .replace {
			panels := upgrade_panel(&state.target[0])
			if panels.values.len != 1 { return error('terminal panel has been released') }
		}
		if state.kind in [.add_dock_shell, .add_dock_task] && !is_enabled_in_workspace(&state.host, &state.workspace[0])! {
			return error(if state.kind == .add_dock_shell {
				'terminal not yet supported for collaborative projects'
			} else {
				'terminal not yet supported for remote projects'
			})
		}
		ws := workspace_snapshot(&state.host, &state.workspace[0])!
		state.project = ws.project.clone()
	}
	if state.kind == .create_pane && state.factory.kind == .clone_terminal {
		item := call(&state.host, Request{ op: .item_snapshot, handles: state.captures.clone() })!
		state.factory.captures = item.item.terminal.clone()
	}
	if state.project.len != 1 { return error('project is missing') }
	reply := if state.factory.kind == .custom {
		state.factory.custom(&state.host, &state.project[0], &state.factory)!
	} else {
		call(&state.host, Request{ op: .create_terminal, handles: state.project.clone(), factory: state.factory.clone() })!
	}
	state.pending = pending_from_reply(&reply)!
	state.stage = 1
}

fn create_terminal_view(state &TaskState, terminal &Native, project &Native, database_id ?i64) !Native {
	mut ids := []i64{}
	if id := database_id { ids << id }
	return one_native(&state.host, Request{
		op:      .create_terminal_view
		handles: [clone_native(terminal)]
		weak:    [
			clone_weak_native(&state.workspace[0]),
			downgrade_native(project),
		]
		ints:    ids
	})
}

fn finish_creation(mut state TaskState, reply &Reply, mut runtime Runtime) ! {
	if reply.state == .failed {
		if state.kind == .add_dock_shell { insert_failed_terminal(state, &reply.error_text)! }
		if state.kind == .create_pane {
			state.host.log(reply.error_text.clone())
			state.outcome = Outcome{ kind: .absent }
			return
		}
		return error(reply.error_text)
	}
	if reply.handles.len != 1 || reply.handles[0].kind != .terminal {
		return error('terminal factory must return one terminal owner')
	}
	terminal := clone_native(&reply.handles[0])
	if state.kind == .replace {
		finish_replacement(state, &terminal, mut runtime)!
		state.outcome = Outcome{ kind: .terminal, terminal: [downgrade_native(&terminal)] }
		return
	}
	if state.kind == .create_pane {
		panels := upgrade_panel(&state.target[0])
		if panels.values.len != 1 {
			state.outcome = Outcome{ kind: .absent }
			return
		}
		view := create_terminal_view(state, &terminal, &state.project[0], state.database_id)!
		new_pane := new_terminal_pane(&panels.values[0], &state.workspace[0], &state.project[0], state.zoomed)!
		apply_tab_bar_buttons(&panels.values[0], &new_pane)!
		effect(&state.host, Request{
			op:          .pane_add_item
			handles:     [
				clone_native(&new_pane),
				clone_native(&view),
			]
			flag:        true
			second_flag: true
		})!
		state.outcome = Outcome{ kind: .pane, panes: [clone_native(&new_pane)] }
		return
	}
	if state.kind == .add_center {
		finish_center_creation(state, &terminal)!
	} else {
		finish_dock_creation(state, &terminal)!
	}
	state.outcome = Outcome{ kind: .terminal, terminal: [downgrade_native(&terminal)] }
}

fn finish_center_creation(state &TaskState, terminal &Native) ! {
	ws := workspace_snapshot(&state.host, &state.workspace[0])!
	view := create_terminal_view(state, terminal, &ws.project[0], ws.database_id)!
	current := workspace_snapshot(&state.host, &state.workspace[0])!
	if current.active_pane.len != 1 { return error('workspace active pane is missing') }
	effect(&state.host, Request{
		op:          .pane_add_item
		handles:     [
			clone_native(&current.active_pane[0]),
			clone_native(&view),
		]
		flag:        true
		second_flag: !current.has_modal
	})!
}

fn finish_dock_creation(state &TaskState, terminal &Native) ! {
	panels := upgrade_panel(&state.target[0])
	if panels.values.len != 1 { return error('terminal panel has been released') }
	panel_state := panel_snapshot(&panels.values[0])
	ws := workspace_snapshot(&state.host, &state.workspace[0])!
	view := create_terminal_view(state, terminal, &ws.project[0], ws.database_id)!
	current := workspace_snapshot(&state.host, &state.workspace[0])!
	take_focus := state.reveal == .always && !current.has_modal
	reveal_creation(&state.host, &state.workspace[0], state.reveal, take_focus)!
	effect(&state.host, Request{
		op:          .pane_add_item
		handles:     [
			clone_native(&panel_state.active_pane[0]),
			clone_native(&view),
		]
		flag:        true
		second_flag: take_focus
	})!
}

fn insert_failed_terminal(state &TaskState, message &string) ! {
	panels := upgrade_panel(&state.target[0])
	if panels.values.len != 1 { return error('terminal panel has been released') }
	panel_state := panel_snapshot(&panels.values[0])
	view := pane_snapshot(&state.host, &panel_state.active_pane[0])!
	failed := one_native(&state.host, Request{ op: .create_failed_view, texts: [message.clone()] })!
	effect(&state.host, Request{
		op:          .pane_add_item
		handles:     [
			clone_native(&panel_state.active_pane[0]),
			failed,
		]
		flag:        true
		second_flag: view.has_focus
	})!
}

fn reveal_creation(host &Host, workspace &WeakNative, strategy RevealStrategy, take_focus bool) ! {
	match strategy {
		.always {
			effect(host, Request{ op: if take_focus { Op.focus_panel } else { Op.open_panel }, weak: [clone_weak_native(workspace)] })!
		}
		.no_focus {
			effect(host, Request{ op: .open_panel, weak: [clone_weak_native(workspace)] })!
		}
		.never {}
	}
}

fn finish_replacement(state &TaskState, terminal &Native, mut runtime Runtime) ! {
	effect(&state.host, Request{
		op:      .set_terminal
		handles: [
			clone_native(&state.captures[1]),
			clone_native(terminal),
		]
	})!
	panels := upgrade_panel(&state.target[0])
	if panels.values.len != 1 { return error('terminal panel has been released') }
	all := panes(&panels.values[0])!
	mut in_dock := false
	for pane in all.values { if pane.id == state.captures[0].id { in_dock = true } }
	match state.reveal {
		.always {
			if in_dock {
				activate_terminal_view(&panels.values[0], &state.captures[0], state.item_index, true)!
				defer_workspace_reveal(state, true, mut runtime)
			} else {
				reply := call(&state.host, Request{ op: .workspace_activate_item, weak: state.workspace.clone(), handles: [clone_native(&state.captures[1])], flag: true, second_flag: true })!
				if !reply.flag { return error('Failed to retrieve terminal pane') }
			}
		}
		.no_focus {
			if in_dock {
				activate_terminal_view(&panels.values[0], &state.captures[0], state.item_index, false)!
				defer_workspace_reveal(state, false, mut runtime)
			} else {
				ws := workspace_snapshot(&state.host, &state.workspace[0])!
				if ws.active_pane.len == 1 { focus_pane(&state.host, &ws.active_pane[0])! }
			}
		}
		.never {}
	}
}

fn defer_workspace_reveal(state &TaskState, focus bool, mut runtime Runtime) {
	task := new_task(TaskState{ kind: .reveal_workspace, workspace: state.workspace.clone(), host: state.host.clone(), force_local: focus }, mut runtime)
	detach(task, mut runtime)
}
