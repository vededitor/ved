module prettierstore

import sync.arc

fn release_native(_ u64) {}

struct FixtureHost {
mut:
	releases              arc.Atomic[int] = arc.new_atomic(0)
	created               int
	next_id               u64
	next_server           u64 = 100
	timeout               i64 = 4000
	requests              map[u64]string
	pending               map[string]bool
	failures              map[string]string
	events                []StoreEvent
	logs                  []string
	calls                 []string
	installations         []InstallationJob
	removals              []RemovalJob
	clears                []CacheClearJob
	installation_results  map[u64]VoidPoll
	start_results         map[u64]arc.Arc[Prettier]
	start_ids             map[u64]u64
	start_dirs            map[u64]string
	observers             map[u64]StartObserver
	language              ?string   = 'JavaScript'
	file                  ?FileInfo = FileInfo{ worktree_id: 7, absolute_path: '/project/src/main.js' }
	installation_location Location  = Location{ kind: .found, path: '/project/node_modules/prettier' }
	ignore_location       Location  = Location{ kind: .found, path: '/project' }
	root                  ?string   = '/project'
	metadata_value        ?Metadata = Metadata{ is_dir: true }
	wrapper_exists        bool
	wrapper_text          string = 'wrapper source'
	has_server            bool   = true
	default_dir           string = '/default/prettier'
	format_path           ?string
	format_ignore         ?string
	format_range          ?Utf16Range
	format_timeout        i64
}

fn (mut host FixtureHost) resource(kind string) Entity {
	host.created++
	host.next_id++
	host.requests[host.next_id] = kind
	return new_entity(host.next_id, release_native, host.releases.clone())
}

fn (mut host FixtureHost) request(kind string) Entity {
	host.calls << kind.clone()
	return host.resource(kind)
}

fn (mut host FixtureHost) buffer_info(_ &Entity) BufferInfo { return host.current_buffer_info() }

fn (host &FixtureHost) current_buffer_info() BufferInfo {
	mut file := ?FileInfo(none)
	if value := host.file {
		file = FileInfo{ worktree_id: value.worktree_id, absolute_path: value.absolute_path.clone() }
	}
	mut language := ?string(none)
	if text := host.language { language = text.clone() }
	return BufferInfo{ language: language, file: file }
}

fn (mut host FixtureHost) begin_locate_installation(_ &Entity, installed &[]string, path &string) Entity {
	host.calls << 'locate:${*path}:${installed.len}'
	return host.request('locate')
}

fn (mut host FixtureHost) begin_locate_ignore(_ &Entity, cached &[]string, path &string) Entity {
	host.calls << 'ignore:${*path}:${cached.len}'
	return host.request('ignore')
}

fn (mut host FixtureHost) poll_location(request &Entity) LocationPoll {
	kind := host.requests[request.id()]
	if host.pending[kind] { return LocationPoll{} }
	if failure := host.failures[kind] {
		return LocationPoll{ state: .failed, failure: failure.clone() }
	}
	value := if kind == 'ignore' { &host.ignore_location } else { &host.installation_location }
	return LocationPoll{ state: .ready, value: Location{ kind: value.kind, path: value.path.clone() } }
}

fn (mut host FixtureHost) next_server_id(_ &Entity) u64 {
	host.next_server++
	return host.next_server
}

fn (mut host FixtureHost) request_timeout_ms() i64 { return host.timeout }

fn (mut host FixtureHost) start_prettier(server_id u64, directory &string, _ &Entity, timeout i64) Entity {
	request := host.request('start')
	host.start_ids[request.id()] = server_id
	host.start_dirs[request.id()] = directory.clone()
	host.calls << 'start:${*directory}:${timeout}'
	return request
}

fn (mut host FixtureHost) attach_start_observer(request &Entity, observer StartObserver) {
	host.observers[request.id()] = observer
}

fn (mut host FixtureHost) poll_start(request &Entity) StartPoll {
	if host.pending['start'] { return StartPoll{} }
	if failure := host.failures['start'] {
		return StartPoll{ state: .failed, failure: failure.clone() }
	}
	if prettier := host.start_results[request.id()] {
		return StartPoll{ state: .ready, value: prettier.clone() }
	}
	mut server := ?LanguageServer(none)
	if host.has_server {
		server = LanguageServer{ native: host.resource('language_server'), server_id: host.start_ids[request.id()] + 1000 }
	}
	directory := host.start_dirs[request.id()].clone()
	prettier := arc.new(Prettier{ native: host.resource('prettier'), server: server, directory: directory, is_default: directory == host.default_dir })
	host.start_results[request.id()] = prettier.clone()
	return StartPoll{ state: .ready, value: prettier }
}

