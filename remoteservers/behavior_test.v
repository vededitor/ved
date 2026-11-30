// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module remoteservers

struct Event implements IClone {
	op      Op
	text    string
	detail  string
	paths   []string
	flags   []bool
	replace bool
	row     u32
	column  u32
}

struct Spec implements IClone {
	state      PollState = .ready
	text       string
	detail     string
	flag       bool
	number     ?int
	handles    int
	connection Connection
	paths      []string
	positions  []PathPosition
	filters    []FilteredServer
	path_style PathStyle
	item_kinds []int
}

struct Plan implements IClone {
	op    Op
	steps []Spec
}

struct Stream implements IClone {
	id u64
mut:
	steps []Spec
}

struct Fixture {
mut:
	settings        Settings
	acquired        int
	released        int
	context_alive   bool
	released_ids    []u64
	app             []WeakLease
	events          []Event
	plans           []Plan
	streams         []Stream
	configs         []DevContainerConfig
	visible_flags   []int
	has_project     bool = true
	is_local        bool = true
	workspace_reads int
}

__global (
	fixture        Fixture
	total_acquired int
	total_released int
	scenarios      int
)

fn reset_fixture() {
	assert fixture.acquired == fixture.released, 'native owners: ${fixture.acquired} acquired, ${fixture.released} released'
	if fixture.acquired > 0 {
		assert !fixture.context_alive
		total_acquired += fixture.acquired
		total_released += fixture.released
		scenarios++
		println('native scenario ${scenarios}: ${fixture.acquired} acquisitions = ${fixture.released} releases; context released last')
	}
	fixture.settings = Settings{}
	fixture.acquired = 0
	fixture.released = 0
	fixture.context_alive = false
	fixture.released_ids.clear()
	fixture.app.clear()
	fixture.events.clear()
	fixture.plans.clear()
	fixture.streams.clear()
	fixture.configs.clear()
	fixture.visible_flags.clear()
	fixture.has_project = true
	fixture.is_local = true
	fixture.workspace_reads = 0
}

fn mock_release(id u64) {
	assert id !in fixture.released_ids, 'resource ${id} released twice'
	assert fixture.context_alive, 'resource ${id} callback context already destroyed'
	if id == 1 {
		assert fixture.released == fixture.acquired - 1, 'callback context dropped before native captures'
		fixture.context_alive = false
	}
	fixture.released_ids << id
	fixture.released++
}

fn native() Lease {
	fixture.acquired++
	return new_lease(u64(fixture.acquired), mock_release)
}

fn fixture_host(windows bool, global_config bool) Host {
	assert fixture.acquired == 0
	fixture.context_alive = true
	return Host{ owners: [native()], context_id: 1, request: mock_request, poll: mock_poll, is_windows: windows, has_global_ssh_config: global_config }
}

struct World {
	workspace Lease
	app       Lease
	modal     Modal
	host      Host
}

fn world(windows bool, global_config bool) !World {
	host := fixture_host(windows, global_config)
	workspace := native()
	app := native()
	fixture.app = [downgrade_lease(&app)]
	modal := new_modal(host.clone(), downgrade_lease(&workspace), downgrade_lease(&app), false)!
	return World{ workspace: workspace.clone(), app: app.clone(), modal: modal.clone(), host: host.clone() }
}

fn plan(op Op, steps []Spec) { fixture.plans << Plan{ op: op, steps: steps } }

fn spec_reply(spec &Spec) Reply {
	mut handles := []Lease{}
	for _ in 0 .. spec.handles { handles << native() }
	mut items := []OpenedItem{}
	for kind in spec.item_kinds {
		items << OpenedItem{
			editor:    kind != 0
			singleton: kind == 2
			lease:     if kind == 0 {
				[]Lease{}
			} else {
				[native()]
			}
		}
	}
	return Reply{ state: spec.state, text: spec.text.clone(), detail: spec.detail.clone(), flag: spec.flag, number: spec.number, handles: handles.clone(), connection: spec.connection.clone(), paths: spec.paths.clone(), positions: spec.positions.clone(), filters: spec.filters.clone(), path_style: spec.path_style, items: items.clone() }
}

