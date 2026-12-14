// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -gc none -enable-globals
module settingsstore

struct TestState {
mut:
	parses                map[string]ParsedRoot
	trace                 []string
	active_profile        string
	file_text             string
	file_exists           bool = true
	write_error           bool
	load_missing          bool
	canonical_error       bool
	lsp_properties_scalar bool
	schemas               map[int]Json
	watch_events          []WatchEvent
	callback_runs         int
	released_hosts        int
	released_resources    int
	capture_drops         int
	reader_drops          int
	reader_runs           int
	completions           map[u64]CompletionState
	next_completion       u64
}

__global state = TestState{}

struct TestSetting implements SettingPayload {
	label      string
	disable_ai bool
}

fn (setting &TestSetting) setting_type_id() string { return 'test.setting' }

fn label_content(label string, disabled bool) Content {
	return Content{
		data:       json_object({
			'label': json_string(label)
		})
		disable_ai: disabled
	}
}

fn content_label(content &Content) string {
	if value := content.data.properties['label'] { return value.text.clone() }
	return ''
}

fn from_test_content(content &Content) Value {
	return new_value(TestSetting{ label: content_label(content), disable_ai: content.disable_ai })
}

fn value_label(value &Value) string {
	payload := value.payload()
	if payload is TestSetting { return payload.label.clone() }
	panic('unexpected payload')
}

fn value_disabled(value &Value) bool {
	payload := value.payload()
	if payload is TestSetting { return payload.disable_ai }
	panic('unexpected payload')
}

fn fixture(text string, content Content) {
	state.parses[text] = ParsedRoot{ contents: [content.clone()], users: [UserSettings{ content: content }] }
}

fn fake_parse(_ u64, _ RootKind, text &string) ParsedRoot {
	state.trace << 'parse:${*text}'
	if *text in state.parses { return state.parses[*text].clone() }
	if *text == '{}' { return ParsedRoot{ contents: [Content{}], users: [UserSettings{}] } }
	return ParsedRoot{ status: ParseStatus{ kind: .failed, error_text: 'syntax error' } }
}

fn fake_migrate(_ u64, text &string) !Migration {
	if *text == 'migration-failed' { return error('migration rejected') }
	if *text == 'old-user' { return Migration{ changed: true, text: 'migrated-user' } }
	return Migration{}
}

fn fake_merge(_ u64, base &Content, added &Content) Content {
	mut result := base.clone()
	for key, value in added.data.properties { result.data.properties[key.clone()] = value.clone() }
	result.disable_ai = result.disable_ai || added.disable_ai
	return result
}

fn fake_registrations(_ u64) []RegisteredSetting {
	return [RegisteredSetting{ type_id: 'test.setting', type_name: 'TestSetting', from_settings: from_test_content }]
}

fn fake_profile(_ u64) string { return state.active_profile.clone() }

fn fake_id(_ u64) { state.trace << 'context' }

fn fake_create(_ u64) u64 { return 10 }

fn fake_release(_ u64) { state.released_hosts++ }

fn fake_release_resource(_ u64, kind ResourceKind, id u64) {
	if kind == .completion { state.completions.delete(id) }
	state.released_resources++
	state.trace << 'release:${kind}'
}

fn fake_log(_ u64, message &string) { state.trace << 'log:${*message}' }

fn fake_path(_ u64) string { return '/config/settings.json' }

fn fake_debug_path(_ u64, path &string) string {
	return '"' + path.replace('\\', '\\\\').replace('"', '\\"') + '"'
}

fn fake_task_file(_ u64) string { return 'tasks.json' }

fn fake_local_file(_ u64) string { return '.zed/settings.json' }

fn fake_initial(_ u64) string { return '{}' }

fn fake_validate(_ u64, path &string) ! {
	if path.starts_with('/') || path.split('/').contains('..') {
		return error('invalid relative path')
	}
}

fn fake_fs_load(_ u64, _ &string) !string {
	state.trace << 'load'
	if state.load_missing { return FsError{ not_found: true, message: 'missing' } }
	return state.file_text.clone()
}

fn fake_fs_is_file(_ u64, _ &string) !bool {
	state.trace << 'is_file'
	return state.file_exists
}

fn fake_canonicalize(_ u64, _ &string) !string {
	state.trace << 'canonicalize'
	if state.canonical_error { return error('canonicalize failed') }
	return '/real/settings.json'
}