fn (mut host FixtureHost) worktree_path(_ &Entity, _ u64) ?string { return host.root_path() }

fn (host &FixtureHost) root_path() ?string {
	if path := host.root { return path.clone() }
	return none
}

fn (mut host FixtureHost) emit(_ &Entity, event StoreEvent) { host.events << event }

fn (mut host FixtureHost) log(level string, message string) { host.logs << '${level}:${message}' }

fn (mut host FixtureHost) begin_clear_cache(prettier &Prettier, timeout i64) Entity {
	host.calls << 'clear:${prettier.native.id()}:${timeout}'
	return host.request('clear')
}

fn (mut host FixtureHost) begin_format(_ &Prettier, _ &Entity, path ?string, ignore ?string, range ?Utf16Range, timeout i64) Entity {
	host.format_path = path
	host.format_ignore = ignore
	host.format_range = range
	host.format_timeout = timeout
	return host.request('format')
}

fn (mut host FixtureHost) poll_diff(request &Entity) DiffPoll {
	result := host.poll_void(request)
	return DiffPoll{
		state:   result.state
		failure: result.failure.clone()
		value:   if result.state == .ready {
			?Diff(Diff{ edits: [TextEdit{ start: 1, end: 2, text: 'formatted' }] })
		} else {
			none
		}
	}
}

fn (mut host FixtureHost) queue_removal(job RemovalJob) { host.removals << job }

fn (mut host FixtureHost) queue_cache_clear(job CacheClearJob) { host.clears << job }

fn (mut host FixtureHost) queue_installation(job InstallationJob) { host.installations << job }

fn (mut host FixtureHost) begin_delay_ms(delay i64) Entity {
	host.calls << 'delay:${delay}'
	return host.request('delay')
}

fn (mut host FixtureHost) poll_void(request &Entity) VoidPoll {
	kind := host.requests[request.id()]
	if host.pending[kind] { return VoidPoll{} }
	if failure := host.failures[kind] {
		return VoidPoll{ state: .failed, failure: failure.clone() }
	}
	return VoidPoll{ state: .ready }
}

fn (mut host FixtureHost) poll_installation(ticket &InstallationTicket) VoidPoll {
	result := host.installation_results[ticket.id()] or { return VoidPoll{} }
	return VoidPoll{ state: result.state, failure: result.failure.clone() }
}

fn (mut host FixtureHost) finish_installation(ticket &InstallationTicket, failure ?string) {
	if message := failure {
		host.installation_results[ticket.id()] = VoidPoll{ state: .failed, failure: message.clone() }
	} else {
		host.installation_results[ticket.id()] = VoidPoll{ state: .ready }
	}
}

fn (mut host FixtureHost) begin_metadata(_ &Entity, path &string) Entity {
	host.calls << 'metadata:${*path}'
	return host.request('metadata')
}

fn (mut host FixtureHost) poll_metadata(request &Entity) MetadataPoll {
	result := host.poll_void(request)
	return MetadataPoll{ state: result.state, failure: result.failure.clone(), value: host.metadata_value }
}

fn (mut host FixtureHost) begin_create_dir(_ &Entity, path &string) Entity {
	host.calls << 'mkdir:${*path}'
	return host.request('mkdir')
}

fn (mut host FixtureHost) begin_npm_install_latest(_ &Entity, path &string, packages &[]string) Entity {
	host.calls << 'npm:${*path}:${packages.join(',')}'
	return host.request('npm')
}

fn (mut host FixtureHost) begin_is_file(_ &Entity, _ &string) Entity {
	return host.request('is_file')
}

fn (mut host FixtureHost) poll_bool(request &Entity) BoolPoll {
	result := host.poll_void(request)
	return BoolPoll{ state: result.state, failure: result.failure.clone(), value: host.wrapper_exists }
}

fn (mut host FixtureHost) begin_load(_ &Entity, _ &string) Entity { return host.request('load') }

fn (mut host FixtureHost) poll_text(request &Entity) TextPoll {
	result := host.poll_void(request)
	return TextPoll{ state: result.state, failure: result.failure.clone(), value: host.wrapper_text.clone() }
}

fn (mut host FixtureHost) begin_save(_ &Entity, path &string, contents &string, unix bool) Entity {
	host.calls << 'save:${*path}:${*contents}:${unix}'
	return host.request('save')
}

