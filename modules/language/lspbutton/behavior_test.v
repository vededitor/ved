// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync.arc

struct MockOwned {
mut:
	entities        []arc.Arc[lspbutton.Resource]
	statuses        []NativeServerStatus
	reentrant_state []arc.Arc[StateCell]
	restart_name    string
	message_text    string
}

__global (
	mock_owned                  MockOwned
	mock_now                    i64
	mock_process_refreshes      int
	mock_system_drops           int
	mock_schedules              int
	mock_cancellations          int
	mock_notifications          int
	mock_editor_subscriptions   int
	mock_editor_unsubscriptions int
	mock_restricted             bool
	mock_logs_available         bool
	mock_button_enabled         bool
	mock_restart_count          int
	mock_restart_buffer_count   int
	mock_restart_first_buffer   u64
	mock_stop_count             int
	mock_stop_id                u64
	mock_restart_all_count      int
	mock_stop_all_count         int
	mock_detach_count           int
	mock_readonly_count         int
	mock_added_item_count       int
	mock_logs_opened            int
	mock_security_actions       int
	mock_telemetry_count        int
)

fn reset_fixture() {
	mock_owned.reentrant_state = []arc.Arc[StateCell]{}
	mock_owned.entities = []arc.Arc[lspbutton.Resource]{}
	for id in [u64(1), 2, 3, 4, 10, 11, 20, 30, 31, 41, 42, 51] {
		mock_owned.entities << arc.new(Resource{ id: id })
	}
	mock_owned.statuses = []NativeServerStatus{}
	mock_now = 0
	mock_process_refreshes = 0
	mock_system_drops = 0
	mock_schedules = 0
	mock_cancellations = 0
	mock_notifications = 0
	mock_editor_subscriptions = 0
	mock_editor_unsubscriptions = 0
	mock_restricted = false
	mock_logs_available = true
	mock_button_enabled = true
	mock_restart_count = 0
	mock_owned.restart_name = ''
	mock_restart_buffer_count = 0
	mock_restart_first_buffer = 0
	mock_stop_count = 0
	mock_stop_id = 0
	mock_restart_all_count = 0
	mock_stop_all_count = 0
	mock_detach_count = 0
	mock_owned.message_text = ''
	mock_readonly_count = 0
	mock_added_item_count = 0
	mock_logs_opened = 0
	mock_security_actions = 0
	mock_telemetry_count = 0
}

fn clock_mock() i64 { return mock_now }

fn system_release(_ u64) { mock_system_drops++ }

fn system_mock() Resource { return Resource{ id: 999, release: system_release } }

fn processes_mock(_ &Resource, options ProcessRefreshOptions) []ProcessInfo {
	assert options.only_processes && options.include_memory && !options.include_tasks
	mock_process_refreshes++
	return [ProcessInfo{ pid: 1, memory: u64(1024 * 1024 * 1024) },
		ProcessInfo{ pid: 2, parent: u32(1), memory: 1024 },
		ProcessInfo{ pid: 3, parent: u32(2), memory: 2048 },
		ProcessInfo{ pid: 4, parent: u32(5), memory: 999 },
		ProcessInfo{ pid: 5, parent: u32(4), memory: 999 }, ProcessInfo{ pid: 6, memory: 77 }]
}

fn workspace_mock(_ &Resource) WorkspaceSnapshot {
	return WorkspaceSnapshot{ restricted: mock_restricted, via_remote_server: true }
}

fn style_mock() PathStyle { return .posix }

fn store_mock(_ &Resource) arc.Arc[lspbutton.Resource] { return mock_owned.entities[1].clone() }

fn statuses_mock(_ &Resource) []NativeServerStatus { return mock_owned.statuses.clone() }

fn logs_mock() ?arc.Arc[lspbutton.Resource] {
	if !mock_logs_available { return none }
	return mock_owned.entities[11].clone()
}

fn remote_mock(_ &Resource) bool { return false }

fn has_logs_mock(_ &Resource, _ &LanguageServerSelector, _ &Resource, _ &arc.Weak[lspbutton.Resource]) bool {
	return true
}