fn fake_write(_ u64, path &string, text &string) ! {
	state.trace << 'write:${*path}:${*text}'
	if state.write_error { return error('disk full') }
	state.file_text = text.clone()
}

fn fake_serialize(_ u64, user &UserSettings) Json { return user.content.data.clone() }

fn fake_indent(_ u64, _ &string) int { return 4 }

fn fake_edits(_ u64, text &string, indent int, _ &Json, new_data &Json) []TextEdit {
	assert indent == 4
	value := new_data.properties['label'] or { return []TextEdit{} }
	return [TextEdit{ end: text.len, replacement: value.text.clone() }]
}

fn fake_vscode(_ u64, value &Json) Content { return Content{ data: value.clone() } }

fn fake_editor_set(_ u64, _ u64, _ u64, path &LocalSettingsPath, contents &[]string) ! {
	state.trace << 'editorconfig:${path.path}:${contents.len}'
}

fn fake_editor_clear(_ u64, _ u64, _ u64) { state.trace << 'editorconfig-clear' }

fn fake_editor_has(_ u64, _ u64, _ u64) bool { return false }

fn fake_watch_initial(_ u64, _ u64, kind FileKind) !string {
	state.trace << 'watch-initial:${kind}'
	return if kind == .global { 'global' } else { 'user' }
}

fn fake_watch_next(_ u64, _ u64) !WatchEvent {
	if state.watch_events.len == 0 { return WatchEvent{ ended: true } }
	return state.watch_events.pop_left()
}

fn fake_changed(_ u64, file &SettingsFile, _ &SettingsParseResult) {
	state.trace << 'changed:${file.kind}'
}

fn fake_schema_new(_ u64, kind SchemaType, options SchemaOptions) !u64 {
	assert options.draft_2019_09 && options.deny_unknown_fields && options.allow_trailing_commas
	state.trace << 'schema:${kind}'
	return 90
}

fn fake_subschema(_ u64, _ u64, kind SchemaType) !Json {
	return json_object({
		'$ref': json_string('#/definitions/${kind}')
	})
}

fn fake_definition(_ u64, _ u64, name &string) !Json {
	assert *name == 'LspSettings'
	if state.lsp_properties_scalar {
		return json_object({
			'type':       json_string('object')
			'properties': json_string('unchanged')
		})
	}
	return json_object({
		'type':       json_string('object')
		'properties': json_object({
			'keep': json_string('preserved')
		})
	})
}

fn fake_schema_replace(_ u64, _ u64, kind SchemaType, value &Json) ! {
	state.schemas[int(kind)] = value.clone()
}

fn fake_schema_root(_ u64, _ u64, kind SchemaType) !Json { return json_string('${kind}') }

fn fake_alias_schema(_ u64, params &SettingsJsonSchemaParams) !Json {
	assert params.action_documentation['do'] == 'documentation'
	assert params.deprecations['old'] == 'do'
	assert params.deprecation_messages['old'] == 'renamed'
	return json_strings(&params.action_names)
}

fn fake_host() Host {
	return new_host(1, NativeApi{
		parse:                             fake_parse
		migrate:                           fake_migrate
		merge:                             fake_merge
		serialize_user:                    fake_serialize
		infer_indent:                      fake_indent
		json_edits:                        fake_edits
		vscode_content:                    fake_vscode
		validate_relative_path:            fake_validate
		initial_user_text:                 fake_initial
		settings_path:                     fake_path
		debug_path:                        fake_debug_path
		task_file_name:                    fake_task_file
		local_settings_file_relative_path: fake_local_file
		fs_load:                           fake_fs_load
		fs_is_file:                        fake_fs_is_file
		fs_canonicalize:                   fake_canonicalize
		fs_atomic_write:                   fake_write
		create_completion:                 fake_create_completion
		read_completion:                   fake_read_completion
		resolve_completion:                fake_resolve_completion
		registrations:                     fake_registrations
		ensure_default_semantic_rules:     fake_id
		create_editorconfig:               fake_create
		editorconfig_set:                  fake_editor_set
		editorconfig_clear:                fake_editor_clear
		editorconfig_has:                  fake_editor_has
		active_profile_name:               fake_profile
		observe_profile:                   fake_create
		watch_start:                       fake_create
		watch_initial:                     fake_watch_initial
		watch_next:                        fake_watch_next
		settings_changed:                  fake_changed
		refresh_windows:                   fake_id
		log_error:                         fake_log
		log_warning:                       fake_log
		schema_new:                        fake_schema_new
		schema_subschema:                  fake_subschema
		schema_definition:                 fake_definition
		schema_replace:                    fake_schema_replace
		schema_root:                       fake_schema_root
		command_alias_schema:              fake_alias_schema
		release_resource:                  fake_release_resource
		release:                           fake_release
	})
}

