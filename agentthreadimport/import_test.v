// vtest vflags: -ownership -gc none
module agentthreadimport

__global (
	fixture_created  int
	fixture_released int
	fixture_polls    map[string]int
)

fn release_fixture(_ u64) { fixture_released++ }

fn native_fixture(id u64) Handle {
	fixture_created++
	return handle(id, release_fixture)
}

struct ConnectionScript implements IClone {
mut:
	pending_polls int
	failed        bool
	error_text    string
	connection_id u64
}

struct PageScript implements IClone {
mut:
	pending_polls int
	failed        bool
	error_text    string
	sessions      []SessionInfo
	next_cursor   ?string
}

fn page_cursor(script &PageScript) ?string {
	if cursor := script.next_cursor { return cursor.clone() }
	return none
}

struct FixtureConnectionFuture implements Drop {
mut:
	script   ConnectionScript
	lease    Handle @[required]
	key      string
	released bool
}

fn (mut future FixtureConnectionFuture) poll() ConnectionPoll {
	fixture_polls[future.key] = fixture_polls[future.key] + 1
	if future.script.pending_polls > 0 {
		future.script.pending_polls--
		return ConnectionPoll{ pending: true }
	}
	if future.script.failed { return ConnectionPoll{ errors: [future.script.error_text.clone()] } }
	return ConnectionPoll{ connections: [native_fixture(future.script.connection_id)] }
}

fn (mut future FixtureConnectionFuture) drop() {
	if future.released { return }
	future.released = true
	future.lease.drop()
}

struct FixturePageFuture implements Drop {
mut:
	script   PageScript
	lease    Handle @[required]
	key      string
	released bool
}

fn (mut future FixturePageFuture) poll() !SessionPagePoll {
	fixture_polls[future.key] = fixture_polls[future.key] + 1
	if future.script.pending_polls > 0 {
		future.script.pending_polls--
		return SessionPagePoll{ pending: true }
	}
	if future.script.failed { return error(future.script.error_text.clone()) }
	return SessionPagePoll{ responses: [SessionListResponse{ sessions: future.script.sessions.clone(), next_cursor: page_cursor(&future.script) }] }
}

fn (mut future FixturePageFuture) drop() {
	if future.released { return }
	future.released = true
	future.lease.drop()
	unsafe { future.script.sessions.free() }
}

struct FixtureHost implements Drop {
mut:
	dismissed          map[string]bool
	channel            ?ReleaseChannel = .stable
	channel_paths      map[string]bool
	channel_has        map[u64]bool
	channel_errors     map[u64]bool
	channel_threads    map[u64][]ThreadMetadata
	agents             []string
	names              map[string]string
	icons              map[string]string
	registry           map[string]RegistryAgent
	infos              []WorkspaceInfo
	remotes            map[u64][]Handle
	connection_scripts map[string]ConnectionScript
	unsupported        map[u64]bool
	page_scripts       map[string]PageScript
	metadata           []ThreadMetadata
	saved              []ThreadMetadata
	deferred           []DeferredFetch
	fetch_jobs         []AgentFetchDelivery
	cross_jobs         []CrossChannelImport
	toasts             []Toast
	logs               []string
	events             []string
	notifications      int
	dismiss_events     int
	next_id            int
	next_lease         u64 = 30000
}

fn (mut host FixtureHost) drop() {
	unsafe {
		host.infos.free()
		host.remotes.free()
		host.page_scripts.free()
		host.metadata.free()
		host.saved.free()
		host.channel_threads.free()
		host.deferred.free()
		host.fetch_jobs.free()
		host.cross_jobs.free()
	}
}

fn (mut host FixtureHost) onboarding_dismissed(key &string) bool { return host.dismissed[*key] }

fn (mut host FixtureHost) set_onboarding_dismissed(key &string, value bool) {
	host.dismissed[*key] = value
}

fn (mut host FixtureHost) current_channel() ?ReleaseChannel { return host.channel }

fn (mut host FixtureHost) all_channels() []ReleaseChannel {
	return [.stable, .preview, .nightly, .dev]
}

