// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -gc none -enable-globals
module agentserverstore

import sync.arc

struct WeakFixture implements Copy {
	id         u64
	generation u64
}

struct Fixture implements Owned {
mut:
	calls                 []Call
	events                []string
	strong                map[u64]int
	generation            map[u64]u64
	weak                  map[u64]WeakFixture
	next                  u64 = 100
	weak_releases         int
	host_releases         int
	files                 map[string]Metadata
	entries               map[string][]string
	directory_paths       map[u64]string
	directory_indices     map[u64]int
	directory_error_at    map[string]int
	directory_open_errors map[string]bool
	future_entities       map[u64]u64
	fail_environment_task bool
	fail_remote_request   bool
	lock_paths            map[u64]string
	blocked               map[string]bool
	parse                 map[string]ParsedUrl
	settings              AllAgentServersSettings
	registry              RegistrySnapshot
	environment           map[string]string
	npm_calls             int
	npm_manifest          string
	watch_values          []OptionalString
	watch_index           int
	fail_download         bool
	cleanup_jobs          []CleanupJob
	notifications         []SharedNotification
	pending_commands      []ResolvedAgentServerCommand
}

__global fixture Fixture

fn reset_fixture() {
	fixture.reset()
}

fn (mut state Fixture) reset() {
	// Drop queued owners before the maps their native release callbacks inspect.
	// Replacing fields preserves the global owner and avoids moving it wholesale.
	state.cleanup_jobs = []CleanupJob{}
	state.notifications = []SharedNotification{}
	state.pending_commands = []ResolvedAgentServerCommand{}
	state.calls = []Call{}
	state.events = []string{}
	state.strong = map[u64]int{}
	state.generation = map[u64]u64{}
	state.weak = map[u64]WeakFixture{}
	state.next = 100
	state.weak_releases = 0
	state.host_releases = 0
	state.files = map[string]Metadata{}
	state.entries = map[string][]string{}
	state.directory_paths = map[u64]string{}
	state.directory_indices = map[u64]int{}
	state.directory_error_at = map[string]int{}
	state.directory_open_errors = map[string]bool{}
	state.future_entities = map[u64]u64{}
	state.fail_environment_task = false
	state.fail_remote_request = false
	state.lock_paths = map[u64]string{}
	state.blocked = map[string]bool{}
	state.parse = map[string]ParsedUrl{}
	state.settings = AllAgentServersSettings{}
	state.registry = RegistrySnapshot{}
	state.environment = map[string]string{}
	state.npm_calls = 0
	state.npm_manifest = ''
	state.watch_values = []OptionalString{}
	state.watch_index = 0
	state.fail_download = false
}

fn fixture_release_host(_ u64) { fixture.host_releases++ }

fn fixture_release_weak(_ u64, _ ResourceKind, token u64) {
	assert token in fixture.weak
	fixture.weak.delete(token)
	fixture.weak_releases++
}

fn fixture_release(_ u64, kind ResourceKind, id u64) {
	fixture.events << 'release:${kind}:${id}'
	if kind == .environment || kind == .remote_client {
		assert fixture.strong[id] > 0
		fixture.strong[id]--
	}
	if kind == .file_lock { fixture.lock_paths.delete(id) }
	if kind == .directory_stream {
		fixture.directory_paths.delete(id)
		fixture.directory_indices.delete(id)
	}
	if kind == .environment_task || kind == .remote_request_task {
		fixture.future_entities.delete(id)
	}
}

fn fixture_downgrade(_ u64, _ ResourceKind, id u64) !u64 {
	assert fixture.strong[id] > 0
	fixture.next++
	fixture.weak[fixture.next] = WeakFixture{ id: id, generation: fixture.generation[id] }
	return fixture.next
}

fn fixture_upgrade(_ u64, _ ResourceKind, token u64) ?u64 {
	if record := fixture.weak[token] {
		if fixture.strong[record.id] > 0 && fixture.generation[record.id] == record.generation {
			fixture.strong[record.id]++
			return record.id
		}
	}
	return none
}

fn fixture_parse(_ u64, text &string) !ParsedUrl {
	if *text in fixture.parse { return fixture.parse[*text].clone() }
	return error('invalid fixture URL')
}

// These fixture-only path primitives supply POSIX behavior for the paths in
// these tests. Production hosts must supply exact native std::path semantics.
fn fixture_file_name(_ u64, path &string) OptionalString {
	clean := path.trim_right('/')
	if clean.len == 0 { return OptionalString{} }
	name := clean.all_after_last('/')
	if name == '.' || name == '..' { return OptionalString{} }
	return some_string(name)
}

fn fixture_parent(_ u64, path &string) OptionalString {
	clean := path.trim_right('/')
	if clean.len == 0 { return OptionalString{} }
	at := clean.last_index('/') or { return some_string('') }
	return some_string(if at == 0 { '/'.to_owned() } else { clean[..at].clone() })
}

fn fixture_with_name(_ u64, path &string, name &string) string {
	parent := fixture_parent(0, path)
	if parent.value.len == 0 { return name.clone() }
	return parent.value.trim_right('/') + '/' + name.clone()
}

