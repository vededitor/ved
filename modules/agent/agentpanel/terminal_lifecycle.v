// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// Rust AgentPanel::new_terminal, agent_panel.rs:2101.
pub fn (mut panel AgentPanel) new_terminal(workspace ?PanelWorkspace, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	if !panel.supports_terminal(cx) { return }
	panel.set_last_created_entry_kind_from_user_action(.terminal, mut cx)
	directory := panel.terminal_working_directory(workspace, cx)
	panel.spawn_terminal(string(new_terminal_id()), directory, none, none, none, true, true, true, source, mut window, mut cx)
}

pub fn (panel &AgentPanel) terminal_working_directory(workspace ?PanelWorkspace, cx &PanelContext) ?string {
	if supplied := workspace {
		return supplied.default_terminal_working_directory
	}
	return panel.default_terminal_working_directory(cx)
}

pub fn (panel &AgentPanel) supports_terminal(cx &PanelContext) bool {
	return panel.has_open_project(cx) && panel.project.supports_terminal
}

pub fn (panel &AgentPanel) should_create_terminal_for_new_entry(cx &PanelContext) bool {
	return panel.last_created_entry_kind == .terminal && panel.project.supports_terminal
}

pub fn (mut panel AgentPanel) set_last_created_entry_kind_from_user_action(entry_kind AgentPanelEntryKind, mut cx PanelContext) {
	if panel.last_created_entry_kind != entry_kind {
		panel.last_created_entry_kind = entry_kind
		panel.serialize(mut cx)
	}
	write_global_last_created_entry_kind(entry_kind, mut cx)
}

// Rust AgentPanel::spawn_terminal, agent_panel.rs:2166.
pub fn (mut panel AgentPanel) spawn_terminal(terminal_id string, working_directory ?string, custom_title ?string, initial_title ?string, created_at ?i64, select_terminal bool, focus bool, run_init_command bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) u64 {
	// The spawn is async, so the panel keeps its current base view until
	// the terminal lands. Marking the spawn as pending stops
	// `ensure_thread_initialized` from treating a still-uninitialized panel
	// as empty and spawning a second, "initial" terminal on activation.
	panel.pending_terminal_spawn = terminal_id.clone()
	init_command := terminal_init_command(run_init_command, cx)
	task_id := panel.create_terminal_shell(working_directory, mut cx)
	panel.terminal_state.pending_spawns[task_id] = TerminalSpawnRequest{
		task_id:           task_id
		terminal_id:       terminal_id.clone()
		working_directory: working_directory
		custom_title:      custom_title
		initial_title:     initial_title
		created_at:        created_at
		select_terminal:   select_terminal
		focus:             focus
		source:            source
		init_command:      init_command
		workspace:         panel.workspace.clone()
		workspace_id:      panel.workspace_id
		project_id:        panel.project.id.clone()
	}
	return task_id
}

// Rust AgentPanel::create_terminal_shell, agent_panel.rs:2238. Test gates are
// intentionally excluded along with the upstream test-only implementations.
pub fn (mut panel AgentPanel) create_terminal_shell(working_directory ?string, mut cx PanelContext) u64 {
	task_id := cx.allocate_task_id()
	cx.terminal_host.shell_requests << TerminalShellRequest{
		task_id:           task_id
		working_directory: working_directory
		project_id:        panel.project.id.clone()
	}
	return task_id
}