fn filename_mock(path &string, _ PathStyle) OptionalText {
	return some_text(path.all_after_last('/'))
}

fn compact_mock(path &string, _ PathStyle) string { return path.clone() }

fn find_worktree_mock(_ &Resource, path &string) ?arc.Arc[lspbutton.Resource] {
	if path.starts_with('/alpha/') { return mock_owned.entities[4].clone() }
	if path.starts_with('/zed/') { return mock_owned.entities[5].clone() }
	return none
}

fn worktree_id_mock(_ &Resource, id u64) ?arc.Arc[lspbutton.Resource] {
	if id == 10 { return mock_owned.entities[4].clone() }
	if id == 11 { return mock_owned.entities[5].clone() }
	return none
}

fn worktree_mock(worktree &Resource) WorktreeSnapshot {
	if worktree.id == 10 { return WorktreeSnapshot{ abs_path: '/alpha', root_name: 'Alpha' } }
	return WorktreeSnapshot{ abs_path: '/zed', root_name: 'Zed' }
}

fn buffers_mock(_ &Resource) []EditorBuffer {
	return [EditorBuffer{ id: 7, is_project_file: true, worktree: [mock_owned.entities[5].clone()] }]
}

fn excerpts_mock(_ &Resource) []u64 { return [u64(7), 8, 7] }

fn project_mock(_ &Resource) arc.Arc[lspbutton.Resource] { return mock_owned.entities[2].clone() }

fn project_style_mock(_ &Resource) PathStyle { return .posix }

fn buffer_store_mock(_ &Resource) arc.Arc[lspbutton.Resource] {
	return mock_owned.entities[3].clone()
}

fn strip_mock(path &string, root &string, _ PathStyle) OptionalText {
	prefix := *root + '/'
	if path.starts_with(prefix) { return some_text(path[prefix.len..].clone()) }
	return OptionalText{}
}

fn relative_mock(path &string, _ PathStyle) !string { return path.clone() }

fn entry_mock(worktree &Resource, path &string) ?u64 {
	if *path == 'a.rs' { return worktree.id * 100 + 1 }
	return none
}

fn project_path_mock(_ &Resource, entry u64) ?ProjectPath {
	return ProjectPath{ worktree_id: entry / 100, path: 'a.rs' }
}

fn buffer_mock(_ &Resource, path &ProjectPath) ?arc.Arc[lspbutton.Resource] {
	if path.worktree_id == 10 { return mock_owned.entities[7].clone() }
	if path.worktree_id == 11 { return mock_owned.entities[8].clone() }
	return none
}

fn log_error_mock(_ &string) {
	assert false, 'unexpected relative-path error'
}

fn restart_mock(_ &Resource, buffers []arc.Arc[lspbutton.Resource], selectors []LanguageServerSelector) {
	mock_restart_count++
	mock_restart_buffer_count = buffers.len
	mock_restart_first_buffer = if buffers.len > 0 { buffers[0].get().id } else { 0 }
	assert selectors.len == 1 && selectors[0].kind == .name
	mock_owned.restart_name = selectors[0].name.clone()
}

fn stop_mock(_ &Resource, buffers []arc.Arc[lspbutton.Resource], selectors []LanguageServerSelector) Resource {
	assert buffers.len == 0 && selectors.len == 1 && selectors[0].kind == .id
	mock_stop_count++
	mock_stop_id = selectors[0].id
	return Resource{ id: 60 }
}

fn restart_all_mock(_ &Resource) {
	if mock_owned.reentrant_state.len > 0 {
		state := mock_owned.reentrant_state[0].get()
		{
			mut locked_state := state.borrow_mut()
			locked_state.data.language_servers.update_server_health(888, .ok, &OptionalText{}, &OptionalText{ present: true, text: 'reentrant' })

			drop_owned(locked_state)
		}
	}
	mock_restart_all_count++
}

fn stop_all_mock(_ &Resource) { mock_stop_all_count++ }

fn detach_mock(_ Resource) { mock_detach_count++ }

fn security_mock(_ &Window) { mock_security_actions++ }

