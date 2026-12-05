module daplog

import sync.arc

fn native_release(_ u64) {}

fn native_cancel(_ u64) {}

struct TestHost {
mut:
	releases           arc.Atomic[int] @[required]
	cancellations      arc.Atomic[int] @[required]
	created            int
	events             []string
	workers            []LogWorker
	queue              []LogStoreMessage
	entries            []EntryEvent
	release_handlers   []ProjectReleaseHandler
	dap_handlers       []ProjectEventHandler
	rpc_handlers       []RawLogHandler
	adapter_handlers   []RawLogHandler
	session_labels     []string
	session_has_client bool = true
	session_has_logs   bool = true
	session_exists     bool = true
	format             bool
	channel_closed     bool
	yield_pending      bool
	log_handlers       []LogEntryHandler
	forward_handlers   []ForwardHandler
	language_tasks     []LanguageTask
	buffers            []Entity
	languages          []Entity
	language_pending   bool
	language_error     bool
	editor_texts       map[u64]string
	workspace_handlers []WorkspaceHandler
	open_actions       []OpenLogsAction
	stores             []LogStore
	store_updates      int
	views              []DapLogView
	pane_items         []Entity
}

fn fixture(counter arc.Atomic[int], cancellations arc.Atomic[int]) TestHost {
	return TestHost{ releases: counter, cancellations: cancellations }
}

fn fixture_host() TestHost { return fixture(arc.new_atomic(0), arc.new_atomic(0)) }

fn (mut h TestHost) entity() Entity {
	h.created++
	return new_entity(u64(h.created), native_release, h.releases.clone())
}

fn (mut h TestHost) request() NativeRequest {
	return NativeRequest{ native: h.entity(), cancellations: h.cancellations.clone(), cancel: native_cancel }
}

fn (mut h TestHost) unbounded_channel() ChannelPair {
	return ChannelPair{ sender: h.entity(), receiver: h.entity() }
}

fn (mut h TestHost) spawn_worker(worker LogWorker, log_errors bool) {
	assert log_errors
	h.workers << worker
}

fn (mut h TestHost) poll_message(_ &Entity) MessagePoll {
	if h.queue.len > 0 {
		h.queue.reverse_in_place()
		message := h.queue.pop()
		h.queue.reverse_in_place()
		return MessagePoll{ state: .ready, messages: [message] }
	}
	return MessagePoll{ state: if h.channel_closed { .closed } else { .pending } }
}

fn (mut h TestHost) apply_store_update(owner &Entity, incoming StoreDelivery) {
	mut delivery := incoming
	defer { delivery.drop() }
	assert h.stores.len == 1 && h.stores[0].identity.id == owner.id(), 'native registry has no state for a live store'
	mut store := h.stores.pop()
	delivery.apply(mut store, mut h)
	h.stores << store
	h.store_updates++
}

fn (mut h TestHost) begin_yield() NativeRequest {
	h.events << 'yield'
	return h.request()
}

fn (mut h TestHost) poll_yield(_ &Entity) PollState {
	return if h.yield_pending { .pending } else { .ready }
}

fn (mut h TestHost) send_message(_ &Entity, message LogStoreMessage) bool {
	h.queue << message
	return true
}

fn (mut h TestHost) observe_release(_ &Entity, handler ProjectReleaseHandler) Entity {
	h.release_handlers << handler
	return h.entity()
}

fn (mut h TestHost) subscribe_dap(_ &Entity, handler ProjectEventHandler) Entity {
	h.dap_handlers << handler
	return h.entity()
}

fn (mut h TestHost) session_by_id(_ &WeakEntity, _ u64) ?Entity {
	if !h.session_exists { return none }
	return h.entity()
}