fn planned(op Op) !Reply {
	for i in 0 .. fixture.plans.len {
		if fixture.plans[i].op != op { continue }
		planned := fixture.plans[i].clone()
		fixture.plans.delete(i)
		if planned.steps.len == 0 { return error('empty fixture plan') }
		if planned.steps[0].state == .pending {
			receiver := native()
			fixture.streams << Stream{ id: receiver.id, steps: planned.steps[1..].clone() }
			return Reply{ state: .pending, handles: [receiver.clone()] }
		}
		return spec_reply(&planned.steps[0])
	}
	return error('missing fixture plan for ${op}')
}

fn mock_poll(context u64, receiver &Lease) !Reply {
	assert context == 1 && fixture.context_alive
	for i in 0 .. fixture.streams.len {
		if fixture.streams[i].id == receiver.id {
			if fixture.streams[i].steps.len == 0 { return Reply{ state: .pending } }
			step := fixture.streams[i].steps[0].clone()
			fixture.streams[i].steps.delete(0)
			return spec_reply(&step)
		}
	}
	return error('unknown fixture receiver ${receiver.id}')
}

fn record_event(request &Request) {
	fixture.events << Event{ op: request.op, text: request.text.clone(), detail: request.detail.clone(), paths: request.paths.clone(), flags: request.flags.clone(), replace: request.replace_window, row: request.row, column: request.column }
}

fn mock_request(context u64, request &Request) !Reply {
	assert context == 1 && fixture.context_alive
	record_event(request)
	match request.op {
		.new_focus, .new_editor, .new_picker, .new_prompt, .new_remote_project, .open_window {
			return Reply{ handles: [native()] }
		}
		.subscribe {
			return Reply{
				handles: if request.text == 'settings-and-picker-dismiss' {
					[native(), native()]
				} else {
					[]Lease{}
				}
			}
		}
		.read_settings { return Reply{ settings: fixture.settings.clone() } }
		.write_settings {
			fixture.settings = request.settings.clone()
			return Reply{}
		}
		.workspace_snapshot {
			fixture.workspace_reads++
			app := weak_handles_upgrade(&fixture.app)
			mut handles := app.values.clone()
			if request.text == 'dev-container-context' { handles << native() }
			return Reply{ flag: fixture.has_project, second_flag: fixture.is_local, handles: handles.clone() }
		}
		.parse_ssh {
			if request.text == 'bad' { return error('invalid command') }
			return Reply{ connection: Connection{ kind: .ssh, host: request.text.clone(), username: Text{ present: true, value: 'user' }, port: u16(2222), nickname: Text{ present: true, value: 'parsed-nickname' }, has_args: true, args: ['-v'], port_forwards: ['8080:80'], connection_timeout: u64(30) } }
		}
		.add_wsl_distro {
			fixture.settings.has_wsl_connections = true
			fixture.settings.wsl_connections << request.connection.clone()
			return Reply{}
		}
		.connect, .open_remote, .open_existing, .filter_async, .environment, .start_container,
		.resolve_home, .determine_paths, .warning_prompt, .critical_prompt {
			return planned(request.op)
		}
		.new_project_picker {
			response := planned(.new_project_picker)!
			return Reply{ handles: [native(), response.handles[0].clone()] }
		}
		.watch_user_config, .watch_global_config {
			response := planned(request.op)!
			return Reply{ handles: [response.handles[0].clone(), native()] }
		}
		.parse_ssh_hosts { return Reply{ paths: request.text.split(',') } }
		.filter_sync {
			mut filters := []FilteredServer{}
			for ix, server in request.servers {
				name := display_host(&server)
				alias := host_alias(&server)
				if name.contains(request.text) || (alias.present && alias.value.contains(request.text)) {
					filters << FilteredServer{ server_index: ix, host_positions: [0] }
				}
			}
			return Reply{ filters: filters.clone() }
		}
		.find_configs { return Reply{ configs: fixture.configs.clone() } }
		.active_connection_modal { return Reply{ handles: [native()] } }
		.visible_worktrees {
			mut trees := []VisibleWorktree{}
			for flag in fixture.visible_flags {
				trees << VisibleWorktree{ root_exists: flag != 0, is_dir: flag == 2, lease: [native()] }
			}
			return Reply{ worktrees: trees.clone() }
		}
		.relative_path {
			if request.text.starts_with('/') { return error('absolute path') }
			return Reply{ text: request.text.clone() }
		}
		.open_path { return Reply{} }
		.focus_contains {
			return Reply{ flag: request.handles.len > 0 && request.handles[0].id % 2 == 0 }
		}
		.default_open_in_new_window { return Reply{ flag: true } }
		.ssh_connection_string {
			return Reply{ text: '${request.connection.username.value}@${request.connection.host}:${request.connection.port or { u16(22) }}' }
		}
		.unicode_lowercase { return Reply{ text: mock_lowercase(&request.text) } }
		.user_ssh_config_path { return Reply{ text: 'user.conf', detail: '"user.conf"' } }
		.global_ssh_config_path { return Reply{ text: 'global.conf', detail: '"global.conf"' } }
		.rust_debug_string { return Reply{ text: mock_debug_string(&request.text) } }
		.focus, .notify, .dismiss, .editor_set_text, .editor_set_placeholder, .editor_read_only,
		.prompt_confirm, .new_connection_modal, .finish_connection_modal, .toggle_default_modal,
		.toggle_project_picker, .build_window_options, .navigate_editor, .install_extension,
		.clipboard, .toast, .open_url, .dispatch_action, .log, .telemetry {
			return Reply{}
		}
	}
}