fn fixture_join(_ u64, parts &[]string) string {
	mut result := ''.to_owned()
	for part in parts {
		if part.len == 0 { continue }
		if part.starts_with('/') || result.len == 0 {
			result = part.clone()
		} else {
			result = result.trim_right('/') + '/' + part.clone()
		}
	}
	return result
}

fn fixture_settings(_ u64) !AllAgentServersSettings { return fixture.settings.clone() }

fn fixture_registry(_ u64) !RegistrySnapshot { return fixture.registry.clone() }

fn fixture_update(_ u64, id string, update fn (mut AllAgentServersSettings, &string)) ! {
	update(mut fixture.settings, &id)
}

fn fixture_cleanup(_ u64, job CleanupJob) ! { fixture.cleanup_jobs << job }

fn fixture_delay(_ u64, notification SharedNotification) ! { fixture.notifications << notification }

fn fixture_schedule(_ u64, job CommandJob) !u64 {
	resolved := run_command(job)!
	fixture.pending_commands << resolved
	fixture.next++
	return fixture.next
}

fn fixture_await(_ u64, _ u64) !ResolvedAgentServerCommand {
	if fixture.pending_commands.len == 0 { return error('no pending command') }
	return fixture.pending_commands.pop()
}

fn fixture_debug_quote(value &string) string {
	return '"' + value.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t') + '"'
}

fn fixture_next_directory_entry(resource u64) !Reply {
	if resource !in fixture.directory_paths {
		return error('missing directory stream')
	}
	directory := fixture.directory_paths[resource].clone()
	index := fixture.directory_indices[resource]
	if directory in fixture.directory_error_at && index == fixture.directory_error_at[directory] {
		return error('entry failure')
	}
	if index == fixture.entries[directory].len { return Reply{} }
	fixture.directory_indices[resource] = index + 1
	// Retain the yielded entry as its own snapshot before constructing the reply.
	entry := fixture.entries[directory][index].clone()
	return Reply{ flag: true, text: entry }
}

fn fixture_request(_ u64, call &Call) !Reply {
	fixture.calls << call.clone()
	fixture.events << '${call.op}:${call.path}'
	match call.op {
		.create_dir {
			fixture.files[call.path] = Metadata{ present: true, is_dir: true }
			return Reply{}
		}
		.is_dir {
			return Reply{ flag: fixture.files[call.path].present && fixture.files[call.path].is_dir }
		}
		.is_file {
			return Reply{ flag: fixture.files[call.path].present && !fixture.files[call.path].is_dir }
		}
		.metadata { return Reply{ metadata: fixture.files[call.path] } }
		.read_dir {
			if fixture.directory_open_errors[call.path] { return error('open failure') }
			fixture.next++
			fixture.directory_paths[fixture.next] = call.path.clone()
			fixture.directory_indices[fixture.next] = 0
			return Reply{ id: fixture.next }
		}
		.read_dir_next { return fixture_next_directory_entry(call.resource) }
		.lock_shared, .lock_exclusive, .try_lock_exclusive {
			if call.op == .try_lock_exclusive && fixture.blocked[call.path] { return Reply{} }
			fixture.next++
			fixture.lock_paths[fixture.next] = call.path.clone()
			return Reply{ flag: true, id: fixture.next }
		}
		.rename {
			fixture.files[call.other_path] = fixture.files[call.path]
			fixture.files.delete(call.path.clone())
			return Reply{}
		}
		.remove_file {
			fixture.files.delete(call.path.clone())
			return Reply{}
		}
		.remove_dir {
			for _, path in fixture.lock_paths {
				assert !path.ends_with('/leases.lock')
			}
			fixture.files.delete(call.path.clone())
			return Reply{}
		}
		.start_default_environment, .start_remote_command {
			assert fixture.strong[call.resource] == 2
			fixture.next++
			fixture.future_entities[fixture.next] = call.resource
			return Reply{ id: fixture.next }
		}
		.await_default_environment {
			assert fixture.strong[fixture.future_entities[call.resource]] == 1
			if fixture.fail_environment_task { return error('environment task failed') }
			return Reply{ env: fixture.environment.clone() }
		}
		.platform_keys { return Reply{ strings: ['linux-x86_64', 'linux'] } }
		.node_binary { return Reply{ text: '/node' } }
		.npm_environment {
			return Reply{
				env: {
					'PATH': '/node/bin'
					'KEY':  'npm'
				}
			}
		}
		.external_agents_directory { return Reply{ text: '/agents' } }
		.new_async_mutex {
			fixture.next++
			return Reply{ id: fixture.next }
		}
		.lock_async_mutex {
			assert npx_mutex_cache_lock.try_lock()
			npx_mutex_cache_lock.unlock()
			fixture.next++
			return Reply{ id: fixture.next }
		}
		.run_npm {
			fixture.npm_calls++
			if fixture.npm_calls > 1 && fixture.npm_manifest.len > 0 {
				fixture.files[fixture.npm_manifest] = Metadata{ present: true }
			}
			return Reply{}
		}
		.read_package_executable {
			return Reply{ text: '/agents/registry/npx/agent/node_modules/pkg/run.js' }
		}
		.github_release {
			return Reply{ assets: [ReleaseAsset{ name: 'agent.zip', digest: some_string('sha256:ABC') }] }
		}
		.download_archive, .download_raw_binary {
			if fixture.fail_download { return error('download failed') }
			fixture.files[call.path] = Metadata{ present: true, is_dir: true, mtime_seconds: 100 }
			fixture.files[call.path + '/agent'] = Metadata{ present: true }
			return Reply{}
		}
		.visible_worktree_paths { return Reply{ strings: ['/workspace', '/second'] } }
		.await_remote_command {
			assert fixture.strong[fixture.future_entities[call.resource]] == 1
			if fixture.fail_remote_request { return error('remote request failed') }
			return Reply{
				command: ProtoCommand{
					path: '/remote/agent'
					args: ['server']
					env:  {
						'KEY': 'remote'
					}
				}
			}
		}
		.subscribe_settings, .subscribe_registry {
			fixture.next++
			return Reply{ id: fixture.next }
		}
		.refresh_registry, .emit_agents_updated, .send_agents_updated, .watch_send,
		.send_new_version, .send_loading_status {
			return Reply{}
		}
		.watch_receive {
			if fixture.watch_index == fixture.watch_values.len { return error('closed') }
			value := fixture.watch_values[fixture.watch_index].clone()
			fixture.watch_index++
			return Reply{ optional_text: value }
		}
		.current_home { return Reply{ text: '/home/remote' } }
		.debug_path { return Reply{ text: fixture_debug_quote(&call.path) } }
		.debug_string { return Reply{ text: fixture_debug_quote(&call.text) } }
		.should_redact { return Reply{ flag: call.text == 'TOKEN' } }
		.client_has_wsl_interop { return Reply{ flag: false } }
		.expand_tilde { return Reply{ text: call.path.replace('~/', '/home/test/') } }
		.log_error, .log_warning, .log_debug, .log_info { return Reply{} }
		else { return error('unimplemented fixture operation ${call.op}') }
	}
}