fn (mut h TestHost) session_snapshot(_ &Entity) SessionSnapshot {
	mut label := ?string(none)
	if h.session_labels.len > 0 { label = h.session_labels[0].clone() }
	return SessionSnapshot{
		adapter_name:     'lldb'
		label:            label
		has_adapter_logs: h.session_has_logs
		clients:          if h.session_has_client {
			[h.entity()]
		} else {
			[]Entity{}
		}
	}
}

fn (mut h TestHost) add_log_handler(_ &Entity, kind LogKind, handler RawLogHandler) {
	if kind == .rpc { h.rpc_handlers << handler } else { h.adapter_handlers << handler }
}

fn (mut h TestHost) format_dap_log_messages() bool { return h.format }

fn (mut h TestHost) pretty_json(message &string) ?string {
	if *message == '{"a":1}' { return '{\n  "a": 1\n}' }
	return none
}

fn (mut h TestHost) emit_entry(_ &WeakEntity, event EntryEvent) { h.entries << event }

fn (mut h TestHost) notify(_ &WeakEntity) { h.events << 'notify' }

fn (mut h TestHost) new_multiline_editor() Entity { return h.entity() }

fn (mut h TestHost) set_editor_text(editor &Entity, text string) {
	h.editor_texts[editor.id()] = text
}

fn (mut h TestHost) move_to_end(_ &Entity) { h.events << 'end' }

fn (mut h TestHost) set_editor_flags(_ &Entity, flags EditorFlags) {
	assert !flags.code_actions && !flags.bookmarks && !flags.breakpoints && !flags.git_diff_gutter && !flags.runnables && !flags.input_enabled && !flags.autoclose && flags.read_only
	prediction := flags.edit_predictions or { panic('explicit flag') }
	assert !prediction
	h.events << 'flags'
}

fn (mut h TestHost) subscribe_editor(_ &Entity, handler ForwardHandler) Entity {
	h.forward_handlers << handler
	return h.entity()
}

fn (mut h TestHost) subscribe_search(_ &Entity, handler ForwardHandler) Entity {
	h.forward_handlers << handler
	return h.entity()
}

fn (mut h TestHost) emit_forward(_ &WeakEntity, event Entity, kind ForwardKind) {
	mut owner := event
	owner.release()
	h.events << 'forward:${kind}'
}

fn (mut h TestHost) focus_handle() Entity { return h.entity() }

fn (mut h TestHost) subscribe_store(_ &Entity, handler LogEntryHandler) Entity {
	h.log_handlers << handler
	return h.entity()
}

fn (mut h TestHost) set_read_only(_ &Entity, value bool) { h.events << 'readonly:${value}' }

fn (mut h TestHost) editor_length(editor &Entity) u64 {
	return u64(h.editor_texts[editor.id()].len)
}

fn (mut h TestHost) edit_same_position(editor &Entity, position u64, text string, newline string) {
	old := h.editor_texts[editor.id()]
	assert position == u64(old.len)
	h.editor_texts[editor.id()] = old + text + newline
	h.events << 'append'
}

fn (mut h TestHost) clear_editor(editor &Entity) {
	h.editor_texts[editor.id()] = ''
	h.events << 'clear'
}

fn (mut h TestHost) focus_self(_ &WeakEntity) { h.events << 'focus' }

fn (mut h TestHost) singleton_buffer(_ &Entity) ?Entity {
	buffer := h.entity()
	h.buffers << buffer.clone()
	return buffer
}

fn (mut h TestHost) begin_language(_ &Entity, name string) NativeRequest {
	assert name == 'JSON'
	h.events << 'language'
	return h.request()
}

fn (mut h TestHost) poll_language(_ &Entity) LanguagePoll {
	if h.language_pending { return LanguagePoll{ state: .pending } }
	if h.language_error { return LanguagePoll{ state: .failed, message: 'missing' } }
	return LanguagePoll{ state: .ready, language: [h.entity()] }
}

fn (mut h TestHost) set_buffer_language(buffer &Entity, language []Entity) ! {
	h.events << 'set-language:${buffer.id()}:${language.len}'
	h.languages << language
}

