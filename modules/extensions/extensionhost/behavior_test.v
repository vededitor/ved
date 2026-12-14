// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

#include "@VMODROOT/modules/extensions/extensionhost/fixture_counts.h"

fn C.zed_v_eh_reset()
fn C.zed_v_eh_increment(int) int
fn C.zed_v_eh_count(int) int
fn C.zed_v_eh_set_mode(int)
fn C.zed_v_eh_mode() int
fn C.zed_v_eh_now() u64
fn C.zed_v_eh_set_now(u64)

fn reset() {
	unsafe { C.zed_v_eh_reset() }
}

fn count(id int) int { return unsafe { C.zed_v_eh_count(id) } }

fn hit(id int) int { return unsafe { C.zed_v_eh_increment(id) } }

fn mode() int { return unsafe { C.zed_v_eh_mode() } }

fn set_mode(value int) {
	unsafe { C.zed_v_eh_set_mode(value) }
}

fn clock() u64 { return unsafe { C.zed_v_eh_now() } }

fn set_clock(value u64) {
	unsafe { C.zed_v_eh_set_now(value) }
}

fn release_service(resource &ServiceResource) { _ = hit(200 + int(resource.handle)) }

fn fixture_service(id u64) Service {
	_ = hit(100 + int(id))
	return service(ServiceResource{ kind: 'resource-${id}', state: 'heap-owned-'.repeat(3), handle: id, release: release_service })
}

fn fixture_dependencies() Dependencies {
	return Dependencies{ fs: fixture_service(1), http: fixture_service(2), proxy: fixture_service(3), builder: fixture_service(4), wasm_host: fixture_service(5), node_runtime: fixture_service(6) }
}

fn no_fixture_log(_ &string) {}

fn fixture_event(event Event) {
	_ = hit(700 + int(event.kind))
	if event.global_bus { _ = hit(720 + int(event.kind)) }
}

fn fixture_notify() { _ = hit(750) }

fn wasm_supported(_ ReleaseChannel, version &string) !bool { return *version == '0.2.0' }

fn wasm_range(_ ReleaseChannel) !(string, string) { return '0.1.0', '0.3.0' }

fn fixture_host() Host {
	return Host{ begin: fixture_begin, block_on: fixture_block_on, emit: fixture_event, notify: fixture_notify, log: no_fixture_log, monotonic_ms: clock, wasm_supported: wasm_supported, wasm_range: wasm_range, test_mode: true }
}

fn fixture_release_native(resource &NativeResource) { _ = hit(500 + int(resource.handle)) }

fn fixture_native_poll(resource &NativeResource, index int) NativePoll {
	if resource.state == 'watch' { return NativePoll{ status: .pending } }
	if resource.state == 'delay' && index == 0 { return NativePoll{ status: .pending } }
	if resource.state == 'never' { return NativePoll{ status: .pending } }
	return NativePoll{ status: .ready, reply: resource.result.clone() }
}

fn fixture_begin(_ &Dependencies, request NativeRequest) !NativeOperation {
	_ = hit(int(request.kind))
	result := fixture_reply(&request)!
	state := if mode() == 16 && request.kind == .load_file && !request.path.ends_with('config.toml') {
		'never'
	} else if request.kind == .watch_directory {
		'watch'
	} else if mode() == 90 {
		'never'
	} else if mode() == 91 {
		'delay'
	} else {
		''
	}
	return native_operation(NativeResource{ state: state, handle: u64(request.kind), poll: fixture_native_poll, release: fixture_release_native, result: result, leases: request.resources.clone() })
}

fn fixture_block_on(_ &Dependencies, requests &[]NativeRequest) ![]Reply {
	mut result := []Reply{}
	for i in 0 .. requests.len {
		_ = hit(int((*requests)[i].kind))
		result << fixture_reply(&(*requests)[i])!
	}
	return result
}