fn fresh_store() SettingsStore {
	fixture('defaults', label_content('default', false))
	defaults := 'defaults'
	return new_store(fake_host(), &defaults)
}

fn test_order_paths_unicode_and_parse_statuses() {
	files := [SettingsFile{ kind: .project, worktree_id: 1, path: 'a/z' },
		SettingsFile{ kind: .project, worktree_id: 1, path: 'a' },
		SettingsFile{ kind: .project, worktree_id: 2 }, SettingsFile{ kind: .server },
		SettingsFile{ kind: .user }, SettingsFile{ kind: .global }, SettingsFile{}]
	for index in 0 .. files.len - 1 {
		assert files[index].compare(&files[index + 1]) < 0
	}
	parent := 'foo'
	child := 'foo/bar'
	sibling := 'foobar'
	unicode_text := '\u2003\u00a0 café \u202f'
	zero_width := '\u200b'
	assert path_starts_with(&child, &parent)
	assert !path_starts_with(&sibling, &parent)
	assert trim_unicode(&unicode_text) == 'café'
	assert trim_unicode(&zero_width) == '\u200b'
	result := SettingsParseResult{ parse_status: ParseStatus{ kind: .failed, error_text: 'bad parse' }, migration_status: MigrationStatus{ kind: .failed, error_text: 'bad migration' } }
	assert result.requires_user_action()
	assert result.clone().result() or {
		assert err.msg() == 'Failed to parse settings: bad parse'
		false
	} == false
	assert SettingsParseResult{ migration_status: MigrationStatus{ kind: .succeeded } }.result() or { false }
}

fn test_merge_profiles_paths_and_value_ownership() {
	key := 'test.setting'
	state = TestState{}
	mut store := fresh_store()
	old_value := store.get(&key, none)
	fixture('global', label_content('global', false))
	_ = set_global_text(mut store, 'global')
	state.parses['user'] = ParsedRoot{ users: [UserSettings{ content: label_content('user', false), release_channel: [label_content('release', false)], platform: [label_content('os', false)], profiles: [Profile{ name: 'special', base: .defaults, settings: label_content('profile', true) }] }] }
	_ = set_user_text(mut store, 'user')
	assert label_at(&store, none) == 'os'
	state.active_profile = 'special'
	store.active_profile_changed()
	assert label_at(&store, none) == 'profile'
	assert disabled_at(&store, none)
	fixture('root', label_content('root', false))
	fixture('child', label_content('child', false))
	fixture('sibling', label_content('sibling', false))
	store.set_local_settings(1, &LocalSettingsPath{ path: 'foo' }, .settings, 'root') or { panic(err) }
	// The source's local-only disable_ai path deliberately omits profile settings.
	assert !disabled_at(&store, none)
	store.set_local_settings(1, &LocalSettingsPath{ path: 'foo/bar' }, .settings, 'child') or { panic(err) }
	store.set_local_settings(1, &LocalSettingsPath{ path: 'foobar' }, .settings, 'sibling') or { panic(err) }
	assert label_at(&store, SettingsLocation{ worktree_id: 1, path: 'foo/bar/file' }) == 'child'
	assert label_at(&store, SettingsLocation{ worktree_id: 1, path: 'foobar/file' }) == 'sibling'
	assert label_at(&store, SettingsLocation{ worktree_id: 2, path: 'foo/bar/file' }) == 'profile'
	store.active_profile_changed()
	assert disabled_at(&store, none)
	assert value_label(&old_value) == 'default'
	store.override_global(&key, new_value(TestSetting{ label: 'override' }))
	assert label_at(&store, none) == 'override'
	store.register_setting(RegisteredSetting{ type_id: 'test.setting', type_name: 'duplicate', from_settings: from_test_content })
	assert label_at(&store, none) == 'override'
	store.clear_local_settings(1)
	assert !store.has_local_settings(1)
	assert store.get_all_locals(&key).len == 0
	store.drop()
	assert value_label(&old_value) == 'default'
	assert state.released_resources == 1
	assert state.released_hosts == 1
}

