// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync.arc

__global (
	fixture_settings             Settings
	fixture_env                  map[string]string
	fixture_jobs                 []Job
	fixture_job_ids              []u64
	fixture_detached             []ClientTask
	fixture_observers            []Resource
	fixture_specs                []SubscriptionSpec
	fixture_spec_ids             []u64
	fixture_requests             []LspRequest
	fixture_notifications        []Notification
	fixture_events               []Event
	fixture_releases             map[u64]int
	fixture_native_ids           []u64
	fixture_responses            map[u64]LspResponse
	fixture_poll_after           map[u64]int
	fixture_poll_count           map[u64]int
	fixture_poll_errors          map[u64]string
	fixture_status               NativeSignInStatus
	fixture_nes                  []NativeCompletion
	fixture_inline               []NativeCompletion
	fixture_nes_after            int
	fixture_inline_after         int
	fixture_nes_error            string
	fixture_inline_error         string
	fixture_sign_in_error        string
	fixture_infos                map[u64]BufferInfo
	fixture_text                 map[u64]string
	fixture_edits                []Edit
	fixture_actions              []string
	fixture_file_exists          bool
	fixture_install_creates_file bool
	fixture_should_install       bool
	fixture_platform             string
	fixture_arch                 string
	fixture_next                 u64
	fixture_notify_count         int
	fixture_visible              bool
	fixture_global               []arc.Arc[copilotclient.ClientCell]
)

fn reset_fixture() {
	for fixture_global.len > 0 {
		owner := fixture_global.pop()
		drop_owned(owner)
	}
	for fixture_detached.len > 0 {
		task := fixture_detached.pop()
		drop_owned(task)
	}
	for fixture_observers.len > 0 {
		observer := fixture_observers.pop()
		drop_owned(observer)
	}
	for fixture_jobs.len > 0 {
		job := fixture_jobs.pop()
		drop_owned(job)
	}
	for fixture_specs.len > 0 {
		spec := fixture_specs.pop()
		drop_owned(spec)
	}
	for fixture_requests.len > 0 {
		request := fixture_requests.pop()
		drop_owned(request)
	}
	for fixture_notifications.len > 0 {
		notification := fixture_notifications.pop()
		drop_owned(notification)
	}
	fixture_job_ids = []u64{}
	fixture_spec_ids = []u64{}
	fixture_releases = map[u64]int{}
	fixture_native_ids = []u64{}
	fixture_settings = Settings{ provider_is_copilot: true }
	fixture_env = map[string]string{}
	fixture_responses = map[u64]LspResponse{}
	fixture_poll_after = map[u64]int{}
	fixture_poll_count = map[u64]int{}
	fixture_poll_errors = map[u64]string{}
	fixture_status = NativeSignInStatus{ kind: .ok, user: OptionalText{ present: true, value: 'user' } }
	fixture_nes = []NativeCompletion{}
	fixture_inline = []NativeCompletion{}
	fixture_nes_after = 1
	fixture_inline_after = 1
	fixture_nes_error = ''
	fixture_inline_error = ''
	fixture_sign_in_error = ''
	fixture_infos = map[u64]BufferInfo{}
	fixture_text = map[u64]string{}
	fixture_edits = []Edit{}
	fixture_actions = []string{}
	fixture_events = []Event{}
	fixture_file_exists = true
	fixture_install_creates_file = true
	fixture_should_install = false
	fixture_platform = 'linux'
	fixture_arch = 'x86_64'
	fixture_next = 100
	fixture_notify_count = 0
	fixture_visible = false
}