fn fixture_reply(request &NativeRequest) !Reply {
	match request.kind {
		.build_api_url {
			if request.path == '/extensions' {
				for pair in request.query {
					if pair.name == 'provides' {
						assert pair.value == 'grammars,languages'
					}
				}
			}
			return Reply{ text: 'https://example.test' + request.path }
		}
		.load_file {
			if mode() == 16 && request.path.ends_with('config.toml') {
				return Reply{ failure: 'invalid config' }
			}
			if mode() == 10 && request.path.ends_with('tasks.json') {
				return Reply{ failure: 'no optional tasks' }
			}
			return Reply{ text: 'fixture content', bytes: 'fixture'.bytes() }
		}
		.metadata {
			if mode() == 7 && request.path.ends_with('/demo') {
				return Reply{ metadata: Metadata{ is_symlink: true } }
			}
			return Reply{
				metadata: Metadata{
					mtime:  if request.path.ends_with('index.json') && mode() != 8 {
						20
					} else {
						10
					}
					is_dir: true
				}
			}
		}
		.parse_index {
			if mode() == 9 { return Reply{ failure: 'invalid json' } }
			return Reply{ index: ExtensionIndex{} }
		}
		.read_directory {
			if mode() == 11 || mode() == 12 {
				if request.path.ends_with('/languages') {
					return Reply{ paths: [DirectoryEntry{ path: request.path + '/demo' }] }
				}
				if request.path.ends_with('/languages/demo') {
					if mode() == 12 { return Reply{ failure: 'query listing unavailable' } }
					return Reply{
						paths: [
							DirectoryEntry{ path: request.path + '/unknown' },
							DirectoryEntry{ path: request.path + '/injections.scm' },
							DirectoryEntry{ path: request.path + '/highlights.scm' },
						]
					}
				}
				if request.path.ends_with('/themes') {
					return Reply{ paths: [DirectoryEntry{ path: request.path + '/demo.json' }] }
				}
				if request.path.ends_with('/icon_themes') {
					return Reply{ paths: [DirectoryEntry{ path: request.path + '/icons.json' }] }
				}
			}
			return Reply{ paths: []DirectoryEntry{} }
		}
		.parse_extension_list {
			return Reply{
				extensions: [
					ExtensionMetadata{ id: 'kept', manifest: Manifest{ id: 'kept', version: '2.0.0' } },
					ExtensionMetadata{ id: 'snippets', manifest: Manifest{ id: 'snippets' } },
				]
			}
		}
		.http_get {
			return Reply{
				status:    if mode() == 1 {
					404
				} else if mode() == 2 {
					503
				} else {
					200
				}
				headers:   [Pair{ name: 'Content-Length', value: '7' }]
				resources: [fixture_service(10)]
			}
		}
		.read_http_body {
			return Reply{
				bytes: if mode() == 3 {
					'short'.bytes()
				} else {
					'fixture'.bytes()
				}
			}
		}
		.create_temp_dir {
			if mode() == 4 { return Reply{ failure: 'temp unavailable' } }
			return Reply{ text: '/tmp/extension-123', resources: [fixture_service(11)] }
		}
		.load_manifest {
			return Reply{ manifest: Manifest{ id: 'demo', name: 'Demo', version: '1.0.0' } }
		}
		.serialize_manifest { return Reply{ text: 'id = "demo"' } }
		.serialize_index { return Reply{ text: '{}' } }
		.update_languages {
			return Reply{ registered: []bool{len: request.language_registrations.len, init: mode() != 13}, removed: request.names.clone() }
		}
		.remote_connection_state { return Reply{ path_style: .unix, connection_state: .connected } }
		.remote_sync {
			if mode() == 14 {
				return Reply{
					text:              '/tmp/remote'
					remote_extensions: [
						RemoteExtension{ id: 'demo', version: '1' },
						RemoteExtension{ id: 'missing', version: '2' },
					]
				}
			}
			return Reply{ text: '/tmp/remote', remote_extensions: []RemoteExtension{} }
		}
		.parse_language {
			return Reply{ language: LanguageConfig{ name: 'Demo', grammar: 'demo' } }
		}
		.parse_tasks { return Reply{ text: '[]' } }
		.parse_rules { return Reply{ text: '{}' } }
		.hash_directory { return Reply{ fingerprint: 42 } }
		.is_file { return Reply{ flag: mode() == 11 || mode() == 12 } }
		.list_theme_names { return Reply{ names: ['Dark', 'Light'] } }
		.list_icon_theme_names { return Reply{ names: ['Icons'] } }
		.remove_dir {
			if mode() == 5 && request.path.contains('/work/') && count(int(NativeKind.remove_dir)) < 4 {
				return Reply{ failure: 'temporarily busy' }
			}
			return Reply{}
		}
		.compile_extension {
			if mode() == 6 { return Reply{ failure: 'compile failed' } }
			return Reply{}
		}
		.subscribe_remote, .observe_remote_release {
			return Reply{ resources: [fixture_service(12)] }
		}
		.wasm_load { return Reply{ resources: [fixture_service(13)] } }
		else { return Reply{} }
	}
}