fn fixture_config() Configuration {
	return Configuration{
		default_dir:       '/default/prettier'
		server_file:       'server.cjs'
		server_js:         'wrapper source'
		config_file_names: [
			'.prettierrc',
			'package.json',
		]
		fail_threshold:    2
	}
}

fn fixture_store(mut host FixtureHost) PrettierStore {
	return new_store(host.resource('node'), host.resource('fs'), host.resource('languages'), host.resource('worktrees'), fixture_config(), mut host)
}

fn test_defaults_and_language_plugin_borrow() {
	default := default_prettier()
	assert !default.installed
	assert default.installation_attempts == 0
	assert default.instance() == none
	settings := LanguageSettings{ formatters: [.language_server, .prettier], prettier_plugins: ['typescript'] }
	plugins := prettier_plugins_for_language(&settings) or { panic('plugins missing') }
	assert *plugins.values() == ['typescript']
	auto_settings := LanguageSettings{ formatters: [.auto] }
	auto_view := prettier_plugins_for_language(&auto_settings) or { panic('auto plugins missing') }
	assert auto_view.values().len == 0
	assert prettier_plugins_for_language(&LanguageSettings{ formatters: [.external] }) == none
}

fn test_selection_pending_cache_and_threshold_fresh_restart() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	host.pending['locate'] = true
	mut selecting := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selecting.poll(mut store, mut host) == .pending
	assert store.instances.len == 0
	host.pending['locate'] = false
	assert selecting.poll(mut store, mut host) == .ready
	first := selecting.selection() or { panic('selection missing') }
	assert first.selected_path() or { '' } == '/project/node_modules/prettier'
	assert store.prettiers_per_worktree[7] == ['/project/node_modules/prettier']
	mut cached := store.prettier_instance_for_buffer(&buffer, mut host)
	assert cached.poll(mut store, mut host) == .ready
	second := cached.selection() or { panic('cached missing') }
	assert second.task.request_id() == first.task.request_id()
	store.instances['/project/node_modules/prettier'] = PrettierInstance{ attempt: 3 }
	mut retry := store.prettier_instance_for_buffer(&buffer, mut host)
	assert retry.poll(mut store, mut host) == .ready
	next := retry.selection() or { panic('retry missing') }
	assert next.task.request_id() != first.task.request_id()
	assert store.instances['/project/node_modules/prettier'].attempt == 0
	assert host.logs.any(it.contains('exceeded launch threshold'))
}

fn test_selection_none_error_and_default_installation_wait() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	host.language = none
	mut missing_language := store.prettier_instance_for_buffer(&buffer, mut host)
	assert missing_language.poll(mut store, mut host) == .ready
	assert missing_language.selection() == none
	host.language = 'JavaScript'
	host.failures['locate'] = 'filesystem error'
	mut error_task := store.prettier_instance_for_buffer(&buffer, mut host)
	assert error_task.poll(mut store, mut host) == .ready
	assert error_task.selection() == none
	host.failures.delete('locate')
	host.installation_location = Location{ kind: .disabled }
	mut disabled := store.prettier_instance_for_buffer(&buffer, mut host)
	assert disabled.poll(mut store, mut host) == .ready
	assert disabled.selection() == none
	host.installation_location = Location{ kind: .not_found }
	store.install_default_prettier(7, ['plugin'], mut host)
	ticket := store.default_prettier.installation_owner() or { panic('ticket missing') }
	mut waiting := store.prettier_instance_for_buffer(&buffer, mut host)
	assert waiting.poll(mut store, mut host) == .pending
	assert store.prettiers_per_worktree[7] == ['']
	host.installation_results[ticket.id()] = VoidPoll{ state: .ready }
	assert waiting.poll(mut store, mut host) == .ready
	selected := waiting.selection() or { panic('default missing') }
	assert selected.path == none
	assert store.default_prettier.installed
	assert store.default_prettier.instance_value.attempt == 0
}