fn release_native(id u64) {
	fixture_releases[id] = (fixture_releases[id] or { 0 }) + 1
	// Native Task cancellation drops its queued continuation immediately.
	mut jobs := []Job{}
	mut ids := []u64{}
	for fixture_jobs.len > 0 {
		job := fixture_jobs.pop()
		queued_id := fixture_job_ids.pop()
		if queued_id == id {
			drop_owned(job)
		} else {
			jobs << job
			ids << queued_id
		}
	}
	for jobs.len > 0 {
		fixture_jobs << jobs.pop()
		fixture_job_ids << ids.pop()
	}
	mut specs := []SubscriptionSpec{}
	mut spec_ids := []u64{}
	for fixture_specs.len > 0 {
		spec := fixture_specs.pop()
		spec_id := fixture_spec_ids.pop()
		if spec_id == id {
			drop_owned(spec)
		} else {
			specs << spec
			spec_ids << spec_id
		}
	}
	for specs.len > 0 {
		fixture_specs << specs.pop()
		fixture_spec_ids << spec_ids.pop()
	}
}

fn fixture_native(id u64) Resource {
	fixture_native_ids << id
	return Resource{ id: id, release: release_native }
}

fn fresh_native() Resource {
	fixture_next++
	return fixture_native(fixture_next)
}

fn settings_read() Settings { return fixture_settings.clone() }

fn env_read(name &string) ?string {
	if value := fixture_env[*name] { return value.clone() }
	return none
}

fn platform_read() string { return fixture_platform.clone() }

fn arch_read() string { return fixture_arch.clone() }

fn fixture_directory() string { return '/cache/copilot' }

fn fixture_version() string { return '9.9' }

fn next_id() u64 { return 77 }

fn notified(_ u64) { fixture_notify_count++ }

fn emitted(_ u64, event Event) { fixture_events << event }

fn log_message(message &string) { fixture_actions << 'log:${*message}' }

fn visibility(show bool) { fixture_visible = show }

fn global_read() ?arc.Arc[copilotclient.ClientCell] {
	if fixture_global.len > 0 { return fixture_global[0].clone() }
	return none
}

fn global_write(owner arc.Arc[copilotclient.ClientCell]) {
	for fixture_global.len > 0 {
		old := fixture_global.pop()
		drop_owned(old)
	}
	fixture_global << owner
}

fn global_remove() {
	for fixture_global.len > 0 {
		old := fixture_global.pop()
		drop_owned(old)
	}
}

fn subscribe(spec SubscriptionSpec) !Resource {
	resource := fresh_native()
	fixture_specs << spec
	fixture_spec_ids << resource.id
	return resource
}

fn detach_subscription(resource Resource) { fixture_observers << resource }

fn enqueue(job Job) !Resource {
	resource := fresh_native()
	fixture_jobs << job
	fixture_job_ids << resource.id
	return resource
}

fn detach_task(task ClientTask) { fixture_detached << task }

fn run_next() ! {
	if fixture_jobs.len == 0 { return error('fixture has no queued job') }
	fixture_jobs.reverse_in_place()
	fixture_job_ids.reverse_in_place()
	job := fixture_jobs.pop()
	fixture_job_ids.pop()
	fixture_jobs.reverse_in_place()
	fixture_job_ids.reverse_in_place()
	run_job(job)
}

fn wait_io() ! {}

fn latest(_ &Resource, package &string) !string {
	assert *package == '@github/copilot-language-server'
	fixture_actions << 'latest'
	return '1.2.3'
}

fn fixture_should_install_fn(_ &Resource, package &string, path &string, dir &string, latest &string) bool {
	assert package.len > 0 && path.ends_with('language-server.js') && dir.len > 0 && *latest == '1.2.3'
	fixture_actions << 'should_install'
	return fixture_should_install
}

fn install(_ &Resource, _ &string, packages &[]string) ! {
	assert packages.len == 1
	fixture_actions << 'install'
	if fixture_install_creates_file { fixture_file_exists = true }
}

fn create_dir(_ &Resource, _ &string) ! { fixture_actions << 'mkdir' }

fn is_file(_ &Resource, _ &string) bool {
	fixture_actions << 'is_file'
	return fixture_file_exists
}

fn remove_matching(_ &string) { fixture_actions << 'remove_matching' }