fn minimal_store() ExtensionStore {
	return ExtensionStore{ dependencies: fixture_dependencies(), installed_dir: '/extensions/installed'.clone(), staging_dir: '/extensions/staging'.clone(), work_dir: '/extensions/work'.clone(), build_dir: '/extensions/build'.clone(), index_path: '/extensions/index.json'.clone(), initial_index_load: ready_task(Outcome{}), initial_actions_started: true }
}

fn test_reply_resource_projection_retains_exactly_one_observer() {
	reset()
	host := fixture_host()
	mut run := Runner{ dependencies: fixture_dependencies() }
	mut response := run.raw(NativeRequest{ kind: .http_get }, &host)!
	mut observer := response.resources[0].clone()
	response.drop()
	run.drop()
	assert observer.owner.strong_count() == 1
	observer.drop()
	assert count(210) == 1
}

fn test_retry_semver_and_compatibility() {
	assert remote_sync_retry_delay(0) == 1000
	assert remote_sync_retry_delay(5) == 32000
	assert remote_sync_retry_delay(6) == 60000
	assert remote_sync_retry_delay(u64(-1)) == 60000
	values := ['1.0.0-alpha', '1.0.0-alpha.1', '1.0.0-alpha.beta', '1.0.0-beta', '1.0.0-beta.2',
		'1.0.0-beta.11', '1.0.0-rc.1', '1.0.0']
	for i in 1 .. values.len {
		a := parse_version(&values[i - 1])!
		b := parse_version(&values[i])!
		assert compare_versions(&a, &b) < 0
	}
	for invalid in ['1.2', '1.02.3', '1.0.0-01', '1.0.0+', '1.0.0-', '18446744073709551616.0.0'] {
		if _ := parse_version(&invalid) {
			assert false
		}
	}
	host := fixture_host()
	assert is_version_compatible(.stable, &ExtensionMetadata{ schema_version: 0, wasm_api_version: 'invalid' }, &host)!
	assert is_version_compatible(.stable, &ExtensionMetadata{ schema_version: 1, wasm_api_version: '0.2.0' }, &host)!
	assert !is_version_compatible(.stable, &ExtensionMetadata{ schema_version: 2 }, &host)!
	assert !is_version_compatible(.stable, &ExtensionMetadata{ wasm_api_version: '0.1.0' }, &host)!
}

fn test_paths_normalize_and_preserve_platform_roots() {
	unix := './languages/../languages/demo//'
	assert relative_path(&unix, .unix)! == 'languages/demo'
	windows := '.\\languages\\.\\demo\\'
	assert relative_path(&windows, .windows)! == 'languages/demo'
	drive := 'C:relative'
	assert relative_path(&drive, .windows)! == 'C:relative'
	for invalid in ['../outside', '/absolute', 'x/../../outside'] {
		if _ := relative_path(&invalid, .unix) {
			assert false
		}
	}
	rooted := 'C:\\root'
	if _ := relative_path(&rooted, .windows) {
		assert false
	}
	root := '/extensions/installed/demo'
	name := 'debugger'
	meta := DebugAdapter{}
	assert adapter_schema_location(&root, &name, &meta, .unix) == '/extensions/installed/demo/debug_adapter_schemas/debugger.json'
}