fn test_default_start_failure_and_deferred_retry_increment() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	host.file = none
	mut missing := store.prettier_instance_for_buffer(&buffer, mut host)
	assert missing.poll(mut store, mut host) == .ready
	assert missing.selection() == none
	assert host.logs.any(it.contains('not installed and cannot be started'))
	store.install_default_prettier(none, [], mut host)
	ticket := store.default_prettier.installation_owner() or { panic('ticket missing') }
	host.installation_results[ticket.id()] = VoidPoll{ state: .failed, failure: 'network offline' }
	mut failed := store.prettier_instance_for_buffer(&buffer, mut host)
	assert failed.poll(mut store, mut host) == .ready
	assert failed.selection() == none
	assert store.default_prettier.installation_attempts == 1
	assert store.default_prettier.installation == none
	store.default_prettier.installed = true
	store.default_prettier.instance_value = PrettierInstance{ attempt: 1 }
	mut retry := store.prettier_instance_for_buffer(&buffer, mut host)
	assert store.default_prettier.instance_value.attempt == 2
	assert retry.poll(mut store, mut host) == .ready
	retried := retry.selection() or { panic('retry missing') }
	assert retried.path == none
	assert store.default_prettier.instance_value.attempt == 3
	mut stopped := store.prettier_instance_for_buffer(&buffer, mut host)
	assert stopped.poll(mut store, mut host) == .ready
	assert stopped.selection() == none
}

fn make_orphan_ignore(mut host FixtureHost) IgnoreTask {
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	return store.prettier_ignore_for_buffer(&buffer, mut host)
}

fn test_ignore_cache_pending_and_closed_store_still_returns_path() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	host.pending['ignore'] = true
	mut pending := store.prettier_ignore_for_buffer(&buffer, mut host)
	assert pending.poll(mut store, mut host) == .pending
	assert store.ignores_per_worktree.len == 0
	host.pending['ignore'] = false
	assert pending.poll(mut store, mut host) == .ready
	assert pending.ignore_directory() or { '' } == '/project'
	assert store.ignores_per_worktree[7] == ['/project']
	mut cached := store.prettier_ignore_for_buffer(&buffer, mut host)
	assert cached.poll(mut store, mut host) == .ready
	assert host.calls.any(it == 'ignore:/project/src/main.js:1')
	mut orphan := make_orphan_ignore(mut host)
	assert !orphan.store.matches(&store)
	assert orphan.poll_orphaned(mut host) == .ready
	assert orphan.ignore_directory() or { '' } == '/project'
	host.ignore_location = Location{ kind: .disabled }
	mut disabled := store.prettier_ignore_for_buffer(&buffer, mut host)
	assert disabled.poll(mut store, mut host) == .ready
	assert disabled.ignore_directory() == none
	host.failures['ignore'] = 'read failed'
	mut failed := store.prettier_ignore_for_buffer(&buffer, mut host)
	assert failed.poll(mut store, mut host) == .ready
	assert failed.ignore_directory() == none
	assert host.logs.any(it.contains('Failed to determine prettier ignore path for buffer: read failed'))
}

fn test_start_shared_registration_names_and_semantic_server_ids() {
	mut host := FixtureHost{}
	store := fixture_store(mut host)
	context := store.start_context()
	for path in ['/project', '/project/packages/pkg', '/other/node_modules/prettier',
		'/default/prettier'] {
		task := start_prettier(&context, path.clone(), 7, mut host)
		host.complete_start(task.request_id(), &store)
		mut first := task.poll_result(mut host)
		defer { first.release() }
		assert first.state == .ready
		mut again := task.poll_result(mut host)
		defer { again.release() }
		assert again.state == .ready
	}
	assert host.events.len == 4
	assert host.events[0].name == 'prettier (project)'
	assert host.events[1].name == 'prettier (packages/pkg)'
	assert host.events[2].name == 'prettier (/other/node_modules/prettier)'
	assert host.events[3].name == 'prettier (default)'
	assert host.events[0].server_id == 101
	assert host.event_server_id(0) == 1101
	host.has_server = false
	no_server := start_prettier(&context, '/none', none, mut host)
	mut no_server_result := no_server.poll_result(mut host)
	defer { no_server_result.release() }
	assert no_server_result.state == .ready
	assert host.events.len == 4
	host.root = none
	host.has_server = true
	absolute := start_prettier(&context, '/elsewhere', 7, mut host)
	host.complete_start(absolute.request_id(), &store)
	mut absolute_result := absolute.poll_result(mut host)
	defer { absolute_result.release() }
	assert absolute_result.state == .ready
	assert host.event_name(host.events.len - 1) == 'prettier (/elsewhere)'
}