fn create_buffer_mock(_ &Resource) Resource { return Resource{ id: 61 } }

fn await_buffer_mock(_ &Resource) !arc.Arc[lspbutton.Resource] {
	return mock_owned.entities[7].clone()
}

fn insert_mock(_ &Resource, offset u64, text &string) {
	assert offset == 0
	mock_owned.message_text = text.clone()
}

fn buffer_readonly_mock(_ &Resource) { mock_readonly_count++ }

fn editor_mock(buffer arc.Arc[lspbutton.Resource], _ &Window) arc.Arc[lspbutton.Resource] {
	assert buffer.get().id == 30
	return mock_owned.entities[6].clone()
}

fn editor_readonly_mock(_ &Resource, readonly bool) {
	assert readonly
	mock_readonly_count++
}

fn add_item_mock(workspace &Resource, editor arc.Arc[lspbutton.Resource], _ &Window, activate bool) ! {
	assert workspace.id == 1 && editor.get().id == 20 && activate
	mock_added_item_count++
}

fn spawn_message_mock(job MessageJob) {
	host := fixture_host()
	job.run(&host) or { panic(err) }
}

fn open_logs_mock(_ &Resource, workspace arc.Weak[lspbutton.Resource], selector LanguageServerSelector, _ &Window) {
	upgraded := workspace.upgrade() or { panic('log workspace expired') }
	drop_owned(upgraded)
	assert selector.kind == .id && selector.id == 999
	mock_logs_opened++
}

fn enabled_mock() bool { return mock_button_enabled }

fn observe_settings_mock(_ &Window) Resource { return Resource{ id: 70 } }

fn subscribe_store_mock(_ &Resource, _ &Window) Resource { return Resource{ id: 71 } }

fn editor_unsubscribe(_ u64) { mock_editor_unsubscriptions++ }

fn subscribe_editor_mock(_ &Resource, _ &Window) Resource {
	mock_editor_subscriptions++
	return Resource{ id: 72, release: editor_unsubscribe }
}

fn cancel_mock(_ u64) { mock_cancellations++ }

fn schedule_mock(job RefreshJob) Resource {
	assert job.delay_ms == 30
	upgraded := job.button.upgrade() or { panic('scheduled button expired') }
	drop_owned(upgraded)
	mock_schedules++
	return Resource{ id: u64(mock_schedules), release: cancel_mock }
}

fn refresh_popover_mock(_ &Resource, _ &Window, factory MenuFactory) {
	retained := factory.build()
	assert retained.get().entries.len > 0
	assert retained.strong_count() == 3
}

fn notify_mock() { mock_notifications++ }

fn copilot_mock() bool { return true }

fn telemetry_mock(event ToolbarMenuOpened) {
	assert event.event == 'Toolbar Menu Opened' && event.name == 'Language Servers'
	assert event.copilot_enabled && event.is_via_ssh
	mock_telemetry_count++
}

fn decode_binary_mock(value int) ?BinaryStatusKind {
	return match value {
		0 { .idle }
		1 { .checking_for_update }
		2 { .downloading }
		3 { .starting }
		4 { .stopping }
		5 { .stopped }
		6 { .failed }
		else { return none }
	}
}

fn decode_health_mock(value int) ?ServerHealth {
	return match value {
		0 { .ok }
		1 { .warning }
		2 { .error }
		else { return none }
	}
}