fn new_server(id u64, name &string, binary LanguageServerBinary, root &string) !arc.Arc[copilotclient.Resource] {
	assert id == 77 && *name == 'copilot'
	assert binary.arguments == ['--stdio']
	assert *root == if fixture_platform == 'windows' { 'C:/' } else { '/' }
	fixture_actions << 'new_server'
	return arc.new(fresh_native())
}

fn initialize(server arc.Arc[copilotclient.Resource], options Initialization, _ u64) !arc.Arc[copilotclient.Resource] {
	assert options.editor_name == 'zed' && options.editor_version == '9.9' && options.plugin_name == 'zed-copilot' && options.plugin_version == '0.0.1'
	assert options.show_document_support
	assert !options.default_flag_one && !options.default_flag_two
	fixture_actions << 'initialize'
	return server
}

fn begin_request(_ &Resource, request LspRequest, _ u64) !Resource {
	kind := request.kind
	fixture_requests << request
	resource := fresh_native()
	fixture_responses[resource.id] = match kind {
		.check_status { LspResponse{ sign_in: fixture_status.clone() } }
		.sign_in {
			LspResponse{ prompt: DeviceFlow{ user_code: 'ABCD', verification_uri: 'https://github.com/login/device' } }
		}
		.next_edit_suggestions { LspResponse{ completions: fixture_nes.clone() } }
		.inline_completions { LspResponse{ completions: fixture_inline.clone() } }
		else { LspResponse{} }
	}
	fixture_poll_after[resource.id] = match kind {
		.next_edit_suggestions { fixture_nes_after }
		.inline_completions { fixture_inline_after }
		else { 1 }
	}
	fixture_poll_errors[resource.id] = match kind {
		.next_edit_suggestions { fixture_nes_error.clone() }
		.inline_completions { fixture_inline_error.clone() }
		.sign_in { fixture_sign_in_error.clone() }
		else { '' }
	}
	return resource
}

fn poll_response(resource &Resource) !ResponsePoll {
	count := (fixture_poll_count[resource.id] or { 0 }) + 1
	fixture_poll_count[resource.id] = count
	if count < fixture_poll_after[resource.id] { return ResponsePoll{} }
	return ResponsePoll{ ready: true, response: fixture_responses[resource.id].clone(), error_message: fixture_poll_errors[resource.id].clone() }
}

fn notify_lsp(_ &Resource, message Notification) ! { fixture_notifications << message }

fn shutdown(_ &Resource, await bool) ! { fixture_actions << 'shutdown:${await}' }

fn open_url(url &string) { fixture_actions << 'url:${*url}' }

fn focus_path(_ u64, id u64) ?string {
	if id == 9 { return '/project/main.v' }
	return none
}

fn file_uri(path &string) !string {
	if *path == 'invalid' { return error('invalid file path') }
	return 'file://${*path}'
}

fn parse_uri(uri &string) !string { return uri.clone() }

fn buffer_info(buffer &Resource) !BufferInfo { return fixture_infos[buffer.id].clone() }

fn fixture_snapshot(buffer &Resource) !BufferSnapshot {
	return BufferSnapshot{ native: arc.new(fresh_native()), version: fixture_infos[buffer.id].version, text: fixture_text[buffer.id].clone() }
}

fn edits_since(_ &BufferSnapshot, _ u64) ![]Edit { return fixture_edits.clone() }

fn buffer_settings(_ &BufferSnapshot) BufferSettings {
	return BufferSettings{ tab_size: 8, hard_tabs: true }
}

fn point_for_anchor(_ &BufferSnapshot, anchor Anchor) Point {
	return Point{ column: u32(anchor.id) }
}

fn clip_point(snapshot &BufferSnapshot, point Point) Point {
	return Point{ column: if point.column > u32(snapshot.text.len) {
		u32(snapshot.text.len)
	} else {
		point.column
	} }
}