fn fixture_host() Host {
	return new_host(0, NativeApi{
		request:                   fixture_request
		read_settings:             fixture_settings
		read_registry:             fixture_registry
		parse_url:                 fixture_parse
		path_file_name:            fixture_file_name
		path_parent:               fixture_parent
		path_with_file_name:       fixture_with_name
		path_join:                 fixture_join
		downgrade_resource:        fixture_downgrade
		upgrade_resource:          fixture_upgrade
		release_resource:          fixture_release
		release_weak:              fixture_release_weak
		release_host:              fixture_release_host
		detach_cleanup:            fixture_cleanup
		delay_shared_notification: fixture_delay
		update_settings_file:      fixture_update
		schedule_command:          fixture_schedule
		await_command:             fixture_await
	})
}

fn fixture_native(host &Host, kind ResourceKind, id u64) Native {
	if kind == .environment || kind == .remote_client {
		if fixture.strong[id] == 0 { fixture.generation[id]++ }
		fixture.strong[id]++
	}
	return adopt_native(host, kind, id)
}

fn test_native_arc_and_generation_safe_weak_identity() {
	reset_fixture()
	mut host := fixture_host()
	mut first := fixture_native(&host, .environment, 7)
	mut another_adoption := fixture_native(&host, .environment, 7)
	mut clone := first.clone()
	mut weak := first.downgrade() or { panic(err) }
	assert first.strong_count() == 2
	first.drop()
	assert fixture.strong[7] == 2
	clone.drop()
	assert fixture.strong[7] == 1
	mut upgraded := weak.upgrade() or { panic('separate native owner was ignored') }
	assert fixture.strong[7] == 2
	another_adoption.drop()
	upgraded.drop()
	assert fixture.strong[7] == 0
	assert weak.upgrade() == none
	mut replacement := fixture_native(&host, .environment, 7)
	assert weak.upgrade() == none
	replacement.drop()
	weak.drop()
	assert fixture.weak_releases == 1
	host.drop()
	assert fixture.host_releases == 1
}