fn (mut host FixtureHost) channel_display_name(channel ReleaseChannel) string {
	return channel.str()
}

fn (mut host FixtureHost) channel_dev_name(channel ReleaseChannel) string { return channel.str() }

fn (mut host FixtureHost) database_directory() string {
	host.events << 'database_directory'
	return '/db'
}

fn (mut host FixtureHost) database_path(root &string, channel ReleaseChannel) string {
	return '${*root}/${channel}'
}

fn (mut host FixtureHost) path_exists(path &string) bool { return host.channel_paths[*path] }

fn (mut host FixtureHost) open_database(path &string) !Handle {
	host.events << 'open:${*path}'
	for channel in host.all_channels() {
		if path.ends_with(channel.str()) { return native_fixture(u64(int(channel)) + 100) }
	}
	return error('missing database')
}

fn (mut host FixtureHost) database_has_threads(database &Handle, query &string) !bool {
	assert *query == channel_threads_query
	if host.channel_errors[database.identity()] { return error('query failed') }
	return host.channel_has[database.identity()]
}

fn (mut host FixtureHost) list_thread_metadata(database &Handle) ![]ThreadMetadata {
	if host.channel_errors[database.identity()] { return error('query failed') }
	return host.channel_threads[database.identity()].clone()
}

fn (mut host FixtureHost) external_agents(_ &Handle) []string { return host.agents.clone() }

fn (mut host FixtureHost) server_display_name(_ &Handle, id &string) ?string {
	if name := host.names[*id] { return name.clone() }
	return none
}

fn (mut host FixtureHost) server_icon(_ &Handle, id &string) ?string {
	if icon := host.icons[*id] { return icon.clone() }
	return none
}

fn (mut host FixtureHost) registry_agent(_ &Handle, id &string) ?RegistryAgent {
	if agent := host.registry[*id] { return agent.clone() }
	return none
}

fn (mut host FixtureHost) lowercase(value &string) string { return value.to_lower() }

fn (mut host FixtureHost) new_focus_handle() Handle { return native_fixture(5) }

fn (mut host FixtureHost) workspace_infos(_ &Handle) []WorkspaceInfo {
	mut infos := []WorkspaceInfo{}
	for item in &host.infos {
		infos << WorkspaceInfo{ is_local: item.is_local, is_remote: item.is_remote, connection_store: item.connection_store.clone() }
	}
	return infos
}

fn (mut host FixtureHost) remote_connection_options(store &Handle) []Handle {
	return host.remotes[store.identity()].clone()
}

fn (mut host FixtureHost) agent_server(id &string) Handle {
	host.events << 'server:${*id}'
	return native_fixture(6)
}

fn (mut host FixtureHost) request_connection(store &Handle, id &string, server Handle) ConnectionFuture {
	mut server_owner := server
	defer { server_owner.drop() }
	assert server_owner.identity() == 6
	key := '${*id}:${store.identity()}'
	host.events << 'connect:${key}'
	script := host.connection_scripts[key] or { ConnectionScript{ connection_id: store.identity() + 1000 } }
	host.next_lease++
	return FixtureConnectionFuture{ script: script, lease: native_fixture(host.next_lease), key: 'connection:${key}' }
}

fn (mut host FixtureHost) session_list(connection &Handle) []Handle {
	host.events << 'list:${connection.identity()}'
	if host.unsupported[connection.identity()] { return []Handle{} }
	return [native_fixture(connection.identity() + 1000)]
}

fn (mut host FixtureHost) list_sessions(list &Handle, request SessionListRequest) SessionPageFuture {
	key := '${list.identity()}:' + if cursor := request.cursor { 'some:${cursor}' } else { 'none' }
	host.events << 'page:${key}'
	script := host.page_scripts[key] or { PageScript{} }
	host.next_lease++
	return FixturePageFuture{ script: script, lease: native_fixture(host.next_lease), key: 'page:${key}' }
}

fn (mut host FixtureHost) metadata_entries() []ThreadMetadata { return host.metadata.clone() }