fn before(_ &BufferSnapshot, point Point) Anchor { return Anchor{ id: u64(point.column) * 2 } }

fn after(_ &BufferSnapshot, point Point) Anchor { return Anchor{ id: u64(point.column) * 2 + 1 } }

fn fixture_host() Host {
	return Host{ settings: settings_read, env: env_read, platform: platform_read, architecture: arch_read, copilot_dir: fixture_directory, editor_version: fixture_version, next_server_id: next_id, notify: notified, emit: emitted, log: log_message, show_reinstall: visibility, get_global: global_read, set_global: global_write, remove_global: global_remove, subscribe: subscribe, detach_subscription: detach_subscription, enqueue: enqueue, detach_task: detach_task, wait_for_jobs: run_next, wait_io: wait_io, npm_latest: latest, npm_should_install: fixture_should_install_fn, npm_install: install, create_dir: create_dir, is_file: is_file, remove_all_matching: remove_matching, new_server: new_server, initialize: initialize, begin_request: begin_request, poll_response: poll_response, notify_lsp: notify_lsp, shutdown: shutdown, open_url: open_url, focus_path: focus_path, file_uri: file_uri, parse_uri: parse_uri, buffer_info: buffer_info, snapshot: fixture_snapshot, edits_since: edits_since, settings_at_zero: buffer_settings, point_for_anchor: point_for_anchor, clip_point_left: clip_point, anchor_before: before, anchor_after: after }
}

fn fixture_owner() arc.Arc[copilotclient.ClientCell] {
	h := fixture_host()
	return new([]arc.Arc[copilotclient.Resource]{}, 77, arc.new(fixture_native(1)), arc.new(fixture_native(2)), &h) or { panic(err) }
}

fn running_owner() arc.Arc[copilotclient.ClientCell] {
	result := fixture_owner()
	run_next() or { panic(err) }
	assert result.get().is_authenticated()
	return result
}

fn fixture_buffer() arc.Arc[copilotclient.Resource] {
	fixture_infos[10] = BufferInfo{ version: 1, language_id: OptionalText{ present: true, value: 'v' } }
	fixture_text[10] = 'abc'
	return arc.new(fixture_native(10))
}

fn drain_host() {
	for fixture_detached.len > 0 {
		task := fixture_detached.pop()
		drop_owned(task)
	}
	for fixture_observers.len > 0 {
		observer := fixture_observers.pop()
		drop_owned(observer)
	}
}

fn assert_all_released() {
	mut missing := []string{}
	for id in fixture_native_ids {
		if fixture_releases[id] != 1 { missing << '${id}:${fixture_releases[id]}' }
	}
	assert missing.len == 0, missing.join(', ')
}

fn test_environment_installation_and_platform_mapping() {
	reset_fixture()
	h := fixture_host()
	fixture_env['GH_COPILOT_TOKEN'] = 'first'
	fixture_env['GITHUB_COPILOT_TOKEN'] = 'second'
	assert !build_env(&CopilotSettings{}, &h).present
	env := build_env(&CopilotSettings{ proxy: 'https://proxy', proxy_no_verify: true }, &h)
	assert env.values['HTTPS_PROXY'] == 'https://proxy'
	assert env.values['NODE_TLS_REJECT_UNAUTHORIZED'] == '0'
	assert env.values['GH_COPILOT_TOKEN'] == 'first'
	assert 'GITHUB_COPILOT_TOKEN' !in env.values
	invalid := build_env(&CopilotSettings{ proxy: 'socks5://proxy' }, &h)
	assert invalid.values['GH_COPILOT_TOKEN'] == 'first'
	assert fixture_actions[0].starts_with('log:Unsupported')
	fixture_file_exists = false
	path := get_copilot_lsp(arc.new(fixture_native(1)), arc.new(fixture_native(2)), &h) or { panic(err) }
	assert path == '/cache/copilot/node_modules/@github/copilot-language-server-linux-x64/copilot-language-server'
	assert 'should_install' !in fixture_actions
	assert 'install' in fixture_actions
	assert fixture_releases[1] == 1 && fixture_releases[2] == 1
	fixture_platform = 'macos'
	fixture_arch = 'aarch64'
	assert (copilot_lsp_native_binary_path(&h) or { panic(err) }).contains('darwin-arm64')
	fixture_platform = 'windows'
	assert (copilot_lsp_native_binary_path(&h) or { panic(err) }).ends_with('copilot-language-server.exe')
	fixture_arch = 'mips'
	if _ := copilot_lsp_native_binary_path(&h) {
		assert false
	} else {
		assert err.msg().contains('architecture: mips')
	}
	fixture_arch = 'x86_64'
	fixture_platform = 'freebsd'
	if _ := copilot_lsp_native_binary_path(&h) {
		assert false
	} else {
		assert err.msg().contains('platform: freebsd')
	}
}

