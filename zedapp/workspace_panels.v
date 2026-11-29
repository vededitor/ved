// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// zed.rs:774. Launch all six native loads before waiting. Each successful
// result is attached as soon as it becomes ready; restoration waits for all
// six and the independently running agent initialization, including failures.
pub fn initialize_panels(workspace_id u64, window_id u64, mut cx AppContext) Task {
	task := cx.new_task()
	if !workspace_window_alive(workspace_id, window_id, &cx) {
		cx.fail_task(task, 'Workspace or window was released')
		return task
	}
	for kind in ['project', 'outline', 'terminal', 'git', 'collaboration', 'debug'] {
		request_id := cx.request(HostRequest{ operation: 'panel.load', workspace_id: workspace_id, window_id: window_id, text: kind.clone() })
		cx.workspace_runtime.panel_loads[request_id] = PanelLoadPending{ request_id: request_id, workspace_id: workspace_id, window_id: window_id, panel_kind: kind.clone(), join_task: task }
	}
	agent_task := initialize_agent_panel(workspace_id, window_id, mut cx)
	cx.workspace_runtime.panel_joins[task.id] = PanelJoinPending{ task: task, workspace_id: workspace_id, window_id: window_id, remaining: 6, agent_task: agent_task }
	return task
}

// zed.rs:784. Panel-load errors are logged and do not cancel sibling loads.
fn add_panel_when_ready(pending &PanelLoadPending, reply &HostReply, mut cx AppContext) {
	if !reply.ok {
		cx.errors << 'failed to load panel: ${reply.error}'
		return
	}
	panel_id := reply.value.id_value() or {
		cx.errors << 'failed to load panel: ${err}'
		return
	}
	if !workspace_window_alive(pending.workspace_id, pending.window_id, &cx) {
		cx.errors << 'Workspace or window was released while adding a panel'
		cx.emit(HostRequest{ operation: 'entity.release', subject_id: panel_id })
		return
	}
	mut workspace := cx.workspace(pending.workspace_id) or { return }
	workspace.panels[pending.panel_kind] = panel_id
	cx.workspaces[workspace.id] = workspace.clone()
	cx.emit(HostRequest{ operation: 'workspace.add_panel', workspace_id: workspace.id, window_id: pending.window_id, subject_id: panel_id, text: pending.panel_kind.clone() })
}

// zed.rs:817. panel_kind carries the Rust generic Panel identity; its loader is
// the typed native panel.load operation. Existing panels are removed directly.
pub fn setup_or_teardown_ai_panel(workspace_id u64, window_id u64, panel_kind string, mut cx AppContext) Task {
	workspace := cx.workspace(workspace_id) or { return cx.failed_task(err.msg()) }
	if cx.settings.disable_ai {
		if panel_id := workspace.panels[panel_kind] {
			mut updated := workspace.clone()
			updated.panels.delete(panel_kind)
			cx.workspaces[workspace_id] = updated
			cx.emit(HostRequest{ operation: 'workspace.remove_panel', workspace_id: workspace_id, window_id: window_id, subject_id: panel_id, text: panel_kind.clone() })
		}
		return cx.ready_task(HostUnit{})
	}
	if panel_kind in workspace.panels { return cx.ready_task(HostUnit{}) }
	task := cx.new_task()
	request_id := cx.request(HostRequest{ operation: 'panel.load', workspace_id: workspace_id, window_id: window_id, text: panel_kind.clone() })
	cx.workspace_runtime.ai_panel_tasks[task.id] = AiPanelPending{ task: task, workspace_id: workspace_id, window_id: window_id, panel_kind: panel_kind.clone(), request_id: request_id }
	return task
}

// zed.rs:853. Source-workspace initialization happens after setup settles, and
// uses the panel that is present then, even if another load won the race.
pub fn ensure_agent_panel_for_workspace(workspace_id u64, source_workspace ?u64, window_id u64, mut cx AppContext) Task {
	setup_task := setup_or_teardown_ai_panel(workspace_id, window_id, 'agent', mut cx)
	task := cx.new_task()
	cx.workspace_runtime.ensure_agent_tasks[task.id] = EnsureAgentPending{ task: task, setup_task: setup_task, workspace_id: workspace_id, window_id: window_id, source_workspace: source_workspace }
	return task
}

// zed.rs:877. The observer and shared assistant actions are installed only
// after the first ensure operation succeeds.
pub fn initialize_agent_panel(workspace_id u64, window_id u64, mut cx AppContext) Task {
	if !workspace_window_alive(workspace_id, window_id, &cx) {
		return cx.failed_task('Workspace or window was released')
	}
	ensure_task := ensure_agent_panel_for_workspace(workspace_id, none, window_id, mut cx)
	task := cx.new_task()
	cx.workspace_runtime.initialize_agent_tasks[task.id] = InitializeAgentPending{ task: task, ensure_task: ensure_task, workspace_id: workspace_id, window_id: window_id }
	return task
}

