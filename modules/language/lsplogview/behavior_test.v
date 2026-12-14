// vtest vflags: -ownership -enable-globals
module lsplogview

import modules.project.lsplogstore
import sync.arc

struct LogTestData {
mut:
	lv_test_next_native         u64
	lv_test_native_drops        [8192]int
	lv_test_bridge_drops        int
	lv_test_roots               []lsplogstore.Entity
	lv_test_states              []ServerSnapshot
	lv_test_stored_logs         []lsplogstore.LogMessage
	lv_test_stored_traces       []lsplogstore.TraceMessage
	lv_test_stored_rpc          []lsplogstore.RpcMessage
	lv_test_texts               map[u64]string
	lv_test_cursors             map[u64]int
	lv_test_read_only           map[u64]bool
	lv_test_retains             map[string]int
	lv_test_releases            map[string]int
	lv_test_folds               []TextRange
	lv_test_autoscrolls         int
	lv_test_notifications       int
	lv_test_focuses             int
	lv_test_json_requests       int
	lv_test_last_log_level      lsplogstore.MessageType
	lv_test_last_trace_level    lsplogstore.TraceValue
	lv_test_trace_notifications int
	lv_test_search_calls        []string
	lv_test_opened              []ToolRequest
}

__global lv_fixture LogTestData

fn release_native(id u64) {
	lv_fixture.lv_test_native_drops[id]++
	assert lv_fixture.lv_test_native_drops[id] == 1
}

fn native() lsplogstore.Entity {
	lv_fixture.lv_test_next_native++
	return lsplogstore.new_entity(lv_fixture.lv_test_next_native, release_native)
}

struct TestHost {
	PlaceholderHost
}

fn (host &TestHost) release() { lv_fixture.lv_test_bridge_drops++ }

fn (host &TestHost) new_identity(_ string) lsplogstore.Entity { return native() }

fn (host &TestHost) project_info(_ &lsplogstore.Entity) ProjectInfo {
	return ProjectInfo{ local: true, lsp_store: lv_fixture.lv_test_roots[1].clone() }
}

fn (host &TestHost) project_for_workspace(_ &lsplogstore.Entity) lsplogstore.Entity {
	return lv_fixture.lv_test_roots[0].clone()
}

fn (host &TestHost) servers(_ &lsplogstore.Entity) []ServerSnapshot {
	return lv_fixture.lv_test_states.clone()
}

