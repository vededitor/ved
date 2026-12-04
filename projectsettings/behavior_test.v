// vtest vflags: -ownership
module projectsettings

import json2
import sync.arc

struct FixtureHost {
	MissingHost
mut:
	trusted       bool
	trust_checks  int
	applied       []SettingUpdate
	events        []ObserverEvent
	messages      []WorktreeSettingsMessage
	user_messages []UserSettingsMessage
	files         map[string]string
	discoveries   int
}

fn (mut h FixtureHost) subscribe(_ WatchKind, _ arc.Weak[ObserverIdentity], _ u64) !WatchHandle {
	return new_watch_handle()
}

fn (mut h FixtureHost) trusted_worktrees_available() bool { return true }

fn (mut h FixtureHost) settings_store_available() bool { return true }

fn (mut h FixtureHost) worktree(_ u64, id u64) ?WorktreeInfo {
	if id != 1 { return none }
	return WorktreeInfo{ id: 1, absolute_path: '/repo' }
}

fn (mut h FixtureHost) worktrees(_ u64) []WorktreeInfo {
	return [WorktreeInfo{ id: 1, absolute_path: '/repo' }]
}

fn (mut h FixtureHost) can_trust(_ u64, _ u64) ?bool {
	h.trust_checks++
	return h.trusted
}

fn (mut h FixtureHost) set_local_settings(_ u64, update &SettingUpdate) ApplyResult {
	h.applied << update.clone()
	return ApplyResult{}
}

fn (mut h FixtureHost) update_tasks(_ u64, _ &TaskScope, update &SettingUpdate) ApplyResult {
	h.applied << update.clone()
	return ApplyResult{}
}

fn (mut h FixtureHost) update_debug(_ u64, _ &TaskScope, update &SettingUpdate) ApplyResult {
	h.applied << update.clone()
	return ApplyResult{}
}

fn (mut h FixtureHost) emit(event ObserverEvent) { h.events << event }

fn (mut h FixtureHost) send_worktree_settings(_ u64, message WorktreeSettingsMessage) ! {
	h.messages << message
}

fn (mut h FixtureHost) send_user_settings(_ u64, message UserSettingsMessage) ! {
	h.user_messages << message
}

fn (mut h FixtureHost) settings_path_from_proto(path &string, outside bool) !SettingsPath {
	return SettingsPath{ path: path.clone(), outside_worktree: outside }
}

fn (mut h FixtureHost) is_file(_ u64, path &string) bool { return *path in h.files }

fn (mut h FixtureHost) load(_ u64, path &string) !string {
	return h.files[*path] or { return error('missing file') }
}

fn (mut h FixtureHost) discover_external_editorconfigs(_ &WorktreeInfo, _ u64) { h.discoveries++ }

fn (mut h FixtureHost) convert_vscode(_ LocalSettingsKind, _ &string, _ &string) !string {
	return '[{"label":"converted"}]'
}

fn (mut h FixtureHost) local_settings(_ u64) []SnapshotSetting {
	return [SnapshotSetting{
		path:    ''
		content: json2.Any(map[string]json2.Any{
			'tab_size': json2.Any(4)
		})
	}]
}

fn (mut h FixtureHost) local_editorconfig(_ u64) []SettingUpdate {
	return [SettingUpdate{ path: SettingsPath{ path: '/external/.editorconfig', outside_worktree: true }, kind: .editorconfig, content: 'root=true' }]
}

fn (mut h FixtureHost) watch_config(_ WatchKind, _ u64, _ &string, _ arc.Weak[ObserverIdentity]) !WatchRegistration {
	return WatchRegistration{ handle: new_watch_handle() }
}

fn (mut h FixtureHost) task_store_alive(_ u64) bool { return true }

fn fixture_observer(mut host FixtureHost) SettingsObserver {
	return new_local(arc.new(ObserverIdentity{ id: 1 }), arc.new(FileSystemHandle{ id: 1 }), arc.new(EntityHandle{ id: 1 }), arc.new(EntityHandle{ id: 2 }), false, Paths{}, mut host) or { panic(err) }
}

fn test_trust_queue_editorconfig_exemption_and_replay() {
	mut host := FixtureHost{}
	mut observer := fixture_observer(mut host)
	tree := WorktreeInfo{ id: 1, absolute_path: '/repo' }
	updates := [
		SettingUpdate{ path: SettingsPath{}, kind: .settings, content: '{"a":1}' },
		SettingUpdate{ path: SettingsPath{ path: '.zed' }, kind: .tasks, content: '[]' },
		SettingUpdate{ path: SettingsPath{}, kind: .editorconfig, content: 'root=true' },
	]
	observer.update_settings(&tree, updates, false, mut host)
	assert host.trust_checks == 1
	assert host.applied.len == 1
	assert host.applied[0].kind == .editorconfig
	assert observer.pending.len == 2
	host.trusted = true
	trusted := [TrustPath{ worktree_id: 1 }]
	observer.trusted_paths(&trusted, mut host)
	assert observer.pending.len == 0
	assert host.applied.len == 3
}

