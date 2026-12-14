module rustanalyzerext

#include "@VMODROOT/modules/editor/rustanalyzerext/ownership_checks/counters.h"
fn C.ra_ext_reset()
fn C.ra_ext_release(u64)
fn C.ra_ext_count(int) int
fn release_native(id u64) { C.ra_ext_release(id) }

struct FixtureHost {
mut:
	registered []ActionKind
	jobs []Job
	remote bool
	available bool = true
	servers []string
	requests []Request
	operations []string
	lookups []u64
	paths map[u64]string
	opened []string
	macro_response ExpandedMacro
	docs_response DocsUrls
	local_exists bool
	workspace_alive bool = true
	request_error string
	decode_error string
	find_calls int
	navigation_head u64
	last_flycheck_path []ProjectPath
	last_flycheck ActionKind
	macro_text string
	macro_title string
}

fn (mut host FixtureHost) language_server_names(_ &Handle) []string { return host.servers.clone() }
fn (mut host FixtureHost) register_action(_ Target, action ActionKind) ! { host.registered << action }
fn (mut host FixtureHost) find_specific_language_server(_ &EditorState, language &string, server &string) !SelectionMatchOption {
	assert *language == 'Rust' && *server == 'rust-analyzer'
	host.find_calls++
	if !host.available { return SelectionMatchOption{} }
	return SelectionMatchOption{values: [SelectionMatch{anchor: Anchor{id: 17, payload: [u8(7), 8]}, server_id: 99, language: handle(3, release_native), buffer: handle(2, release_native)}]}
}
fn (mut host FixtureHost) navigation_entry(_ &EditorState, head &Anchor) !Handle {
	host.navigation_head = head.id
	return handle(4, release_native)
}
fn (mut _ FixtureHost) lsp_store(project &Handle) !Handle { assert project.id() == 1; return handle(7, release_native) }
fn (mut host FixtureHost) upstream_client(store &Handle) UpstreamClient {
 assert store.id() == 7
 return UpstreamClient{present: host.remote, project_id: 77, client: if host.remote { [handle(6, release_native)] } else { []Handle{} }}
}
fn (mut host FixtureHost) spawn(job Job) ! { host.jobs << job }
fn (mut _ FixtureHost) remote_buffer_id(buffer &Handle) u64 { assert buffer.id() == 2; return 202 }
fn (mut _ FixtureHost) anchor_to_utf16(buffer &Handle, anchor &Anchor) PointUtf16 {
	assert buffer.id() == 2 && anchor.id == 17
	return PointUtf16{row: 4, column: 9}
}
fn (mut host FixtureHost) rpc_parent(client &Handle, request &Request) ![]ProtoLocation {
	assert client.id() == 6
	host.requests << request.clone(); host.operations << 'rpc_parent'
	if host.request_error != '' { return error(host.request_error) }
	return [ProtoLocation{payload: [u8(1)]}, ProtoLocation{payload: [u8(2)]}]
}
fn (mut host FixtureHost) decode_locations(links []ProtoLocation, _ &Handle) ![]LocationLink {
	host.operations << 'decode_all'
	assert links.len == 2
	if host.decode_error != '' { return error(host.decode_error) }
	return [LocationLink{native: handle(8, release_native)}, LocationLink{native: handle(9, release_native)}]
}
fn (mut host FixtureHost) local_parent(_ &Handle, _ &Handle, request &Request) ![]LocationLink {
	host.requests << request.clone(); host.operations << 'local_parent'
	if host.request_error != '' { return error(host.request_error) }
	return [LocationLink{native: handle(10, release_native)}]
}
fn (mut host FixtureHost) navigate(editor Target, links []LocationLink, navigation &Handle, declaration bool, split bool) ! {
	assert editor == Target{id: 10, generation: 8}
	assert declaration && !split && navigation.id() == 4
	defer { drop_owned(links) }
	for link in &links { host.operations << 'navigate:${link.native.id()}' }
}
fn (mut host FixtureHost) rpc_macro(client &Handle, request &Request) !ExpandedMacro {
	assert client.id() == 6
	host.requests << request.clone(); host.operations << 'rpc_macro'
	if host.request_error != '' { return error(host.request_error) }
	return host.macro_response.clone()
}
fn (mut host FixtureHost) local_macro(_ &Handle, _ &Handle, request &Request) !ExpandedMacro {
	host.requests << request.clone(); host.operations << 'local_macro'
	if host.request_error != '' { return error(host.request_error) }
	return host.macro_response.clone()
}
fn (mut host FixtureHost) create_buffer(project &Handle, language &Handle, remote bool) !Handle {
	assert project.id() == 1 && language.id() == 3 && !remote
	host.operations << 'create_buffer'
	return handle(5, release_native)
}
fn (mut host FixtureHost) add_macro_editor(workspace Target, buffer Handle, title string, text string, read_only bool, activate bool) ! {
	defer { drop_owned(buffer) }
	assert workspace == Target{id: 11, generation: 9}
	assert buffer.id() == 5 && read_only && activate
	if !host.workspace_alive { return error('workspace dropped') }
	host.macro_text = text
	host.macro_title = title
	host.operations << 'set_text_read_only'
	host.operations << 'add_editor'
}
fn (mut host FixtureHost) rpc_docs(client &Handle, request &Request) !DocsUrls {
	assert client.id() == 6
	host.requests << request.clone(); host.operations << 'rpc_docs'
	if host.request_error != '' { return error(host.request_error) }
	return host.docs_response.clone()
}
fn (mut host FixtureHost) local_docs(_ &Handle, _ &Handle, request &Request) !DocsUrls {
	host.requests << request.clone(); host.operations << 'local_docs'
	if host.request_error != '' { return error(host.request_error) }
	return host.docs_response.clone()
}
fn (mut host FixtureHost) local_document_exists(_ &string) bool { host.operations << 'stat_local'; return host.local_exists }
fn (mut host FixtureHost) open_url_in_workspace(workspace Target, url &string) bool {
	assert workspace == Target{id: 11, generation: 9}
	if !host.workspace_alive { return false }
	host.opened << url.clone()
	return true
}
fn (mut host FixtureHost) multibuffer_snapshot(_ &EditorState) !Handle { host.operations << 'snapshot'; return handle(12, release_native) }
fn (mut host FixtureHost) path_for_anchor(_ &Handle, snapshot &Handle, anchor &Anchor) []ProjectPath {
	assert snapshot.id() == 12
	host.lookups << anchor.id
	if path := host.paths[anchor.id] { return [ProjectPath{worktree_id: 9, path: path.clone()}] }
	return []ProjectPath{}
}
fn (mut host FixtureHost) flycheck(project &Handle, kind ActionKind, path &[]ProjectPath) ! {
	assert project.id() == 1
	host.last_flycheck = kind
	host.last_flycheck_path = path.clone()
}
fn (mut host FixtureHost) log(level LogLevel, message string) { host.operations << '${level}:${message}' }