fn (mut host FixtureHost) new_thread_id() string {
	host.next_id++
	return 'thread-${host.next_id}'
}

fn (mut host FixtureHost) now_utc() Timestamp {
	host.events << 'now'
	return Timestamp{ seconds: 123 }
}

fn (mut host FixtureHost) worktree_paths(paths &FolderPaths) WorktreePaths {
	return WorktreePaths{ paths: paths.paths.clone() }
}

fn (mut host FixtureHost) save_all(threads []ThreadMetadata) { host.saved << threads }

fn (mut host FixtureHost) defer_fetch(job DeferredFetch) { host.deferred << job }

fn (mut host FixtureHost) detach_agent_fetch(job AgentFetchDelivery) { host.fetch_jobs << job }

fn (mut host FixtureHost) detach_cross_channel(job CrossChannelImport) { host.cross_jobs << job }

fn (mut host FixtureHost) notify() { host.notifications++ }

fn (mut host FixtureHost) emit_dismiss() { host.dismiss_events++ }

fn (mut host FixtureHost) focus(handle &Handle) { host.events << 'focus:${handle.identity()}' }

fn (mut host FixtureHost) secondary_confirm_binding() []Handle { return []Handle{} }

fn (mut host FixtureHost) show_toast(workspace &Handle, toast Toast) ! {
	assert workspace.identity() == 3
	host.toasts << toast
}

fn (mut host FixtureHost) log(level LogLevel, message string) { host.logs << '${level}:${message}' }

fn session(id string, dirs bool) SessionInfo {
	return SessionInfo{
		session_id: id
		work_dirs:  if dirs {
			?FolderPaths(FolderPaths{ paths: ['/project'] })
		} else {
			none
		}
	}
}

fn fixture_modal(workspace &Handle, multi &Handle, mut host FixtureHost) SharedCell[ThreadImportModal] {
	return new_modal(native_fixture(1), native_fixture(2), workspace.downgrade(), multi.downgrade(), mut host)
}

fn test_counts_are_per_agent_but_collection_deduplicates_globally_before_folder_check() {
	mut host := FixtureHost{}
	remote := native_fixture(80)
	groups := [
		SessionByAgent{
			agent_id:          'a'
			remote_connection: [remote.clone()]
			sessions:          [session('existing', true), session('same', true),
				session('hidden', false), session('hidden', true)]
		},
		SessionByAgent{
			agent_id: 'b'
			sessions: [session('same', true),
				SessionInfo{ session_id: 'new', work_dirs: FolderPaths{ paths: []string{} }, title: 'named', updated_at: Timestamp{ seconds: 7 }, created_at: Timestamp{ seconds: 2 } }]
		},
	]
	existing := {
		'existing': true
	}
	counts := count_importable_threads_by_agent(&groups, &existing)
	assert counts['a'] == 1 && counts['b'] == 2
	threads := collect_importable_threads(groups, existing, mut host)
	assert threads.len == 2
	assert threads[0].session_id or { '' } == 'same'
	assert threads[0].agent_id == 'a'
	assert threads[0].remote_connection[0].identity() == 80
	assert threads[0].updated_at.seconds == 123
	assert threads[0].archived && threads[0].title_override == none && threads[0].interacted_at == none
	assert threads[1].title or { '' } == 'named'
	assert threads[1].updated_at.seconds == 7
	assert (threads[1].created_at or { Timestamp{} }).seconds == 2
	assert host.events == ['now']
}

fn test_store_selection_consumes_first_local_even_without_panel_and_keeps_all_remotes() {
	mut host := FixtureHost{
		infos: [WorkspaceInfo{ is_local: true },
			WorkspaceInfo{ is_local: true, connection_store: [native_fixture(10)] },
			WorkspaceInfo{ is_remote: true, connection_store: [native_fixture(11)] },
			WorkspaceInfo{ is_remote: true, connection_store: [native_fixture(12)] },
			WorkspaceInfo{ connection_store: [native_fixture(13)] }]
	}
	multi := native_fixture(4)
	stores := resolve_agent_connection_stores(&multi, mut host)
	assert stores.len == 2 && stores[0].identity() == 11 && stores[1].identity() == 12
}