fn mock_lowercase(text &string) string {
	if *text == 'İ' { return 'i\u0307' }
	if *text == 'ΟΣ' { return 'ος' }
	return text.to_lower()
}

fn mock_debug_string(text &string) string {
	escaped := text.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\t', '\\t').replace('\r', '\\r')
	return '"${escaped}"'
}

fn events(op Op) int {
	mut count := 0
	for event in fixture.events { if event.op == op { count++ } }
	return count
}

fn last_event(op Op) Event {
	for i := fixture.events.len - 1; i >= 0; i-- {
		if fixture.events[i].op == op { return fixture.events[i].clone() }
	}
	panic('missing ${op} event')
}

fn test_picker_sorted_settings_hosts_alias_and_filter_presence() ! {
	reset_fixture()
	settings := Settings{
		read_ssh_config:     true
		has_ssh_connections: true
		ssh_connections:     [Connection{
			host:     'alpha'
			nickname: Text{ present: true, value: '' }
			projects: [
				RemoteProject{ paths: ['z'] },
				RemoteProject{ paths: ['a'] },
				RemoteProject{ paths: ['z'] },
			]
		}]
		has_wsl_connections: true
		wsl_connections:     [Connection{ kind: .wsl, distro_name: 'Ubuntu' }]
	}
	hosts := ['beta', 'alpha', 'beta', 'aardvark']
	mut picker := picker_new(&settings, &hosts, true, true, true)
	assert picker.state.servers.len == 4
	assert picker.state.servers[0].projects.len == 2
	assert picker.state.servers[0].projects[0].paths == ['a']
	assert display_host(&picker.state.servers[0]) == ''
	alias := host_alias(&picker.state.servers[0])
	assert alias.present && alias.value == 'alpha'
	assert picker.state.servers[2].host == 'aardvark'
	assert picker.state.servers[3].host == 'beta'
	assert picker.matches[0].kind == .add_server && picker.matches[1].kind == .add_dev_container && picker.matches[2].kind == .add_wsl
	picker.query = 'x'
	picker.state.filter_active = true
	picker.state.filtered_servers = []FilteredServer{}
	rebuild_matches(mut picker)
	assert picker.matches.len == 0
	picker.state.filtered_servers = [FilteredServer{ server_index: 99 }, FilteredServer{
		server_index:    0
		host_positions:  [2]
		project_matches: [ProjectMatch{
			project_index:  1
			path_positions: [
				0,
				2,
			]
		}]
	}]
	rebuild_matches(mut picker)
	assert picker.matches.len == 4 && picker.selected_index == 1
	assert !picker_can_select(&picker, 0) && picker_can_select(&picker, 1)
	assert picker.matches[1].project == 1 && picker.matches[1].positions == [0, 2]
}

