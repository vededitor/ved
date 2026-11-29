// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

pub fn set_crash_handler(handler CrashHandler, mut cx AppContext) {
	cx.workspace_runtime.crash_handler_id = handler.client_id
}

// zed.rs:426. All observer callbacks are named V entrypoints below. The host
// delivers native creation/settings/window events after updating its snapshots.
pub fn initialize_workspace(app_state_id u64, mut cx AppContext) {
	cx.workspace_runtime.on_close_subscription = bind_on_window_closed(mut cx)
	cx.workspace_runtime.settings_observer = true
	cx.emit(HostRequest{ operation: 'settings.observe_store', text: 'workspace_window_closed' })
	init_cursor_hide_mode(mut cx)
	init_app_appearance(mut cx)
	init_reduce_motion(mut cx)
	init_global_config_error_notifications(mut cx)
	cx.workspace_runtime.multi_workspace_observer = true
	cx.workspace_runtime.workspace_observer = true
	cx.workspace_runtime.workspace_init_app_states << app_state_id
	cx.emit(HostRequest{
		operation: 'app.observe_new_multi_workspace'
		data:      {
			'handler': 'on_multi_workspace_created'
		}
	})
	cx.emit(HostRequest{
		operation:  'app.observe_new_workspace'
		subject_id: app_state_id
		data:       {
			'handler': 'on_workspace_created'
		}
	})
}

pub fn on_multi_workspace_created(multi_workspace_id u64, workspace_id u64, optional_window_id ?u64, mut cx AppContext) {
	if !cx.workspace_runtime.multi_workspace_observer { return }
	window_id := optional_window_id or { return }
	workspace := cx.workspace(workspace_id) or {
		cx.errors << err.msg()
		return
	}
	if !workspace_window_alive(workspace_id, window_id, &cx) { return }
	cx.workspace_runtime.multi_workspaces[multi_workspace_id] = MultiWorkspaceState{ id: multi_workspace_id, window_id: window_id, active_workspace_id: workspace_id }
	mut window := cx.window(window_id) or { return }
	window.multi_workspace_id = multi_workspace_id
	window.workspace_id = workspace_id
	cx.windows[window_id] = window.clone()
	if cx.workspace_runtime.track_project_leak {
		cx.workspace_runtime.leak_watches << LeakWatch{ window_id: window_id, multi_workspace_id: multi_workspace_id, workspace_id: workspace_id, project_id: workspace.project_id }
		cx.emit(HostRequest{
			operation: 'app.on_window_closed'
			window_id: window_id
			text:      'track_project_leak'
			ids:       [
				multi_workspace_id,
				workspace_id,
				workspace.project_id,
			]
		})
	}
	timer_id := cx.request(HostRequest{ operation: 'executor.timer', window_id: window_id, delay_ms: 300_000 })
	cx.workspace_runtime.telemetry_loops[timer_id] = TelemetryPending{ window_id: window_id, request_id: timer_id }
	cx.emit(HostRequest{
		operation:  'window.on_should_close'
		window_id:  window_id
		subject_id: multi_workspace_id
		data:       {
			'handler': 'on_window_should_close'
		}
	})
	cx.workspace_runtime.multi_workspace_event_observers[multi_workspace_id] = true
	cx.emit(HostRequest{
		operation:  'multi_workspace.subscribe_events'
		subject_id: multi_workspace_id
		window_id:  window_id
		data:       {
			'handler': 'on_multi_workspace_event'
		}
	})
	deferred := cx.request(HostRequest{ operation: 'app.defer', window_id: window_id, subject_id: multi_workspace_id })
	cx.workspace_runtime.sidebar_tasks[deferred] = SidebarPending{ window_id: window_id, multi_workspace_id: multi_workspace_id, request_id: deferred }
}

// The native close callback handles a live MultiWorkspace asynchronously.
// Only a released weak entity falls back to immediate native window closure.
pub fn on_window_should_close(multi_workspace_id u64, window_id u64, mut cx AppContext) bool {
	state := cx.workspace_runtime.multi_workspaces[multi_workspace_id] or { return true }
	if !state.alive { return true }
	cx.emit(HostRequest{ operation: 'multi_workspace.close_window', subject_id: multi_workspace_id, window_id: window_id, text: 'workspace::CloseWindow' })
	return false
}

pub fn on_multi_workspace_event(multi_workspace_id u64, event MultiWorkspaceInitEvent, mut cx AppContext) {
	match event.kind {
		.active_workspace_changed {
			on_active_workspace_changed(multi_workspace_id, event.active_workspace_id, event.source_workspace, mut cx)
		}
		.other {}
	}
}