fn test_format_await_order_live_path_and_timeout_capture() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	weak := store.downgrade()
	host.pending['locate'] = true
	host.pending['ignore'] = true
	host.pending['start'] = true
	host.pending['format'] = true
	mut task := format_with_prettier(&weak, &buffer, Utf16Range{ start: 3, end: 9 }, mut store, mut host)
	assert task.poll(mut store, mut host) == .pending
	assert 'ignore' !in host.calls
	host.pending['locate'] = false
	assert task.poll(mut store, mut host) == .pending
	assert 'ignore' in host.calls
	assert 'format' !in host.calls
	host.pending['ignore'] = false
	host.timeout = 9000
	assert task.poll(mut store, mut host) == .pending
	host.file = FileInfo{ worktree_id: 7, absolute_path: '/project/renamed.js' }
	host.timeout = 12000
	host.pending['start'] = false
	assert task.poll(mut store, mut host) == .pending
	assert host.format_path or { '' } == '/project/renamed.js'
	assert host.format_ignore or { '' } == '/project'
	assert host.format_timeout == 9000
	assert (host.format_range or { Utf16Range{} }).end == 9
	host.pending['format'] = false
	assert task.poll(mut store, mut host) == .ready
	result := task.format_result() or { panic('result absent') }
	assert result.failure == none
	diff := result.diff or { panic('diff absent') }
	assert diff.edits[0].text == 'formatted'
}

fn test_format_none_still_locates_ignore_and_failures_clear_retry_cache() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	weak := store.downgrade()
	host.installation_location = Location{ kind: .disabled }
	mut disabled := format_with_prettier(&weak, &buffer, none, mut store, mut host)
	assert disabled.poll(mut store, mut host) == .ready
	assert disabled.format_result() == none
	assert 'ignore' in host.calls
	host.installation_location = Location{ kind: .found, path: '/custom' }
	host.failures['start'] = 'node missing'
	mut failed := format_with_prettier(&weak, &buffer, none, mut store, mut host)
	assert failed.poll(mut store, mut host) == .ready
	failure := failed.format_result() or { panic('missing spawn error') }
	assert (failure.failure or { '' }).contains('prettier at "/custom" failed to spawn: default prettier spawn: node missing')
	assert store.instances['/custom'].attempt == 1
	assert store.instances['/custom'].task == none
	host.failures.delete('start')
	host.failures['format'] = 'invalid syntax'
	mut bad_format := format_with_prettier(&weak, &buffer, none, mut store, mut host)
	assert bad_format.poll(mut store, mut host) == .ready
	bad_result := bad_format.format_result() or { panic('format result absent') }
	assert (bad_result.failure or { '' }).contains('failed to format buffer: invalid syntax')
	assert store.instances['/custom'].attempt == 2
	assert store.instances['/custom'].task != none
}

fn test_remove_worktree_waits_for_server_and_uses_server_semantic_id() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	mut selecting := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selecting.poll(mut store, mut host) == .ready
	store.prettiers_per_worktree[8] = ['/project/node_modules/prettier']
	store.ignores_per_worktree[7] = ['/project']
	empty := ''
	store.record_path(7, &empty)
	host.pending['start'] = true
	store.remove_worktree(7, mut host)
	assert store.ignores_per_worktree[7].len == 0
	assert store.instances.len == 0
	assert store.prettiers_per_worktree[8].len == 1
	assert host.removals.len == 1
	mut job := host.removals.pop()
	assert job.poll(mut host) == .pending
	host.pending['start'] = false
	selected := selecting.selection() or { panic('selection absent') }
	host.complete_start(selected.task.request_id(), &store)
	assert job.poll(mut host) == .ready
	assert host.events.len == 2
	assert host.events[0].kind == .added
	assert host.events[1].kind == .removed
	assert host.events[1].server_id == 1101
	assert job.poll(mut host) == .ready
	assert host.events.len == 2
}

fn test_settings_filter_and_reload_default_even_without_worktree_record() {
	mut host := FixtureHost{}
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	mut selecting := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selecting.poll(mut store, mut host) == .ready
	selected := selecting.selection() or { panic('selection absent') }
	store.default_prettier.installed = true
	store.default_prettier.instance_value = PrettierInstance{ task: selected.task.clone() }
	store.update_prettier_settings(7, &[
		ChangedPath{ path: '.prettierrc', change: .loaded },
		ChangedPath{ path: 'node_modules/.prettierrc', change: .updated },
		ChangedPath{ path: 'subdir/.prettierrc', change: .updated },
	], mut host)
	assert host.clears.len == 0
	store.update_prettier_settings(7, &[ChangedPath{ path: 'package.json', change: .updated }], mut host)
	assert host.clears.len == 2
	host.pending['start'] = true
	mut job := host.clears.pop()
	assert job.poll(mut host) == .pending
	host.pending['start'] = false
	host.pending['clear'] = true
	assert job.poll(mut host) == .pending
	host.failures['clear'] = 'clear failed'
	host.pending['clear'] = false
	assert job.poll(mut host) == .ready
	assert host.logs.any(it.contains('clear failed'))
	store.update_prettier_settings(99, &[ChangedPath{ path: '.prettierrc', change: .removed }], mut host)
	assert host.clears.len == 2
}

