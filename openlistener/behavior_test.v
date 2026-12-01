// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module openlistener

__global (
	fixture_ops []HostOp
	fixture_responses []CliResponse
	fixture_paths []string
	fixture_windows bool
	fixture_tick int
	fixture_releases int
	fixture_scope_open bool
)

fn release_fixture(id u64) { fixture_releases++; if id == 900 { fixture_scope_open = false } }
fn fixture() Host {
	fixture_ops = []HostOp{}
	fixture_responses = []CliResponse{}
	fixture_paths = []string{}
	fixture_windows = false
	fixture_tick = 0
	fixture_scope_open = false
	return Host{owner: new_native(1, release_fixture), request: fixture_call}
}
fn fixture_call(_ u64, request &HostRequest) !HostReply {
	fixture_ops << request.op
	match request.op {
		.begin_app_update { assert !fixture_scope_open; fixture_scope_open = true; return HostReply{handles: [new_native(900, release_fixture)]} }
		.log_error, .activate, .save_cli_behavior, .navigate_positions, .onboarding, .open_new, .restore_workspace { return HostReply{} }
		.send_response { fixture_responses << request.response.clone(); return HostReply{} }
		.default_open_behavior { return HostReply{code: 1} }
		.cli_default_open_behavior { return HostReply{} }
		.windows_for_location { return HostReply{handles: [new_native(9, release_fixture)]} }
		.parse_zed_link { return HostReply{} }
		.url_path_to_path { return HostReply{text: request.text.clone()} }
		.external_prompt { return HostReply{available: request.text.len > 0, text: request.text.clone()} }
		.decode_skill { return HostReply{text: '# Example skill'.to_owned()} }
		.all_windows {
			if request.handles.len > 0 { assert fixture_scope_open && request.handles[0].id == 900 }
			if fixture_windows { return HostReply{windows: [WindowSnapshot{owner: new_native(9, release_fixture), multi_workspace: true}]} }
			return HostReply{}
		}
		.window_workspaces { assert fixture_scope_open && request.handles[1].id == 900; return HostReply{handles: [new_native(8, release_fixture)]} }
		.project_visibility { assert fixture_scope_open && request.handles[1].id == 900; return HostReply{} }
		.begin_is_directory { assert !fixture_scope_open; return HostReply{handles: [new_native(70, release_fixture)]} }
		.any_directory { return HostReply{boolean: true} }
		.load_settings { return HostReply{text: '{}'.to_owned()} }
		.debug_state_json { return HostReply{text: '{"windows": []}'.to_owned()} }
		.path_list { return HostReply{texts: request.texts.clone()} }
		.first_open_missing { return HostReply{boolean: true} }
		.active_window { return HostReply{handles: [new_native(9, release_fixture)]} }
		.parse_path_position {
			if request.text.ends_with(' (3)') { return HostReply{path: PathWithPosition{path: request.text[..request.text.len-4], row: Number{present: true, value: 3}}} }
			if request.text.ends_with(':2:3') { return HostReply{path: PathWithPosition{path: request.text[..request.text.len-4], row: Number{present: true, value: 2}, column: Number{present: true, value: 3}}} }
			return HostReply{path: PathWithPosition{path: request.text.clone()}}
		}
		.path_file_name { return HostReply{available: true, text: request.text.clone()} }
		.is_file { return HostReply{boolean: request.text.ends_with(':2:3')} }
		.is_directory { return HostReply{boolean: request.text.ends_with(' (3)')} }
		.canonicalize { return HostReply{text: '/canonical' + request.text} }
		.workspace_open_paths {
			fixture_paths = request.texts.clone()
			return HostReply{handles: [new_native(10, release_fixture)], items: [ItemResult{present: true, items: [new_native(11, release_fixture)]}]}
		}
		.workspace_weak { return HostReply{handles: [new_native(12, release_fixture)]} }
		.begin_canonicalize { return HostReply{handles: [new_native(if request.text.contains('old') { 30 } else { 31 }, release_fixture)]} }
		.finish_canonicalize { return error('canonicalization failed ${request.handles[0].id}') }
		.subscribe_item_release { return HostReply{handles: [new_native(20, release_fixture), new_native(21, release_fixture)]} }
		.subscribe_window_release { return HostReply{handles: [new_native(22, release_fixture), new_native(23, release_fixture)]} }
		.wait_release_or_tick { fixture_tick++; return HostReply{boolean: fixture_tick >= 2} }
		else { return error('unexpected fixture operation ${request.op}') }
	}
}