fn fixture_host() Host {
	return Host{
		now_ms:                    clock_mock
		new_system:                system_mock
		refresh_processes:         processes_mock
		workspace_snapshot:        workspace_mock
		local_path_style:          style_mock
		workspace_lsp_store:       store_mock
		language_server_statuses:  statuses_mock
		global_log_store:          logs_mock
		store_is_remote:           remote_mock
		has_server_logs:           has_logs_mock
		file_name:                 filename_mock
		compact_normalized_path:   compact_mock
		find_worktree:             find_worktree_mock
		worktree_for_id:           worktree_id_mock
		worktree_snapshot:         worktree_mock
		editor_buffers:            buffers_mock
		editor_excerpt_buffer_ids: excerpts_mock
		workspace_project:         project_mock
		project_path_style:        project_style_mock
		project_buffer_store:      buffer_store_mock
		strip_path_prefix:         strip_mock
		relative_path:             relative_mock
		worktree_entry_for_path:   entry_mock
		project_path_for_entry:    project_path_mock
		buffer_for_path:           buffer_mock
		log_error:                 log_error_mock
		restart_all_servers:       restart_all_mock
		stop_all_servers:          stop_all_mock
		restart_servers:           restart_mock
		stop_servers:              stop_mock
		detach_and_log_error:      detach_mock
		dispatch_toggle_security:  security_mock
		create_buffer:             create_buffer_mock
		await_buffer:              await_buffer_mock
		buffer_insert:             insert_mock
		buffer_set_read_only:      buffer_readonly_mock
		editor_for_buffer:         editor_mock
		editor_set_read_only:      editor_readonly_mock
		add_item_to_active_pane:   add_item_mock
		spawn_message:             spawn_message_mock
		open_logs:                 open_logs_mock
		settings_button_enabled:   enabled_mock
		observe_settings:          observe_settings_mock
		subscribe_store:           subscribe_store_mock
		subscribe_editor:          subscribe_editor_mock
		schedule_refresh:          schedule_mock
		refresh_popover:           refresh_popover_mock
		notify:                    notify_mock
		copilot_enabled:           copilot_mock
		telemetry:                 telemetry_mock
		decode_binary_status:      decode_binary_mock
		decode_health:             decode_health_mock
	}
}

fn fixture_button() LspButton {
	host := fixture_host()
	workspace := mock_owned.entities[0].clone()
	button := new_lsp_button(&workspace, mock_owned.entities[10].clone(), mock_owned.entities[9].clone(), &Window{ id: 9 }, &host)
	drop_owned(workspace)
	return button
}

fn complete_refresh(mut button LspButton) {
	host := fixture_host()
	job := RefreshJob{ state: button.server_state.clone(), button: button.owner.downgrade(), generation: button.refresh_generation, window: Window{ id: 9 } }
	job.complete(mut button, &host)
}

fn fixture_paths() []PathServersEntry {
	return [PathServersEntry{
		path:  '/alpha/a.rs'
		value: ServersForPath{
			servers:  [NamedServer{ id: 100, name: some_text('rust') }]
			worktree: [mock_owned.entities[4].downgrade()]
		}
	}, PathServersEntry{
		path:  '/zed/a.rs'
		value: ServersForPath{
			servers:  [NamedServer{ id: 200, name: some_text('go') }]
			worktree: [mock_owned.entities[5].downgrade()]
		}
	}]
}

fn cache_scope(host &Host) arc.Weak[ProcessMemoryCell] {
	owner := new_process_memory_cell(new_process_memory_cache(host))
	weak := owner.downgrade()
	second := owner.clone()
	assert owner.strong_count() == 2
	cache := second.get()
	{
		mut locked_cache := cache.borrow_mut()
		assert locked_cache.data.get_memory_usage(1, host) == u64(1024 * 1024 * 1024) + 3072
		assert locked_cache.data.get_memory_usage(2, host) == 3072
		assert locked_cache.data.get_memory_usage(6, host) == 77
		assert locked_cache.data.get_memory_usage(99, host) == 0
		assert mock_process_refreshes == 1
		mock_now = 4999
		assert locked_cache.data.get_memory_usage(1, host) > 0
		assert mock_process_refreshes == 1
		mock_now = 5000
		assert locked_cache.data.get_memory_usage(1, host) > 0
		assert mock_process_refreshes == 2
		assert !locked_cache.data.is_descendant_of(4, 1, &{
			u32(4): u32(5)
			5:      4
		})

		drop_owned(locked_cache)
	}
	row := MetadataRow{ process_memory_cache: owner.clone(), server_metadata: ServerMetadata{ process_id: u32(1) }, status_label: 'Running' }
	assert owner.strong_count() == 3
	plan := row.render(host)
	assert plan.memory_label.text == '1.0 GB'
	return weak
}