fn test_unicode_trim_lowercase_and_derived_contracts() ! {
	reset_fixture()
	host := fixture_host(false, false)
	text := '\u2003\u0085İ\u3000'
	assert rust_trim(&text) == 'İ'
	mut picker := dev_picker_new([
		DevContainerConfig{ name: 'İ', config_path: 'one' },
		DevContainerConfig{ name: 'ΟΣ', config_path: 'two' },
	])
	picker.selected_index = 1
	dev_picker_update_matches(mut picker, 'i\u0307', &host)!
	assert picker.matching_candidates.len == 1 && picker.selected_index == 0
	dev_picker_update_matches(mut picker, 'ος', &host)!
	assert picker.matching_candidates[0].name == 'ΟΣ'
	a := DevContainerCreationProgress{ kind: .error, message: 'quote"\\\n\t' }
	b := DevContainerCreationProgress{ kind: .creating }
	assert progress_compare(&a, &b) > 0
	assert progress_debug(&a, &host)! == 'Error("quote\\"\\\\\\n\\t")'
	assert ssh_index_debug(SshServerIndex{ value: 4 }) == 'SshServerIndex(4)'
	assert index_hash_words(ServerIndex{ kind: .wsl, value: 3 }) == [u64(1), 3]
}

fn test_settings_edits_preserve_presence_order_and_connection_options() {
	reset_fixture()
	mut settings := Settings{}
	options := Connection{ host: 'host', nickname: Text{ present: true, value: 'ignored' }, args: ['-v'], port_forwards: ['1:2'], username: Text{ present: true, value: 'u' }, port: u16(22), connection_timeout: u64(9), upload_binary_over_ssh: true }
	add := SettingsEdit{ kind: .add_ssh, connection: options.clone() }
	apply_settings_edit(mut settings, &add)
	assert settings.has_ssh_connections && !settings.ssh_connections[0].nickname.present
	assert settings.ssh_connections[0].upload_binary_over_ssh == none
	assert settings.ssh_connections[0].args == ['-v'] && settings.ssh_connections[0].port_forwards == ['1:2']
	for path in ['b', 'a', 'b'] {
		edit := SettingsEdit{ kind: .add_project, project: RemoteProject{ paths: [path] } }
		apply_settings_edit(mut settings, &edit)
	}
	assert settings.ssh_connections[0].projects.len == 2 && settings.ssh_connections[0].projects[0].paths == ['a']
	remove := SettingsEdit{ kind: .delete_project, project: RemoteProject{ paths: ['a'] } }
	apply_settings_edit(mut settings, &remove)
	assert settings.ssh_connections[0].projects.len == 1
	nickname := SettingsEdit{ kind: .nickname, text: Text{ present: true, value: ' ' } }
	apply_settings_edit(mut settings, &nickname)
	assert settings.ssh_connections[0].nickname.value == ' '
}

fn test_deferred_workspace_refresh_and_filter_replacement() ! {
	reset_fixture()
	fixture.settings = Settings{
		read_ssh_config:     false
		has_ssh_connections: true
		ssh_connections:     [
			Connection{ host: 'alpha' },
			Connection{ host: 'beta' },
		]
	}
	w := world(false, false)!
	assert fixture.workspace_reads == 0
	poll_modal(&w.modal)!
	assert fixture.workspace_reads == 1
	plan(.filter_async, [Spec{ state: .pending }, Spec{ state: .pending },
		Spec{ filters: [FilteredServer{ server_index: 0 }] }])
	update_matches(&w.modal, 'alpha')!
	old_receiver := u64(fixture.acquired)
	plan(.filter_async, [Spec{ state: .pending }, Spec{ filters: [FilteredServer{ server_index: 1 }] }])
	update_matches(&w.modal, '\u2003beta\u3000')!
	assert old_receiver in fixture.released_ids
	assert last_event(.filter_async).text == 'beta'
	poll_modal(&w.modal)!
	filtered := snapshot(&w.modal)
	assert filtered.matches[0].server == 1
	settings_changed(&w.modal)!
	assert last_event(.filter_sync).text == 'beta'
	update_matches(&w.modal, '\u0085')!
	cleared := snapshot(&w.modal)
	assert cleared.matches[0].kind == .add_server
}

fn test_ssh_parse_error_success_and_exact_retained_client() ! {
	reset_fixture()
	w := world(false, false)!
	enter_create_server(&w.modal)!
	set_editor_text(&w.modal, 'bad')
	create_ssh_server(&w.modal)!
	bad := snapshot(&w.modal)
	assert bad.address_error.present && !bad.read_only && events(.connect) == 0
	set_editor_text(&w.modal, '\u2003example\u3000')
	plan(.connect, [Spec{ state: .pending }, Spec{ handles: 1 }])
	create_ssh_server(&w.modal)!
	creating := snapshot(&w.modal)
	assert creating.read_only
	poll_modal(&w.modal)!
	done := snapshot(&w.modal)
	assert done.mode == .default_mode && done.retained_connections == 1
	assert fixture.settings.ssh_connections[0].host == 'example'
	assert !fixture.settings.ssh_connections[0].nickname.present
	assert (fixture.settings.ssh_connections[0].connection_timeout or { u64(0) }) == u64(30)
	assert last_event(.telemetry).text == 'SSH Server Created'
}