fn (mut h TestHost) spawn_language(task LanguageTask) { h.language_tasks << task }

fn (mut h TestHost) log_error(message string) { h.events << 'error:${message}' }

fn (mut h TestHost) render_editor(_ &Entity) Entity {
	h.events << 'render'
	return h.entity()
}

fn (mut h TestHost) to_editor_item_events(_ &Entity) []Entity {
	h.events << 'item-events'
	return [h.entity()]
}

fn (mut h TestHost) editor_clear_matches(_ &Entity) { h.events << 'clear-matches' }

fn (mut h TestHost) editor_update_matches(_ &Entity, matches &[]SearchMatch, active ?uint, token SearchToken) {
	h.events << 'matches:${matches.len}:${active or { 99 }}:${token.value}'
}

fn (mut h TestHost) editor_query_suggestion(_ &Entity, seed ?SeedQuery) string {
	return if seed == none { 'default' } else { 'seeded' }
}

fn (mut h TestHost) editor_activate_match(_ &Entity, index uint, matches &[]SearchMatch, token SearchToken) {
	h.events << 'activate:${index}:${matches.len}:${token.value}'
}

fn (mut h TestHost) editor_select_matches(_ &Entity, matches &[]SearchMatch, token SearchToken) {
	h.events << 'select:${matches.len}:${token.value}'
}

fn (mut h TestHost) editor_find_matches(_ &Entity, query Entity) SearchTask {
	h.events << 'find'
	return SearchTask{ native: query }
}

fn (mut h TestHost) editor_active_match_index(_ &Entity, direction Direction, matches &[]SearchMatch, token SearchToken) ?uint {
	h.events << 'active:${direction}:${matches.len}:${token.value}'
	return 1
}

fn (mut h TestHost) allocate_identity(kind string) Entity {
	h.events << 'identity:${kind}'
	return h.entity()
}

fn (mut h TestHost) store_log_store(identity Entity, store LogStore) Entity {
	h.stores << store
	return identity
}

fn (mut h TestHost) observe_workspaces(handler WorkspaceHandler) { h.workspace_handlers << handler }

fn (mut h TestHost) register_open_logs(_ &Entity, action OpenLogsAction) {
	h.open_actions << action
}

fn (mut h TestHost) store_log_view(identity Entity, view DapLogView) Entity {
	h.views << view
	return identity
}

fn (mut h TestHost) add_active_pane_item(_ &Entity, item Entity, focus bool) {
	assert focus
	h.pane_items << item
}

fn add_session(mut store LogStore, project &Entity, id u64, mut h TestHost) {
	store.add_debug_session(OwnedIdentifier{ session_id: id, project: project.downgrade() }, h.entity(), mut h)
}

fn make_message(project &Entity, id u64, kind IoKind, command ?string, text string) LogStoreMessage {
	return LogStoreMessage{ id: OwnedIdentifier{ session_id: id, project: project.downgrade() }, kind: kind, command: command, message: text }
}