fn test_process_cache_ttl_cycles_and_shared_owner_cleanup() {
	reset_fixture()
	host := fixture_host()
	weak := cache_scope(&host)
	assert weak.upgrade() == none
	assert mock_system_drops == 1
}

fn test_server_restart_removal_and_status_rules() {
	reset_fixture()
	mut servers := LanguageServers{}
	servers.update_binary_status(BinaryStatus{ kind: .starting }, &OptionalText{}, 'rust')
	servers.update_server_health(1, .ok, &OptionalText{}, &OptionalText{ present: true, text: 'rust' })
	servers.update_server_health(2, .warning, &OptionalText{ present: true, text: 'warn' }, &OptionalText{})
	assert servers.health_statuses.len == 1
	servers.servers_per_buffer_abs_path = [
		PathServersEntry{
			path:  '/a'
			value: ServersForPath{
				servers: [
					NamedServer{ id: 1 },
					NamedServer{ id: 3 },
				]
			}
		},
		PathServersEntry{ path: '/b', value: ServersForPath{ servers: [NamedServer{ id: 1 }] } },
	]
	servers.remove_server(1)
	assert servers.health_statuses.len == 0
	assert servers.binary_statuses.len == 1 && servers.binary_statuses[0].value.status.kind == .starting
	assert servers.servers_per_buffer_abs_path.len == 1 && servers.servers_per_buffer_abs_path[0].value.servers[0].id == 3
	servers.update_server_health(4, .ok, &OptionalText{}, &OptionalText{ present: true, text: 'rust' })
	servers.update_server_health(4, .error, &OptionalText{ present: true, text: 'failure' }, &OptionalText{})
	assert servers.health_statuses[0].value.message().text == 'failure'
	servers.update_binary_status(BinaryStatus{ kind: .stopped }, &OptionalText{}, 'rust')
	assert servers.health_statuses.len == 0
	assert !servers.is_empty()
	assert ServerInfo{}.can_stop()
	assert ServerInfo{ binary_status: [LanguageServerBinaryStatus{ status: BinaryStatus{ kind: .starting } }] }.can_stop()
	assert !ServerInfo{ binary_status: [LanguageServerBinaryStatus{ status: BinaryStatus{ kind: .downloading } }] }.can_stop()
}

fn grouped_menu_scope(mut button LspButton) {
	host := fixture_host()
	state := button.server_state.get()
	{
		mut locked_state := state.borrow_mut()
		locked_state.data.language_servers.servers_per_buffer_abs_path = fixture_paths()
		locked_state.data.language_servers.servers_per_buffer_abs_path[0].value.servers << NamedServer{ id: 300, name: some_text('go') }
		locked_state.data.language_servers.servers_per_buffer_abs_path[1].value.servers = [NamedServer{ id: 201, name: some_text('rust') }]
		locked_state.data.language_servers.update_server_health(999, .warning, &OptionalText{ present: true, text: 'check project' }, &OptionalText{ present: true, text: 'rust' })
		locked_state.data.language_servers.update_binary_status(BinaryStatus{}, &OptionalText{}, 'rust')
		locked_state.data.language_servers.update_binary_status(BinaryStatus{ kind: .stopped }, &OptionalText{}, 'go')

		drop_owned(locked_state)
	}
	button.set_active_pane_item(&PaneItem{ editor: [mock_owned.entities[6].clone()] }, &Window{ id: 9 }, &host)
	button.regenerate_items(&host)
	{
		locked_state := state.borrow_mut()
		assert locked_state.data.items.len == 6
		assert locked_state.data.items[0].header.text == 'Alpha'
		assert locked_state.data.items[1].server_id == 300
		assert locked_state.data.items[2].header.text == 'Zed'
		assert locked_state.data.items[3].server_id == 999

		drop_owned(locked_state)
	}
	mock_owned.statuses = [NativeServerStatus{
		id:                      999
		name:                    'rust'
		server_readable_version: some_text('1.2')
		process_id:              u32(1)
		binary:                  [LanguageServerBinary{
			path:      '/usr/node'
			arguments: [
				'--stdio',
				'/server.js',
			]
		}]
	}]
	mut menu := Menu{}
	{
		locked_state := state.borrow_mut()
		locked_state.data.fill_menu(mut menu, &button.server_state, &host)

		drop_owned(locked_state)
	}
	assert button.server_state.strong_count() == 3
	mut found := false
	for entry in menu.entries {
		if entry.label == 'rust' {
			assert entry.color == .warning
			mut submenu := Menu{}
			entry.submenu[0].build(mut submenu)
			assert submenu.entries.len == 6
			assert submenu.entries[0].label == 'View Message' && submenu.entries[1].label == 'View Logs'
			metadata := submenu.entries[5].metadata[0].render(&host)
			assert metadata.version_label.text == 'v1.2' && metadata.memory_label.text == '1.0 GB'
			assert (metadata.width_px or { f32(0) }) == 240
			assert metadata.tooltip.text == '/server.js (node)'
			found = true
		}
	}
	assert found
}