fn test_modal_catalog_fallback_sort_navigation_and_import_selection() {
	mut host := FixtureHost{
		agents:   ['z', 'b', 'a']
		names:    {
			'z': 'Zeta'
		}
		icons:    {
			'z': 'server.svg'
		}
		registry: {
			'b': RegistryAgent{ display_name: 'Beta', icon_path: 'registry.svg' }
		}
		metadata: [ThreadMetadata{ session_id: 'old' }]
	}
	workspace := native_fixture(3)
	multi := native_fixture(4)
	owner := fixture_modal(&workspace, &multi, mut host)
	assert acp_onboarding_dismissed(mut host)
	assert !cross_channel_onboarding_dismissed(mut host)
	dismiss_cross_channel_onboarding(mut host)
	assert cross_channel_onboarding_dismissed(mut host)
	assert host.deferred.len == 1
	mut guard := write_recover(&owner)
	mut modal := unsafe { guard.get() }
	assert modal.agent_ids() == ['a', 'b', 'z']
	assert modal.agent_entries[1].icon_path or { '' } == 'registry.svg'
	assert modal.agent_entries[2].icon_path or { '' } == 'server.svg'
	modal.agent_import_statuses['a'] = AgentImportStatus{ kind: .ready, importable_count: 1 }
	modal.agent_import_statuses['b'] = AgentImportStatus{ kind: .unsupported }
	modal.agent_import_statuses['z'] = AgentImportStatus{ kind: .ready, importable_count: 1 }
	modal.select_previous(mut host)
	assert modal.selected_index or { -1 } == 2
	modal.select_next(mut host)
	assert modal.selected_index or { -1 } == 0
	modal.confirm(mut host)
	assert 'a' in modal.unchecked_agents
	modal.toggle_agent_checked('b', mut host)
	assert 'b' !in modal.unchecked_agents
	modal.sessions_by_agent = [
		SessionByAgent{ agent_id: 'a', sessions: [session('a-new', true)] },
		SessionByAgent{ agent_id: 'z', sessions: [session('old', true), session('z-new', true)] },
	]
	modal.import_threads(mut host)
	assert host.saved.len == 1 && host.saved[0].agent_id == 'z'
	assert !modal.is_importing && host.dismiss_events == 1
	assert host.toasts[0].message == 'Imported 1 thread.'
	assert host.toasts[0].small_icon
	guard.drop()
}

fn test_pagination_waits_and_stops_on_identical_cursor_preserving_empty_cursor() {
	mut host := FixtureHost{
		page_scripts: {
			'55:none':  PageScript{ pending_polls: 1, sessions: [session('one', true)], next_cursor: '' }
			'55:some:': PageScript{ sessions: [session('two', true)], next_cursor: '' }
		}
	}
	mut task := collect_all_sessions('agent', []Handle{}, native_fixture(55))
	assert task.poll(mut host)!.pending
	result := task.poll(mut host)!
	assert !result.pending && result.groups[0].sessions.len == 2
	assert host.events == ['page:55:none', 'page:55:some:']
	assert fixture_polls['page:55:none'] >= 2
}

fn test_fetch_waits_for_all_connections_before_pages_and_success_wins_over_errors() {
	mut host := FixtureHost{
		connection_scripts: {
			'a:10': ConnectionScript{ pending_polls: 1, connection_id: 100 }
			'a:11': ConnectionScript{ failed: true, error_text: 'offline' }
		}
		page_scripts:       {
			'1100:none': PageScript{ sessions: [session('ok', true)] }
		}
	}
	mut task := fetch_sessions_for_agent('a', map[string]bool{}, [native_fixture(10),
		native_fixture(11)], mut host)
	assert task.poll(mut host).pending
	assert 'list:100' !in host.events
	assert fixture_polls['connection:a:11'] > 0
	result := task.poll(mut host)
	assert !result.pending
	assert result.results[0].status.kind == .ready
	assert result.results[0].status.importable_count == 1
	assert host.logs == ['warning:Failed to connect to a to list sessions: offline']
}