fn pick_label(content &Content) ?Json {
	if value := content.data.properties['label'] { return value.clone() }
	return none
}

fn test_file_queries_errors_and_editorconfig_routing() {
	state = TestState{}
	mut store := fresh_store()
	fixture('root', label_content('root', false))
	fixture('child', label_content('child', false))
	store.set_local_settings(1, &LocalSettingsPath{ path: 'foo' }, .settings, 'root') or { panic(err) }
	store.set_local_settings(1, &LocalSettingsPath{ path: 'foo/bar' }, .settings, 'child') or { panic(err) }
	store.set_local_settings(2, &LocalSettingsPath{ path: 'foo/bar' }, .settings, 'child') or { panic(err) }
	target := SettingsFile{ kind: .project, worktree_id: 1, path: 'foo/bar' }
	assert store.get_value_from_file(&target, pick_label).values[0].text == 'child'
	assert store.get_value_up_to_file(&target, pick_label).values[0].text == 'root'
	assert store.get_all_files()[0].worktree_id == 2
	store.set_local_settings(1, &LocalSettingsPath{ path: 'foo' }, .debug_config, none) or {
		assert err is InvalidSettingsError
		if err is InvalidSettingsError {
			assert err.path.path == 'foo/tasks.json'
		}
	}
	store.set_local_settings(1, &LocalSettingsPath{ path: '/external', outside_worktree: true }, .editorconfig, 'value') or { panic(err) }
	assert state.trace.last() == 'editorconfig:/external:1'
	store.set_local_settings(1, &LocalSettingsPath{ path: '/external', outside_worktree: true }, .settings, 'root') or { panic(err) }
	assert state.trace.last() == 'log:OutsideWorktree path "/external" with kind Settings is only supported by editorconfig'
	fixture('migrated-user', label_content('migrated', false))
	result := set_user_text(mut store, 'old-user')
	assert result.migration_status.kind == .succeeded
	assert store.error_for_file(&SettingsFile{ kind: .user }) != none
	assert set_user_text(mut store, 'old-user').parse_status.kind == .unchanged
	assert store.error_for_file(&SettingsFile{ kind: .user }) != none
	fixture('migration-failed', label_content('retained', false))
	assert set_user_text(mut store, 'migration-failed').migration_status.kind == .failed
	assert label_at(&store, none) == 'retained'
	store.drop()
}

fn set_written(mut content Content) {
	state.callback_runs++
	content.data = json_object({
		'label': json_string('written')
	})
}

fn set_second(mut content Content) {
	state.callback_runs++
	content.data = json_object({
		'label': json_string('second')
	})
}

struct CapturedUpdate implements SettingsUpdate, Drop {
mut:
	host    Host
	label   string
	dropped bool
}

fn (mut captured CapturedUpdate) apply(mut content Content) {
	assert captured.host.id() == 1
	state.callback_runs++
	content.data = json_object({
		'label': json_string(captured.label.clone())
	})
}

@[markused]
fn (mut captured CapturedUpdate) drop() {
	if captured.dropped { return }
	captured.dropped = true
	state.capture_drops++
	captured.host.drop()
	captured.label = ''
}

fn test_queue_atomic_write_failure_and_completion_lifetimes() {
	state = TestState{ file_text: 'initial' }
	mut store := fresh_store()
	fixture('initial', label_content('initial', false))
	fixture('written', label_content('written', false))
	fixture('second', label_content('second', false))
	fs := fake_host()
	mut first := store.update_settings_file_with_completion(fs.clone(), new_update(set_written))
	mut second := store.update_settings_file_with_completion(fs.clone(), new_update(set_second))
	assert !first.is_ready() && !second.is_ready()
	state.trace.clear()
	assert store.process_next_update()
	first.result() or { panic(err) }
	assert !second.is_ready()
	assert state.callback_runs == 1
	assert state.trace.index('canonicalize') < state.trace.index('write:/real/settings.json:written')
	assert state.trace.index('write:/real/settings.json:written') < state.trace.index('parse:written')
	state.write_error = true
	assert store.process_next_update()
	second.result() or { assert err.msg() == 'Failed to write settings to file "/real/settings.json": disk full' }
	assert label_at(&store, none) == 'written'
	assert state.callback_runs == 2
	mut cancelled := store.update_settings_file_with_completion(fs.clone(), new_owned_update(CapturedUpdate{ host: fake_host(), label: 'written'.to_owned() }))
	store.close_update_queue()
	assert cancelled.is_ready()
	cancelled.result() or { assert err.msg().contains('queue closed') }
	assert state.callback_runs == 2
	assert state.capture_drops == 1
	mut rejected := store.update_settings_file_with_completion(fs.clone(), new_owned_update(CapturedUpdate{ host: fake_host(), label: 'written'.to_owned() }))
	assert rejected.is_ready()
	rejected.result() or { assert err.msg().contains('queue closed') }
	assert state.callback_runs == 2
	assert state.capture_drops == 2
	first.drop()
	second.drop()
	cancelled.drop()
	rejected.drop()
	assert state.completions.len == 0
	store.drop()
}