// Both branches of the spawn future are resumed here after the project host
// completes shell creation. Each continuation owns its captured metadata.
pub fn (mut panel AgentPanel) complete_terminal_spawn(task_id u64, completion TerminalShellCompletion, mut window conversation.Window, mut cx PanelContext) {
	request := panel.terminal_state.pending_spawns[task_id] or { return }
	panel.terminal_state.pending_spawns.delete(task_id)
	if error_message := completion.error_message {
		cx.log_error('failed to spawn agent panel terminal: ${error_message}')
		workspace_available := if workspace := cx.workspaces[request.workspace] {
			workspace.available
		} else {
			false
		}
		if workspace_available {
			cx.effect(conversation.HostEffect{
				kind:    'workspace_show_error'
				payload: {
					'workspace': request.workspace.clone()
					'error':     error_message.clone()
				}
			})
		} else {
			cx.log_error('failed to show terminal error: workspace released')
		}
		if !cx.terminal_host.panel_alive || (cx.root.closed_panels[panel.id] or { false }) {
			cx.log_error('failed to clear terminal spawn: panel released')
			return
		}
		if pending := panel.pending_terminal_spawn {
			if pending == request.terminal_id {
				panel.pending_terminal_spawn = none
				cx.notify()
			}
		}
		return
	}
	if !cx.terminal_host.panel_alive || (cx.root.closed_panels[panel.id] or { false }) {
		cx.log_error('failed to complete terminal spawn: panel released')
		return
	}
	view := &TerminalView{
		id:                     'terminal-view-${task_id}'
		focus_handle:           'terminal-focus-${task_id}'
		terminal:               completion.terminal
		show_workspace_actions: false
		workspace:              request.workspace.clone()
		workspace_id:           request.workspace_id
		project_id:             request.project_id.clone()
	}
	cx.terminal_host.terminal_entities[completion.terminal.id.clone()] = completion.terminal
	cx.terminal_host.terminal_views[view.id.clone()] = view
	cx.effect(conversation.HostEffect{
		kind:    'create_terminal_view'
		payload: {
			'view':                   view.id.clone()
			'terminal':               completion.terminal.id.clone()
			'workspace':              request.workspace.clone()
			'project':                request.project_id.clone()
			'show_workspace_actions': 'false'
		}
	})
	panel.insert_terminal(request.terminal_id.clone(), view, request.working_directory, request.custom_title, request.initial_title, request.created_at, request.select_terminal, request.focus, request.source, mut window, mut cx)
	write_terminal_init_command(completion.terminal, request.init_command, mut cx)
}

// Rust AgentPanel::insert_terminal, agent_panel.rs:2322.
pub fn (mut panel AgentPanel) insert_terminal(terminal_id string, terminal_view &TerminalView, working_directory ?string, custom_title ?string, initial_title ?string, created_at ?i64, select_terminal bool, focus bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	cx.terminal_host.terminal_views[terminal_view.id.clone()] = terminal_view
	cx.terminal_host.terminal_entities[terminal_view.terminal.id.clone()] = terminal_view.terminal
	if custom := custom_title {
		mut view := cx.terminal_host.terminal_views[terminal_view.id] or { return }
		view.custom_title = custom.clone()
		cx.effect(conversation.HostEffect{
			kind:    'terminal_set_custom_title'
			payload: {
				'view':  view.id.clone()
				'title': custom.clone()
			}
		})
	}
	view_subscription := cx.allocate_task_id()
	terminal_subscription := cx.allocate_task_id()
	cx.effect(conversation.HostEffect{
		kind:    'subscribe_terminal_view'
		payload: {
			'subscription': view_subscription.str()
			'terminal_id':  terminal_id.clone()
			'view':         terminal_view.id.clone()
		}
	})
	// Listen on the underlying `Terminal` entity for shell-driven metadata
	// changes and bell.
	cx.effect(conversation.HostEffect{
		kind:    'subscribe_terminal'
		payload: {
			'subscription': terminal_subscription.str()
			'terminal_id':  terminal_id.clone()
			'entity':       terminal_view.terminal.id.clone()
		}
	})
	last_title := initial_title or { '' }
	mut terminal := &AgentTerminal{
		view:                      terminal_view
		last_known_title:          last_title.clone()
		last_known_terminal_title: last_title.clone()
		working_directory:         working_directory
		created_at:                created_at or { cx.terminal_host.now }
		subscriptions:             [view_subscription, terminal_subscription]
		source:                    source
	}
	if pending := panel.pending_terminal_spawn {
		if pending == terminal_id { panel.pending_terminal_spawn = none }
	}
	terminal.refresh_metadata(mut cx)
	terminal.report_started_terminal_program(terminal_id.clone(), source, mut cx)
	panel.terminals[terminal_id.clone()] = terminal
	panel.persist_terminal_metadata(terminal_id.clone(), mut cx)
	panel.emit_terminal_thread_started(terminal_id.clone(), source, mut cx)
	if select_terminal {
		panel.set_base_view(BaseView{ kind: .terminal, terminal_id: terminal_id.clone() }, focus, mut window, mut cx)
	}
	cx.emit(AgentPanelEvent{ kind: .entry_changed })
	cx.notify()
}

// The source's ItemEvent subscription callback.
pub fn (mut panel AgentPanel) handle_terminal_item_event(terminal_id string, event TerminalItemEvent, mut cx PanelContext) {
	match event {
		.update_tab, .update_breadcrumbs { panel.refresh_terminal_metadata(terminal_id, mut cx) }
		.close_item, .edit {}
	}
}