pub fn on_active_workspace_changed(multi_workspace_id u64, active_workspace_id u64, source_workspace ?u64, mut cx AppContext) {
	if multi_workspace_id !in cx.workspace_runtime.multi_workspace_event_observers { return }
	mut state := (cx.workspace_runtime.multi_workspaces[multi_workspace_id] or { return }).clone()
	if !state.alive { return }
	state.active_workspace_id = active_workspace_id
	cx.workspace_runtime.multi_workspaces[multi_workspace_id] = state.clone()
	mut window := cx.window(state.window_id) or { return }
	window.workspace_id = active_workspace_id
	cx.windows[window.id] = window.clone()
	workspace := cx.workspace(active_workspace_id) or { return }
	if source := source_workspace {
		if panel_id := workspace.panels['agent'] {
			cx.emit(HostRequest{ operation: 'agent_panel.initialize_from_source_workspace_if_needed', subject_id: panel_id, workspace_id: workspace.id, window_id: window.id, ids: [source] })
		}
	}
	task := ensure_agent_panel_for_workspace(active_workspace_id, source_workspace, window.id, mut cx)
	cx.detach_task(task, 'initializing the active workspace agent panel')
}

pub fn on_window_closed(window_id u64, mut cx AppContext) {
	if previous := cx.windows[window_id] {
		mut window := previous.clone()
		window.alive = false
		cx.windows[window_id] = window
	}
	if cx.workspace_runtime.on_close_subscription != none {
		mut any_open := false
		for _, window in cx.windows {
			if window.alive {
				any_open = true
				break
			}
		}
		if !any_open { cx.emit(HostRequest{ operation: 'app.quit' }) }
	}
	for watch in cx.workspace_runtime.leak_watches {
		if watch.window_id != window_id { continue }
		request_id := cx.request(HostRequest{ operation: 'executor.timer', window_id: window_id, delay_ms: 1500 })
		cx.workspace_runtime.leak_checks[request_id] = LeakCheckPending{ request_id: request_id, watch: watch }
	}
}

pub fn on_multi_workspace_released(multi_workspace_id u64, mut cx AppContext) {
	if original := cx.workspace_runtime.multi_workspaces[multi_workspace_id] {
		mut state := original.clone()
		state.alive = false
		cx.workspace_runtime.multi_workspaces[multi_workspace_id] = state.clone()
	}
	cx.workspace_runtime.multi_workspace_event_observers.delete(multi_workspace_id)
}

pub fn on_workspace_created(workspace_id u64, optional_window_id ?u64, mut cx AppContext) {
	if !cx.workspace_runtime.workspace_observer { return }
	window_id := optional_window_id or { return }
	for app_state_id in cx.workspace_runtime.workspace_init_app_states.clone() {
		initialize_workspace_instance(app_state_id, workspace_id, window_id, mut cx)
	}
}

fn initialize_workspace_instance(app_state_id u64, workspace_id u64, window_id u64, mut cx AppContext) {
	workspace := cx.workspace(workspace_id) or {
		cx.errors << err.msg()
		return
	}
	window := cx.window(window_id) or {
		cx.errors << err.msg()
		return
	}
	app_state := cx.app_states[app_state_id] or {
		cx.errors << 'App state was released'
		return
	}
	initialize_pane(workspace_id, workspace.active_pane_id, window_id, mut cx)
	cx.workspace_runtime.workspace_event_observers[workspace_id] = true
	cx.emit(HostRequest{
		operation:    'workspace.subscribe_events'
		workspace_id: workspace_id
		window_id:    window_id
		data:         {
			'handler': 'on_workspace_event'
		}
	})
	if cx.platform != 'macos' {
		if workspace_app_state := cx.app_states[workspace.app_state_id] {
			initialize_file_watcher(workspace_app_state.fs_id, workspace_id, window_id, mut cx)
		} else {
			cx.errors << 'Workspace app state was released'
		}
	}
	if specs := window.gpu_specs {
		cx.logs << 'Using GPU: ${specs}'
		show_software_emulation_warning_if_needed(specs.clone(), workspace_id, window_id, mut cx)
		if crash_handler := cx.workspace_runtime.crash_handler_id {
			mut details := specs.details.clone()
			details['device_name'] = specs.device_name.clone()
			details['driver_name'] = specs.driver_name.clone()
			details['driver_info'] = specs.driver_info.clone()
			cx.emit(HostRequest{
				operation:  'crashes.set_gpu_info'
				subject_id: crash_handler
				data:       details
				flags:      {
					'is_software_emulated': specs.is_software_emulated
				}
			})
		}
	}
	initialize_status_bar(&app_state, workspace_id, window_id, mut cx)
	task := initialize_panels(workspace_id, window_id, mut cx)
	cx.workspace_runtime.panel_tasks[workspace_id] = task
	cx.emit(HostRequest{ operation: 'workspace.set_panels_task', workspace_id: workspace_id, window_id: window_id, subject_id: task.id })
	register_actions(app_state_id, workspace_id, window_id, mut cx)
	updated := cx.workspace(workspace_id) or { return }
	if !updated.has_active_modal {
		cx.emit(HostRequest{ operation: 'focus_handle.focus', subject_id: updated.focus_handle, workspace_id: workspace_id, window_id: window_id })
		mut focused_window := cx.window(window_id) or { return }
		focused_window.focused_handle = updated.focus_handle
		cx.windows[window_id] = focused_window
	}
}