fn test_url_dispatch_owned_values_and_form_order() {
	host := fixture()
	focus := parse(RawOpenRequest{urls: ['zed://open'], diff_all: true, dev_container: true}, &host) or { panic(err) }
	assert focus.is_focus_app_only()
	mut request := new_open_request()
	clone := '/?repo=https%3A%2F%2Fexample.test%2Fmy+repo&repo=ignored'.to_owned()
	request.parse_git_clone_url(&clone) or { panic(err) }
	assert request.kind.tag == .git_clone
	assert request.kind.text == 'https://example.test/my repo'
	assert clone.len > 0
	commit := 'abc123?repo=%2Fproject%2520name'.to_owned()
	request.parse_git_commit_url(&commit) or { panic(err) }
	assert request.kind.text == 'abc123'
	assert request.open_paths == ['/project%20name']
	empty_first := '?repo=&repo=valid'
	request.parse_git_clone_url(&empty_first) or { assert err.msg().contains('missing repo'); return }
	assert false
}
fn test_agent_empty_prompt_and_wsl_validation() {
	host := fixture()
	parsed := parse(RawOpenRequest{urls: ['zed://agent/?prompt=hello+world']}, &host) or { panic(err) }
	assert parsed.kind.optional_text.value == 'hello world'
	assert parsed.kind.optional_text.present
	empty := parse(RawOpenRequest{urls: ['zed://agent?prompt=']}, &host) or { panic(err) }
	assert !empty.kind.optional_text.present
	wsl := parse(RawOpenRequest{wsl: Text{present: true, value: 'me@Ubuntu'}}, &host) or { panic(err) }
	assert wsl.remote_connection.username.value == 'me'
	assert wsl.remote_connection.distro_name == 'Ubuntu'
	parse(RawOpenRequest{wsl: Text{present: true, value: '@Ubuntu'}}, &host) or { assert err.msg() == 'user is empty in wsl argument'; return }
	assert false
}
fn test_percent_encoding_invalid_utf8_and_lossy_query() {
	encoded := '%FF'
	percent_decode(&encoded, false, false) or { assert err.msg().contains('UTF-8') }
	query := 'x=%F0%80%80%80'
	value := first_query_parameter(&query, 'x')
	assert value.value == '����'
	partial := 'x=%E2%82'
	incomplete := first_query_parameter(&partial, 'x')
	assert incomplete.value == '�'
	malformed := '%zz'
	decoded := percent_decode(&malformed, false, false) or { panic(err) }
	assert decoded == '%zz'
}
fn test_open_options_distinguish_cli_and_application_defaults() {
	host := fixture()
	location := Location{}
	app_default := open_options_for_request(BehaviorOption{}, &location, &host) or { panic(err) }
	assert app_default.workspace_matching == .match_subpaths
	cli_default := open_options_for_behavior(.default_behavior, &location, &host) or { panic(err) }
	assert cli_default.workspace_matching == .match_exact
	assert cli_default.add_dirs_to_sidebar
	reuse := open_options_for_behavior(.reuse, &location, &host) or { panic(err) }
	assert reuse.workspace_matching == .no_match
	assert reuse.requesting_window[0].id == 9
	add := open_options_for_behavior(.add, &location, &host) or { panic(err) }
	assert add.workspace_matching == .match_subdirectory
	assert !add.add_dirs_to_sidebar
}
fn test_existing_suffix_paths_and_windows_colons() {
	host := fixture()
	paths := ['/dir (3)', '/file:2:3']
	parsed := derive_paths_with_position(&host, &paths) or { panic(err) }
	assert parsed[0].path == '/canonical/dir (3)'
	assert !parsed[0].row.present
	assert parsed[1].path == '/canonical/file:2:3'
	assert !parsed[1].row.present
	windows := Host{owner: host.owner.clone(), request: fixture_call, windows: true}
	win_paths := ['/file:2:3']
	win := derive_paths_with_position(&windows, &win_paths) or { panic(err) }
	assert win[0].path == '/canonical/file'
	assert win[0].row.value == 2 && win[0].column.value == 3
}
fn test_debug_request_does_not_activate_and_sends_exit() {
	host := fixture()
	sender, connection := connection_from_sink(new_native(50, release_fixture))
	assert sender.send(Message{kind: .cli, cli: CliRequest{kind: .debug_state}})
	handle_cli_connection(connection, &host)
	assert HostOp.activate !in fixture_ops
	assert fixture_responses.len == 2
	assert fixture_responses[0].kind == .stdout
	assert fixture_responses[1].kind == .exit && fixture_responses[1].status == 0
}
fn test_interactive_behavior_consumes_one_answer_and_persists_it() {
	host := fixture()
	fixture_windows = true
	sender, connection := connection_from_sink(new_native(51, release_fixture))
	mut active := connection
	assert sender.send(Message{kind: .cli, cli: CliRequest{kind: .set_open_behavior, behavior: .new_window}})
	paths := ['/dir']
	result := resolve_open_behavior(&paths, &active.responses, mut active.requests, &host) or { panic(err) }
	assert result.present && result.value == .prefer_new_window
	assert fixture_responses[0].kind == .prompt_open_behavior
	assert fixture_ops.last() == .save_cli_behavior
	assert !fixture_scope_open
}
fn test_diff_join_starts_both_and_reports_each_error_in_order() {
	host := fixture()
	positions := []PathWithPosition{}
	pairs := [DiffPair{old_path: '/old', new_path: '/new'}]
	opened := open_paths_with_positions(&positions, &pairs, false, OpenOptions{}, &host) or { panic(err) }
	assert opened.items.len == 3
	assert opened.items[1].error_text.contains('failed 30')
	assert opened.items[2].error_text.contains('failed 31')
	mut joins := []HostOp{}
	for op in fixture_ops { if op == .begin_canonicalize || op == .finish_canonicalize { joins << op } }
	assert joins == [HostOp.begin_canonicalize, .begin_canonicalize, .finish_canonicalize, .finish_canonicalize]
}
fn test_wait_pings_and_releases_subscriptions() {
	host := fixture()
	sink := new_native(52, release_fixture)
	paths := ['/file']
	pairs := []DiffPair{}
	options := OpenOptions{wait: true}
	cwd := Text{}
	assert !open_local_workspace(paths.clone(), &pairs, false, &options, &cwd, &sink, &host)
	assert fixture_tick == 2
	assert fixture_responses.len == 1 && fixture_responses[0].kind == .ping
	assert HostOp.subscribe_item_release in fixture_ops
}
fn test_listener_clones_share_queue_and_preserve_message_order() {
	listener, initial_receiver := new_listener()
	mut receiver := initial_receiver
	clone := listener.clone()
	listener.open(RawOpenRequest{urls: ['one']})
	clone.open(RawOpenRequest{urls: ['two']})
	first := receiver.receive()
	second := receiver.receive()
	assert first.message.raw.urls == ['one']
	assert second.message.raw.urls == ['two']
}
