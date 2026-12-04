// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync.arc

struct MetadataEntry {
	id    u64
	value ServerMetadata
}

fn status_presentation(info &ServerInfo) (Color, string) {
	if info.binary_status.len > 0 {
		match info.binary_status[0].status.kind {
			.idle {}
			.checking_for_update, .downloading, .starting { return .modified, 'Starting…' }
			.stopping, .stopped { return .disabled, 'Stopped' }
			.failed { return .error, 'Error' }
		}
	}
	if info.has_health {
		match info.health {
			.ok { return .success, 'Running' }
			.warning { return .warning, 'Warning' }
			.error { return .error, 'Error' }
		}
	}
	return .success, 'Running'
}

pub fn (state &LanguageServerState) fill_menu(mut result Menu, owner &arc.Arc[StateCell], host &Host) {
	logs := host.global_log_store() or { return }
	defer { drop_owned(logs) }
	mut restricted := false
	mut path_style := PathStyle.posix
	if workspace := state.workspace.upgrade() {
		snapshot := host.workspace_snapshot(workspace.get())
		restricted = snapshot.restricted
		path_style = snapshot.path_style

		drop_owned(workspace)
	} else {
		path_style = host.local_path_style()
	}
	if restricted {
		result.entries << MenuEntry{
			kind:            .restricted
			label:           'Project is in Restricted Mode'
			secondary_label: "Language Servers can't run until you trust this project."
			icon:            'Warning'
			color:           .warning
			action:          MenuAction{ kind: .toggle_security }
		}
	}
	mut all_metadata := []MetadataEntry{}
	if store := state.lsp_store.upgrade() {
		statuses := host.language_server_statuses(store.get())
		for status in statuses {
			mut binary_path := OptionalText{}
			if status.binary.len > 0 {
				binary_path = some_text(tooltip_for_server_binary(&status.binary[0], path_style, host))
			}
			all_metadata << MetadataEntry{
				id:    status.id
				value: ServerMetadata{
					server_version:      status.server_readable_version.clone()
					binary_display_path: binary_path
					process_id:          status.process_id
				}
			}
		}

		drop_owned(store)
	}
	mut first_button := false
	for item in state.items {
		if item.kind == .toggle_servers_button {
			if !first_button {
				result.entries << MenuEntry{ kind: .separator }
				first_button = true
			}
			result.entries << MenuEntry{
				kind:   .entry
				label:  if item.restart { 'Restart All Servers' } else { 'Stop All Servers' }
				action: MenuAction{
					kind:  if item.restart {
						MenuActionKind.restart_all
					} else {
						MenuActionKind.stop_all
					}
					state: [owner.clone()]
				}
			}
			continue
		} else if item.kind == .header {
			if item.separator { result.entries << MenuEntry{ kind: .separator } }
			if item.header.present {
				result.entries << MenuEntry{ kind: .header, label: item.header.text.clone() }
			}
			continue
		}
		info := item.server_info() or { continue }
		selector := info.server_selector()
		mut is_remote := false
		if store := state.lsp_store.upgrade() {
			is_remote = host.store_is_remote(store.get())
			drop_owned(store)
		}
		mut has_logs := is_remote
		if !has_logs {
			if workspace := state.workspace.upgrade() {
				has_logs = host.has_server_logs(logs.get(), &selector, workspace.get(), &state.lsp_store)

				drop_owned(workspace)
			}
		}
		color, label := status_presentation(&info)
		mut message := info.message.clone()
		if !message.present && info.binary_status.len > 0 {
			message = info.binary_status[0].message.clone()
		}
		mut metadata := ServerMetadata{}
		for entry in all_metadata {
			if entry.id == info.id {
				metadata = entry.value.clone()
				break
			}
		}
		result.entries << MenuEntry{
			kind:    .server_submenu
			label:   info.name.clone()
			icon:    'Circle'
			color:   color
			submenu: [ServerSubmenu{
				workspace:            state.workspace.clone()
				lsp_store:            state.lsp_store.clone()
				state:                owner.downgrade()
				logs:                 logs.clone()
				process_memory_cache: state.process_memory_cache.clone()
				info:                 info
				metadata:             metadata
				has_logs:             has_logs
				status_color:         color
				status_label:         label
				message:              message
			}]
		}
	}
}