fn test_ssh_cancel_drops_receiver_and_preserves_text() ! {
	reset_fixture()
	w := world(false, false)!
	enter_create_server(&w.modal)!
	set_editor_text(&w.modal, 'host')
	plan(.connect, [Spec{ state: .pending }, Spec{ handles: 1 }])
	create_ssh_server(&w.modal)!
	receiver := u64(fixture.acquired)
	cancel(&w.modal)!
	assert receiver in fixture.released_ids
	state := snapshot(&w.modal)
	assert state.mode == .create_remote_server && state.address == 'host' && !state.read_only
	poll_modal(&w.modal)!
	assert events(.telemetry) == 0
}

fn test_ssh_failure_waits_for_error_prompt_then_restores_editor() ! {
	reset_fixture()
	w := world(false, false)!
	enter_create_server(&w.modal)!
	set_editor_text(&w.modal, 'host')
	plan(.connect, [Spec{ state: .pending }, Spec{ state: .failed, text: 'denied' }])
	plan(.critical_prompt, [Spec{ state: .pending }, Spec{ state: .cancelled }])
	create_ssh_server(&w.modal)!
	poll_modal(&w.modal)!
	before := snapshot(&w.modal)
	assert before.read_only
	poll_modal(&w.modal)!
	after := snapshot(&w.modal)
	assert !after.read_only && after.mode == .create_remote_server
}

fn test_wsl_setup_and_cancelled_connection() ! {
	reset_fixture()
	w := world(true, false)!
	enter_add_wsl(&w.modal)!
	set_wsl_distro(&w.modal, 'Ubuntu')
	plan(.connect, [Spec{ state: .pending }, Spec{ state: .cancelled }])
	connect_wsl_distro(&w.modal, 'Ubuntu')!
	poll_modal(&w.modal)!
	state := snapshot(&w.modal)
	assert state.mode == .add_wsl_distro
	plan(.connect, [Spec{ state: .pending }, Spec{ handles: 1 }])
	connect_wsl_distro(&w.modal, 'Ubuntu')!
	poll_modal(&w.modal)!
	assert fixture.settings.wsl_connections[0].distro_name == 'Ubuntu'
	assert last_event(.telemetry).text == 'WSL Distro Added'
}

fn test_nickname_confirmation_and_mismatched_options() ! {
	reset_fixture()
	fixture.settings = Settings{ has_ssh_connections: true, ssh_connections: [Connection{ host: 'host', nickname: Text{ present: true, value: 'old' } }] }
	w := world(false, false)!
	enter_edit_nickname(&w.modal, SshServerIndex{})!
	set_editor_text(&w.modal, ' ')
	mut runtime := Runtime{}
	confirm(&w.modal, mut runtime)!
	assert fixture.settings.ssh_connections[0].nickname.value == ' '
	enter_edit_nickname(&w.modal, SshServerIndex{})!
	set_editor_text(&w.modal, '')
	confirm(&w.modal, mut runtime)!
	assert !fixture.settings.ssh_connections[0].nickname.present
	view_server_options(&w.modal, ServerIndex{}, Connection{ kind: .wsl, distro_name: 'Ubuntu' })!
	state := snapshot(&w.modal)
	assert state.mode == .default_mode
}

fn test_saved_project_window_xor_and_error_prompt() ! {
	reset_fixture()
	w := world(false, false)!
	mut runtime := Runtime{}
	for preference in [false, true] {
		core := w.modal.core.get()
		lock core.storage {
			core.storage.states[0].create_new_window = preference
		}
		for secondary in [false, true] {
			plan(.open_remote, [Spec{}])
			open_remote_project_entry(&w.modal, ServerIndex{}, RemoteProject{ paths: ['/p'] }, Connection{ host: 'host' }, secondary, mut runtime)!
			assert last_event(.open_remote).replace == (preference == secondary)
			poll_runtime(mut runtime)!
		}
	}
	plan(.open_remote, [Spec{ state: .failed, text: 'offline' }])
	plan(.critical_prompt, [Spec{}])
	open_remote_project_entry(&w.modal, ServerIndex{}, RemoteProject{}, Connection{}, false, mut runtime)!
	poll_runtime(mut runtime)!
	assert last_event(.critical_prompt).text == 'Failed to connect'
	poll_runtime(mut runtime)!
	assert runtime.tasks.len == 0
}