fn test_fetch_status_precedence_and_empty_error_message() {
	mut unsupported := FixtureHost{
		unsupported:        {
			u64(1010): true
		}
		connection_scripts: {
			'a:11': ConnectionScript{ failed: true, error_text: 'offline' }
		}
	}
	mut first := fetch_sessions_for_agent('a', map[string]bool{}, [native_fixture(10),
		native_fixture(11)], mut unsupported)
	assert first.poll(mut unsupported).results[0].status.kind == .unsupported
	mut error_host := FixtureHost{
		page_scripts: {
			'2010:none': PageScript{ failed: true, error_text: '' }
		}
	}
	mut second := fetch_sessions_for_agent('a', map[string]bool{}, [native_fixture(10)], mut error_host)
	result := second.poll(mut error_host)
	assert result.results[0].status.kind == .failed && result.results[0].status.message == ''
	mut none_host := FixtureHost{}
	mut third := fetch_sessions_for_agent('a', map[string]bool{}, []Handle{}, mut none_host)
	assert third.poll(mut none_host).results[0].status.kind == .unsupported
}

fn test_deferred_fetch_updates_modal_and_releases_temporary_entity_owners() {
	mut host := FixtureHost{
		agents:       ['a']
		infos:        [WorkspaceInfo{ is_local: true, connection_store: [native_fixture(10)] }]
		page_scripts: {
			'2010:none': PageScript{ sessions: [session('session', true)] }
		}
	}
	workspace := native_fixture(3)
	multi := native_fixture(4)
	owner := fixture_modal(&workspace, &multi, mut host)
	job := host.deferred.pop()
	job.run(mut host)
	assert multi.strong_count() == 1
	assert host.fetch_jobs.len == 1
	mut fetch := host.fetch_jobs.pop()
	assert fetch.poll(mut host)
	assert owner.strong_count() == 1
	mut guard := read_recover(&owner)
	assert !guard.get().is_fetching_sessions
	assert guard.get().sessions_by_agent.len == 1
	assert guard.get().agent_import_statuses['a'].kind == .ready
	guard.drop()
}

fn test_failed_workspace_and_empty_catalog_paths() {
	mut host := FixtureHost{ agents: ['a'] }
	workspace := native_fixture(3)
	mut multi := native_fixture(4)
	owner := fixture_modal(&workspace, &multi, mut host)
	multi.drop()
	fetch_sessions(&owner, mut host)
	mut guard := read_recover(&owner)
	assert guard.get().last_error or { '' } == 'Could not find workspace to import from.'
	assert guard.get().agent_import_statuses['a'].kind == .failed
	guard.drop()
	mut empty := FixtureHost{}
	multi2 := native_fixture(4)
	empty_owner := fixture_modal(&workspace, &multi2, mut empty)
	fetch_sessions(&empty_owner, mut empty)
	assert empty.fetch_jobs.len == 0 && empty.logs.len == 0
}

fn test_render_describes_all_states_footer_precedence_and_dispatches_captured_rows() {
	mut host := FixtureHost{ agents: ['a', 'b', 'c', 'd'] }
	workspace := native_fixture(3)
	multi := native_fixture(4)
	owner := fixture_modal(&workspace, &multi, mut host)
	mut guard := write_recover(&owner)
	mut modal := unsafe { guard.get() }
	modal.agent_import_statuses = {
		'a': AgentImportStatus{ kind: .loading }
		'b': AgentImportStatus{ kind: .ready, importable_count: 1 }
		'c': AgentImportStatus{ kind: .unsupported }
		'd': AgentImportStatus{ kind: .failed, message: 'oops' }
	}
	modal.is_fetching_sessions = true
	modal.last_error = 'error wins'
	guard.drop()
	view := render(&owner, mut host)
	assert view.rows[0].pulsating && view.rows[0].checkbox_disabled
	assert view.rows[1].count_label or { '' } == '1 threads'
	assert view.rows[1].checked && !view.rows[1].disabled
	assert view.rows[2].status_icon == .warning
	assert view.rows[3].tooltip or { '' } == 'Failed to fetch sessions: oops'
	assert view.footer_kind == .error && view.footer_label == 'error wins' && !view.spinner
	assert !view.button_disabled && view.width_rem == 34
	view.dispatch(.row_click, 1, mut host)
	view.dispatch(.mouse_down, 0, mut host)
	view.dispatch(.cancel, 0, mut host)
	assert 'focus:5' in host.events && host.dismiss_events == 1
	mut read := read_recover(&owner)
	assert 'b' in read.get().unchecked_agents
	read.drop()
}