fn (host &TestHost) server_generation(_ &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?u64 {
	for state in lv_fixture.lv_test_states { if state.key.same(key) { return state.generation } }
	return none
}

fn (host &TestHost) logs(_ &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.LogMessage {
	owner := lv_fixture.lv_test_roots[0].clone()
	host.server_generation(&owner, key) or { return none }
	return lv_fixture.lv_test_stored_logs.clone()
}

fn (host &TestHost) traces(_ &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.TraceMessage {
	owner := lv_fixture.lv_test_roots[0].clone()
	host.server_generation(&owner, key) or { return none }
	return lv_fixture.lv_test_stored_traces.clone()
}

fn (host &TestHost) rpc(_ &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) ?[]lsplogstore.RpcMessage {
	owner := lv_fixture.lv_test_roots[0].clone()
	host.server_generation(&owner, key) or { return none }
	return lv_fixture.lv_test_stored_rpc.clone()
}

fn stream_key(key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) string {
	return '${key.server_id}:${kind}'
}

fn (host &TestHost) retain_stream(store &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) ?u64 {
	generation := host.server_generation(store, key) or { return none }
	index := stream_key(key, kind)
	lv_fixture.lv_test_retains[index] = (lv_fixture.lv_test_retains[index] or { 0 }) + 1
	return generation
}

fn (host &TestHost) release_stream(_ &lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) {
	index := stream_key(key, kind)
	lv_fixture.lv_test_releases[index] = (lv_fixture.lv_test_releases[index] or { 0 }) + 1
}

fn (host &TestHost) set_log_level(_ &lsplogstore.Entity, _ &lsplogstore.LanguageServerLogKey, level lsplogstore.MessageType) {
	lv_fixture.lv_test_last_log_level = level
}

fn (host &TestHost) set_trace_level(_ &lsplogstore.Entity, _ &lsplogstore.LanguageServerLogKey, level lsplogstore.TraceValue) {
	lv_fixture.lv_test_last_trace_level = level
}

fn (host &TestHost) server_for_key(_ &lsplogstore.Entity, _ &lsplogstore.LanguageServerLogKey) ?lsplogstore.Entity {
	return none
}

fn (host &TestHost) server_for_id(_ &lsplogstore.Entity, id u64) ?lsplogstore.Entity {
	if id == 999 { return none }
	return lv_fixture.lv_test_roots[1].clone()
}

fn (host &TestHost) server_details(_ &lsplogstore.Entity) ServerInfo {
	return ServerInfo{ id: 7, capabilities_json: '{\n  "hoverProvider": true\n}', status: ServerStatus{ name: 'rust-analyzer', workspace_folders: ['/work/project'] } }
}

fn (host &TestHost) cached_server_details(_ &lsplogstore.Entity, _ u64) ?ServerInfo { return none }

fn (host &TestHost) notify_set_trace(_ &lsplogstore.Entity, _ lsplogstore.TraceValue) ! {
	lv_fixture.lv_test_trace_notifications++
}

fn (host &TestHost) copilot_server(_ &lsplogstore.Entity) ?lsplogstore.Entity { return none }

fn (host &TestHost) sync_copilot(_ &lsplogstore.Entity, _ &lsplogstore.WeakEntity, _ ?lsplogstore.Entity) {}

fn (host &TestHost) new_editor(config EditorConfig) lsplogstore.Entity {
	assert config.multiline && config.hide_minimap && config.read_only && config.soft_wrap_editor_width
	assert !config.git_diff_gutter && !config.runnables && !config.bookmarks && !config.breakpoints && !config.edit_predictions
	owner := native()
	id := owner.id()
	lv_fixture.lv_test_texts[id] = config.content.clone()
	lv_fixture.lv_test_cursors[id] = if config.move_to_end { config.content.len } else { 0 }
	lv_fixture.lv_test_read_only[id] = true
	return owner
}

fn (host &TestHost) observe(_ lsplogstore.WeakEntity, _ &lsplogstore.Entity, _ SubscriptionKind) lsplogstore.Entity {
	return native()
}

fn (host &TestHost) editor_snapshot(editor &lsplogstore.Entity) EditorSnapshot {
	return EditorSnapshot{ text: lv_fixture.lv_test_texts[editor.id()].clone(), newest_cursor_start: lv_fixture.lv_test_cursors[editor.id()] }
}

fn (host &TestHost) set_editor_read_only(editor &lsplogstore.Entity, value bool) {
	lv_fixture.lv_test_read_only[editor.id()] = value
}

fn (host &TestHost) insert_editor(editor &lsplogstore.Entity, offset int, text string) {
	assert !lv_fixture.lv_test_read_only[editor.id()]
	previous := lv_fixture.lv_test_texts[editor.id()].clone()
	assert offset == previous.len
	lv_fixture.lv_test_texts[editor.id()] = previous + text
}

fn (host &TestHost) fold_editor(_ &lsplogstore.Entity, range TextRange, inclusive bool) {
	assert !inclusive
	lv_fixture.lv_test_folds << range
}

fn (host &TestHost) autoscroll_bottom(_ &lsplogstore.Entity) { lv_fixture.lv_test_autoscrolls++ }

fn (host &TestHost) set_editor_text(editor &lsplogstore.Entity, text string, move_end bool) {
	if move_end { lv_fixture.lv_test_cursors[editor.id()] = text.len }
	lv_fixture.lv_test_texts[editor.id()] = text
}

fn (host &TestHost) set_json_language(_ lsplogstore.Entity, _ lsplogstore.Entity) {
	lv_fixture.lv_test_json_requests++
}

fn (host &TestHost) focus_editor(_ &lsplogstore.Entity) { lv_fixture.lv_test_focuses++ }

fn (host &TestHost) focus_handle(_ &lsplogstore.Entity) { lv_fixture.lv_test_focuses++ }

fn (host &TestHost) notify(_ &lsplogstore.Entity) { lv_fixture.lv_test_notifications++ }

fn (host &TestHost) emit(_ &lsplogstore.Entity, _ EditorEvent, search bool) {
	lv_fixture.lv_test_search_calls << if search { 'search_event' } else { 'editor_event' }
}

fn (host &TestHost) editor_item_events(event &EditorEvent) []EditorEvent {
	return [EditorEvent{ kind: event.kind.clone(), payload: event.payload.clone() }]
}

fn (host &TestHost) render_editor(_ &lsplogstore.Entity) Element { return Element{ kind: .editor } }

fn (host &TestHost) clear_matches(_ &lsplogstore.Entity) {
	lv_fixture.lv_test_search_calls << 'clear'
}

fn (host &TestHost) update_matches(_ &lsplogstore.Entity, _ &[]TextRange, _ ?int, token u64) {
	assert token == 42
	lv_fixture.lv_test_search_calls << 'update'
}

fn (host &TestHost) query_suggestion(_ &lsplogstore.Entity, seed ?bool) string {
	assert (seed or { false }) == true
	return 'suggested'.to_owned()
}

fn (host &TestHost) activate_match(_ &lsplogstore.Entity, index int, _ &[]TextRange, _ u64) {
	assert index == 1
	lv_fixture.lv_test_search_calls << 'activate'
}

fn (host &TestHost) select_matches(_ &lsplogstore.Entity, _ &[]TextRange, _ u64) {
	lv_fixture.lv_test_search_calls << 'select'
}

fn (host &TestHost) find_matches(_ &lsplogstore.Entity, query arc.Arc[SearchQuery]) lsplogstore.Entity {
	assert query.get().text == 'needle'
	return native()
}

fn (host &TestHost) active_match_index(_ &lsplogstore.Entity, _ Direction, _ &[]TextRange, _ u64) ?int {
	return 1
}

fn (host &TestHost) spawn_open(request OpenRequest) { request.run() }

fn (host &TestHost) open_tool(request ToolRequest) { lv_fixture.lv_test_opened << request }

fn setup() (arc.Arc[Bridge], lsplogstore.Entity, lsplogstore.Entity, lsplogstore.Entity) {
	lv_fixture.lv_test_states = []ServerSnapshot{}
	lv_fixture.lv_test_opened = []ToolRequest{}
	lv_fixture.lv_test_roots = [native(), native()]
	lv_fixture.lv_test_stored_logs = [lsplogstore.LogMessage{ message: 'hello'.to_owned(), typ: .info }]
	lv_fixture.lv_test_stored_traces = [
		lsplogstore.TraceMessage{ message: 'brief'.to_owned() },
		lsplogstore.TraceMessage{ message: 'verbose'.to_owned(), is_verbose: true },
	]
	lv_fixture.lv_test_stored_rpc = [lsplogstore.RpcMessage{ message: '{"id":1}'.to_owned() }]
	lv_fixture.lv_test_retains = map[string]int{}
	lv_fixture.lv_test_releases = map[string]int{}
	lv_fixture.lv_test_folds = []TextRange{}
	lv_fixture.lv_test_search_calls = []string{}
	lv_fixture.lv_test_autoscrolls = 0
	lv_fixture.lv_test_json_requests = 0
	lv_fixture.lv_test_trace_notifications = 0
	lv_fixture.lv_test_bridge_drops = 0
	return new_bridge(TestHost{}), lv_fixture.lv_test_roots[0].clone(), native(), native()
}

fn server_key(project &lsplogstore.Entity, id u64, tag lsplogstore.ServerKindTag) lsplogstore.LanguageServerLogKey {
	return lsplogstore.new_key(lsplogstore.LanguageServerKind{ tag: tag, owner: project.downgrade() }, id)
}

fn add_state(key &lsplogstore.LanguageServerLogKey, generation u64) {
	lv_fixture.lv_test_states << ServerSnapshot{ key: key.clone(), generation: generation, name: 'rust-analyzer', worktree_root: 'project', trace_level: .messages }
}

fn test_log_filtering_trace_filtering_and_newlines() {
	lines := [lsplogstore.LogMessage{ message: 'error', typ: .error },
		lsplogstore.LogMessage{ message: 'warning', typ: .warning },
		lsplogstore.LogMessage{ message: 'info', typ: .info },
		lsplogstore.LogMessage{ message: 'debug', typ: .debug }]
	assert log_contents(&lines, .warning) == 'error\nwarning\n'
	assert log_contents(&lines, .log) == 'error\nwarning\ninfo\ndebug\n'
	trace := [lsplogstore.TraceMessage{ message: 'short' },
		lsplogstore.TraceMessage{ message: 'details', is_verbose: true }]
	assert trace_contents(&trace, .off) == ''
	assert trace_contents(&trace, .messages) == 'short\n'
	assert trace_contents(&trace, .verbose) == 'short\ndetails\n'
}

fn test_stream_switching_keeps_rpc_and_releases_visible_streams_once() {
	bridge, project, store, identity := setup()
	key := server_key(&project, 7, .local)
	add_state(&key, 1)
	mut view := new_view(bridge, project, store, identity)
	assert lv_fixture.lv_test_texts[view.editor.id()] == 'hello\n'
	view.show_trace_for_server(key.clone())
	assert lv_fixture.lv_test_releases['7:logs'] == 1
	assert view.stream_enabled(&key, .trace)
	view.show_rpc_trace_for_server(key.clone())
	assert lv_fixture.lv_test_releases['7:trace'] == 1 && lv_fixture.lv_test_json_requests == 1
	assert view.stream_enabled(&key, .rpc)
	view.show_logs_for_server(key.clone())
	assert view.stream_enabled(&key, .rpc) && view.stream_enabled(&key, .logs)
	view.set_stream_enabled(&key, .logs, true)
	assert lv_fixture.lv_test_retains['7:logs'] == 2
}

fn test_generation_replacement_prunes_without_releasing_new_registration() {
	bridge, project, store, identity := setup()
	key := server_key(&project, 7, .local)
	add_state(&key, 1)
	mut view := new_view(bridge, project, store, identity)
	old_editor := view.editor.id()
	lv_fixture.lv_test_states = []ServerSnapshot{}
	add_state(&key, 2)
	view.store_changed()
	assert view.editor.id() == old_editor
	assert lv_fixture.lv_test_texts[old_editor] == 'hello\n'
	assert lv_fixture.lv_test_retains['7:logs'] == 2 && lv_fixture.lv_test_releases['7:logs'] == 0
}

fn test_live_entries_follow_cursor_and_fold_at_utf8_boundary() {
	bridge, project, store, identity := setup()
	key := server_key(&project, 7, .local)
	add_state(&key, 1)
	view := new_view(bridge, project, store, identity)
	text := 'x'.repeat(1023) + 'éz'
	view.new_entry(&lsplogstore.EntryEvent{ key: key.clone(), kind: lsplogstore.ServerLogType{ kind: .logs }, text: text })
	assert lv_fixture.lv_test_folds[0].start == 6 + 1025
	assert lv_fixture.lv_test_folds[0].end == lv_fixture.lv_test_texts[view.editor.id()].len
	assert lv_fixture.lv_test_autoscrolls == 1 && lv_fixture.lv_test_read_only[view.editor.id()]
	lv_fixture.lv_test_cursors[view.editor.id()] = 0
	view.new_entry(&lsplogstore.EntryEvent{ key: key.clone(), kind: lsplogstore.ServerLogType{ kind: .trace }, text: 'ignored' })
	view.new_entry(&lsplogstore.EntryEvent{ key: key.clone(), kind: lsplogstore.ServerLogType{ kind: .logs }, text: 'next' })
	assert lv_fixture.lv_test_autoscrolls == 1
}

fn test_info_fallback_levels_and_split_retention() {
	bridge, project, store, identity := setup()
	key := server_key(&project, 7, .local)
	add_state(&key, 1)
	mut view := new_view(bridge, project, store, identity)
	view.show_server_info(key.clone())
	assert lv_fixture.lv_test_texts[view.editor.id()].contains('* Version: Unknown')
	assert lv_fixture.lv_test_cursors[view.editor.id()] == 0 && view.active_entry_kind == .server_info
	assert lv_fixture.lv_test_releases['7:logs'] == 1
	view.update_trace_level(key.clone(), .verbose)
	assert lv_fixture.lv_test_last_trace_level == .verbose && lv_fixture.lv_test_trace_notifications == 1
	split := view.clone_on_split()
	assert split.active_entry_kind == .server_info && !split.identity.same(&view.identity)
	view.update_log_level(key.clone(), .error)
	assert lv_fixture.lv_test_last_log_level == .error && lv_fixture.lv_test_texts[view.editor.id()] == ''
}

fn test_toolbar_menus_clear_toggle_and_weak_listener_expiry() {
	bridge, project, store, identity := setup()
	key := server_key(&project, 7, .local)
	add_state(&key, 1)
	mut view := new_view(bridge, project, store, identity)
	mut toolbar := new_toolbar()
	mut owner := native()
	assert toolbar.set_active_pane_item(&view.bridge, &owner, [view.identity.clone()], true) == .primary_left
	menu := toolbar.render(&view, &owner)
	assert menu.children[0].children[0].children[0].text == 'rust-analyzer (project)'
	assert menu.children[0].children[1].children[1].children.len == 4
	assert menu.children[0].children[2].children[0].id == 'lsp-log-level-menu'
	toggle := &menu.children[0].children[1].children[1].children[2].children[0].actions[0]
	assert toggle.apply(mut view, &toolbar)
	assert view.active_entry_kind == .rpc
	owner.release()
	assert !toggle.apply(mut view, &toolbar)
	assert !menu.children[1].actions[0].apply(mut view, &toolbar)
	assert lv_fixture.lv_test_texts[view.editor.id()] == '' && lv_fixture.lv_test_read_only[view.editor.id()]
}

fn test_search_delegation_read_only_capabilities_and_identity() {
	bridge, project, store, identity := setup()
	view := new_view(bridge, project, store, identity)
	matches := [TextRange{ start: 0, end: 2 }, TextRange{ start: 3, end: 5 }]
	view.clear_matches()
	view.update_matches(&matches, 1, 42)
	view.activate_match(1, &matches, 42)
	view.select_matches(&matches, 42)
	assert lv_fixture.lv_test_search_calls == ['clear', 'update', 'activate', 'select']
	assert view.query_suggestion(true) == 'suggested'
	assert (view.active_match_index(.forward, &matches, 42) or { -1 }) == 1
	query := arc.new(SearchQuery{ text: 'needle'.to_owned() })
	_ := view.find_matches(query.clone())
	view.replace(TextRange{}, query.get(), 42)
	options := view.supported_options()
	assert options.case && options.word && options.regex && options.select_all
	assert !options.replacement && !options.selection && !options.find_in_results
	assert view.telemetry_event_text() == none && view.can_split()
	assert view.render().kind == .editor
	assert (view.act_as_type(.editor, &view.identity) or { panic('missing editor') }).same(&view.editor)
}

fn test_open_prefers_local_matching_server_and_requires_live_weak_owners() {
	bridge, project, store, _ := setup()
	local := server_key(&project, 7, .local)
	remote := server_key(&project, 7, .remote)
	add_state(&remote, 1)
	add_state(&local, 2)
	workspace := native()
	open(&bridge, &store, workspace.downgrade(), lsplogstore.ServerSelector{ id: 7 })
	assert lv_fixture.lv_test_opened.len == 1 && lv_fixture.lv_test_opened[0].selected_key[0].kind.tag == .local
	assert lv_fixture.lv_test_opened[0].split_right && lv_fixture.lv_test_opened[0].get_or_create
	mut expired := native()
	weak := expired.downgrade()
	expired.release()
	open(&bridge, &store, weak, lsplogstore.ServerSelector{ name: 'rust-analyzer'.to_owned() })
	assert lv_fixture.lv_test_opened.len == 1
	lv_fixture.lv_test_opened = []ToolRequest{}
}

fn test_drop_releases_streams_and_native_view_resources() {
	bridge, project, store, identity := setup()
	key := server_key(&project, 7, .local)
	add_state(&key, 1)
	weak := identity.downgrade()
	release_scope(bridge, project, store, identity, &key)
	assert weak.upgrade() == none
	assert lv_fixture.lv_test_releases['7:logs'] == 1 && lv_fixture.lv_test_releases['7:rpc'] == 1
	assert lv_fixture.lv_test_bridge_drops == 1
}

fn test_expired_workspace_releases_the_temporary_store_owner() {
	mut store := native()
	store_id := store.id()
	weak_store := store.downgrade()
	mut workspace := native()
	weak_workspace := workspace.downgrade()
	workspace.release()
	request := OpenRequest{
		bridge: new_bridge(PlaceholderHost{})
		log_store: store.downgrade()
		workspace: weak_workspace
	}
	request.run()
	store.release()
	assert weak_store.upgrade() == none
	assert lv_fixture.lv_test_native_drops[store_id] == 1
}

fn release_scope(bridge arc.Arc[Bridge], project lsplogstore.Entity, store lsplogstore.Entity, identity lsplogstore.Entity, key &lsplogstore.LanguageServerLogKey) {
	mut view := new_view(bridge, project, store, identity)
	view.set_stream_enabled(key, .rpc, true)
}