fn test_receiver_abandon_keeps_work_and_releases_native_one_shot() {
	state = TestState{ file_text: 'initial' }
	mut store := fresh_store()
	fixture('initial', label_content('initial', false))
	fixture('written', label_content('written', false))
	fs := fake_host()
	change := new_owned_update(CapturedUpdate{ host: fake_host(), label: 'written'.to_owned() })
	mut abandoned := store.update_settings_file_with_completion(fs.clone(), change)
	abandoned.drop()
	assert state.completions.len == 1
	assert state.callback_runs == 0
	assert store.process_next_update()
	assert state.callback_runs == 1
	assert state.capture_drops == 1
	assert state.completions.len == 0
	assert label_at(&store, none) == 'written'
	store.drop()
	mut closing_store := fresh_store()
	mut cancelled := closing_store.update_settings_file_with_completion(fs.clone(), new_owned_update(CapturedUpdate{ host: fake_host(), label: 'written'.to_owned() }))
	closing_store.drop()
	assert cancelled.is_ready()
	cancelled.result() or { assert err.msg().contains('queue closed') }
	assert state.callback_runs == 1
	assert state.capture_drops == 2
	cancelled.drop()
	assert state.completions.len == 0
}

fn test_watcher_and_schema_customization() {
	state = TestState{}
	mut store := fresh_store()
	fixture('global', label_content('global', false))
	fixture('user', label_content('user', false))
	state.trace.clear()
	store.watch_settings_files() or { panic(err) }
	assert state.trace[0] == 'watch-initial:global'
	assert state.trace[1] == 'watch-initial:user'
	assert state.trace.index('changed:user') < state.trace.index('changed:global')
	assert !store.poll_settings_files() or { panic(err) }
	assert state.trace.last() == 'release:watcher'
	host := fake_host()
	params := SettingsJsonSchemaParams{
		language_names:       ['V']
		font_names:           ['Mono', 'Mono', '.ZedMono']
		theme_names:          ['Dark']
		icon_theme_names:     ['Icons']
		lsp_adapter_names:    ['vls']
		action_names:         ['do']
		action_documentation: {
			'do': 'documentation'
		}
		deprecations:         {
			'old': 'do'
		}
		deprecation_messages: {
			'old': 'renamed'
		}
	}
	_ = json_schema(&host, &params) or { panic(err) }
	fonts := state.schemas[int(SchemaType.font_family)].properties['enum'].items
	assert fonts.len == 6
	assert fonts[0].text == '.SystemUIFont'
	lsp := state.schemas[int(SchemaType.lsp_settings_map)].properties['properties'].properties['vls'].properties['properties']
	assert lsp.properties['keep'].text == 'preserved'
	assert lsp.properties['settings'].properties['$ref'].text == 'zed://schemas/settings/lsp/vls/settings'
	state.schemas.clear()
	_ = project_json_schema(&host, &params) or { panic(err) }
	assert int(SchemaType.font_family) !in state.schemas
	assert int(SchemaType.command_alias) !in state.schemas
	assert int(SchemaType.language_to_settings) in state.schemas
	state.lsp_properties_scalar = true
	_ = project_json_schema(&host, &params) or { panic(err) }
	assert state.schemas[int(SchemaType.lsp_settings_map)].properties['properties'].properties['vls'].properties['properties'].text == 'unchanged'
	store.drop()
}