fn fixture_editor() EditorState {
	return EditorState{target: Target{id: 10, generation: 8}, project: [handle(1, release_native)], workspace: [Target{id: 11, generation: 9}], selection_count: 1, newest_head: Anchor{id: 51}, buffer_languages: ['Rust'], disjoint_selections: [DisjointSelection{start: Anchor{id: 1}, head: Anchor{id: 11}}, DisjointSelection{start: Anchor{id: 2}, head: Anchor{id: 12}}, DisjointSelection{start: Anchor{id: 3}, head: Anchor{id: 13}}]}
}
fn run_queued(mut host FixtureHost) ! {
	assert host.jobs.len == 1
	job := host.jobs.pop()
	run_job(job, mut host)!
}

fn test_action_registration_is_independent_and_case_sensitive() {
	editor := fixture_editor()
	mut host := FixtureHost{servers: ['clangd', 'rust-analyzer']}
	apply_related_actions(&editor, mut host) or { panic(err) }
	assert host.registered == [ActionKind.cancel_flycheck, .run_flycheck, .clear_flycheck, .go_to_parent_module, .expand_macro_recursively, .open_docs]
	mut empty := FixtureHost{}
	no_project := EditorState{buffer_languages: ['rust', 'Rustic']}
	apply_related_actions(&no_project, mut empty) or { panic(err) }
	assert empty.registered.len == 0
	just_rust := EditorState{buffer_languages: ['Rust']}
	apply_related_actions(&just_rust, mut empty) or { panic(err) }
	assert empty.registered == [ActionKind.go_to_parent_module, .expand_macro_recursively, .open_docs]
}

fn test_guards_preserve_macro_selection_helper_behavior() {
	mut host := FixtureHost{available: false}
	empty := EditorState{}
	assert !go_to_parent_module(&empty, mut host)!
	assert !open_docs(&empty, mut host)!
	assert !expand_macro_recursively(&empty, mut host)!
	assert !run_flycheck_action(&empty, mut host)!
	assert host.find_calls == 0
	zero_selections := EditorState{project: [handle(1, release_native)], workspace: [Target{}]}
	assert !go_to_parent_module(&zero_selections, mut host)!
	assert !open_docs(&zero_selections, mut host)!
	assert !expand_macro_recursively(&zero_selections, mut host)!
	assert host.find_calls == 1
	assert host.jobs.len == 0
}