fn test_grouping_active_worktree_menu_and_arc_lifetimes() {
	reset_fixture()
	mut button := fixture_button()
	grouped_menu_scope(mut button)
	assert button.server_state.strong_count() == 1
}

fn test_refresh_events_editor_subscriptions_and_render() {
	reset_fixture()
	mock_owned.statuses = [NativeServerStatus{ id: 100, name: 'rust', worktree_id: u64(10) }]
	mut button := fixture_button()
	host := fixture_host()
	window := Window{ id: 9 }
	assert mock_schedules == 1 && button.lsp_menu.len == 0
	assert button.render(&host).hidden
	button.on_lsp_store_event(&LspStoreEvent{ kind: .health, server_id: 100, name: some_text('rust'), proto_status: 2 }, &window, &host)
	assert mock_schedules == 1
	complete_refresh(mut button)
	assert mock_notifications == 1 && button.lsp_menu.len == 1
	assert button.render(&host).description == 'All Servers Operational'
	button.on_lsp_store_event(&LspStoreEvent{ kind: .binary, name: some_text('rust'), proto_status: 999 }, &window, &host)
	button.on_lsp_store_event(&LspStoreEvent{ kind: .binary, name: some_text('rust'), proto_status: 6 }, &window, &host)
	assert mock_schedules == 1
	button.on_lsp_store_event(&LspStoreEvent{ kind: .binary, name: some_text('rust'), proto_status: 6, message: some_text('failed') }, &window, &host)
	assert mock_schedules == 2 && mock_cancellations == 1
	assert button.render(&host).description == 'Server with errors'
	mock_restricted = true
	restricted := button.render(&host)
	assert restricted.description == 'Restricted Mode' && restricted.icon_warning_color
	mock_restricted = false
	item := PaneItem{ editor: [mock_owned.entities[6].clone()] }
	button.set_active_pane_item(&item, &window, &host)
	button.set_active_pane_item(&item, &window, &host)
	assert mock_editor_subscriptions == 1
	previous := mock_schedules
	button.on_editor_event(&EditorEvent{ kind: .buffer_ranges_updated, buffer_id: 7 }, &window, &host)
	assert mock_schedules == previous
	button.on_editor_event(&EditorEvent{ kind: .buffer_ranges_updated, buffer_id: 9 }, &window, &host)
	button.on_editor_event(&EditorEvent{
		kind:               .buffers_removed
		removed_buffer_ids: [
			u64(9),
			99,
		]
	}, &window, &host)
	assert mock_schedules == previous + 2
	button.set_active_pane_item(&PaneItem{}, &window, &host)
	assert mock_editor_unsubscriptions == 1
	plan := button.render(&host)
	plan.on_open(&host)
	assert mock_telemetry_count == 1
	current := plan.current_menu(&button) or { panic('menu missing') }
	assert arc.ptr_eq(&current, &button.lsp_menu[0])
	mock_button_enabled = false
	button.on_settings_changed(&window, &host)
	assert button.lsp_menu.len == 0
	mut user_settings := UserSettings{}
	hiding := button.hide_setting() or { panic('hide setting missing') }
	hiding.apply(mut user_settings)
	assert (user_settings.global_lsp_settings[0].button or { true }) == false
}