fn test_installation_waits_for_delay_and_saves_wrapper_after_npm() {
	mut host := FixtureHost{ metadata_value: none }
	mut store := fixture_store(mut host)
	host.installation_location = Location{ kind: .not_found }
	host.pending['delay'] = true
	host.pending['npm'] = true
	store.install_default_prettier(7, ['plugin-a', 'plugin-a', 'plugin-b'], mut host)
	mut job := host.installations.pop()
	ticket := job.ticket_id()
	assert job.poll(mut store, mut host) == .pending
	assert 'locate' !in host.calls
	assert host.calls.any(it == 'delay:30')
	host.pending['delay'] = false
	assert job.poll(mut store, mut host) == .pending
	assert 'mkdir' in host.calls
	assert 'npm' in host.calls
	assert 'save' !in host.calls
	assert host.calls.any(it == 'npm:/default/prettier:plugin-a,plugin-b,prettier')
	assert !store.default_installed()
	host.pending['npm'] = false
	assert job.poll(mut store, mut host) == .ready
	assert store.default_installed()
	assert store.installed_plugins() == ['plugin-a', 'plugin-b']
	assert host.installation_results[ticket].state == .ready
	assert host.calls.index('save') > host.calls.index('npm')
	assert host.calls.any(it == 'save:/default/prettier/server.cjs:wrapper source:true')
	assert store.default_prettier.instance_value.attempt == 0
	assert store.default_prettier.instance_value.task == none
	store.install_default_prettier(7, ['plugin-a'], mut host)
	assert host.installations.len == 0
}

fn test_installation_previous_failure_merges_plugins_and_limit_stops() {
	mut host := FixtureHost{ wrapper_exists: true }
	mut store := fixture_store(mut host)
	host.installation_location = Location{ kind: .not_found }
	store.install_default_prettier(none, ['first'], mut host)
	mut previous := host.installations.pop()
	store.install_default_prettier(none, ['second'], mut host)
	mut current := host.installations.pop()
	assert current.plugins == ['second', 'first']
	assert current.poll(mut store, mut host) == .pending
	host.finish_installation(&previous.ticket, 'previous install failed')
	assert current.poll(mut store, mut host) == .ready
	assert store.installed_plugins() == ['second', 'first']
	assert host.logs.any(it.contains('Failed to install default prettier: previous install failed'))
	assert host.calls.any(it == 'npm:/default/prettier:second,first,prettier')
	store.default_prettier.installed = false
	store.default_prettier.installation_attempts = 2
	store.default_prettier.not_installed_plugins = ['third']
	store.default_prettier.installation = previous.ticket.clone()
	store.install_default_prettier(none, ['fourth'], mut host)
	mut capped := host.installations.pop()
	before := host.calls.filter(it == 'npm').len
	assert capped.poll(mut store, mut host) == .ready
	assert store.default_prettier.installation_attempts == 3
	assert store.default_prettier.installation == none
	assert host.calls.filter(it == 'npm').len == before
	assert !store.default_installed()
	store.install_default_prettier(none, ['fifth'], mut host)
	assert host.installations.len == 0
	assert host.logs.any(it.contains('failed 3 times'))
}

fn test_custom_installation_avoids_plugins_and_disabled_stays_uninstalled() {
	mut host := FixtureHost{ wrapper_exists: true }
	mut store := fixture_store(mut host)
	store.install_default_prettier(7, ['unused-plugin'], mut host)
	mut custom := host.installations.pop()
	assert custom.poll(mut store, mut host) == .ready
	assert store.default_installed()
	assert store.installed_plugins().len == 0
	assert 'npm' !in host.calls
	store.default_prettier.installed = false
	host.installation_location = Location{ kind: .disabled }
	store.install_default_prettier(7, ['disabled-plugin'], mut host)
	mut disabled := host.installations.pop()
	assert disabled.poll(mut store, mut host) == .ready
	assert !store.default_installed()
	assert store.default_prettier.installation != none
}