fn test_remote_dependency_closure_includes_providers_and_cycles() {
	mut index := ExtensionIndex{}
	index.extensions['root'] = entry(Manifest{
		id:                    'root'
		version:               '1.0.0'
		remote_load:           true
		language_dependencies: [
			'B',
			'missing',
		]
	}, false)
	index.extensions['b'] = entry(Manifest{
		id:                    'b'
		version:               '1.0.0'
		remote_load:           true
		language_dependencies: [
			'A',
			'C',
		]
	}, false)
	index.extensions['c'] = entry(Manifest{ id: 'c', version: '1.0.0', language_dependencies: ['D'] }, false)
	index.extensions['d'] = entry(Manifest{ id: 'd', version: '1.0.0' }, false)
	index.languages['A'] = LanguageEntry{ extension: 'root' }
	index.languages['B'] = LanguageEntry{ extension: 'b' }
	index.languages['C'] = LanguageEntry{ extension: 'c' }
	index.languages['D'] = LanguageEntry{ extension: 'd' }
	values := index.extensions_to_sync_to_remote().into_entries()
	assert sorted_strings(&values) == ['b', 'c', 'root']
}

fn timeout_scope() {
	mut owner := fixture_service(20)
	operation := native_operation(NativeResource{ state: 'never', handle: 80, poll: fixture_native_poll, release: fixture_release_native, leases: [owner.clone()] })
	mut timeout := with_remote_sync_timeout(operation, 1000, 'waiting for test', 0)
	assert owner.owner.strong_count() == 2
	assert timeout.poll(999).status == .pending
	failure := timeout.poll(1000)
	assert failure.reply.failure == 'timed out after 1s while waiting for test'
	assert owner.owner.strong_count() == 1
	owner.drop()
	mut ready := with_remote_sync_timeout(native_operation(NativeResource{ handle: 81, poll: fixture_native_poll, release: fixture_release_native, result: Reply{ text: 'ready' } }), 1000, 'ready wins', 0)
	assert ready.poll(1000).reply.text == 'ready'
}

fn test_timeout_polls_future_first_and_releases_native_leases() {
	reset()
	timeout_scope()
	assert count(220) == 1
	assert count(580) == 1 && count(581) == 1
}

fn store_lifetime_scope() {
	host := fixture_host()
	mut store := new_store(StoreConfig{ extensions_dir: '/extensions' }, fixture_dependencies(), &host) or { panic(err) }
	defer { store.drop() }
	assert store.initial_index_load.poll() != none
	assert store.reload_messages.len == 0
	assert store.installed_dir == '/extensions/installed'
	assert store.dependencies.fs.owner.strong_count() == 1
}

fn test_startup_uses_strict_index_mtime_and_releases_services() {
	reset()
	store_lifetime_scope()
	for id in 1 .. 7 {
		assert count(100 + id) == 1
		assert count(200 + id) == 1
	}
	assert count(500 + int(NativeKind.watch_directory)) == 1
}

fn pump(mut store ExtensionStore, host &Host, rounds int) {
	for _ in 0 .. rounds {
		store.poll(host)
		set_clock(clock() + 250)
	}
}

fn fetch_scope(status int) {
	set_mode(status)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut task := store.fetch_extensions(none, ['languages', 'grammars', 'languages'])
	defer { task.drop() }
	store.poll(&host)
	result := task.poll() or { panic('fetch should complete') }
	if status == 1 {
		assert result.failure.contains('status error 404')
		assert count(int(NativeKind.parse_extension_list)) == 0
	} else {
		assert result.failure == ''
		assert result.extensions.len == 1 && result.extensions[0].id == 'kept'
	}
}

fn test_fetch_query_filter_client_errors_and_server_response_parsing() {
	reset()
	fetch_scope(0)
	assert count(210) == 1
	reset()
	fetch_scope(1)
	assert count(210) == 1
	reset()
	fetch_scope(2)
	assert count(210) == 1
}

fn install_scope(selected int) {
	set_mode(selected)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut task := store.install_or_upgrade_extension_at_endpoint('demo', 'https://example.test/download', .install, &host)
	defer { task.drop() }
	id := 'demo'
	assert store.extension_status(&id).kind == .installing
	mut busy := store.install_or_upgrade_extension_at_endpoint('demo', 'ignored', .upgrade, &host)
	defer { busy.drop() }
	assert busy.poll() != none
	pump(mut store, &host, 6)
	result := task.poll() or { panic('install should complete') }
	if selected == 3 {
		assert result.failure.contains('content length')
		assert count(int(NativeKind.unpack_gzip_tar)) == 0
	} else {
		assert result.failure == ''
		assert count(int(NativeKind.unpack_gzip_tar)) == 1
		assert count(int(NativeKind.rename)) == if selected == 4 { 0 } else { 1 }
		assert count(700 + int(EventKind.installed)) == 1
	}
	assert store.extension_status(&id).kind == .not_installed
	assert store.operations.len == 0
}