pub fn (submenu &ServerSubmenu) build(mut result Menu) {
	if submenu.message.present {
		result.entries << MenuEntry{
			kind:   .entry
			label:  'View Message'
			action: MenuAction{
				kind:        .view_message
				workspace:   [submenu.workspace.clone()]
				server_name: submenu.info.name.clone()
				message:     submenu.message.clone()
			}
		}
	}
	if submenu.has_logs {
		result.entries << MenuEntry{
			kind:   .entry
			label:  'View Logs'
			action: MenuAction{
				kind:      .view_logs
				logs:      [submenu.logs.clone()]
				workspace: [submenu.workspace.clone()]
				server_id: submenu.info.id
			}
		}
	}
	result.entries << MenuEntry{
		kind:   .entry
		label:  'Restart Server'
		action: MenuAction{
			kind:        .restart_server
			workspace:   [submenu.workspace.clone()]
			lsp_store:   [submenu.lsp_store.clone()]
			weak_state:  [submenu.state.clone()]
			server_name: submenu.info.name.clone()
		}
	}
	if submenu.info.can_stop() {
		result.entries << MenuEntry{
			kind:   .entry
			label:  'Stop Server'
			action: MenuAction{
				kind:      .stop_server
				lsp_store: [submenu.lsp_store.clone()]
				server_id: submenu.info.id
			}
		}
	}
	result.entries << MenuEntry{ kind: .separator }
	result.entries << MenuEntry{
		kind:     .metadata
		metadata: [MetadataRow{
			process_memory_cache: submenu.process_memory_cache.clone()
			server_metadata:      submenu.metadata.clone()
			server_message:       submenu.message.clone()
			status_color:         submenu.status_color
			status_label:         submenu.status_label.clone()
		}]
	}
}

pub fn (row &MetadataRow) render(host &Host) MetadataRenderPlan {
	mut memory_label := OptionalText{}
	if pid := row.server_metadata.process_id {
		cache := row.process_memory_cache.get()
		memory := cache.memory_usage(pid, host)
		memory_label = some_text(if memory >= 1024 * 1024 * 1024 {
			'${f64(memory) / (1024.0 * 1024.0 * 1024.0):.1f} GB'
		} else {
			'${f64(memory) / (1024.0 * 1024.0):.1f} MB'
		})
	}
	mut version_label := OptionalText{}
	if row.server_metadata.server_version.present {
		version_label = some_text('v${row.server_metadata.server_version.text}')
	}
	return MetadataRenderPlan{
		width_px:       if row.server_message.present { ?f32(240) } else { none }
		status_color:   row.status_color
		status_label:   row.status_label.clone()
		version_label:  version_label
		memory_label:   memory_label
		server_message: row.server_message.clone()
		tooltip:        row.server_metadata.binary_display_path.clone()
	}
}

pub fn (action &MenuAction) execute(window &Window, host &Host) {
	match action.kind {
		.none {}
		.toggle_security { host.dispatch_toggle_security(window) }
		.restart_all, .stop_all {
			if action.state.len == 0 { return }
			state := action.state[0].get()
			store_weak := state.store_weak()
			if store := store_weak.upgrade() {
				if action.kind == .restart_all {
					host.restart_all_servers(store.get())
				} else {
					host.stop_all_servers(store.get())
				}

				drop_owned(store)
			}
		}
		.view_message {
			if action.workspace.len == 0 { return }
			workspace := action.workspace[0].upgrade() or { return }
			defer { drop_owned(workspace) }
			task := host.create_buffer(workspace.get())
			host.spawn_message(MessageJob{
				create_buffer_task: task
				workspace:          action.workspace[0].clone()
				window:             *window
				server_name:        action.server_name.clone()
				message:            action.message.text.clone()
			})
		}
		.view_logs {
			if action.logs.len == 0 || action.workspace.len == 0 { return }
			host.open_logs(action.logs[0].get(), action.workspace[0].clone(), LanguageServerSelector{ kind: .id, id: action.server_id }, window)
		}
		.restart_server { action.restart_server(host) }
		.stop_server {
			if action.lsp_store.len == 0 { return }
			if store := action.lsp_store[0].upgrade() {
				task := host.stop_servers(store.get(), []arc.Arc[lspbutton.Resource]{}, [LanguageServerSelector{ kind: .id, id: action.server_id }])
				host.detach_and_log_error(task)

				drop_owned(store)
			}
		}
	}
}