fn test_package_errors_and_wrapper_rewrite_decisions() {
	mut host := FixtureHost{}
	fs := host.resource('fs')
	node := host.resource('node')
	config := fixture_config()
	host.metadata_value = Metadata{ is_dir: false }
	mut not_directory := install_prettier_packages(&fs, &['a'], &node, &config, mut host)
	assert not_directory.poll(mut host) == .failed
	assert not_directory.error_message().contains('is not a directory')
	assert 'npm' !in host.calls
	host.metadata_value = none
	host.failures['mkdir'] = 'access denied'
	mut mkdir_failure := install_prettier_packages(&fs, &[]string{}, &node, &config, mut host)
	assert mkdir_failure.poll(mut host) == .failed
	assert mkdir_failure.error_message().contains('creating default prettier dir')
	host.failures.delete('mkdir')
	host.failures['metadata'] = 'metadata failure'
	mut metadata_failure := install_prettier_packages(&fs, &[]string{}, &node, &config, mut host)
	assert metadata_failure.poll(mut host) == .failed
	assert metadata_failure.error_message().contains('fetching FS metadata')
	host.failures.delete('metadata')
	host.metadata_value = Metadata{ is_dir: true }
	host.failures['npm'] = 'offline'
	mut npm_failure := install_prettier_packages(&fs, &[]string{}, &node, &config, mut host)
	assert npm_failure.poll(mut host) == .failed
	assert npm_failure.error_message() == 'fetching formatter packages: offline'
	host.failures['save'] = 'disk full'
	mut save_failure := save_prettier_server_file(&fs, &config, mut host)
	assert save_failure.poll(mut host) == .failed
	assert save_failure.error_message().contains('writing server.cjs file at "/default/prettier/server.cjs": disk full')
	mut missing := should_write_prettier_server_file(&fs, &config, mut host)
	assert missing.poll(mut host) == .ready
	assert missing.should_write()
	host.wrapper_exists = true
	mut equal := should_write_prettier_server_file(&fs, &config, mut host)
	assert equal.poll(mut host) == .ready
	assert !equal.should_write()
	host.wrapper_text = 'old wrapper'
	mut changed := should_write_prettier_server_file(&fs, &config, mut host)
	assert changed.poll(mut host) == .ready
	assert changed.should_write()
	host.failures['load'] = 'read failed'
	mut unreadable := should_write_prettier_server_file(&fs, &config, mut host)
	assert unreadable.poll(mut host) == .ready
	assert unreadable.should_write()
}

fn make_orphan_installation(mut host FixtureHost, after_npm bool) InstallationJob {
	mut store := fixture_store(mut host)
	host.installation_location = Location{ kind: .not_found }
	store.install_default_prettier(7, ['plugin'], mut host)
	mut job := host.installations.pop()
	if after_npm {
		host.pending['npm'] = true
		assert job.poll(mut store, mut host) == .pending
	}
	return job
}

fn test_installation_does_not_retain_store_across_native_awaits() {
	mut host := FixtureHost{}
	mut replacement := fixture_store(mut host)
	mut early := make_orphan_installation(mut host, false)
	assert early.poll_orphaned(mut host) == .failed
	assert early.error_message().contains('dropped during installation')
	mut late := make_orphan_installation(mut host, true)
	assert late.poll_orphaned(mut host) == .pending
	host.pending['npm'] = false
	assert late.poll_orphaned(mut host) == .failed
	assert 'save' in host.calls
	assert !replacement.default_installed()
}

fn pending_scope(counter arc.Atomic[int]) int {
	mut host := FixtureHost{ releases: counter }
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	host.pending['locate'] = true
	mut selection := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selection.poll(mut store, mut host) == .pending
	return host.created
}

fn completed_scope(counter arc.Atomic[int]) int {
	mut host := FixtureHost{ releases: counter }
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	mut selection := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selection.poll(mut store, mut host) == .ready
	selected := selection.selection() or { panic('selection missing') }
	clone := selected.task.clone()
	one := clone.poll_result(mut host)
	assert one.state == .ready
	two := selected.task.poll_result(mut host)
	assert two.state == .ready
	store.update_prettier_settings(7, &[ChangedPath{ path: 'package.json', change: .updated }], mut host)
	mut clear := host.clears.pop()
	assert clear.poll(mut host) == .ready
	store.remove_worktree(7, mut host)
	mut remove := host.removals.pop()
	assert remove.poll(mut host) == .ready
	return host.created
}

fn test_native_owners_release_exactly_once_on_cancel_and_shared_results() {
	pending_releases := arc.new_atomic(0)
	pending_created := pending_scope(pending_releases.clone())
	assert pending_releases.load() == pending_created
	complete_releases := arc.new_atomic(0)
	complete_created := completed_scope(complete_releases.clone())
	assert complete_releases.load() == complete_created
	default_releases := arc.new_atomic(0)
	default_created := default_scope(default_releases.clone())
	assert default_releases.load() == default_created
	installation_releases := arc.new_atomic(0)
	installation_created := installation_scope(installation_releases.clone())
	assert installation_releases.load() == installation_created
}