fn advance_ai_panels(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.workspace_runtime.ai_panel_tasks.keys() {
		pending := cx.workspace_runtime.ai_panel_tasks[id].clone()
		reply := cx.take_reply(pending.request_id) or { continue }
		cx.workspace_runtime.ai_panel_tasks.delete(id)
		progressed = true
		if !reply.ok {
			cx.fail_task(pending.task, reply.error.clone())
			continue
		}
		panel_id := reply.value.id_value() or {
			cx.fail_task(pending.task, err.msg())
			continue
		}
		if !workspace_window_alive(pending.workspace_id, pending.window_id, &cx) {
			cx.emit(HostRequest{ operation: 'entity.release', subject_id: panel_id })
			cx.fail_task(pending.task, 'Workspace or window was released')
			continue
		}
		mut workspace := cx.workspace(pending.workspace_id) or {
			cx.fail_task(pending.task, err.msg())
			continue
		}
		// Settings and panel presence can change while the loader is pending.
		if !cx.settings.disable_ai && pending.panel_kind !in workspace.panels {
			workspace.panels[pending.panel_kind] = panel_id
			cx.workspaces[workspace.id] = workspace.clone()
			cx.emit(HostRequest{ operation: 'workspace.add_panel', workspace_id: workspace.id, window_id: pending.window_id, subject_id: panel_id, text: pending.panel_kind.clone() })
		} else {
			cx.emit(HostRequest{ operation: 'entity.release', subject_id: panel_id })
		}
		cx.finish_task(pending.task, HostUnit{})
	}
	for id in cx.workspace_runtime.ensure_agent_tasks.keys() {
		pending := cx.workspace_runtime.ensure_agent_tasks[id].clone()
		result := cx.task_result(pending.setup_task) or { continue }
		cx.workspace_runtime.ensure_agent_tasks.delete(id)
		progressed = true
		if !result.ok {
			cx.fail_task(pending.task, result.error.clone())
			continue
		}
		if !workspace_window_alive(pending.workspace_id, pending.window_id, &cx) {
			cx.fail_task(pending.task, 'Workspace or window was released')
			continue
		}
		workspace := cx.workspace(pending.workspace_id) or {
			cx.fail_task(pending.task, err.msg())
			continue
		}
		if source := pending.source_workspace {
			if panel_id := workspace.panels['agent'] {
				cx.emit(HostRequest{ operation: 'agent_panel.initialize_from_source_workspace_if_needed', subject_id: panel_id, workspace_id: workspace.id, window_id: pending.window_id, ids: [source] })
			}
		}
		cx.finish_task(pending.task, HostUnit{})
	}
	for id in cx.workspace_runtime.initialize_agent_tasks.keys() {
		pending := cx.workspace_runtime.initialize_agent_tasks[id].clone()
		result := cx.task_result(pending.ensure_task) or { continue }
		cx.workspace_runtime.initialize_agent_tasks.delete(id)
		progressed = true
		if !result.ok {
			cx.fail_task(pending.task, result.error.clone())
			continue
		}
		if !workspace_window_alive(pending.workspace_id, pending.window_id, &cx) {
			cx.fail_task(pending.task, 'Workspace or window was released')
			continue
		}
		cx.workspace_runtime.agent_settings_observers << WorkspaceWindowObserver{
			workspace_id: pending.workspace_id
			window_id:    pending.window_id
		}
		cx.emit(HostRequest{ operation: 'settings.observe_store_in_window', workspace_id: pending.workspace_id, window_id: pending.window_id, text: 'agent_panel' })
		mut workspace := cx.workspace(pending.workspace_id) or {
			cx.fail_task(pending.task, err.msg())
			continue
		}
		// These actions are shared by assistant/assistant2 and registered here
		// once for the workspace, not inside each individual agent init.
		for action in ['assistant::ToggleFocus', 'assistant::FocusAgent', 'assistant::Toggle',
			'assistant::InlineAssist'] {
			workspace.actions[action] = ActionBinding{ name: action.clone(), handler: 'native_agent_action' }
			cx.emit(HostRequest{
				operation:    'workspace.register_action'
				workspace_id: workspace.id
				window_id:    pending.window_id
				text:         action.clone()
				data:         {
					'handler': 'native_agent_action'
				}
			})
		}
		cx.workspaces[workspace.id] = workspace.clone()
		cx.finish_task(pending.task, HostUnit{})
	}
	return progressed
}

fn advance_panel_joins(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.workspace_runtime.panel_loads.keys() {
		reply := cx.take_reply(id) or { continue }
		pending := cx.workspace_runtime.panel_loads[id].clone()
		cx.workspace_runtime.panel_loads.delete(id)
		progressed = true
		add_panel_when_ready(&pending, &reply, mut cx)
		if original := cx.workspace_runtime.panel_joins[pending.join_task.id] {
			mut join := original.clone()
			join.remaining--
			cx.workspace_runtime.panel_joins[join.task.id] = join.clone()
		}
	}
	for id in cx.workspace_runtime.panel_joins.keys() {
		mut join := cx.workspace_runtime.panel_joins[id].clone()
		if !join.agent_complete {
			if result := cx.task_result(join.agent_task) {
				join.agent_complete = true
				if !result.ok { cx.errors << result.error.clone() }
				progressed = true
			}
		}
		if join.remaining == 0 && join.agent_complete {
			cx.workspace_runtime.panel_joins.delete(id)
			workspace := cx.workspaces[join.workspace_id] or { WorkspaceState{ alive: false } }
			if !workspace.alive {
				cx.fail_task(join.task, 'Workspace was released before dock restoration')
			} else {
				cx.workspace_runtime.dock_restored[join.workspace_id] = true
				cx.emit(HostRequest{ operation: 'workspace.finish_dock_restoration', workspace_id: join.workspace_id, window_id: join.window_id })
				cx.finish_task(join.task, HostUnit{})
			}
			progressed = true
		} else {
			cx.workspace_runtime.panel_joins[id] = join.clone()
		}
	}
	return progressed
}