fn test_cross_channel_scan_filters_only_preexisting_ids_preserves_metadata_and_logs_failures() {
	mut host := FixtureHost{
		channel_paths:   {
			'/db/preview': true
			'/db/nightly': true
			'/db/dev':     true
		}
		channel_threads: {
			u64(102): [ThreadMetadata{ thread_id: 'old' },
				ThreadMetadata{ thread_id: 'new', session_id: none, title: 'draft', archived: false }]
			u64(101): [ThreadMetadata{ thread_id: 'new', session_id: 'legacy/session:opaque-☃', archived: true }]
		}
		metadata:        [ThreadMetadata{ thread_id: 'old' }]
	}
	workspace := native_fixture(3)
	import_threads_from_other_channels(workspace.downgrade(), mut host)
	assert host.saved.len == 0 && host.cross_jobs.len == 1
	job := host.cross_jobs.pop()
	job.run(mut host)
	assert host.saved.len == 2
	assert host.saved[0].session_id == none && !host.saved[0].archived
	assert host.saved[1].session_id or { '' } == 'legacy/session:opaque-☃'
	assert host.toasts[0].message == 'Imported 2 threads from other channels.'
	assert !host.toasts[0].small_icon
	assert 'open:/db/dev' !in host.events && 'open:/db/stable' !in host.events
	host.channel_errors[102] = true
	import_threads_from_other_channels_in('/db', workspace.downgrade(), mut host)
	next := host.cross_jobs.pop()
	next.run(mut host)
	assert host.logs[0] == 'warning:Failed to read threads from preview channel database: query failed'
}

fn test_channel_discovery_returns_ready_empty_without_global_and_ignores_query_errors() {
	mut absent := FixtureHost{ channel: none }
	assert channels_with_threads(mut absent).run(mut absent).len == 0
	assert absent.events.len == 0
	mut host := FixtureHost{
		channel_paths:  {
			'/db/preview': true
			'/db/nightly': true
			'/db/dev':     true
		}
		channel_has:    {
			u64(102): true
			u64(101): true
		}
		channel_errors: {
			u64(101): true
		}
	}
	assert channels_with_threads(mut host).run(mut host) == ['preview']
	assert 'open:/db/dev' !in host.events
}

fn exercise_native_owner_cleanup() {
	mut host := FixtureHost{
		agents:       ['a']
		infos:        [WorkspaceInfo{ is_local: true, connection_store: [native_fixture(10)] }]
		page_scripts: {
			'2010:none': PageScript{ pending_polls: 1, sessions: [SessionInfo{ session_id: 'owned', work_dirs: FolderPaths{ paths: ['/project'] }, native: [native_fixture(99)] }] }
		}
	}
	defer { host.drop() }
	workspace := native_fixture(3)
	multi := native_fixture(4)
	owner := fixture_modal(&workspace, &multi, mut host)
	host.deferred.pop().run(mut host)
	mut fetch := host.fetch_jobs.pop()
	assert !fetch.poll(mut host)
	assert owner.strong_count() == 1
	assert multi.strong_count() == 1
	// Leaving this scope cancels the pending page future and releases all captures.
}

fn test_cancelling_native_page_job_releases_all_strong_owners() {
	before_created := fixture_created
	before_released := fixture_released
	exercise_native_owner_cleanup()
	assert fixture_created - before_created == fixture_released - before_released
}