fn test_create_project_failure_and_windows_home_fallback() ! {
	reset_fixture()
	w := world(false, false)!
	mut runtime := Runtime{}
	plan(.connect, [Spec{ state: .pending }, Spec{ state: .cancelled }])
	create_remote_project(&w.modal, ServerIndex{}, Connection{ host: 'host' }, mut runtime)!
	assert events(.connect) == 0
	poll_runtime(mut runtime)!
	poll_runtime(mut runtime)!
	assert events(.toggle_default_modal) == 1
	plan(.connect, [Spec{ handles: 1, path_style: .windows }])
	plan(.resolve_home, [Spec{ state: .failed, text: 'no home' }])
	create_remote_project(&w.modal, ServerIndex{}, Connection{ host: 'host' }, mut runtime)!
	for _ in 0 .. 3 { poll_runtime(mut runtime)! }
	assert last_event(.toggle_project_picker).text == 'C:\\'
	assert events(.finish_connection_modal) == 2
}

fn test_project_picker_remote_home_saved_paths_and_cursor_positions() ! {
	reset_fixture()
	fixture.settings = Settings{ has_ssh_connections: true, ssh_connections: [Connection{ host: 'host' }] }
	w := world(false, false)!
	project := native()
	plan(.new_project_picker, [Spec{ state: .pending },
		Spec{ flag: true, paths: ['./a:1:1', '../b:0:0', 'c:9:4'] }])
	plan(.determine_paths, [Spec{
		paths:     ['/home/u/a', '/home/b', '/home/u/c']
		positions: [PathPosition{ row: u32(1), column: u32(1) },
			PathPosition{ row: u32(0), column: u32(0) }, PathPosition{ row: u32(9), column: u32(4) }]
	}])
	plan(.open_existing, [Spec{ item_kinds: [2, 2, 1] }])
	project_picker_new(&w.modal, false, ServerIndex{}, Connection{ host: 'host', username: Text{ present: true, value: 'u' }, port: u16(22) }, project.clone(), '/home/u')!
	assert last_event(.new_project_picker).text == '/home/u' && last_event(.new_project_picker).detail == '/home/u'
	for _ in 0 .. 3 { poll_modal(&w.modal)! }
	assert fixture.settings.ssh_connections[0].projects[0].paths == ['/home/u/a', '/home/b', '/home/u/c']
	assert events(.navigate_editor) == 2
	assert last_event(.navigate_editor).row == 0 && last_event(.navigate_editor).column == 0
	state := snapshot(&w.modal)
	assert state.dismissals == 1
}

fn test_project_picker_cancel_reopens_default() ! {
	reset_fixture()
	w := world(false, false)!
	project := native()
	plan(.new_project_picker, [Spec{ state: .pending }, Spec{ state: .cancelled }])
	project_picker_new(&w.modal, true, ServerIndex{ kind: .wsl }, Connection{ kind: .wsl, distro_name: 'Ubuntu' }, project.clone(), '/home/u')!
	poll_modal(&w.modal)!
	assert last_event(.toggle_default_modal).flags == [true]
	assert events(.determine_paths) == 0
}

fn test_container_selection_edit_path_and_failure_state() ! {
	reset_fixture()
	w := world(false, false)!
	fixture.configs = [DevContainerConfig{ name: 'One', config_path: 'one.json' },
		DevContainerConfig{ name: 'Two', config_path: 'two.json' }]
	mut runtime := Runtime{}
	init_dev_container_mode(&w.modal, mut runtime)!
	state := snapshot(&w.modal)
	assert state.progress.kind == .selecting_config
	fixture.visible_flags = [0, 1, 2, 2]
	dev_picker_confirm(&w.modal, true, mut runtime)!
	assert events(.open_path) == 0
	poll_runtime(mut runtime)!
	poll_runtime(mut runtime)!
	assert last_event(.relative_path).detail == 'Unix'
	assert last_event(.open_path).text == 'one.json'
	plan(.environment, [Spec{ text: 'env' }])
	plan(.start_container, [Spec{ state: .failed, text: 'build failed' }])
	plan(.critical_prompt, [Spec{ state: .pending }, Spec{}])
	dev_picker_confirm(&w.modal, false, mut runtime)!
	assert !on_before_dismiss(&w.modal)
	for _ in 0 .. 3 { poll_runtime(mut runtime)! }
	failed := snapshot(&w.modal)
	assert failed.progress.kind == .error && failed.allow_dismissal
	cancel(&w.modal)!
	after := snapshot(&w.modal)
	assert after.mode == .create_remote_dev_container && after.dismissals == failed.dismissals + 1
}