fn test_start_authentication_events_configuration_and_native_cleanup() {
	reset_fixture()
	client := running_owner()
	weak := client.downgrade()
	assert client.get().status().is_configured()
	assert fixture_events == [Event.signed_in]
	assert fixture_notifications[0].kind == .did_change_configuration
	on_active_entry_changed(&client, 1, u64(9))
	assert fixture_notifications.last().uri.value == 'file:///project/main.v'
	h := fixture_host()
	uri := 'https://example.com'
	assert on_show_document(&uri, true, &h)
	assert fixture_actions.last() == 'url:https://example.com'
	task := sign_in(&client) or { panic(err) }
	assert task.result().done
	drop_owned(task)
	logout := sign_out(&client) or { panic(err) }
	assert !client.get().is_authenticated()
	run_next() or { panic(err) }
	assert logout.result().done
	drop_owned(logout)
	signin := sign_in(&client) or { panic(err) }
	duplicate := sign_in(&client) or { panic(err) }
	assert fixture_jobs.len == 1
	run_next() or { panic(err) }
	assert signin.result().done
	assert duplicate.result().done
	status := client.get().status()
	assert status.kind == .signing_in && status.prompt[0].user_code == 'ABCD'
	update_sign_in_status(&client, NativeSignInStatus{ kind: .already_signed_in })
	assert client.get().is_authenticated()
	drop_owned(signin)
	drop_owned(duplicate)
	drop_owned(client)
	assert weak.upgrade() == none
	drop_owned(weak)
	drain_host()
	assert_all_released()
}

fn test_disabled_start_settings_shutdown_and_start_failure() {
	reset_fixture()
	fixture_settings = Settings{ ai_disabled: true, provider_is_copilot: true }
	client := fixture_owner()
	assert client.get().status().kind == .disabled && fixture_jobs.len == 0
	fixture_settings = Settings{ provider_is_copilot: false }
	start_copilot(&client, true, false) or { panic(err) }
	assert fixture_jobs.len == 0
	start_copilot(&client, false, true) or { panic(err) }
	fixture_status = NativeSignInStatus{ kind: .not_signed_in }
	run_next() or { panic(err) }
	assert client.get().status().kind == .signed_out && client.get().status().awaiting_signing_in
	update_sign_in_status(&client, NativeSignInStatus{ kind: .not_signed_in })
	assert client.get().status().awaiting_signing_in
	fixture_settings = Settings{ ai_disabled: true }
	on_settings_changed(&client) or { panic(err) }
	assert client.get().status().kind == .disabled
	run_next() or { panic(err) }
	assert 'shutdown:true' in fixture_actions
	assert !fixture_visible
	drop_owned(client)
	drain_host()
	assert_all_released()
	reset_fixture()
	fixture_env['ZED_FORCE_COPILOT_ERROR'] = ''
	forced := fixture_owner()
	run_next() or { panic(err) }
	status := forced.get().status()
	assert status.kind == .error && status.errors[0].get().value.contains('Forced error')
	drop_owned(status)
	drop_owned(forced)
	drain_host()
	assert_all_released()
}