fn test_archive_and_filename_decisions_preserve_url_boundary() {
	reset_fixture()
	host := fixture_host()
	fixture.parse['zip'] = ParsedUrl{ scheme: 'https', host: 'example.test', path: '/agent.ZIP', has_path_segments: true }
	fixture.parse['double'] = ParsedUrl{ scheme: 'https', host: 'github.com', path: '//owner/repo/releases/download/v1/agent.zip', has_path_segments: true }
	fixture.parse['github'] = ParsedUrl{ scheme: 'https', host: 'github.com', path: '/owner/repo/releases/download/v%201/nested/agent%2Ezip', has_path_segments: true }
	fixture.parse['opaque'] = ParsedUrl{ scheme: 'https', host: 'github.com', path: '/owner/repo/releases/download/v/agent', has_path_segments: false }
	// The external URL parser supplies normalization; these assertions verify
	// that the local algorithm uses that result instead of reparsing raw input.
	fixture.parse['https:foo.zip'] = ParsedUrl{ scheme: 'https', host: 'foo.zip', path: '/', has_path_segments: true }
	fixture.parse['https://github.com/owner/repo/releases/download/ignored/../v/agent.zip?mirror=1#asset'] = ParsedUrl{ scheme: 'https', host: 'github.com', path: '/owner/repo/releases/download/v/agent.zip', has_path_segments: true }
	zip := 'zip'
	assert registry_archive_kind_for_url(&host, &zip)!.kind == .zip
	unsupported := '/agent.TAR.XZ'
	if _ := registry_archive_kind_for_url(&host, &unsupported) {
		assert false
	} else {
		assert err.msg().contains('/agent.TAR.XZ')
	}
	unicode_suffix := '/agent.MS\u0130'
	assert registry_archive_kind_for_url(&host, &unicode_suffix)!.kind == .raw_binary
	file := '/agent%20one'
	assert raw_binary_file_name(&file)! == 'agent one'
	for text in ['/x%2Fy', '/x%5Cy', '/%2e%2e', '/x%00', '/%FF', '/'] {
		if _ := raw_binary_file_name(&text) {
			assert false
		}
	}
	malformed := '/name%Q1'
	assert raw_binary_file_name(&malformed)! == 'name%Q1'
	double := 'double'
	assert github_release_archive_from_url(&host, &double) == none
	opaque := 'opaque'
	assert github_release_archive_from_url(&host, &opaque) == none
	url := 'github'
	github := github_release_archive_from_url(&host, &url) or { panic('missing GitHub URL') }
	assert github.repo_name_with_owner == 'owner/repo'
	assert github.tag == 'v 1'
	assert github.asset_name == 'nested/agent.zip'
	scheme_without_slashes := 'https:foo.zip'
	if _ := registry_archive_kind_for_url(&host, &scheme_without_slashes) {
		assert false
	}
	normalized := 'https://github.com/owner/repo/releases/download/ignored/../v/agent.zip?mirror=1#asset'
	normalized_release := github_release_archive_from_url(&host, &normalized) or { panic('normalized URL was ignored') }
	assert normalized_release.tag == 'v'
	assert normalized_release.asset_name == 'agent.zip'
}

fn test_cache_hash_and_bounded_npm_specs() {
	reset_fixture()
	host := fixture_host()
	base := '/cache'
	url := 'https://example.test/agent.zip'
	version := some_string('v/1')
	upper := some_string('ABCD')
	lower := some_string('abcd')
	first := versioned_archive_cache_dir(&host, &base, &version, &url, &upper)
	assert first == versioned_archive_cache_dir(&host, &base, &version, &url, &lower)
	assert first != versioned_archive_cache_dir(&host, &base, &version, &url, &OptionalString{})
	assert first.starts_with('/cache/v_v-1_')
	checksum_non_ascii_upper := some_string('AB\u00c4')
	checksum_non_ascii_lower := some_string('ab\u00e4')
	assert versioned_archive_cache_dir(&host, &base, &version, &url, &checksum_non_ascii_upper) != versioned_archive_cache_dir(&host, &base, &version, &url, &checksum_non_ascii_lower)
	unicode := 'aé💻b'
	assert sanitize_path_component(&unicode) == 'a--b'
	for pair in [['pkg@1.2.3', 'pkg@0.0.0 - 1.2.3'],
		['@scope/pkg@1.2.3-beta.1+build', '@scope/pkg@0.0.0 - 1.2.3-beta.1+build'],
		['pkg@01.2.3', 'pkg@01.2.3'], ['pkg@1.2', 'pkg@1.2'], ['@scope/pkg', '@scope/pkg'],
		['pkg@latest', 'pkg@latest']] {
		assert bounded_npm_package_spec(&pair[0]).package_spec == pair[1]
	}
	bad_version := '1.2.3-01'
	assert !valid_semver(&bad_version)
	huge_version := '18446744073709551616.0.0'
	assert !valid_semver(&huge_version)
	invalid := [u8(`/`), `v`, `_`, 0xff, `.`, `l`, `e`, `a`, `s`, `e`].bytestr()
	assert !leased_version_dir(&host, &invalid).present
}

fn test_cleanup_skips_live_and_new_versions_and_unlocks_before_delete() {
	reset_fixture()
	host := fixture_host()
	filesystem := fixture_native(&host, .filesystem, 1)
	base := '/cache'
	current := '/cache/v_current'
	fixture.files[current] = Metadata{ present: true, is_dir: true, mtime_seconds: 10 }
	fixture.entries[base] = ['/cache/retired_old', '/cache/v_old', '/cache/v_live', '/cache/v_new',
		'/cache/v_same', '/cache/unrelated', '/cache/v_orphan.lease']
	for path in ['/cache/retired_old', '/cache/v_old', '/cache/v_live', '/cache/unrelated'] {
		fixture.files[path] = Metadata{ present: true, is_dir: true, mtime_seconds: 1 }
	}
	fixture.files['/cache/v_new'] = Metadata{ present: true, is_dir: true, mtime_seconds: 11 }
	fixture.files['/cache/v_same'] = Metadata{ present: true, is_dir: true, mtime_seconds: 10 }
	fixture.files['/cache/v_orphan.lease'] = Metadata{ present: true }
	fixture.blocked['/cache/v_live.lease'] = true
	remove_stale_versioned_archive_cache_dirs(&host, &filesystem, &base, &current)!
	assert fixture.files['/cache/v_live'].present
	assert fixture.files['/cache/v_new'].present
	assert fixture.files['/cache/v_same'].present
	assert fixture.files['/cache/unrelated'].present
	assert !fixture.files['/cache/v_old'].present
	assert !fixture.files['/cache/v_orphan.lease'].present
	assert !fixture.files['/cache/retired_old'].present
	assert fixture.lock_paths.len == 0
	assert fixture.events.index('remove_dir:/cache/retired_old') < fixture.events.index('rename:/cache/v_old')
}