// The source's underlying TerminalEvent subscription callback.
pub fn (mut panel AgentPanel) handle_terminal_event(terminal_id string, event TerminalEvent, mut window conversation.Window, mut cx PanelContext) {
	terminal := panel.terminals[terminal_id] or { return }
	match event {
		.title_changed, .wakeup, .breadcrumbs_changed {
			panel.refresh_terminal_metadata(terminal_id.clone(), mut cx)
			panel.report_terminal_program(terminal_id.clone(), terminal.source, mut cx)
		}
		.bell { panel.mark_terminal_notification(terminal_id, mut window, mut cx) }
		.close_terminal { panel.request_close_terminal_from_terminal_event(terminal_id, mut cx) }
		.blink_changed, .output_replaced, .selections_changed, .new_navigation_target, .open {}
	}
}

pub fn (mut panel AgentPanel) activate_terminal(terminal_id string, focus bool, mut window conversation.Window, mut cx PanelContext) {
	mut terminal := panel.terminals[terminal_id] or { return }
	had_notification := terminal.has_notification
	terminal.has_notification = false
	if had_notification { panel.dismiss_terminal_notifications(terminal_id.clone(), mut cx) }
	panel.set_base_view(BaseView{ kind: .terminal, terminal_id: terminal_id.clone() }, focus, mut window, mut cx)
	if had_notification {
		cx.emit(AgentPanelEvent{ kind: .entry_changed })
		cx.notify()
	}
}

pub fn (mut panel AgentPanel) close_terminal(terminal_id string, mut window conversation.Window, mut cx PanelContext) {
	panel.close_terminal_internal(terminal_id, true, mut window, mut cx)
}

pub fn (mut panel AgentPanel) close_terminal_without_activating_draft(terminal_id string, mut window conversation.Window, mut cx PanelContext) {
	panel.close_terminal_internal(terminal_id, false, mut window, mut cx)
}

pub fn (mut panel AgentPanel) close_terminal_internal(terminal_id string, activate_draft bool, mut window conversation.Window, mut cx PanelContext) {
	active := panel.active_terminal_id() or { '' }
	was_active := active == terminal_id
	if pending := panel.pending_terminal_spawn {
		if pending == terminal_id { panel.pending_terminal_spawn = none }
	}
	panel.dismiss_terminal_notifications(terminal_id.clone(), mut cx)
	removed := panel.terminals[terminal_id] or { return }
	panel.terminals.delete(terminal_id)
	// Dropping AgentTerminal releases its subscription guards and view handle.
	for subscription in removed.subscriptions {
		cx.effect(conversation.HostEffect{ kind: 'unsubscribe', payload: {
			'subscription': subscription.str()
		} })
	}
	if subscription := removed.title_editor_subscription {
		cx.effect(conversation.HostEffect{ kind: 'unsubscribe', payload: {
			'subscription': subscription.str()
		} })
	}
	cx.effect(conversation.HostEffect{ kind: 'release_terminal_view_handle', payload: {
		'view': removed.view.id.clone()
	} })
	if cx.terminal_host.metadata_store_available {
		cx.root.terminal_metadata.delete(terminal_id.clone())
		cx.terminal_host.metadata_requests << TerminalMetadataRequest{ kind: .delete, terminal_id: terminal_id.clone() }
	}
	if was_active {
		panel.base_view = BaseView{ kind: .uninitialized }
		panel.refresh_base_view_subscriptions(mut window, mut cx)
		if activate_draft { panel.activate_draft(false, .agent_panel, mut window, mut cx) }
	}
	cx.emit(AgentPanelEvent{ kind: .entry_changed })
	cx.notify()
}

pub fn (panel &AgentPanel) request_close_terminal_from_terminal_event(terminal_id string, mut cx PanelContext) {
	if metadata := panel.terminal_metadata(terminal_id, cx) {
		cx.emit(AgentPanelEvent{ kind: .terminal_close_requested, terminal_metadata: metadata })
	}
}

pub fn (panel &AgentPanel) emit_terminal_thread_started(terminal_id string, source AgentThreadSource, mut cx PanelContext) {
	cx.effect(conversation.HostEffect{
		kind:    'telemetry'
		payload: {
			'event':           'Agent Thread Started'
			'agent':           terminal_agent_telemetry_id
			'terminal_id':     terminal_id
			'source':          source.as_str()
			'side':            cx.conv.ui.settings.sidebar_side.clone()
			'thread_location': 'current_worktree'
		}
	})
}

pub fn (mut panel AgentPanel) refresh_terminal_metadata(terminal_id string, mut cx PanelContext) {
	if mut terminal := panel.terminals[terminal_id] {
		if terminal.refresh_metadata(mut cx) {
			panel.persist_terminal_metadata(terminal_id.clone(), mut cx)
			cx.emit(AgentPanelEvent{ kind: .entry_changed })
			cx.notify()
		}
	}
}