pub fn (job &MessageJob) run(host &Host) ! {
	buffer := host.await_buffer(&job.create_buffer_task)!
	text := 'Language server ${job.server_name}:\n\n${job.message}'
	host.buffer_insert(buffer.get(), 0, &text)
	host.buffer_set_read_only(buffer.get())
	workspace := job.workspace.upgrade() or { return error('lspbutton: workspace released before message completion') }
	defer { drop_owned(workspace) }
	editor := host.editor_for_buffer(buffer, &job.window)
	host.editor_set_read_only(editor.get(), true)
	host.add_item_to_active_pane(workspace.get(), editor, &job.window, true)!
}

fn (action &MenuAction) restart_server(host &Host) {
	if action.workspace.len == 0 || action.weak_state.len == 0 || action.lsp_store.len == 0 {
		return
	}
	workspace := action.workspace[0].upgrade() or { return }
	defer { drop_owned(workspace) }
	project := host.workspace_project(workspace.get())
	defer { drop_owned(project) }
	path_style := host.project_path_style(project.get())
	buffer_store := host.project_buffer_store(project.get())
	defer { drop_owned(buffer_store) }
	mut buffers := []arc.Arc[lspbutton.Resource]{}
	if state_owner := action.weak_state[0].upgrade() {
		state := state_owner.get()
		{
			locked_state := state.borrow_mut()
			buffers = buffers_for_restart(locked_state.data, &action.server_name, project.get(), buffer_store.get(), path_style, host)

			drop_owned(locked_state)
		}

		drop_owned(state_owner)
	}
	if buffers.len > 0 {
		if store := action.lsp_store[0].upgrade() {
			host.restart_servers(store.get(), buffers, [LanguageServerSelector{ kind: .name, name: action.server_name.clone() }])

			drop_owned(store)
		}
	}
}

fn buffers_for_restart(state &LanguageServerState, server_name &string, project &Resource, buffer_store &Resource, path_style PathStyle, host &Host) []arc.Arc[lspbutton.Resource] {
	mut matched := []arc.Arc[lspbutton.Resource]{}
	for entry in state.language_servers.servers_per_buffer_abs_path {
		// Check if this server is associated with this path.
		mut has_server := false
		for server in entry.value.servers {
			if server.name.present && server.name.text == *server_name {
				has_server = true
				break
			}
		}
		if !has_server { continue }
		if buffer := resolve_path_buffer(&entry, project, buffer_store, path_style, host) {
			matched << buffer
		}
	}
	if matched.len > 0 { return matched }
	mut fallback := []arc.Arc[lspbutton.Resource]{}
	for entry in state.language_servers.servers_per_buffer_abs_path {
		if buffer := resolve_path_buffer(&entry, project, buffer_store, path_style, host) {
			fallback << buffer
		}
	}
	return fallback
}

fn resolve_path_buffer(entry &PathServersEntry, project &Resource, buffer_store &Resource, path_style PathStyle, host &Host) ?arc.Arc[lspbutton.Resource] {
	if entry.value.worktree.len == 0 { return none }
	worktree := entry.value.worktree[0].upgrade() or { return none }
	defer { drop_owned(worktree) }
	snapshot := host.worktree_snapshot(worktree.get())
	stripped := host.strip_path_prefix(&entry.path, &snapshot.abs_path, path_style)
	if !stripped.present { return none }
	relative := host.relative_path(&stripped.text, path_style) or {
		message := err.msg()
		host.log_error(&message)
		return none
	}
	entry_id := host.worktree_entry_for_path(worktree.get(), &relative) or { return none }
	path := host.project_path_for_entry(project, entry_id) or { return none }
	return host.buffer_for_path(buffer_store, &path)
}

pub fn (factory &MenuFactory) build() arc.Arc[Menu] { return factory.menu.clone() }
