// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync.arc

pub fn new_lsp_button(workspace &arc.Arc[lspbutton.Resource], owner arc.Arc[lspbutton.Resource], popover_menu_handle arc.Arc[lspbutton.Resource], window &Window, host &Host) LspButton {
	settings_subscription := host.observe_settings(window)
	store := host.workspace_lsp_store(workspace.get())
	defer { drop_owned(store) }
	mut servers := LanguageServers{}
	statuses := host.language_server_statuses(store.get())
	for status in statuses {
		servers.update_binary_status(BinaryStatus{}, &OptionalText{}, status.name.clone())
	}
	store_subscription := host.subscribe_store(store.get(), window)
	has_binary_statuses := servers.binary_statuses.len > 0
	state := new_state_cell(LanguageServerState{
		workspace:            workspace.downgrade()
		lsp_store:            store.downgrade()
		language_servers:     servers
		process_memory_cache: new_process_memory_cell(new_process_memory_cache(host))
	})
	mut button := LspButton{
		owner:               owner
		server_state:        state
		popover_menu_handle: popover_menu_handle
		subscriptions:       [settings_subscription, store_subscription]
	}
	if host.workspace_snapshot(workspace.get()).restricted || has_binary_statuses {
		button.refresh_lsp_menu(true, window, host)
	}
	return button
}

pub fn (mut button LspButton) on_settings_changed(window &Window, host &Host) {
	if host.settings_button_enabled() {
		if button.lsp_menu.len == 0 { button.refresh_lsp_menu(true, window, host) }
	} else if button.lsp_menu.len > 0 {
		button.lsp_menu = []arc.Arc[Menu]{}
		host.notify()
	}
}

pub fn (mut button LspButton) on_lsp_store_event(event &LspStoreEvent, window &Window, host &Host) {
	if button.lsp_menu.len == 0 { return }
	state := button.server_state.get()
	mut updated := false
	// TODO `LspStore` is global and reports status from all language servers, even from the other windows.
	match event.kind {
		.binary {
			if !event.name.present { return }
			kind := host.decode_binary_status(event.proto_status) or { return }
			if kind == .failed && !event.message.present { return }
			status := BinaryStatus{
				kind:  kind
				error: if kind == .failed {
					event.message.clone()
				} else {
					OptionalText{}
				}
			}
			{
				mut locked_state := state.borrow_mut()
				locked_state.data.language_servers.update_binary_status(status, &event.message, event.name.text.clone())

				drop_owned(locked_state)
			}
			updated = true
		}
		.health {
			health := host.decode_health(event.proto_status) or { return }
			{
				mut locked_state := state.borrow_mut()
				locked_state.data.language_servers.update_server_health(event.server_id, health, &event.message, &event.name)

				drop_owned(locked_state)
			}
			updated = true
		}
		.registered_for_buffer {
			{
				mut locked_state := state.borrow_mut()
				register_server_for_buffer(mut locked_state.data, event, host)

				drop_owned(locked_state)
			}
			updated = true
		}
		.removed {
			{
				mut locked_state := state.borrow_mut()
				locked_state.data.language_servers.remove_server(event.server_id)

				drop_owned(locked_state)
			}
			updated = true
		}
		.other {}
	}
	if updated { button.refresh_lsp_menu(false, window, host) }
}

fn register_server_for_buffer(mut state LanguageServerState, event &LspStoreEvent, host &Host) {
	workspace := state.workspace.upgrade() or { return }
	defer { drop_owned(workspace) }
	mut worktrees := []arc.Weak[lspbutton.Resource]{}
	if worktree := host.find_worktree(workspace.get(), &event.buffer_abs_path) {
		worktrees << worktree.downgrade()
		drop_owned(worktree)
	}
	mut index := state.language_servers.path_index(&event.buffer_abs_path) or { -1 }
	if index < 0 {
		index = state.language_servers.servers_per_buffer_abs_path.len
		state.language_servers.servers_per_buffer_abs_path << PathServersEntry{ path: event.buffer_abs_path.clone(), value: ServersForPath{ worktree: worktrees.clone() } }
	}
	mut replaced := false
	for i, server in state.language_servers.servers_per_buffer_abs_path[index].value.servers {
		if server.id == event.server_id {
			state.language_servers.servers_per_buffer_abs_path[index].value.servers[i] = NamedServer{ id: event.server_id, name: event.name.clone() }
			replaced = true
			break
		}
	}
	if !replaced {
		state.language_servers.servers_per_buffer_abs_path[index].value.servers << NamedServer{ id: event.server_id, name: event.name.clone() }
	}
	if worktrees.len > 0 {
		state.language_servers.servers_per_buffer_abs_path[index].value.worktree = worktrees
	}
}

pub fn (mut button LspButton) refresh_lsp_menu(create_if_empty bool, window &Window, host &Host) {
	if create_if_empty || button.lsp_menu.len > 0 {
		button.refresh_generation++
		task := host.schedule_refresh(RefreshJob{
			state:      button.server_state.clone()
			button:     button.owner.downgrade()
			generation: button.refresh_generation
			window:     *window
		})
		button.lsp_menu_refresh = [task]
	}
}

// The native scheduler calls this continuation after the 30ms timer, borrowing
// its live LspButton entity. The generation is the cancellation token of Task.
pub fn (job &RefreshJob) complete(mut button LspButton, host &Host) {
	live_button := job.button.upgrade() or { return }
	defer { drop_owned(live_button) }
	if !arc.ptr_eq(&live_button, &button.owner) || job.generation != button.refresh_generation {
		return
	}
	button.regenerate_items(host)
	state := job.state.get()
	mut prepared := Menu{}
	{
		locked_state := state.borrow_mut()
		locked_state.data.fill_menu(mut prepared, &job.state, host)

		drop_owned(locked_state)
	}
	menu := arc.new(prepared)
	button.lsp_menu = [menu.clone()]
	host.refresh_popover(button.popover_menu_handle.get(), &job.window, MenuFactory{ menu: menu })
	host.notify()
}