pub fn (mut panel AgentPanel) report_terminal_program(terminal_id string, source AgentThreadSource, mut cx PanelContext) {
	if mut terminal := panel.terminals[terminal_id] {
		terminal.report_started_terminal_program(terminal_id.clone(), source, mut cx)
	}
}

pub fn (panel &AgentPanel) persist_all_terminal_metadata(mut cx PanelContext) {
	for terminal_id in panel.terminals.keys() {
		panel.persist_terminal_metadata(terminal_id, mut cx)
	}
}

pub fn (panel &AgentPanel) persist_terminal_metadata(terminal_id string, mut cx PanelContext) {
	if !cx.terminal_host.metadata_store_available { return }
	metadata := panel.terminal_metadata(terminal_id.clone(), cx) or { return }
	cx.root.terminal_metadata[terminal_id.clone()] = metadata.clone()
	cx.terminal_host.metadata_requests << TerminalMetadataRequest{
		kind:        .save
		terminal_id: terminal_id.clone()
		metadata:    metadata
	}
}

pub fn (panel &AgentPanel) terminal_metadata(terminal_id string, cx &PanelContext) ?TerminalThreadMetadata {
	terminal := panel.terminals[terminal_id] or { return none }
	return TerminalThreadMetadata{
		terminal_id:         terminal_id.clone()
		title:               terminal.terminal_title(cx)
		custom_title:        terminal.custom_title(cx)
		created_at:          terminal.created_at
		worktree_paths:      panel.project.worktree_paths.clone()
		main_worktree_paths: panel.project.main_worktree_paths.clone()
		remote_connection:   panel.project.remote_connection
		working_directory:   terminal.working_directory
	}
}

pub fn (mut panel AgentPanel) restore_terminal(metadata TerminalThreadMetadata, focus bool, source AgentThreadSource, workspace ?PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	if panel.has_terminal(metadata.terminal_id.clone()) {
		panel.activate_terminal(metadata.terminal_id.clone(), focus, mut window, mut cx)
		return
	}
	if !panel.supports_terminal(cx) { return }
	directory := panel.terminal_restore_working_directory(metadata, workspace, cx)
	initial_title := terminal_restore_initial_title(metadata)
	panel.spawn_terminal(metadata.terminal_id.clone(), directory, metadata.custom_title, initial_title, metadata.created_at, true, focus, true, source, mut window, mut cx)
}

pub fn (mut panel AgentPanel) restore_terminal_for_panel_load(metadata TerminalThreadMetadata, focus bool, source AgentThreadSource, workspace ?PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	panel.restore_terminal(metadata, focus, source, workspace, mut window, mut cx)
}

pub fn (panel &AgentPanel) terminal_restore_working_directory(metadata &TerminalThreadMetadata, workspace ?PanelWorkspace, cx &PanelContext) ?string {
	if directory := metadata.working_directory { return directory.clone() }
	if supplied := workspace { return supplied.default_terminal_working_directory }
	return panel.default_terminal_working_directory(cx)
}

pub fn terminal_restore_initial_title(metadata &TerminalThreadMetadata) ?string {
	if metadata.title != '' { return metadata.title.clone() }
	return none
}

pub fn (panel &AgentPanel) default_terminal_working_directory(cx &PanelContext) ?string {
	// Reuse the workspace-based helper so behavior matches the regular
	// terminal panel (e.g. `WorkingDirectory::FirstProjectDirectory` falling
	// back to a file's parent directory when the worktree root is a file).
	workspace := cx.workspaces[panel.workspace] or { return none }
	if !workspace.available { return none }
	return workspace.default_terminal_working_directory
}

pub fn (panel &AgentPanel) has_open_project(cx &PanelContext) bool {
	return panel.project.visible_worktrees.len > 0
}

pub fn (panel &AgentPanel) active_terminal_id() ?string {
	if panel.base_view.kind == .terminal { return panel.base_view.terminal_id.clone() }
	return none
}

pub fn (panel &AgentPanel) has_terminal(terminal_id string) bool {
	return terminal_id in panel.terminals
}

pub fn (panel &AgentPanel) terminals(cx &PanelContext) []AgentPanelTerminalInfo {
	mut result := []AgentPanelTerminalInfo{cap: panel.terminals.len}
	for terminal_id, terminal in panel.terminals {
		result << AgentPanelTerminalInfo{
			id:                terminal_id.clone()
			title:             terminal.title(cx)
			created_at:        terminal.created_at
			has_notification:  terminal.has_notification
			custom_title:      terminal.custom_title(cx)
			working_directory: terminal.working_directory
		}
	}
	return result
}