fn test_collab_bypass_and_invalid_outside_paths() {
	mut host := FixtureHost{}
	mut observer := fixture_observer(mut host)
	tree := WorktreeInfo{ id: 1, absolute_path: '/repo' }
	observer.update_settings(&tree, [SettingUpdate{ kind: .settings, content: '{}' }], true, mut host)
	assert host.trust_checks == 0
	assert host.applied.len == 1
	observer.update_settings(&tree, [SettingUpdate{ path: SettingsPath{ path: '/outside', outside_worktree: true }, kind: .tasks, content: '[]' }], true, mut host)
	assert host.applied.len == 1
	message := WorktreeSettingsMessage{ worktree_id: 1, kind: 99 }
	if _ := observer.handle_update_worktree_settings(message, mut host) {
		assert false
	}
}

fn test_local_path_classification_and_removal() {
	mut host := FixtureHost{
		trusted: true
		files:   {
			'/repo/.zed/settings.json': '{}'
			'/repo/.vscode/tasks.json': '{}'
			'/repo/.editorconfig':      'root=true'
		}
	}
	mut observer := fixture_observer(mut host)
	tree := WorktreeInfo{ id: 1, absolute_path: '/repo' }
	changes := [ChangedPath{ path: '.zed/settings.json', change: .updated },
		ChangedPath{ path: '.vscode/tasks.json', change: .added },
		ChangedPath{ path: '.zed/tasks.json', change: .removed },
		ChangedPath{ path: '.editorconfig', change: .loaded },
		ChangedPath{ path: 'README.md', change: .updated }]
	observer.update_local_worktree_settings(&tree, &changes, mut host)
	assert host.applied.len == 4
	assert host.applied[0].path.path == ''
	assert host.applied[1].path.path == '.vscode'
	assert host.applied[1].content == ?string('[{"label":"converted"}]')
	assert host.applied[2].content == none
	assert host.discoveries == 1
}

fn test_snapshot_sharing_and_user_settings_deduplication() {
	mut host := FixtureHost{ trusted: true }
	mut observer := fixture_observer(mut host)
	observer.share(44, arc.new(ClientHandle{ id: 5 }), mut host)
	assert host.messages.len == 2
	assert host.messages[1].outside_worktree == ?bool(true)
	assert host.messages[0].project_id == 44
	observer.unshared()
	observer.upstream = arc.new(ClientHandle{ id: 6 })
	first := json2.decode[json2.Any]('{"a":1,"b":2}') or { panic(err) }
	second := json2.decode[json2.Any]('{"b":2,"a":1}') or { panic(err) }
	observer.user_settings_changed(&first, mut host)
	observer.user_settings_changed(&second, mut host)
	assert host.user_messages.len == 1
	third := json2.decode[json2.Any]('{"a":3}') or { panic(err) }
	observer.user_settings_changed(&third, mut host)
	assert host.user_messages.len == 2
}

fn test_context_settings_severity_and_defaults() {
	mut extension := default_extension()
	assert extension.enabled()
	extension.set_enabled(false)
	assert !extension.enabled()
	text := '{"source":"http","url":"https://example.invalid","oauth":{"client_id":"client"}}'
	http := context_server_from_json(&text) or { panic(err) }
	assert http.enabled()
	assert http.headers.len == 0
	encoded := context_server_to_json(&http)
	assert !encoded.contains('client_secret')
	assert !encoded.contains('headers')
	assert diagnostic_severity_from_content(.all) == .hint
	assert DiagnosticSeverity.off.into_lsp() == none
	filter := GoToDiagnosticSeverityFilter{ only: .warning }
	assert filter.matches(2)
	assert !filter.matches(1)
	assert default_goto_filter().matches(3)
	assert default_branch_picker().show_author_name
	assert default_global_lsp_settings().get_request_timeout() == Duration{ seconds: 120 }
}