pub fn (mut button LspButton) set_active_pane_item(item &PaneItem, window &Window, host &Host) {
	state := button.server_state.get()
	if host.settings_button_enabled() && item.editor.len > 0 {
		editor := &item.editor[0]
		mut same_editor := false
		{
			locked_state := state.borrow_mut()
			if locked_state.data.active_editor.len > 0 {
				if previous := locked_state.data.active_editor[0].editor.upgrade() {
					same_editor = arc.ptr_eq(&previous, editor)

					drop_owned(previous)
				}
			}

			drop_owned(locked_state)
		}
		if !same_editor {
			mut buffer_ids := map[u64]bool{}
			for id in host.editor_excerpt_buffer_ids(editor.get()) { buffer_ids[id] = true }
			subscription := host.subscribe_editor(editor.get(), window)
			{
				mut locked_state := state.borrow_mut()
				locked_state.data.active_editor = [ActiveEditor{ editor: editor.downgrade(), subscription: subscription, editor_buffers: buffer_ids }]

				drop_owned(locked_state)
			}
			button.refresh_lsp_menu(true, window, host)
		}
	} else {
		mut had_editor := false
		{
			mut locked_state := state.borrow_mut()
			had_editor = locked_state.data.active_editor.len > 0
			if had_editor { locked_state.data.active_editor = []ActiveEditor{} }

			drop_owned(locked_state)
		}
		if had_editor { button.refresh_lsp_menu(false, window, host) }
	}
}

pub fn (mut button LspButton) on_editor_event(event &EditorEvent, window &Window, host &Host) {
	state := button.server_state.get()
	mut updated := false
	{
		mut locked_state := state.borrow_mut()
		if locked_state.data.active_editor.len > 0 {
			match event.kind {
				.buffer_ranges_updated {
					updated = event.buffer_id !in locked_state.data.active_editor[0].editor_buffers
					locked_state.data.active_editor[0].editor_buffers[event.buffer_id] = true
				}
				.buffers_removed {
					for id in event.removed_buffer_ids {
						if id in locked_state.data.active_editor[0].editor_buffers {
							updated = true
							locked_state.data.active_editor[0].editor_buffers.delete(id)
						}
					}
				}
				.other {}
			}
		}

		drop_owned(locked_state)
	}
	if updated { button.refresh_lsp_menu(false, window, host) }
}

pub fn (_ &LspButton) hide_setting() ?HideStatusItem { return HideStatusItem{} }

pub fn hide_lsp_setting(mut settings UserSettings) {
	if settings.global_lsp_settings.len == 0 {
		settings.global_lsp_settings << UserGlobalLspSettings{}
	}
	settings.global_lsp_settings[0].button = false
}

pub fn (button &LspButton) render(host &Host) RenderPlan {
	state := button.server_state.get()
	mut restricted := false
	mut via_ssh := false
	mut servers_empty := false
	mut has_errors := false
	mut has_warnings := false
	mut has_other_notifications := false
	{
		locked_state := state.borrow_mut()
		if workspace := locked_state.data.workspace.upgrade() {
			snapshot := host.workspace_snapshot(workspace.get())
			restricted = snapshot.restricted
			via_ssh = snapshot.via_remote_server

			drop_owned(workspace)
		}
		servers_empty = locked_state.data.language_servers.is_empty()
		for entry in locked_state.data.language_servers.binary_statuses {
			has_errors = has_errors || entry.value.status.kind == .failed
			has_other_notifications = has_other_notifications || entry.value.message.present
		}
		for entry in locked_state.data.language_servers.health_statuses {
			if entry.value.has_health {
				has_other_notifications = has_other_notifications || entry.value.current_message.present
				match entry.value.current_health {
					.ok {}
					.warning { has_warnings = true }
					.error { has_errors = true }
				}
			}
		}

		drop_owned(locked_state)
	}
	if !restricted && (servers_empty || button.lsp_menu.len == 0) {
		return RenderPlan{ hidden: true }
	}
	mut indicator := true
	mut color := Color.success
	mut description := ''
	if restricted {
		color = .warning
		description = 'Restricted Mode'
	} else if has_errors {
		color = .error
		description = 'Server with errors'
	} else if has_warnings {
		color = .warning
		description = 'Server with warnings'
	} else if has_other_notifications {
		color = .modified
		description = 'Server with notifications'
	} else {
		indicator = false
		description = 'All Servers Operational'
	}
	return RenderPlan{
		button:             [button.owner.downgrade()]
		popover_handle:     [button.popover_menu_handle.clone()]
		icon_warning_color: restricted
		indicator_dot:      indicator
		indicator_color:    color
		description:        description
		is_via_ssh:         via_ssh
	}
}

pub fn (plan &RenderPlan) on_open(host &Host) {
	host.telemetry(ToolbarMenuOpened{ copilot_enabled: host.copilot_enabled(), is_via_ssh: plan.is_via_ssh })
}

// GPUI supplies the borrowed entity after upgrading the callback's weak handle.
pub fn (plan &RenderPlan) current_menu(button &LspButton) ?arc.Arc[Menu] {
	if plan.button.len == 0 { return none }
	owner := plan.button[0].upgrade() or { return none }
	defer { drop_owned(owner) }
	if !arc.ptr_eq(&owner, &button.owner) || button.lsp_menu.len == 0 { return none }
	return button.lsp_menu[0].clone()
}