fn test_archive_command_environment_and_retained_installation_lease() {
	reset_fixture()
	host := fixture_host()
	fixture.environment = {
		'KEY':  'default'
		'BASE': 'yes'
	}
	url := 'https://example.test/agent.zip'
	fixture.parse[url] = ParsedUrl{ scheme: 'https', host: 'example.test', path: '/agent.zip', has_path_segments: true }
	mut agent := ExternalAgentServer{
		kind:                   .archive
		name:                   'agent'
		version_value:          '1.2.3'
		installation_dir:       '/agents/registry/agent'
		targets:                {
			'linux-x86_64': RegistryTargetConfig{
				archive: url.clone()
				sha256:  some_string('ABC')
				cmd:     './agent'
				args:    ['distribution']
				env:     {
					'KEY': 'distribution'
				}
			}
		}
		settings_env:           {
			'KEY': 'settings'
		}
		services:               [fixture_native(&host, .filesystem, 1),
			fixture_native(&host, .http, 2), fixture_native(&host, .node_runtime, 3),
			fixture_native(&host, .environment, 4)]
		loading_status_senders: [fixture_native(&host, .watch_sender, 5)]
	}
	job := agent.prepare_command(&host, ['extra'], {
		'KEY': 'extra'
	})!
	assert agent.loading_status_senders.len == 0
	mut result := run_command(job)!
	assert result.command.env['KEY'] == 'settings'
	assert result.command.env['BASE'] == 'yes'
	assert result.command.args == ['distribution', 'extra']
	assert result.installation_leases.len == 1
	assert fixture.lock_paths.len == 1
	assert fixture.cleanup_jobs.len == 1
	for call in fixture.calls {
		if call.op == .download_archive {
			assert call.optional_text.value == 'ABC'
		}
	}
	result.installation_leases.clear()
	assert fixture.lock_paths.len == 0
	fixture.cleanup_jobs.clear()
}

fn test_archive_failure_releases_installation_and_shared_lease_guards() {
	reset_fixture()
	host := fixture_host()
	fixture.fail_download = true
	url := 'https://example.test/agent.zip'
	fixture.parse[url] = ParsedUrl{ scheme: 'https', host: 'example.test', path: '/agent.zip', has_path_segments: true }
	mut agent := ExternalAgentServer{
		kind:             .archive
		name:             'agent'
		version_value:    '1.2.3'
		installation_dir: '/agents/registry/agent'
		targets:          {
			'linux-x86_64': RegistryTargetConfig{ archive: url.clone(), cmd: './agent' }
		}
		services:         [fixture_native(&host, .filesystem, 1), fixture_native(&host, .http, 2),
			fixture_native(&host, .node_runtime, 3), fixture_native(&host, .environment, 4)]
	}
	job := agent.prepare_command(&host, []string{}, map[string]string{})!
	if _ := run_command(job) {
		assert false
	} else {
		assert err.msg() == 'download failed'
	}
	assert fixture.lock_paths.len == 0
	assert fixture.cleanup_jobs.len == 0
	assert fixture.strong[4] == 1
}

fn test_custom_and_remote_command_merge_order_and_weak_expiration() {
	reset_fixture()
	host := fixture_host()
	fixture.environment = {
		'KEY': 'default'
	}
	mut custom := ExternalAgentServer{
		kind:           .custom
		custom_command: AgentServerCommand{
			path:    '/custom'
			args:    ['base']
			has_env: true
			env:     {
				'KEY': 'command'
			}
		}
		services:       [fixture_native(&host, .environment, 4)]
	}
	first := run_command(custom.prepare_command(&host, ['extra'], {
		'KEY': 'extra'
	})!)!
	assert first.command.env['KEY'] == 'extra'
	assert first.command.args == ['base', 'extra']
	assert fixture.events.index('start_default_environment:') < fixture.events.index('release:environment:4')
	assert fixture.events.index('release:environment:4') < fixture.events.index('await_default_environment:')
	assert fixture.future_entities.len == 0
	job := custom.prepare_command(&host, []string{}, map[string]string{})!
	custom.services.clear()
	if _ := run_command(job) {
		assert false
	}
	mut remote := ExternalAgentServer{
		kind:       .remote
		name:       'remote'
		project_id: 9
		services:   [
			fixture_native(&host, .remote_client, 7),
			fixture_native(&host, .worktree_store, 8),
		]
	}
	resolved := run_command(remote.prepare_command(&host, ['client'], {
		'KEY': 'client'
	})!)!
	assert resolved.command.args == ['server', 'client']
	assert resolved.command.env['KEY'] == 'client'
	assert resolved.installation_leases.len == 0
	assert fixture.events.index('start_remote_command:') < fixture.events.index('release:remote_client:7')
	assert fixture.events.index('release:remote_client:7') < fixture.events.index('await_remote_command:')
	assert fixture.future_entities.len == 0
}