fn test_text_edit_boundaries_missing_file_and_single_callback() {
	key := 'test.setting'
	state = TestState{}
	mut store := fresh_store()
	malformed := 'malformed'
	valid_edits := [TextEdit{ start: 1, end: 3, replacement: 'V' }]
	invalid_edits := [TextEdit{ start: 2, end: 3, replacement: 'V' }]
	assert apply_text_edits('aéz'.to_owned(), &valid_edits) or { panic(err) } == 'aVz'
	apply_text_edits('aéz'.to_owned(), &invalid_edits) or {
		assert err.msg().contains('UTF-8')
	}
	store.edits_for_update(&malformed, new_owned_update(CapturedUpdate{ host: fake_host(), label: 'written'.to_owned() })) or {
		assert err.msg().contains('Fix syntax errors')
	}
	assert state.callback_runs == 0
	assert state.capture_drops == 1
	state.load_missing = true
	state.file_exists = false
	fixture('written', label_content('written', false))
	fs := fake_host()
	completion := store.update_settings_file_with_completion(fs.clone(), new_update(set_written))
	state.trace.clear()
	assert store.process_next_update()
	completion.result() or { panic(err) }
	assert state.callback_runs == 1
	assert 'canonicalize' !in state.trace
	assert 'write:/config/settings.json:written' in state.trace
	assert try_get_global(none, &key) == none
	read := try_read_global[string](&store, &key, read_owned_label) or { panic('missing global') }
	assert read == 'written'
	stateful := try_read_global_with_context[string, ReadContext](&store, &key,
		ReadContext{ host: fake_host(), prefix: 'owned:'.to_owned() }, read_with_context) or { panic('missing global') }
	assert stateful == 'owned:written'
	assert state.reader_runs == 1 && state.reader_drops == 1
	assert try_read_global_with_context[string, ReadContext](none, &key,
		ReadContext{ host: fake_host(), prefix: 'unused'.to_owned() }, read_with_context) == none
	assert state.reader_runs == 1 && state.reader_drops == 2
	mut updated, report := update[StoreReport](store, update_with_report)
	assert report.label == 'from-owned-update'
	assert label_at(&updated, none) == report.label
	assert report.profiles.len == 0
	updated.drop()
}

struct StoreReport {
	label    string
	profiles []string
}

fn update_with_report(store SettingsStore) (SettingsStore, StoreReport) {
	mut retained := store
	key := 'test.setting'
	retained.override_global(&key, new_value(TestSetting{ label: 'from-owned-update' }))
	report := StoreReport{ label: label_at(&retained, none), profiles: retained.configured_settings_profiles() }
	return retained, report
}

fn read_owned_label(value Value) string {
	mut retained := value
	defer { retained.drop() }
	return value_label(&retained)
}

struct ReadContext implements Owned, Drop {
mut:
	host    Host
	prefix  string
	dropped bool
}

@[markused]
fn (mut context ReadContext) drop() {
	if context.dropped { return }
	context.dropped = true
	state.reader_drops++
	context.host.drop()
	context.prefix = ''
}

fn read_with_context(context ReadContext, value Value) string {
	mut captured := context
	defer { captured.drop() }
	mut retained := value
	defer { retained.drop() }
	state.reader_runs++
	return captured.prefix + value_label(&retained)
}

fn set_user_text(mut store SettingsStore, text string) SettingsParseResult {
	return store.set_user_settings(&text)
}

fn set_global_text(mut store SettingsStore, text string) SettingsParseResult {
	return store.set_global_settings(&text)
}

fn label_at(store &SettingsStore, path ?SettingsLocation) string {
	key := 'test.setting'
	mut value := store.get(&key, path)
	defer { value.drop() }
	return value_label(&value)
}

fn disabled_at(store &SettingsStore, path ?SettingsLocation) bool {
	key := 'test.setting'
	mut value := store.get(&key, path)
	defer { value.drop() }
	return value_disabled(&value)
}

fn fake_create_completion(_ u64) u64 {
	state.next_completion++
	id := state.next_completion
	state.completions[id] = CompletionState{}
	return id
}

fn fake_read_completion(_ u64, id u64) CompletionState {
	if id !in state.completions { panic('completion read after native release') }
	return state.completions[id].clone()
}

fn fake_resolve_completion(_ u64, id u64, message &string, cancelled bool) {
	if id !in state.completions { panic('completion resolved after native release') }
	if !state.completions[id].done {
		state.completions[id] = CompletionState{ done: true, error_text: message.clone(), cancelled: cancelled }
	}
}