fn detached_container() !Runtime {
	w := world(false, false)!
	context := native()
	mut runtime := Runtime{}
	plan(.environment, [Spec{ state: .pending }, Spec{ text: 'environment' }])
	plan(.start_container, [Spec{
		connection: Connection{
			kind:          .dev_container
			name:          'container'
			extension_ids: [
				'lang',
				'theme',
			]
		}
		text:       '/src'
	}])
	open_dev_container(&w.modal, Configs{}, w.app.clone(), context.clone(), mut runtime)!
	return runtime
}

fn test_detached_container_retains_context_but_not_modal_or_app() ! {
	reset_fixture()
	mut runtime := detached_container()!
	assert fixture.context_alive
	for _ in 0 .. 2 { poll_runtime(mut runtime)! }
	assert events(.install_extension) == 2
	assert events(.open_remote) == 0
	assert runtime.tasks.len == 0
	assert !fixture.context_alive
}

fn retained_remove_task() !Runtime {
	w := world(false, false)!
	mut runtime := Runtime{}
	plan(.warning_prompt, [Spec{ state: .pending }, Spec{ number: 1 }])
	remove_ssh_server(w.modal.clone(), SshServerIndex{}, 'host', mut runtime)!
	assert modal_count(&w.modal) >= 2
	return runtime
}

fn test_remove_confirmation_retains_modal_and_context_until_completion() ! {
	reset_fixture()
	mut runtime := retained_remove_task()!
	assert fixture.context_alive
	poll_runtime(mut runtime)!
	assert events(.write_settings) == 0 && runtime.tasks.len == 0
	assert !fixture.context_alive
}

fn escaped_copy_action() !Action {
	fixture.settings = Settings{ has_ssh_connections: true, ssh_connections: [Connection{ host: 'host' }] }
	w := world(false, false)!
	view_server_options(&w.modal, ServerIndex{}, Connection{ host: 'host' })!
	tree := render(&w.modal)!
	// Root -> navigable -> SSH edit -> Copy Address row -> click callback.
	return tree.children[0].children[2].children[1].actions[1].clone()
}

fn test_escaped_callback_keeps_service_context_and_weak_workspace() ! {
	reset_fixture()
	action := escaped_copy_action()!
	assert fixture.context_alive
	mut runtime := Runtime{}
	dispatch_action(action, mut runtime)!
	assert events(.clipboard) == 1 && events(.toast) == 0
	assert !fixture.context_alive
}

fn test_watch_union_settings_toggle_and_background_task_lifetime() ! {
	reset_fixture()
	fixture.settings = Settings{ read_ssh_config: true, has_ssh_connections: true, ssh_connections: [Connection{ host: 'saved' }] }
	plan(.watch_user_config, [Spec{ state: .pending }, Spec{ text: 'z,saved' },
		Spec{ state: .pending }])
	plan(.watch_global_config, [Spec{ state: .pending }, Spec{ text: 'a,z' }, Spec{ state: .pending }])
	w := world(false, true)!
	watch_acquired := fixture.acquired
	assert fixture.released == 0
	poll_modal(&w.modal)!
	poll_modal(&w.modal)!
	state := snapshot(&w.modal)
	assert state.servers.len == 3 && state.servers[1].host == 'a' && state.servers[2].host == 'z'
	fixture.settings.read_ssh_config = false
	settings_changed(&w.modal)!
	assert fixture.released == 4
	assert fixture.acquired == watch_acquired
	cleared := snapshot(&w.modal)
	assert cleared.servers.len == 1
}