fn test_install_atomic_staging_fallback_integrity_and_busy_guard() {
	reset()
	install_scope(0)
	assert count(210) == 1
	assert count(211) == 1
	reset()
	install_scope(3)
	assert count(210) == 1
	reset()
	install_scope(4)
	assert count(210) == 1
	assert count(111) == 0
}

fn cancellation_scope() {
	set_mode(90)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut task := store.install_or_upgrade_extension_at_endpoint('demo', 'url', .install, &host)
	store.poll(&host)
	assert task.poll() == none
	assert store.operations.len == 1
	task.drop()
	store.poll(&host)
	assert store.operations.len == 0
	assert count(500 + int(NativeKind.http_get)) == 1
}

fn test_cancelling_last_task_releases_pending_operation_and_reservation() {
	reset()
	cancellation_scope()
	for id in 1 .. 7 {
		assert count(200 + id) == 1
	}
	assert count(210) == 1
}

fn startup_rebuild_scope(selected int) {
	set_mode(selected)
	host := fixture_host()
	mut store := new_store(StoreConfig{ extensions_dir: '/extensions' }, fixture_dependencies(), &host) or { panic(err) }
	defer { store.drop() }
	assert store.initial_index_load.poll() == none
	assert store.reload_messages.len == 1
	assert count(700 + int(EventKind.started_reloading)) == 1
}

fn test_startup_rebuilds_equal_mtime_and_invalid_index() {
	reset()
	startup_rebuild_scope(8)
	for id in 1 .. 7 {
		assert count(200 + id) == 1
	}
	reset()
	startup_rebuild_scope(9)
	for id in 1 .. 7 {
		assert count(200 + id) == 1
	}
}

fn reload_scope() {
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut first := store.reload('first', &host)
	defer { first.drop() }
	store.poll(&host)
	assert store.reload_deadline == 200
	set_clock(100)
	mut second := store.reload('second', &host)
	defer { second.drop() }
	store.poll(&host)
	assert store.modified_extensions.len == 2 && store.reload_deadline == 300
	set_clock(299)
	store.poll(&host)
	assert count(int(NativeKind.serialize_index)) == 0
	set_clock(300)
	store.poll(&host)
	assert count(int(NativeKind.serialize_index)) == 1
	store.poll(&host)
	assert first.poll() != none && second.poll() != none
	assert store.modified_extensions.len == 0
}

fn test_reload_debounce_coalesces_changes_and_completes_waiters() {
	reset()
	reload_scope()
}

fn uninstall_scope() {
	set_mode(5)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	store.extension_index.extensions['demo'] = entry(Manifest{ id: 'demo', version: '1.0.0' }, false)
	mut task := store.uninstall_extension('demo', &host)
	defer { task.drop() }
	assert count(750) == 0
	pump(mut store, &host, 10)
	result := task.poll() or { panic('uninstall unfinished') }
	assert result.failure == ''
	assert count(int(NativeKind.remove_dir)) == 4
	assert count(700 + int(EventKind.uninstalled)) == 1
	assert store.operations.len == 0
}

fn dev_scope(selected int) {
	set_mode(selected)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut task := store.install_dev_extension('/sources/demo')
	defer { task.drop() }
	pump(mut store, &host, 8)
	result := task.poll() or { panic('dev install unfinished') }
	if selected == 6 {
		assert result.failure == 'compile failed'
		assert count(int(NativeKind.create_symlink)) == 0
	} else {
		assert result.failure == ''
		assert count(int(NativeKind.remove_file)) == 1
		assert count(int(NativeKind.create_symlink)) == 1
	}
	assert store.operations.len == 0
}

fn test_uninstall_retries_and_dev_install_compilation_and_symlink() {
	reset()
	uninstall_scope()
	reset()
	dev_scope(6)
	reset()
	dev_scope(7)
}