fn test_entity_tasks_release_upgraded_entities_before_failed_await() {
	reset_fixture()
	host := fixture_host()
	fixture.fail_environment_task = true
	mut custom := ExternalAgentServer{ kind: .custom, services: [fixture_native(&host, .environment, 4)] }
	job := custom.prepare_command(&host, []string{}, map[string]string{})!
	if _ := run_command(job) {
		assert false
	} else {
		assert err.msg() == 'environment task failed'
	}
	assert fixture.strong[4] == 1
	assert fixture.future_entities.len == 0
	fixture.fail_remote_request = true
	mut remote := ExternalAgentServer{
		kind:     .remote
		services: [
			fixture_native(&host, .remote_client, 7),
			fixture_native(&host, .worktree_store, 8),
		]
	}
	request := remote.prepare_command(&host, []string{}, map[string]string{})!
	if _ := run_command(request) {
		assert false
	} else {
		assert err.msg() == 'remote request failed'
	}
	assert fixture.strong[7] == 1
	assert fixture.future_entities.len == 0
}

fn test_npx_cache_shares_identity_and_repairs_partial_packages() {
	reset_fixture()
	host := fixture_host()
	first_path := '/fixture/cache/one'
	second_path := '/fixture/cache/two'
	first := npx_install_lock(&host, &first_path)!
	same := npx_install_lock(&host, &first_path)!
	again := npx_install_lock(&host, &first_path)!
	other := npx_install_lock(&host, &second_path)!
	assert first.id() == same.id()
	assert first.id() == again.id()
	assert first_path in npx_mutex_cache
	assert first.id() != other.id()
	fixture.environment = {
		'KEY': 'default'
	}
	modules := '/agents/registry/npx/agent/node_modules'
	fixture.entries[modules] = [modules + '/.cache', modules + '/@scope', modules + '/plain']
	fixture.entries[modules + '/@scope'] = [modules + '/@scope/pkg']
	for path in [modules + '/.cache', modules + '/@scope', modules + '/@scope/pkg', modules + '/plain'] {
		fixture.files[path] = Metadata{ present: true, is_dir: true }
	}
	fixture.files[modules + '/plain/package.json'] = Metadata{ present: true }
	fixture.npm_manifest = modules + '/@scope/pkg/package.json'
	mut agent := ExternalAgentServer{
		kind:             .npx
		name:             'agent'
		package:          '@scope/pkg@1.2.3'
		args:             ['dist']
		distribution_env: {
			'KEY': 'distribution'
		}
		settings_env:     {
			'KEY': 'settings'
		}
		services:         [fixture_native(&host, .filesystem, 1),
			fixture_native(&host, .node_runtime, 3), fixture_native(&host, .environment, 4)]
	}
	resolved := run_command(agent.prepare_command(&host, ['extra'], {
		'KEY': 'extra'
	})!)!
	assert fixture.npm_calls == 2
	assert resolved.command.path == '/node'
	assert resolved.command.env['KEY'] == 'settings'
	assert resolved.command.env['PATH'] == '/node/bin'
	assert resolved.command.args == [
		'/agents/registry/npx/agent/node_modules/pkg/run.js',
		'dist',
		'extra',
	]
	assert resolved.installation_leases.len == 0
	for call in fixture.calls {
		if call.op == .run_npm {
			assert call.strings == ['@scope/pkg@0.0.0 - 1.2.3', '--save-exact']
		}
	}
}

fn test_settings_migration_keeps_existing_registry_and_translates_custom_paths() {
	reset_fixture()
	host := fixture_host()
	fixture.settings.values['codebuddy'] = CustomAgentServerSettings{ source: .custom, mode: some_string('old') }
	fixture.settings.values['codebuddy-code'] = CustomAgentServerSettings{ source: .registry, mode: some_string('keep') }
	id := 'codebuddy'
	migrate_agent_server_settings(mut fixture.settings, &id)
	assert 'codebuddy' !in fixture.settings.values
	assert fixture.settings.values['codebuddy-code'].mode.value == 'keep'
	new_id := 'autohand-acp'
	migrate_agent_server_settings(mut fixture.settings, &new_id)
	assert fixture.settings.values['autohand'].source == .registry
	converted := settings_from_content(&host, [SettingsEntry{ name: 'custom', settings: CustomAgentServerSettings{ source: .custom, custom_command: AgentServerCommand{ path: '~/agent' } } }])!
	assert converted.values['custom'].custom_command.path == '/home/test/agent'
	assert converted.values['custom'].custom_command.has_env
}

fn test_registry_rebuild_transfers_or_notifies_watchers() {
	reset_fixture()
	host := fixture_host()
	fixture.settings.values['agent'] = CustomAgentServerSettings{ source: .registry }
	fixture.registry = RegistrySnapshot{ registry_available: true, registry_agents: [RegistryAgent{ id: 'agent', kind: .npx, version: '1', name: 'Agent', package: 'pkg@1.0.0' }] }
	mut store := new_local_store(host.clone(), 1, [
		fixture_native(&host, .filesystem, 1),
		fixture_native(&host, .node_runtime, 3),
		fixture_native(&host, .environment, 4),
		fixture_native(&host, .http, 2),
	])!
	mut entry := store.external_agents['agent'].clone()
	entry.server.set_new_version_available_tx(fixture_native(&host, .watch_sender, 50))
	store.external_agents['agent'] = entry
	store.reregister_agents()!
	assert store.external_agents['agent'].server.new_version_senders.len == 1
	fixture.registry = RegistrySnapshot{ registry_available: true, registry_agents: [RegistryAgent{ id: 'agent', kind: .npx, version: '2', name: 'Agent', package: 'pkg@2.0.0' }] }
	store.reregister_agents()!
	assert store.external_agents['agent'].server.new_version_senders.len == 0
	assert sent_watch_value('2')
}