fn (host &FixtureHost) observer_owner(id u64) ?StartObserver {
	if observer := host.observers[id] { return observer.clone() }
	return none
}

fn (mut host FixtureHost) complete_start(id u64, store &PrettierStore) {
	mut observer := host.observer_owner(id) or { return }
	defer { observer.release() }
	mut request := observer.request.upgrade() or { return }
	defer { request.release() }
	mut result := host.poll_start(&request)
	defer { result.release() }
	mut prettier := result.prettier() or { return }
	defer { prettier.drop() }
	observer.completed(store, prettier.get(), mut host)
}

fn (host &FixtureHost) event_name(index int) string { return host.events[index].name.clone() }

fn (host &FixtureHost) event_server_id(index int) u64 {
	if server := host.events[index].server { return server.server_id }
	return 0
}

fn orphan_format(mut host FixtureHost, before_ignore bool) FormatTask {
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	weak := store.downgrade()
	if before_ignore {
		host.pending['locate'] = true
	} else {
		host.pending['ignore'] = true
	}
	mut task := format_with_prettier(&weak, &buffer, none, mut store, mut host)
	assert task.poll(mut store, mut host) == .pending
	return task
}

fn test_orphaned_format_waits_then_finishes_without_replacement_store() {
	mut host := FixtureHost{}
	mut early := orphan_format(mut host, true)
	assert early.store.upgrade() == none
	assert early.poll_orphaned(mut host) == .pending
	host.pending['locate'] = false
	assert early.poll_orphaned(mut host) == .ready
	assert early.format_result() == none
	assert 'ignore' !in host.calls
	mut late := orphan_format(mut host, false)
	assert late.store.upgrade() == none
	assert late.poll_orphaned(mut host) == .pending
	host.pending['ignore'] = false
	host.pending['start'] = true
	assert late.poll_orphaned(mut host) == .pending
	host.pending['start'] = false
	host.pending['format'] = true
	assert late.poll_orphaned(mut host) == .pending
	host.pending['format'] = false
	assert late.poll_orphaned(mut host) == .ready
	result := late.format_result() or { panic('orphan result absent') }
	assert result.failure == none
	assert result.diff != none
}

fn orphan_cache(mut host FixtureHost) CacheClearJob {
	mut store := fixture_store(mut host)
	buffer := host.resource('buffer')
	mut selection := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selection.poll(mut store, mut host) == .ready
	store.update_prettier_settings(7, &[ChangedPath{ path: 'package.json', change: .updated }], mut host)
	return host.clears.pop()
}

fn test_detached_cache_clear_outlives_store_and_observer_skips_event() {
	mut host := FixtureHost{}
	mut job := orphan_cache(mut host)
	assert job.task.store.upgrade() == none
	host.pending['start'] = true
	assert job.poll(mut host) == .pending
	host.pending['start'] = false
	mut observer := host.observer_owner(job.task.request_id()) or { panic('observer absent') }
	defer { observer.release() }
	mut ready := job.task.poll_result(mut host)
	defer { ready.release() }
	mut prettier := ready.prettier() or { panic('prettier absent') }
	defer { prettier.drop() }
	observer.completed_orphaned(prettier.get(), mut host)
	assert host.events.len == 0
	host.pending['clear'] = true
	assert job.poll(mut host) == .pending
	host.pending['clear'] = false
	assert job.poll(mut host) == .ready
	assert 'clear' in host.calls
}

fn default_scope(counter arc.Atomic[int]) int {
	mut host := FixtureHost{ releases: counter, file: none }
	mut store := fixture_store(mut host)
	store.default_prettier.installed = true
	buffer := host.resource('buffer')
	mut selection := store.prettier_instance_for_buffer(&buffer, mut host)
	assert selection.poll(mut store, mut host) == .ready
	selected := selection.selection() or { panic('default selection absent') }
	assert selected.path == none
	return host.created
}

fn installation_scope(counter arc.Atomic[int]) int {
	mut host := FixtureHost{ releases: counter }
	mut store := fixture_store(mut host)
	host.pending['delay'] = true
	store.install_default_prettier(none, ['plugin'], mut host)
	mut task := host.installations.pop()
	assert task.poll(mut store, mut host) == .pending
	return host.created
}