fn test_rpc_separators_initialization_filter_and_independent_direction() {
	mut h := fixture_host()
	owner := h.entity()
	mut store := new_log_store(&owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	store.add_debug_adapter_message(make_message(&project, 1, .stdin, 'initialize', 'one'), mut h)
	store.add_debug_adapter_message(make_message(&project, 1, .stdin, 'threads', 'two'), mut h)
	store.add_debug_adapter_message(make_message(&project, 1, .stdout, 'launch', 'three'), mut h)
	store.add_debug_adapter_message(make_message(&project, 1, .stderr, 'attach', 'four'), mut h)
	weak := project.downgrade()
	id := identifier(1, &weak)
	lines := store.rpc_messages_for_session(&id) or { panic('rpc') }
	assert *lines.values() == ['// Send', 'one', 'two', '// Receive', 'three', 'four']
	initial := store.initialization_sequence_for_session(&id) or { panic('init') }
	assert *initial.values() == ['// Send', 'one', '// Receive', 'three', 'four']
	assert h.entries.len == 6 && MessageKind.send.label() == '// Send'
}

fn test_queue_bound_is_source_limit_plus_one_and_json_fallback() {
	mut h := fixture_host()
	owner := h.entity()
	mut store := new_log_store(&owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	for i in 0 .. 260 {
		store.add_debug_adapter_log(make_message(&project, 1, .stdout, none, i.str()), mut h)
	}
	assert store.projects[0].debug_sessions[0].log_messages.len == 256
	assert store.projects[0].debug_sessions[0].log_messages[0] == '4'
	h.format = true
	store.add_debug_adapter_log(make_message(&project, 1, .stdout, none, '{"a":1}'), mut h)
	store.add_debug_adapter_log(make_message(&project, 1, .stderr, none, 'oops'), mut h)
	lines := store.projects[0].debug_sessions[0].log_messages.clone()
	assert lines[254] == '{\n  "a": 1\n}' && lines[255] == 'stderr: oops'
	before := h.entries.len
	store.add_debug_adapter_log(make_message(&project, 88, .stdout, none, 'missing'), mut h)
	assert h.entries.len == before
}

fn test_sessions_order_duplicate_no_client_fallback_and_keep_nine_terminated() {
	mut h := fixture_host()
	owner := h.entity()
	mut store := new_log_store(&owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	h.session_has_client = false
	for id in [u64(12), 2, 4, 1, 10, 3, 9, 8, 7, 6, 5, 11] {
		add_session(mut store, &project, id, mut h)
	}
	assert store.projects[0].debug_sessions.len == 12 && h.rpc_handlers.len == 0
	assert store.projects[0].debug_sessions[0].session_label == 'Session 1 (child)'
	add_session(mut store, &project, 1, mut h)
	assert store.projects[0].debug_sessions.len == 12
	for i in 0 .. store.projects[0].debug_sessions.len {
		store.projects[0].debug_sessions[i].is_terminated = true
	}
	store.projects[0].debug_sessions[10].is_terminated = false
	store.clean_sessions(mut h)
	assert store.projects[0].debug_sessions.len == 10
	assert store.projects[0].debug_sessions[8].id == 9 && store.projects[0].debug_sessions[9].id == 11
}

fn test_project_callbacks_start_shutdown_release_and_replace_subscriptions() {
	mut h := fixture_host()
	owner := h.entity()
	mut store := new_log_store(&owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	handler := h.dap_handlers.pop()
	handler.handle(mut store, DapEvent{ kind: .client_started, session_id: 5 }, mut h)
	assert store.projects[0].debug_sessions.len == 1 && h.rpc_handlers.len == 1 && h.adapter_handlers.len == 1
	handler.handle(mut store, DapEvent{ kind: .client_shutdown, session_id: 5 }, mut h)
	assert store.projects[0].debug_sessions[0].is_terminated
	store.add_project(&project, mut h)
	assert store.projects.len == 1 && store.projects[0].debug_sessions.len == 0
	release := h.release_handlers.pop()
	release.handle(mut store)
	assert store.projects.len == 0
}

fn live_store_worker_scope(counter arc.Atomic[int], cancellations arc.Atomic[int]) int {
	mut h := fixture(counter, cancellations)
	owner := h.entity()
	mut store := new_log_store(&owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	handler := h.adapter_handlers.pop()
	text := 'payload'
	handler.handle(.stderr, none, &text, mut h)
	mut worker := h.workers.pop()
	assert worker.kind == .adapter
	h.stores << store
	assert worker.poll(mut h) == .pending
	assert h.stores[0].projects[0].debug_sessions[0].log_messages == ['stderr: payload'] && h.events[h.events.len - 1] == 'yield'
	assert h.store_updates == 1
	h.yield_pending = true
	assert worker.poll(mut h) == .pending
	h.yield_pending = false
	h.channel_closed = true
	assert worker.poll(mut h) == .closed
	mut rpc_worker := h.workers.pop()
	assert rpc_worker.kind == .rpc
	h.queue << make_message(&project, 1, .stdin, 'initialize', 'rpc payload')
	assert rpc_worker.poll(mut h) == .pending
	assert h.stores[0].projects[0].debug_sessions[0].rpc.messages == ['// Send', 'rpc payload']
	assert h.stores[0].projects[0].debug_sessions[0].rpc.initialization_sequence == [
		'// Send',
		'rpc payload',
	]
	assert h.store_updates == 2
	assert rpc_worker.poll(mut h) == .closed
	return h.created
}

fn test_native_log_callback_owned_payload_and_worker_yield_boundaries() {
	counter := arc.new_atomic(0)
	cancellations := arc.new_atomic(0)
	created := live_store_worker_scope(counter.clone(), cancellations.clone())
	assert counter.load() == created
	assert cancellations.load() == 0
}

fn test_view_initial_selection_editor_flags_and_new_entry_filtering() {
	mut h := fixture_host()
	store_owner := h.entity()
	mut store := new_log_store(&store_owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	add_session(mut store, &project, 3, mut h)
	store.add_debug_adapter_log(make_message(&project, 3, .stdout, none, 'before'), mut h)
	view_owner := h.entity()
	mut view := new_log_view(&view_owner, project.clone(), store_owner.clone(), &store, mut h)
	selected := view.current_view or { panic('selection') }
	assert selected.session_id == 3 && selected.kind == .adapter_logs
	assert h.editor_texts[view.editor.id()] == 'before\n' && h.events[h.events.len - 1] == 'focus'
	handler := h.log_handlers.pop()
	wrong := EntryEvent{ id: OwnedIdentifier{ session_id: 1, project: project.downgrade() }, entry: 'skip', kind: .adapter }
	handler.handle(mut view, &wrong, mut h)
	event := EntryEvent{ id: OwnedIdentifier{ session_id: 3, project: project.downgrade() }, entry: ' \u00a0trimmed\u3000 ', kind: .adapter }
	handler.handle(mut view, &event, mut h)
	assert h.editor_texts[view.editor.id()] == 'before\ntrimmed\n'
	assert h.events[h.events.len - 3..] == ['readonly:false', 'append', 'readonly:true']
}

fn test_view_switch_language_weak_rpc_and_strong_initialization_lifetimes() {
	mut h := fixture_host()
	store_owner := h.entity()
	mut store := new_log_store(&store_owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	view_owner := h.entity()
	mut view := new_log_view(&view_owner, project.clone(), store_owner.clone(), &store, mut h)
	weak_project := project.downgrade()
	id := identifier(1, &weak_project)
	view.show_rpc_trace_for_server(&id, &store, mut h)
	mut rpc := h.language_tasks.pop()
	h.language_pending = true
	assert rpc.poll(mut h) == .pending
	h.buffers = []Entity{}
	h.language_pending = false
	assert rpc.poll(mut h) == .ready
	assert h.events[h.events.len - 1].starts_with('error:buffer entity was released')
	view.show_initialization_sequence_for_server(&id, &store, mut h)
	mut initial := h.language_tasks.pop()
	probe := h.buffers[h.buffers.len - 1].downgrade()
	h.buffers = []Entity{}
	mut live := probe.upgrade() or { panic('initialization task owns buffer') }
	live.release()
	h.language_error = true
	assert initial.poll(mut h) == .ready
	assert probe.upgrade() == none
	assert h.events[h.events.len - 1].ends_with(':0')
	assert h.cancellations.load() == 0
}

fn test_toolbar_rows_order_selection_clear_only_display_and_active_item_rules() {
	mut h := fixture_host()
	store_owner := h.entity()
	mut store := new_log_store(&store_owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	h.session_has_logs = false
	add_session(mut store, &project, 2, mut h)
	view_owner := h.entity()
	mut view := new_log_view(&view_owner, project.clone(), store_owner.clone(), &store, mut h)
	toolbar_owner := h.entity()
	mut toolbar := new_toolbar(&toolbar_owner)
	mut active := [view_owner.clone()]
	assert toolbar.set_active_pane_item(&active, mut h) == .primary_left
	active = []Entity{}
	root := toolbar.render(&view, &store, mut h)
	assert root.children[0].children[0].text == 'lldb - Session 2 (child) - RPC Messages'
	rows := root.children[0].menus[0].build()
	assert rows.len == 7 && rows[0].children[0].text == 'lldb - Session 2 (child)' && rows[1].children[0].text == 'RPC Messages'
	rows[4].selections[0].handle(mut view, &store, mut h)
	selection := view.current_view or { panic('selection') }
	assert selection.session_id == 1 && selection.kind == .adapter_logs
	root.children[1].children[0].clears[0].handle(&toolbar, &view, mut h)
	assert h.events[h.events.len - 3..] == ['readonly:false', 'clear', 'readonly:true']
	assert toolbar.set_active_pane_item(&[]Entity{}, mut h) == .hidden
	empty := toolbar.render(&view, &store, mut h)
	assert empty.kind == .empty
}

fn test_readonly_search_delegation_and_item_focus() {
	mut h := fixture_host()
	store_owner := h.entity()
	store := new_log_store(&store_owner, mut h)
	project := h.entity()
	view_owner := h.entity()
	mut view := new_log_view(&view_owner, project, store_owner.clone(), &store, mut h)
	matches := [SearchMatch{ native: h.entity() }]
	token := SearchToken{ value: 8 }
	view.clear_matches(mut h)
	view.update_matches(&matches, 0, token, mut h)
	view.activate_match(0, &matches, token, mut h)
	view.select_matches(&matches, token, mut h)
	assert view.query_suggestion(none, mut h) == 'default'
	assert view.active_match_index(.next, &matches, token, mut h) == ?uint(1)
	before := h.events.len
	query := h.entity()
	view.replace(&matches[0], &query, token)
	assert h.events.len == before
	task := view.find_matches(query, mut h)
	assert task.native.id() > 0
	options := view.supported_options()
	assert options.case && options.word && options.regex && options.find_in_results && options.select_all && !options.replacement && !options.selection
	assert view.tab_content_text() == 'DAP Logs' && view.telemetry_event_text() == none
	searchable := view.as_searchable(&view_owner) or { panic('searchable') }
	assert searchable.id() == view_owner.id()
	focus := view.focus_handle()
	assert focus.id() == view.focus.id()
	root := view.render(mut h)
	assert root.kind == .native
}

fn test_workspace_initialization_skips_headless_and_opens_focused_view() {
	mut h := fixture_host()
	init(mut h)
	handler := h.workspace_handlers.pop()
	workspace := h.entity()
	project := h.entity()
	mut store := h.stores.pop()
	handler.handle(&workspace, &project, false, mut store, mut h)
	assert store.projects.len == 0
	handler.handle(&workspace, &project, true, mut store, mut h)
	assert store.projects.len == 1 && h.open_actions.len == 1
	action := h.open_actions.pop()
	action.handle(&workspace, project.clone(), &store, mut h)
	assert h.views.len == 1 && h.pane_items.len == 1
}

fn whole_scope(counter arc.Atomic[int], cancellations arc.Atomic[int]) int {
	mut h := fixture(counter, cancellations)
	store_owner := h.entity()
	mut store := new_log_store(&store_owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	store.add_debug_adapter_message(make_message(&project, 1, .stdin, 'initialize', '{"a":1}'), mut h)
	view_owner := h.entity()
	mut view := new_log_view(&view_owner, project.clone(), store_owner.clone(), &store, mut h)
	weak := project.downgrade()
	id := identifier(1, &weak)
	view.show_initialization_sequence_for_server(&id, &store, mut h)
	mut language := h.language_tasks.pop()
	assert language.poll(mut h) == .ready
	toolbar_owner := h.entity()
	mut toolbar := new_toolbar(&toolbar_owner)
	mut active := [view_owner.clone()]
	toolbar.set_active_pane_item(&active, mut h)
	active = []Entity{}
	root := toolbar.render(&view, &store, mut h)
	menu := root.children[0].menus[0].build()
	assert menu.len == 4
	root.children[1].children[0].clears[0].handle(&toolbar, &view, mut h)
	return h.created
}

fn test_full_store_view_menu_language_and_subscription_native_owners_release() {
	counter := arc.new_atomic(0)
	cancelled := arc.new_atomic(0)
	created := whole_scope(counter.clone(), cancelled.clone())
	assert counter.load() == created
	assert cancelled.load() == 0
}

fn worker_after_store_destruction(mut h TestHost) LogWorker {
	mut owner := h.entity()
	mut store := new_log_store(&owner, mut h)
	project := h.entity()
	store.add_project(&project, mut h)
	add_session(mut store, &project, 1, mut h)
	worker := h.workers.pop()
	h.queue << make_message(&project, 1, .stderr, none, 'discarded')
	h.queue << make_message(&project, 1, .stderr, none, 'also discarded')
	owner.release()
	return worker
}

fn weak_store_worker_scope(counter arc.Atomic[int], cancelled arc.Atomic[int]) int {
	mut h := fixture(counter, cancelled)
	mut worker := worker_after_store_destruction(mut h)
	assert worker.store.upgrade() == none
	assert h.stores.len == 0
	assert worker.poll(mut h) == .pending
	assert h.entries.len == 0 && h.store_updates == 0 && h.queue.len == 1
	assert h.events[h.events.len - 1] == 'yield'
	h.yield_pending = true
	assert worker.poll(mut h) == .pending
	assert h.queue.len == 1
	h.yield_pending = false
	assert worker.poll(mut h) == .pending
	assert h.queue.len == 0 && h.store_updates == 0
	assert h.events[h.events.len - 1] == 'yield'
	h.channel_closed = true
	assert worker.poll(mut h) == .closed
	assert worker.poll(mut h) == .closed
	return h.created
}

fn test_worker_weak_store_expiry_discards_then_yields_without_leaking() {
	counter := arc.new_atomic(0)
	cancelled := arc.new_atomic(0)
	created := weak_store_worker_scope(counter.clone(), cancelled.clone())
	assert counter.load() == created && cancelled.load() == 0
}

fn weak_language_scope(counter arc.Atomic[int], cancelled arc.Atomic[int]) int {
	mut h := fixture(counter, cancelled)
	mut buffer := h.entity()
	weak := buffer.downgrade()
	mut task := LanguageTask{ request: h.request(), weak_buffers: [weak.clone()], log_errors: true }
	h.language_pending = true
	assert task.poll(mut h) == .pending
	buffer.release()
	h.language_pending = false
	assert task.poll(mut h) == .ready
	assert h.events[h.events.len - 1].starts_with('error:buffer entity was released')
	return h.created
}

fn test_completed_language_result_is_released_when_weak_target_is_gone() {
	counter := arc.new_atomic(0)
	cancelled := arc.new_atomic(0)
	created := weak_language_scope(counter.clone(), cancelled.clone())
	assert counter.load() == created && cancelled.load() == 0
}

fn cancelled_language_scope(mut h TestHost) {
	mut task := LanguageTask{ request: h.request(), buffers: [h.entity()] }
	h.language_pending = true
	assert task.poll(mut h) == .pending
}

fn test_pending_language_task_cancels_once_when_dropped() {
	mut h := fixture_host()
	cancelled_language_scope(mut h)
	assert h.cancellations.load() == 1
}