fn test_server_actions_restart_fallback_and_message_buffer() {
	reset_fixture()
	button := fixture_button()
	host := fixture_host()
	window := Window{ id: 9 }
	state := button.server_state.get()
	{
		mut locked_state := state.borrow_mut()
		locked_state.data.language_servers.servers_per_buffer_abs_path = fixture_paths()

		drop_owned(locked_state)
	}
	restart := MenuAction{
		kind:        .restart_server
		workspace:   [mock_owned.entities[0].downgrade()]
		lsp_store:   [mock_owned.entities[1].downgrade()]
		weak_state:  [button.server_state.downgrade()]
		server_name: 'rust'
	}
	restart.execute(&window, &host)
	assert mock_restart_count == 1
	assert mock_restart_buffer_count == 1
	assert mock_restart_first_buffer == 30
	assert mock_owned.restart_name == 'rust'
	fallback := MenuAction{
		kind:        .restart_server
		workspace:   [mock_owned.entities[0].downgrade()]
		lsp_store:   [mock_owned.entities[1].downgrade()]
		weak_state:  [button.server_state.downgrade()]
		server_name: 'unknown'
	}
	fallback.execute(&window, &host)
	assert mock_restart_count == 2 && mock_restart_buffer_count == 2
	stop := MenuAction{ kind: .stop_server, lsp_store: [mock_owned.entities[1].downgrade()], server_id: 999 }
	stop.execute(&window, &host)
	assert mock_stop_id == 999 && mock_stop_count == 1 && mock_detach_count == 1
	mock_owned.reentrant_state = [button.server_state.clone()]
	MenuAction{ kind: .restart_all, state: [button.server_state.clone()] }.execute(&window, &host)
	MenuAction{ kind: .stop_all, state: [button.server_state.clone()] }.execute(&window, &host)
	assert mock_restart_all_count == 1 && mock_stop_all_count == 1
	mock_owned.reentrant_state = []arc.Arc[StateCell]{}
	MenuAction{ kind: .view_message, workspace: [mock_owned.entities[0].downgrade()], server_name: 'rust', message: some_text('failure details') }.execute(&window, &host)
	assert mock_owned.message_text == 'Language server rust:\n\nfailure details'
	assert mock_readonly_count == 2 && mock_added_item_count == 1
	MenuAction{ kind: .view_logs, logs: [mock_owned.entities[11].clone()], workspace: [mock_owned.entities[0].downgrade()], server_id: 999 }.execute(&window, &host)
	MenuAction{ kind: .toggle_security }.execute(&window, &host)
	assert mock_logs_opened == 1 && mock_security_actions == 1
	assert tooltip_for_server_binary(&LanguageServerBinary{
		path:      '/bin/python3'
		arguments: [
			'-u',
			'/server.py',
		]
	}, .posix, &host) == '/server.py (python)'
	assert tooltip_for_server_binary(&LanguageServerBinary{ path: '/bin/rust-analyzer', arguments: ['--stdio'] }, .posix, &host) == '/bin/rust-analyzer'
}

fn complete_button_lifetime() {
	mut button := fixture_button()
	host := fixture_host()
	window := Window{ id: 9 }
	complete_refresh(mut button)
	item := PaneItem{ editor: [mock_owned.entities[6].clone()] }
	button.set_active_pane_item(&item, &window, &host)
	drop_owned(item)
	button.set_active_pane_item(&PaneItem{}, &window, &host)
	plan := button.render(&host)
	assert !plan.hidden
}

fn test_native_entity_owners_release_with_button_and_menu() {
	reset_fixture()
	mock_owned.statuses = [NativeServerStatus{ id: 100, name: 'rust', worktree_id: u64(10) }]
	complete_button_lifetime()
	assert mock_system_drops == 1
	assert_native_entity_counts(&mock_owned.entities)
}

fn assert_native_entity_counts(entities &[]arc.Arc[lspbutton.Resource]) {
	for index in 0 .. entities.len {
		assert entities[index].strong_count() == 1, 'native entity ${entities[index].get().id} retained after button/menu drop'
	}
}