fn test_missing_adapter_rejected_and_static_context_explicit() ! {
	reset_fixture()
	host := Host{}
	if _ := validate_host(&host) {
		assert false, 'unowned callback context accepted'
	}
	static_host := Host{ static_context: true }
	validate_host(&static_host)!
	if _ := call(&static_host, Request{ op: .connect }) {
		assert false, 'missing adapter manufactured success'
	}
}

fn escaped_focus() !Leases {
	w := world(false, false)!
	return focus_handle(&w.modal)
}

fn consume_leases(value Leases) {
	assert value.values.len == 1
}

fn test_returned_focus_owner_keeps_context_after_modal_and_host() ! {
	reset_fixture()
	owners := escaped_focus()!
	assert fixture.context_alive
	assert fixture.acquired - fixture.released == 2
	consume_leases(owners)
	assert !fixture.context_alive
}

fn test_container_success_installs_before_dismiss_and_remote_open() ! {
	reset_fixture()
	w := world(false, false)!
	context := native()
	mut runtime := Runtime{}
	plan(.environment, [Spec{ text: 'environment' }])
	plan(.start_container, [Spec{
		connection: Connection{
			kind:          .dev_container
			name:          'dev'
			extension_ids: [
				'rust',
				'v',
			]
		}
		text:       '/src'
	}])
	plan(.open_remote, [Spec{ state: .pending }, Spec{}])
	open_dev_container(&w.modal, Configs{}, w.app.clone(), context.clone(), mut runtime)!
	view_in_progress_dev_container(&w.modal)!
	poll_runtime(mut runtime)!
	poll_runtime(mut runtime)!
	state := snapshot(&w.modal)
	assert state.allow_dismissal && state.dismissals == 1
	assert events(.install_extension) == 2
	assert last_event(.open_remote).paths == ['/src'] && last_event(.open_remote).replace
	mut install := -1
	mut dismiss_index := -1
	mut open := -1
	for i, event in fixture.events {
		if event.op == .install_extension { install = i }
		if event.op == .dismiss { dismiss_index = i }
		if event.op == .open_remote { open = i }
	}
	assert install < dismiss_index && dismiss_index < open
	poll_runtime(mut runtime)!
	assert runtime.tasks.len == 0
}

fn test_removal_yes_and_rendered_modal_confirm_dispatch() ! {
	reset_fixture()
	fixture.settings = Settings{ has_ssh_connections: true, ssh_connections: [Connection{ host: 'host' }] }
	w := world(false, false)!
	mut runtime := Runtime{}
	plan(.warning_prompt, [Spec{ number: 0 }])
	remove_ssh_server(w.modal.clone(), SshServerIndex{}, 'host', mut runtime)!
	poll_runtime(mut runtime)!
	assert fixture.settings.ssh_connections.len == 0
	enter_create_server(&w.modal)!
	set_editor_text(&w.modal, 'new-host')
	plan(.connect, [Spec{ handles: 1 }])
	tree := render(&w.modal)!
	dispatch_action(tree.actions[1].clone(), mut runtime)!
	assert events(.connect) == 1 && events(.dispatch_action) == 0
	poll_modal(&w.modal)!
	assert fixture.settings.ssh_connections[0].host == 'new-host'
}

fn test_dev_constructor_multiple_configs_and_missing_context() ! {
	reset_fixture()
	host := fixture_host(false, false)
	workspace := native()
	app := native()
	fixture.app = [downgrade_lease(&app)]
	mut runtime := Runtime{}
	configs := Configs{ values: [DevContainerConfig{ name: 'one' }, DevContainerConfig{ name: 'two' }] }
	modal := new_dev_container(host.clone(), downgrade_lease(&workspace), app.clone(), configs, Leases{}, mut runtime)!
	state := snapshot(&modal)
	assert state.progress.kind == .selecting_config && state.allow_dismissal
	missing := new_dev_container(host.clone(), downgrade_lease(&workspace), app.clone(), Configs{}, Leases{}, mut runtime)!
	missing_state := snapshot(&missing)
	assert missing_state.progress.kind == .creating && missing_state.allow_dismissal
	assert last_event(.log).text == 'No active project directory for Dev Container'
	assert runtime.tasks.len == 0
}

fn test_zz_final_native_release_balance() {
	reset_fixture()
	assert total_acquired == total_released
	println('REMOTE_SERVERS_NATIVE_TOTAL acquired=${total_acquired} released=${total_released} scenarios=${scenarios}; every release asserted callback context still alive')
}