fn test_registration_serial_changes_and_rename_saved_events() {
	reset_fixture()
	registered_client := running_owner()
	doc := fixture_buffer()
	h := fixture_host()
	register_buffer(&registered_client, &doc) or { panic(err) }
	register_buffer(&registered_client, &doc) or { panic(err) }
	assert fixture_notifications.last().kind == .did_open && fixture_notifications.last().text == 'abc'
	receiver := report_changes(&registered_client, &doc) or { panic(err) }
	result := receiver.await_result(&h) or { panic(err) }
	assert result.snapshots[0].version == 0
	drop_owned(receiver)
	drop_owned(result)
	fixture_infos[10] = BufferInfo{ version: 2, language_id: OptionalText{ present: true, value: 'v' } }
	fixture_text[10] = 'aXYZc'
	fixture_edits = [Edit{ old_start: Point{ column: 1 }, old_end: Point{ column: 2 }, new_start: Point{ column: 1 }, new_start_offset: 1, new_end_offset: 4 }]
	first := report_changes(&registered_client, &doc) or { panic(err) }
	second := report_changes(&registered_client, &doc) or { panic(err) }
	run_next() or { panic(err) }
	fixture_edits = []Edit{}
	run_next() or { panic(err) }
	first_result := first.await_result(&h) or { panic(err) }
	second_result := second.await_result(&h) or { panic(err) }
	assert first_result.snapshots[0].version == 1 && second_result.snapshots[0].version == 1
	assert fixture_notifications.last().kind == .did_change && fixture_notifications.last().changes[0].text == 'XYZ' && fixture_notifications.last().changes[0].range.end.column == 2
	fixture_infos[10] = BufferInfo{ version: 2, local_path: OptionalText{ present: true, value: '/changed.v' }, language_id: OptionalText{ present: true, value: 'rust' } }
	handle_buffer_event(&registered_client, doc.clone(), .language_changed) or { panic(err) }
	assert fixture_notifications[fixture_notifications.len - 2].kind == .did_close
	assert fixture_notifications.last().kind == .did_open && fixture_notifications.last().version == 1 && fixture_notifications.last().text == 'aXYZc' && fixture_notifications.last().language_id == 'rust'
	handle_buffer_event(&registered_client, doc.clone(), .saved) or { panic(err) }
	assert fixture_notifications.last().kind == .did_save
	update_sign_in_status(&registered_client, NativeSignInStatus{ kind: .not_authorized })
	assert fixture_notifications.last().kind == .did_close
	update_sign_in_status(&registered_client, NativeSignInStatus{ kind: .maybe_ok })
	assert fixture_notifications.last().kind == .did_open
	on_buffer_released(&registered_client, 10)
	assert fixture_notifications.last().kind == .did_close
	drop_owned(first)
	drop_owned(second)
	drop_owned(first_result)
	drop_owned(second_result)
	drop_owned(doc)
	drop_owned(registered_client)
	drain_host()
	assert_all_released()
}