fn test_watch_forwarding_preserves_none_and_version_is_one_shot() {
	reset_fixture()
	host := fixture_host()
	fixture.watch_values = [some_string('installing'), OptionalString{}, some_string('done')]
	run_watch_forward(WatchForwardJob{ host: host.clone(), client: fixture_native(&host, .remote_client, 7), receiver: fixture_native(&host, .watch_receiver, 8), name: 'agent', project_id: 3 })!
	assert count_calls(.send_loading_status) == 3
	fixture.watch_values = [some_string('v2'), some_string('v3')]
	fixture.watch_index = 0
	run_watch_forward(WatchForwardJob{ host: host.clone(), client: fixture_native(&host, .remote_client, 7), receiver: fixture_native(&host, .watch_receiver, 9), name: 'agent', project_id: 3, version_only: true })!
	assert fixture.watch_index == 1
	assert count_calls(.send_new_version) == 1
}

fn count_calls(operation Operation) int {
	mut count := 0
	for call in fixture.calls { if call.op == operation { count++ } }
	return count
}

fn sent_watch_value(value string) bool {
	for call in fixture.calls {
		if call.op == .watch_send && call.optional_text.value == value { return true }
	}
	return false
}

fn notification_after_store_drop(host &Host) SharedNotification {
	mut store := new_local_store(host.clone(), 55, []Native{}) or { panic(err) }
	store.shared(9, fixture_native(host, .remote_client, 70)) or { panic(err) }
	return fixture.notifications.pop()
}

fn test_delayed_notification_cannot_revive_reused_store_id() {
	reset_fixture()
	host := fixture_host()
	previous := notification_after_store_drop(&host)
	assert !previous.is_alive()
	mut replacement := new_local_store(host.clone(), 55, []Native{})!
	replacement.shared(10, fixture_native(&host, .remote_client, 70))!
	current := fixture.notifications.pop()
	assert current.is_alive()
	assert !previous.is_alive()
	assert current.delay_milliseconds == 1000
	replacement.send_shared_agents(current)!
	assert count_calls(.send_agents_updated) == 1
}

fn test_mtime_comparison_retains_before_epoch_and_nanoseconds() {
	assert mtime_bad_is_greater_than(Metadata{ mtime_before_epoch: true, mtime_seconds: 1 }, Metadata{ mtime_before_epoch: true, mtime_seconds: 2 })
	assert mtime_bad_is_greater_than(Metadata{}, Metadata{ mtime_before_epoch: true, mtime_seconds: 1 })
	assert !mtime_bad_is_greater_than(Metadata{ mtime_seconds: 8, mtime_nanos: 20 }, Metadata{ mtime_seconds: 8, mtime_nanos: 20 })
	assert mtime_bad_is_greater_than(Metadata{ mtime_seconds: 8, mtime_nanos: 21 }, Metadata{ mtime_seconds: 8, mtime_nanos: 20 })
}

fn owned_id_projections() (string, string) {
	id := new_agent_id('snapshot'.to_owned())
	return id.as_ref(), id.borrow()
}

fn add_scoped_settings_entry(mut values map[string]CustomAgentServerSettings) {
	values['added'] = CustomAgentServerSettings{ source: .registry }
}

fn mutate_scoped_agent(mut agent ExternalAgentServer) {
	agent.name = 'mutated'.to_owned()
}

fn mutate_agent_and_fail(mut agent ExternalAgentServer) ! {
	agent.name = 'changed before error'.to_owned()
	return error('owned callback error')
}

fn test_projection_snapshots_and_scoped_mutation() {
	first, second := owned_id_projections()
	assert first == 'snapshot' && second == 'snapshot'
	mut settings := AllAgentServersSettings{
		values: {
			'old': CustomAgentServerSettings{ source: .custom }
		}
	}
	snapshot := settings.deref()
	settings.deref_mut(add_scoped_settings_entry)
	assert 'added' in settings.values
	assert 'added' !in snapshot
	options := CustomAgentServerSettings{
		config_options: {
			'mode': ConfigOptionValue{ value_id: 'original' }
		}
	}
	mut copied_options := options.default_config_options()
	copied_options['mode'] = ConfigOptionValue{ value_id: 'copied' }
	assert options.config_options['mode'].value_id == 'original'
	mut agent := ExternalAgentServer{ kind: .custom, name: 'initial' }
	assert agent.as_any().kind == .custom
	agent.as_any_mut(mutate_scoped_agent)
	assert agent.name == 'mutated'
	reset_fixture()
	host := fixture_host()
	mut store := new_collab_store(host.clone(), 90)
	store.external_agents['agent'] = new_external_agent_entry(agent, .custom, OptionalString{}, OptionalString{})
	id := new_agent_id('agent'.to_owned())
	if _ := store.get_external_agent(&id, mutate_agent_and_fail) {
		assert false
	} else {
		assert err.msg() == 'owned callback error'
	}
	assert store.external_agents['agent'].server.name == 'changed before error'
}