fn test_remote_parent_captures_request_and_retains_resources_until_completion() {
	C.ra_ext_reset()
	editor := fixture_editor()
	mut host := FixtureHost{remote: true}
	assert go_to_parent_module(&editor, mut host)!
	assert host.navigation_head == 51
	drop_owned(editor)
	assert C.ra_ext_count(1) == 0 && C.ra_ext_count(6) == 0 && C.ra_ext_count(7) == 0
	assert C.ra_ext_count(3) == 1
	host.remote = false
	run_queued(mut host) or { panic(err) }
	assert host.operations == ['rpc_parent', 'decode_all', 'navigate:8', 'navigate:9']
	assert host.requests[0].project_id == 77 && host.requests[0].buffer_id == 202
	assert host.requests[0].server_id == 99 && host.requests[0].anchor.payload == [u8(7), 8]
	for id in [1, 2, 3, 4, 6, 7, 8, 9] { assert C.ra_ext_count(id) == 1 }
}

fn test_local_parent_uses_utf16_position() {
	editor := fixture_editor()
	mut host := FixtureHost{}
	assert go_to_parent_module(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.operations == ['local_parent', 'navigate:10']
	assert host.requests[0].position == PointUtf16{row: 4, column: 9}
	assert host.requests[0].server_id == 99
}

fn test_parent_remote_and_decode_errors_keep_distinct_contexts() {
	editor := fixture_editor()
	mut host := FixtureHost{remote: true, request_error: 'offline'}
	assert go_to_parent_module(&editor, mut host)!
	run_queued(mut host) or { assert err.msg() == 'lsp ext go to parent module proto request: offline' }
	host.request_error = ''; host.decode_error = 'bad link'
	assert go_to_parent_module(&editor, mut host)!
	run_queued(mut host) or { assert err.msg() == 'go to parent module via collab: bad link'; return }
	assert false
}

fn test_macro_requires_both_fields_empty_and_creates_read_only_active_editor() {
	C.ra_ext_reset()
	editor := fixture_editor()
	mut host := FixtureHost{macro_response: ExpandedMacro{name: 'macro_name', expansion: ''}}
	assert expand_macro_recursively(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.operations == ['local_macro', 'create_buffer', 'set_text_read_only', 'add_editor']
	assert host.macro_title == 'macro_name' && host.macro_text == ''
	assert C.ra_ext_count(5) == 1
	host.operations.clear(); host.macro_response = ExpandedMacro{}
	assert expand_macro_recursively(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.operations == ['local_macro', 'info:Empty macro expansion for position 17']
}

fn test_remote_macro_uses_remote_request_and_propagates_workspace_loss() {
	editor := fixture_editor()
	mut host := FixtureHost{remote: true, workspace_alive: false, macro_response: ExpandedMacro{expansion: 'expanded'}}
	assert expand_macro_recursively(&editor, mut host)!
	run_queued(mut host) or { assert err.msg() == 'workspace dropped'; assert host.macro_text == ''; assert host.macro_title == ''; return }
	assert false
}

fn test_docs_prefers_existing_local_and_falls_back_to_web() {
	editor := fixture_editor()
	mut host := FixtureHost{docs_response: DocsUrls{local: 'file:///docs/index.html', web: 'https://docs.example'}, local_exists: true}
	assert open_docs(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.opened == ['file:///docs/index.html']
	host.local_exists = false; host.remote = true
	assert open_docs(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.opened == ['file:///docs/index.html', 'https://docs.example']
	assert 'rpc_docs' in host.operations
	host.workspace_alive = false
	assert open_docs(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.opened.len == 2
}

fn test_empty_docs_and_missing_local_without_web_do_not_open() {
	editor := fixture_editor()
	mut host := FixtureHost{}
	assert open_docs(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.operations == ['local_docs', 'debug:Empty docs urls for position 17']
	host.docs_response = DocsUrls{local: 'invalid-url'}
	assert open_docs(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.opened.len == 0
}

fn test_flycheck_cancel_uses_start_and_run_clear_use_head_and_first_valid_path() {
	editor := fixture_editor()
	mut host := FixtureHost{paths: {u64(2): 'start.rs', u64(12): 'head.rs'}}
	assert cancel_flycheck_action(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.lookups == [u64(1), 2] && host.last_flycheck == .cancel_flycheck
	assert host.last_flycheck_path[0].path == 'start.rs'
	host.lookups.clear()
	assert run_flycheck_action(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.lookups == [u64(11), 12] && host.last_flycheck == .run_flycheck
	assert host.last_flycheck_path[0].path == 'head.rs'
	host.paths.clear()
	assert clear_flycheck_action(&editor, mut host)!
	run_queued(mut host) or { panic(err) }
	assert host.last_flycheck == .clear_flycheck && host.last_flycheck_path.len == 0
}

fn test_detached_failures_are_logged_at_error_level() {
 editor := fixture_editor()
 mut host := FixtureHost{request_error: 'failed'}
 assert go_to_parent_module(&editor, mut host)!
 job := host.jobs.pop()
 run_detached(job, mut host)
 assert host.operations == ['local_parent', 'error:go to parent module: failed']
}