fn index_scope(selected int) {
	set_mode(selected)
	host := fixture_host()
	mut run := Runner{ dependencies: fixture_dependencies() }
	defer { run.drop() }
	mut index := ExtensionIndex{}
	root := '/extensions/installed/demo'
	add_extension_to_index(mut run, &root, mut index, .unix, &host) or { panic(err) }
	assert index.extensions['demo'].manifest.get().languages == ['languages/demo']
	assert index.extensions['demo'].manifest.get().themes == ['themes/demo.json']
	assert index.extensions['demo'].manifest.get().icon_themes == ['icon_themes/icons.json']
	assert index.extensions['demo'].manifest.get().library_kind or { '' } == 'Rust'
	assert index.themes.len == 2 && index.icon_themes.len == 1
	if selected == 11 {
		assert index.languages['Demo'].query_files or { []string{} } == [
			'highlights.scm',
			'injections.scm',
		]
	} else {
		assert index.languages['Demo'].query_files == none
	}
}

fn test_index_discovers_languages_themes_queries_and_wasm_library() {
	reset()
	index_scope(11)
	reset()
	index_scope(12)
}

fn language_scope() {
	set_mode(10)
	host := fixture_host()
	mut store := minimal_store()
	mut loader := store.language_loader('/languages/demo', ['highlights.scm', 'injections.scm'])
	mut task := loader.start()
	store.drop()
	value := task.poll(&host) or { panic('language unfinished') }
	assert value.failure == '' && value.language.config.name == 'Demo'
	assert value.language.queries.len == 2
	assert value.language.context_provider_json == none
	assert value.language.toolchain_provider == none && value.language.manifest_name == none
	task.drop()
	loader.drop()
}

fn test_language_loader_retains_services_and_optional_tasks() {
	reset()
	language_scope()
	for id in 1 .. 7 {
		assert count(200 + id) == 1
	}
}

fn updates_scope() {
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut index := ExtensionIndex{}
	index.extensions['demo'] = entry(Manifest{
		id:               'demo'
		version:          '1.0.0'
		library_kind:     'Rust'
		grammars:         {
			'demo': 'grammar'
		}
		language_servers: {
			'server': ['Demo']
		}
		context_servers:  ['context']
		debug_adapters:   {
			'debug': DebugAdapter{}
		}
		debug_locators:   ['locator']
		themes:           ['themes/demo.json']
		snippets:         ['snippets/demo.json']
	}, false)
	index.languages['Demo'] = LanguageEntry{ extension: 'demo', path: 'languages/demo', grammar: 'demo', query_files: []string{} }
	mut task := store.extensions_updated(index, &host)
	defer { task.drop() }
	assert (task.poll() or { panic('update unfinished') }).failure == ''
	assert store.wasm_extensions.len == 1
	assert count(int(NativeKind.register_language_server)) == 1
	assert count(int(NativeKind.register_context_server)) == 1
	assert count(int(NativeKind.register_debug_adapter)) == 1
	assert count(int(NativeKind.register_debug_locator)) == 1
	assert count(int(NativeKind.extensions_loaded)) == 1
	assert count(213) == 0
	mut unload := store.extensions_updated(ExtensionIndex{}, &host)
	defer { unload.drop() }
	assert unload.poll() != none
	assert store.wasm_extensions.len == 0
	assert count(int(NativeKind.remove_language_server)) == 1
	assert count(int(NativeKind.unregister_context_server)) == 1
	assert count(213) == 1
}

fn test_extension_update_registers_and_unloads_actual_wasm_owner() {
	reset()
	updates_scope()
	for id in 1 .. 7 {
		assert count(200 + id) == 1
	}
	assert count(213) == 1
}