fn create_and_drop_local_store(host &Host) ! {
	store := new_local_store(host.clone(), 62, [fixture_native(host, .environment, 71)])!
	assert store.kind == .local
}

fn test_store_aggregate_releases_native_services_and_subscriptions() {
	reset_fixture()
	host := fixture_host()
	create_and_drop_local_store(&host)!
	assert fixture.strong[71] == 0
	assert fixture.events.contains('release:subscription:101')
	assert host.core.strong_count() == 1
}

fn test_debug_redaction_and_reference_diagnostics_use_values() {
	reset_fixture()
	host := fixture_host()
	command := AgentServerCommand{
		path:    '/agent'
		args:    ['--stdio']
		has_env: true
		env:     {
			'TOKEN':   'secret'
			'VISIBLE': 'public'
		}
	}
	shown := command.debug(&host)!
	assert shown.contains('[REDACTED]')
	assert !shown.contains('secret')
	assert shown.contains('public')
	missing := '/cache/with"quote'
	filesystem := fixture_native(&host, .filesystem, 1)
	base := '/cache'
	if _ := stale_archive_cache_entries(&host, &filesystem, &base, &missing) {
		assert false
	} else {
		assert err.msg() == 'missing metadata for "/cache/with\\"quote"'
	}
	mut store := new_local_store(host.clone(), 88, []Native{})!
	name := 'missing agent'
	if _ := store.begin_get_agent_server_command(&name, OptionalString{}) {
		assert false
	} else {
		assert err.msg() == 'agent `missing agent` not found'
	}
}

fn test_directory_stream_keeps_entry_order_and_error_context() {
	reset_fixture()
	host := fixture_host()
	filesystem := fixture_native(&host, .filesystem, 1)
	base := '/cache'
	current := '/cache/v_current'
	fixture.files[current] = Metadata{ present: true, is_dir: true, mtime_seconds: 10 }
	fixture.files['/cache/v_first'] = Metadata{ present: true, is_dir: true, mtime_seconds: 1 }
	fixture.files['/cache/v_second'] = Metadata{ present: true, is_dir: true, mtime_seconds: 2 }
	fixture.entries[base] = ['/cache/v_first', '/cache/v_second']
	fixture.directory_error_at[base] = 1
	if _ := stale_archive_cache_entries(&host, &filesystem, &base, &current) {
		assert false
	} else {
		assert err.msg() == 'reading entry in "/cache": entry failure'
	}
	assert fixture.events.contains('metadata:/cache/v_first')
	assert !fixture.events.contains('metadata:/cache/v_second')
	assert fixture.directory_paths.len == 0
	if _ := npm_package_dir_entries(&host, &filesystem, &base) {
		assert false
	} else {
		assert err.msg() == 'reading entry in "/cache": entry failure'
	}
	assert fixture.events.contains('is_dir:/cache/v_first')
	assert !fixture.events.contains('is_dir:/cache/v_second')
	assert fixture.directory_paths.len == 0
	fixture.directory_open_errors[base] = true
	if _ := stale_archive_cache_entries(&host, &filesystem, &base, &current) {
		assert false
	} else {
		assert err.msg() == 'reading archive cache directory "/cache": open failure'
	}
}

fn test_unconfigured_executors_drop_their_owned_payloads() {
	reset_fixture()
	host := new_host(0, NativeApi{
		downgrade_resource: fixture_downgrade
		upgrade_resource:   fixture_upgrade
		release_resource:   fixture_release
		release_weak:       fixture_release_weak
		release_host:       fixture_release_host
	})
	mut agent := ExternalAgentServer{ kind: .custom, services: [fixture_native(&host, .environment, 4)] }
	if _ := agent.get_command(&host, []string{}, map[string]string{}) {
		assert false
	} else {
		assert err.msg() == 'missing command executor'
	}
	assert fixture.weak.len == 0
	assert fixture.strong[4] == 1
	assert host.core.strong_count() == 2
	missing_cleanup(0, CleanupJob{ host: host.clone(), filesystem: fixture_native(&host, .filesystem, 8), base_dir: '/cache', current_version_dir: '/cache/v_1' }) or {
		assert err.msg() == 'missing background cleanup executor'
	}
	assert fixture.events.contains('release:filesystem:8')
	lifetime := arc.new(StoreLifetime{ id: 0 })
	missing_shared(0, SharedNotification{ lifetime: lifetime.downgrade(), client: fixture_native(&host, .remote_client, 7) }) or {
		assert err.msg() == 'missing delayed notification executor'
	}
	assert fixture.strong[7] == 0
	missing_watch_forward(0, WatchForwardJob{ host: host.clone(), client: fixture_native(&host, .remote_client, 7), receiver: fixture_native(&host, .watch_receiver, 9), name: 'agent' }) or {
		assert err.msg() == 'missing watch forwarding executor'
	}
	assert fixture.strong[7] == 0
	assert fixture.events.contains('release:watch_receiver:9')
	assert host.core.strong_count() == 2
}