fn test_from_settings_normalizes_optional_defaults_and_interval_floor() {
	content := SettingsContent{
		project:             ProjectContent{ load_direnv: 'shell_hook' }
		diagnostics:         DiagnosticsContent{ button: true, include_warnings: true, lsp_pull_diagnostics: LspPullContent{ enabled: true, debounce_ms: 50 }, inline: InlineDiagnosticsContent{ enabled: false, update_debounce_ms: 150, padding: 4, min_column: 0, max_severity: .all } }
		global_lsp_settings: GlobalLspContent{ button: true, request_timeout: 0, max_buffer_line_length: 20000, notifications: LspNotificationSettings{}, semantic_token_rules: '{}' }
		git:                 GitContent{ date_format: 'iso', enabled: GitEnabledSettings{ status: true, diff: true }, git_gutter: 'tracked_files', inline_blame: InlineBlameSettings{}, blame: BlameSettings{}, branch_picker: BranchPickerSettings{}, stash_picker: StashPickerSettings{}, hunk_style: 'staged_hollow', path_style: .file_name_first, auto_fetch: AutoFetchContent{ interval_secs: 1 } }
		node:                NodeBinaryContent{}
		session:             SessionContent{ restore_unsaved_buffers: true, trust_all_worktrees: false }
	}
	mut dates := MissingDateHost{}
	settings := from_settings(&content, mut dates)
	assert settings.context_server_timeout == 60
	assert settings.git.auto_fetch.interval_secs == 15
	assert settings.git.show_stage_restore_buttons
	assert settings.git.worktree_directory == '../worktrees'
	assert !settings.node.ignore_system_version
	assert settings.global_lsp_settings.get_request_timeout() == Duration{}
	assert settings.diagnostics.inline.max_severity == ?DiagnosticSeverity(.hint)
	timestamp := Timestamp{ year: 2026, month: 12, day: 4, hour: 8, minute: 9 }
	assert settings.git.date_format.format(timestamp, mut dates) == ?string('2026-12-04 08:09')
}

fn test_context_server_json_preserves_numbers_and_rejects_invalid_required_fields() {
	text := '{"source":"extension","settings":{"integer":9007199254740993,"maximum":18446744073709551615,"fraction":1.0,"_type":"ordinary-key"}}'
	settings := context_server_from_json(&text) or { panic(err) }
	assert settings.settings_json == '{"integer":9007199254740993,"maximum":18446744073709551615,"fraction":1.0,"_type":"ordinary-key"}'
	roundtrip := context_server_to_json(&settings)
	again := context_server_from_json(&roundtrip) or { panic(err) }
	assert again.settings_json == settings.settings_json
	null_settings := '{"source":"extension","settings":null}'
	assert (context_server_from_json(&null_settings) or { panic(err) }).settings_json == 'null'
	http_text := '{"source":"http","url":"https://example.invalid","headers":{"Authorization":"Bearer example"},"timeout":18446744073709551615,"oauth":{"client_id":"client"}}'
	http := context_server_from_json(&http_text) or { panic(err) }
	assert http.headers['Authorization'] == 'Bearer example'
	assert http.timeout or { 0 } == u64(18446744073709551615)
	http_roundtrip := context_server_to_json(&http)
	http_again := context_server_from_json(&http_roundtrip) or { panic(err) }
	assert http_again.headers == http.headers && http_again.timeout == http.timeout
	null_timeout := '{"source":"http","url":"https://example.invalid","headers":{},"timeout":null}'
	assert (context_server_from_json(&null_timeout) or { panic(err) }).timeout == none
	for invalid in [
		'{"source":"extension"}',
		'{"source":"extension","settings":{},"enabled":null}',
		'{"source":"extension","settings":{},"enabled":"true"}',
		'{"source":"extension","settings":{},"remote":null}',
		'{"source":"http"}',
		'{"source":"http","url":"https://example.invalid","oauth":{}}',
		'{"source":"http","url":"https://example.invalid","headers":null}',
		'{"source":"http","url":"https://example.invalid","headers":[]}',
		'{"source":"http","url":"https://example.invalid","headers":{"x":null}}',
		'{"source":"http","url":"https://example.invalid","headers":{"x":1}}',
		'{"source":"http","url":"https://example.invalid","timeout":1.0}',
		'{"source":"http","url":"https://example.invalid","timeout":1e0}',
		'{"source":"http","url":"https://example.invalid","timeout":1.5}',
		'{"source":"http","url":"https://example.invalid","timeout":-1}',
		'{"source":"http","url":"https://example.invalid","timeout":"3"}',
		'{"source":"http","url":"https://example.invalid","timeout":18446744073709551616}',
	] {
		if _ := context_server_from_json(&invalid) {
			assert false, 'invalid context-server settings accepted: ${invalid}'
		}
	}
}