fn remote_policy_scope() {
	mut client := fixture_service(30)
	mut state := RemoteClientState{ client: WeakService{ owner: client.owner.downgrade() } }
	defer {
		state.drop()
		client.drop()
	}
	assert !state.reconcile_remote_client(.connected, false, 0)
	assert state.reconcile_remote_client(.connected, true, 0)
	state.phase = .backoff
	state.failed_attempts = 3
	state.deadline = 1000
	state.signals = [.index_changed]
	assert !state.reconcile_remote_client(.connected, true, 999)
	assert state.failed_attempts == 3 && state.deadline == 1000 && state.signals.len == 0
	state.signals = [.index_changed, .reconnected]
	assert state.reconcile_remote_client(.connected, true, 1000)
	assert state.failed_attempts == 0
	state.phase = .ready
	state.failed_attempts = 8
	assert !state.reconcile_remote_client(.disconnected, true, 0)
	assert state.phase == .waiting_connection && state.failed_attempts == 0
	state.signals = [.index_changed]
	assert state.reconcile_remote_client(.connected, true, 0)
}

fn test_remote_reconciliation_reconnect_priority_and_backoff() {
	reset()
	remote_policy_scope()
	assert count(230) == 1
}

fn remote_client_scope() {
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut client := fixture_service(30)
	store.register_remote_client(123, client.clone(), &host)
	assert client.owner.strong_count() == 1
	store.register_remote_client(123, client.clone(), &host)
	assert count(int(NativeKind.subscribe_remote)) == 1
	assert count(int(NativeKind.observe_remote_release)) == 1
	store.remote_clients[123].phase = .backoff
	store.remote_clients[123].deadline = 1000
	store.remote_clients[123].signals = [.index_changed]
	store.poll_remotes(&host)
	assert count(int(NativeKind.remote_connection_state)) == 0
	client.drop()
	store.remote_client_released(123)
	assert count(230) == 1
	assert count(212) == 2
	assert store.remote_clients.len == 0
}

fn test_remote_client_is_weak_and_subscription_release_is_exact() {
	reset()
	remote_client_scope()
	for id in 1 .. 7 {
		assert count(200 + id) == 1
	}
}

fn remote_sync_scope() {
	set_mode(14)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	store.extension_index.extensions['demo'] = entry(Manifest{ id: 'demo', version: '1.0.0', remote_load: true }, false)
	mut run := Runner{ dependencies: store.dependencies.clone() }
	sync_extensions_to_remote(mut run, mut store, 123, &host) or { assert err.msg().contains('missing') }
	assert count(int(NativeKind.remote_upload)) == 1
	assert count(int(NativeKind.remote_install)) == 1
	assert count(int(NativeKind.create_temp_dir)) == 2
	run.drop()
	assert count(211) == 2
	assert store.extension_index.extensions['demo'].manifest.strong_count() == 1
}

fn test_remote_sync_continues_missing_installs_and_releases_payloads() {
	reset()
	remote_sync_scope()
}

fn root_guard_scope(style PathStyle, id string, rooted bool) {
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut run := Runner{ dependencies: store.dependencies.clone() }
	defer { run.drop() }
	missing := RemoteExtension{ id: id, version: '1.0.0' }
	tmp := '/remote'
	local := '/local'
	if _ := upload_extension_to_remote(mut run, &store, 123, &missing, &tmp, style, &local, true, &host) {
		assert !rooted
	} else {
		assert rooted && err.msg().contains('must not be rooted')
	}
}

fn test_remote_upload_checks_remote_platform_roots() {
	reset()
	root_guard_scope(.unix, '/abs', true)
	assert count(int(NativeKind.remote_upload)) == 0
	reset()
	root_guard_scope(.windows, 'C:\\absolute', true)
	assert count(int(NativeKind.remote_upload)) == 0
	reset()
	root_guard_scope(.windows, '\\root', true)
	assert count(int(NativeKind.remote_upload)) == 0
	reset()
	root_guard_scope(.windows, 'relative', false)
	assert count(int(NativeKind.remote_upload)) == 1
}

fn test_required_language_config_failure_cancels_pending_query_reads() {
	reset()
	set_mode(16)
	host := fixture_host()
	mut store := minimal_store()
	defer { store.drop() }
	mut loader := store.language_loader('/language', none)
	defer { loader.drop() }
	mut task := loader.start()
	defer { task.drop() }
	result := task.poll(&host) or { panic('required config error must complete before pending siblings') }
	assert result.failure == 'invalid config'
	assert count(int(NativeKind.load_file)) == 12
	assert count(500 + int(NativeKind.load_file)) == 12
}