fn test_completion_bias_empty_fallback_snapshot_anchors_and_accept() {
	reset_fixture()
	completion_client := running_owner()
	doc := fixture_buffer()
	h := fixture_host()
	fixture_nes = [NativeCompletion{ range: PointRange{ start: Point{ column: 1 }, end: Point{ column: 99 } }, text: 'nes', command: [Command{ command: 'accepted' }] }]
	fixture_inline = [NativeCompletion{ range: PointRange{}, text: 'inline' }]
	task := completions(&completion_client, &doc, Anchor{ id: 2 }) or { panic(err) }
	run_next() or { panic(err) }
	completion_result := task.await_result(&h) or { panic(err) }
	assert completion_result.predictions.len == 1
	assert completion_result.predictions[0].source == .next_edit_suggestion && completion_result.predictions[0].text == 'nes'
	assert completion_result.predictions[0].range.start.id == 2 && completion_result.predictions[0].range.end.id == 7
	assert fixture_requests[fixture_requests.len - 2].kind == .next_edit_suggestions
	assert fixture_requests.last().kind == .inline_completions && fixture_requests.last().tab_size == 8 && !fixture_requests.last().insert_spaces && fixture_requests.last().automatic
	accepted := accept_completion(&completion_client, &completion_result.predictions[0]) or { panic(err) }
	run_next() or { panic(err) }
	assert accepted.result().done && fixture_requests.last().command == 'accepted'
	drop_owned(accepted)
	drop_owned(completion_result)
	drop_owned(task)
	fixture_nes_after = 5
	fast := completions(&completion_client, &doc, Anchor{}) or { panic(err) }
	run_next() or { panic(err) }
	fast_result := fast.await_result(&h) or { panic(err) }
	assert fast_result.predictions[0].source == .inline_completion
	drop_owned(fast_result)
	drop_owned(fast)
	fixture_nes = []NativeCompletion{}
	fixture_nes_after = 1
	fixture_inline_after = 2
	fallback := completions(&completion_client, &doc, Anchor{}) or { panic(err) }
	run_next() or { panic(err) }
	fallback_result := fallback.await_result(&h) or { panic(err) }
	assert fallback_result.predictions[0].text == 'inline'
	drop_owned(fallback_result)
	drop_owned(fallback)
	fixture_nes_error = 'NES failed'
	fixture_inline_error = 'inline failed'
	empty := completions(&completion_client, &doc, Anchor{}) or { panic(err) }
	run_next() or { panic(err) }
	empty_result := empty.await_result(&h) or { panic(err) }
	assert empty_result.predictions.len == 0
	drop_owned(empty_result)
	drop_owned(empty)
	drop_owned(doc)
	drop_owned(completion_client)
	drain_host()
	assert_all_released()
}

fn test_pending_task_cancellation_releases_captures_and_global_switch() {
	reset_fixture()
	client := fixture_owner()
	weak := client.downgrade()
	assert fixture_jobs.len == 1
	drop_owned(client)
	assert fixture_jobs.len == 0
	assert weak.upgrade() == none
	drop_owned(weak)
	drain_host()
	assert_all_released()
	reset_fixture()
	h := fixture_host()
	app := arc.new(AppState{ fs: arc.new(fixture_native(1)), node_runtime: arc.new(fixture_native(2)) })
	global := try_get_or_init(app.clone(), &h) or { panic(err) }
	assert global.owners.len == 1
	again := try_get_or_init(app.clone(), &h) or { panic(err) }
	assert again.owners.len == 1 && fixture_jobs.len == 1
	fixture_settings = Settings{ ai_disabled: true }
	disabled := try_get_or_init(app.clone(), &h) or { panic(err) }
	assert disabled.owners.len == 0 && fixture_global.len == 0
	drop_owned(global)
	drop_owned(again)
	drop_owned(disabled)
	drop_owned(app)
	drain_host()
	assert fixture_jobs.len == 0
	assert_all_released()
}

fn test_report_receiver_does_not_retain_cancelled_producer() {
	reset_fixture()
	cancel_client := running_owner()
	cancel_buffer := fixture_buffer()
	h := fixture_host()
	register_buffer(&cancel_client, &cancel_buffer) or { panic(err) }
	fixture_infos[10] = BufferInfo{ version: 2 }
	fixture_text[10] = 'changed'
	receiver := report_changes(&cancel_client, &cancel_buffer) or { panic(err) }
	assert fixture_jobs.len == 1
	unregister_buffer(&cancel_client, 10)
	assert fixture_jobs.len == 0
	if _ := receiver.await_result(&h) {
		assert false
	} else {
		assert err.msg().contains('cancelled')
	}
	drop_owned(receiver)
	drop_owned(cancel_buffer)
	drop_owned(cancel_client)
	drain_host()
	assert_all_released()
}