pub fn on_workspace_event(workspace_id u64, event WorkspaceInitEvent, window_id u64, mut cx AppContext) {
	match event.kind {
		.pane_added { on_workspace_pane_added(workspace_id, event.pane_id, window_id, mut cx) }
		.open_bundled_file {
			on_workspace_open_bundled_file(workspace_id, event.text.clone(), event.title.clone(), event.language.clone(), window_id, mut cx)
		}
		.other {}
	}
}

pub fn on_workspace_pane_added(workspace_id u64, pane_id u64, window_id u64, mut cx AppContext) {
	if workspace_id !in cx.workspace_runtime.workspace_event_observers { return }
	initialize_pane(workspace_id, pane_id, window_id, mut cx)
}

pub fn on_workspace_open_bundled_file(workspace_id u64, text string, title string, language string, window_id u64, mut cx AppContext) {
	if workspace_id !in cx.workspace_runtime.workspace_event_observers { return }
	task := open_bundled_file(workspace_id, text, title, language, window_id, mut cx)
	cx.detach_task(task, 'opening a bundled file')
}

fn advance_workspace_lifecycle(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.workspace_runtime.telemetry_loops.keys() {
		reply := cx.take_reply(id) or { continue }
		pending := cx.workspace_runtime.telemetry_loops[id]
		cx.workspace_runtime.telemetry_loops.delete(id)
		progressed = true
		if !reply.ok { continue }
		window := cx.window(pending.window_id) or { continue }
		cx.emit(HostRequest{ operation: 'input_latency.report_input_latency_telemetry', window_id: window.id })
		cx.emit(HostRequest{ operation: 'input_latency.report_frame_duration_telemetry', window_id: window.id })
		next := cx.request(HostRequest{ operation: 'executor.timer', window_id: window.id, delay_ms: 300_000 })
		cx.workspace_runtime.telemetry_loops[next] = TelemetryPending{ window_id: window.id, request_id: next }
	}
	for id in cx.workspace_runtime.sidebar_tasks.keys() {
		reply := cx.take_reply(id) or { continue }
		pending := cx.workspace_runtime.sidebar_tasks[id]
		cx.workspace_runtime.sidebar_tasks.delete(id)
		progressed = true
		if !reply.ok { continue }
		window := cx.window(pending.window_id) or { continue }
		mut state := (cx.workspace_runtime.multi_workspaces[pending.multi_workspace_id] or { continue }).clone()
		if !state.alive { continue }
		sidebar := cx.alloc_id()
		state.sidebar_id = sidebar
		cx.workspace_runtime.multi_workspaces[state.id] = state.clone()
		cx.emit(HostRequest{ operation: 'sidebar.new', subject_id: sidebar, window_id: window.id, ids: [state.id] })
		cx.emit(HostRequest{ operation: 'multi_workspace.register_sidebar', subject_id: state.id, window_id: window.id, ids: [sidebar] })
	}
	for id in cx.workspace_runtime.leak_checks.keys() {
		reply := cx.take_reply(id) or { continue }
		pending := cx.workspace_runtime.leak_checks[id]
		cx.workspace_runtime.leak_checks.delete(id)
		progressed = true
		if !reply.ok { continue }
		for entity_id in [pending.watch.multi_workspace_id, pending.watch.workspace_id,
			pending.watch.project_id] {
			cx.emit(HostRequest{ operation: 'weak_entity.assert_released', subject_id: entity_id })
		}
	}
	return progressed
}

pub fn advance_workspace_tasks(mut cx AppContext) bool {
	mut progressed := advance_window_options(mut cx)
	progressed = advance_global_actions(mut cx) || progressed
	progressed = advance_file_watchers(mut cx) || progressed
	progressed = advance_workspace_prompts(mut cx) || progressed
	progressed = advance_ai_panels(mut cx) || progressed
	progressed = advance_panel_joins(mut cx) || progressed
	progressed = advance_workspace_lifecycle(mut cx) || progressed
	return progressed
}
