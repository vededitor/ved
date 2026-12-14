module jsonschemastore

import modules.settings.settingsjson as json
import sync.arc

struct TestRuntime {
mut:
	debug              bool = true
	registrations      int
	static_calls       int
	action_calls       int
	settings_calls     int
	notifications      []string
	project_parameters []SchemaParameters
	missing_lsp_schema bool
}

fn (runtime &TestRuntime) debug_assertions() bool { return runtime.debug }

fn (_ &TestRuntime) extension_events_available() bool { return true }

fn (_ &TestRuntime) settings_parameters() SchemaParameters {
	return SchemaParameters{
		font_names:           ['Mono']
		theme_names:          ['Dark']
		icon_theme_names:     ['Icons']
		action_names:         ['editor::Move']
		action_documentation: {
			'editor::Move': 'Move'
		}
	}
}

fn (_ &TestRuntime) all_action_names() []string { return ['editor::Move'] }

fn (_ &TestRuntime) paths() SchemaPaths {
	return SchemaPaths{ settings: '/config/zed/settings.json', local_settings: '.zed/settings.json', keymap: '/config/zed/keymap.json', tasks: '/config/zed/tasks.json', local_tasks: '.zed/tasks.json', debug_scenarios: '/config/zed/debug.json', local_debug: '.zed/debug.json', snippets_dir: '/config/zed/snippets' }
}

fn (_ &TestRuntime) jsonc_file_type_overrides(_ ?&SettingsLocation) []string {
	return ['*.overridden']
}

fn (_ &TestRuntime) action_schema_generator() SchemaGenerator { return SchemaGenerator{} }

fn (_ &TestRuntime) feature_flags_schema_name() string { return 'FeatureFlagsMap' }

fn (_ &TestRuntime) feature_flags_schema() json.JsonValue {
	mut result := json.json_object()
	result.put('known', json.json_bool(true))
	return result
}

fn (mut runtime TestRuntime) register_schema_handler() { runtime.registrations++ }

fn (mut runtime TestRuntime) observe_new_lsp_stores() { runtime.registrations++ }

fn (mut runtime TestRuntime) subscribe_extension_events() { runtime.registrations++ }

fn (mut runtime TestRuntime) observe_dap_registry() { runtime.registrations++ }

fn (mut runtime TestRuntime) notify_schemas_changed(store &arc.Arc[LspStore], uris &[]string) {
	for uri in uris { runtime.notifications << '${store.get().id}:${uri}' }
}

fn (mut runtime TestRuntime) static_schema(kind StaticSchemaKind) !json.JsonValue {
	runtime.static_calls++
	return json.json_string(kind.str())
}

fn (mut _ TestRuntime) inspector_style_schema(generator &SchemaGenerator) json.JsonValue {
	assert generator.deny_unknown_fields
	return json.json_string('StyleRefinement')
}

fn (mut runtime TestRuntime) action_schema(name string, _ bool, mut generator SchemaGenerator) ?json.JsonValue {
	runtime.action_calls++
	if name == 'missing' { return none }
	generator.definitions.put('Arg', json.json_bool(true))
	mut value := json.json_object()
	value.put('title', json.json_string(name.clone()))
	return value
}

fn (mut _ TestRuntime) load_available_lsp_adapter(name string) ?arc.Arc[LspAdapter] {
	if name == 'available' { return arc.new(LspAdapter{ name: name.clone() }) }
	return none
}

fn (mut runtime TestRuntime) lsp_schema(adapter arc.Arc[LspAdapter], delegate arc.Arc[LspAdapterDelegate], kind LspSchemaKind) ?json.JsonValue {
	assert delegate.get().worktree == 9
	drop_owned(adapter)
	drop_owned(delegate)
	if runtime.missing_lsp_schema { return none }
	return json.json_string(kind.str())
}

fn (mut runtime TestRuntime) settings_schema(parameters &SchemaParameters, project_only bool) json.JsonValue {
	runtime.settings_calls++
	if project_only { runtime.project_parameters << parameters.clone() }
	mut result := json.json_object()
	result.put(r'$defs', json.json_object())
	result.put('languages', json.json_string(parameters.language_names.join(',')))
	return result
}

fn (mut _ TestRuntime) debug_tasks_schema() json.JsonValue { return json.json_string('debug') }

fn (mut _ TestRuntime) registered_keymap_schema() json.JsonValue {
	return json.json_string('registered_keymap')
}

fn fixture_store() arc.Arc[LspStore] {
	return arc.new(LspStore{
		id:        1
		languages: arc.new(LanguageRegistry{
			language_names:          ['Rust']
			initialized_adapters:    [arc.new(LspAdapter{ name: 'rust-analyzer' })]
			available_adapter_names: [
				'available',
				'rust-analyzer',
			]
			jsonc_suffixes:          ['jsonc', 'settings.json']
		})
		is_local:  true
		worktrees: [u64(9)]
	})
}

fn test_request_completion_releases_entity_on_success_error_and_cache_hit() {
	mut runtime := TestRuntime{}
	mut cache := SchemaCaches{}
	lsp := fixture_store()
	weak := lsp.downgrade()
	request := handle_schema_request(lsp.clone(), 'zed://schemas/settings', mut cache, mut runtime)
	assert lsp.strong_count() == 2
	resolved := request.resolve(mut cache, mut runtime) or { panic(err) }
	assert resolved.contains('FeatureFlagsMap') && lsp.strong_count() == 1
	cached := handle_schema_request(lsp.clone(), 'zed://schemas/settings', mut cache, mut runtime)
	assert lsp.strong_count() == 1
	assert cached.resolve(mut cache, mut runtime) or { panic(err) } == resolved
	failed := handle_schema_request(lsp.clone(), 'zed://schemas/unknown', mut cache, mut runtime)
	assert lsp.strong_count() == 2
	if _ := failed.resolve(mut cache, mut runtime) {
		assert false
	}
	assert lsp.strong_count() == 1
	lsp_request := handle_schema_request(lsp.clone(), 'zed://schemas/settings/lsp/rust-analyzer/settings', mut cache, mut runtime)
	assert lsp_request.resolve(mut cache, mut runtime) or { panic(err) } == '"settings"'
	assert lsp.strong_count() == 1
	drop_owned(lsp)
	assert weak.upgrade() == none
}

fn test_notification_releases_upgraded_entity_and_prunes_after_final_drop() {
	mut runtime := TestRuntime{}
	mut cache := SchemaCaches{}
	mut schemas := init(mut runtime)
	lsp := fixture_store()
	weak := lsp.downgrade()
	schemas.observe_lsp_store(&lsp)
	cache.dynamic_schemas['zed://schemas/settings'] = 'cached'
	schemas.notify_schema_changed(.settings, mut cache, mut runtime)
	assert runtime.notifications.len == 1 && lsp.strong_count() == 1
	drop_owned(lsp)
	assert weak.upgrade() == none
	cache.dynamic_schemas['zed://schemas/settings'] = 'cached-again'
	schemas.notify_schema_changed(.settings, mut cache, mut runtime)
	assert runtime.notifications.len == 1 && schemas.lsp_stores.len == 0
}

fn test_static_lazy_schemas_action_cache_and_embedded_assets() {
	mut runtime := TestRuntime{}
	mut cache := SchemaCaches{}
	tasks := 'tasks'
	assert resolve_static_schema(&tasks, mut cache, mut runtime) or { '' } == '"tasks"'
	assert resolve_static_schema(&tasks, mut cache, mut runtime) or { '' } == '"tasks"'
	assert runtime.static_calls == 1
	action := 'action/editor__Move'
	text := resolve_static_schema(&action, mut cache, mut runtime) or { panic('action') }
	assert text.contains('editor::Move') && text.contains('allowTrailingCommas') && text.contains('Arg')
	_ = resolve_static_schema(&action, mut cache, mut runtime)
	assert runtime.action_calls == 1
	missing := 'action/missing'
	assert resolve_static_schema(&missing, mut cache, mut runtime) or { '' } == 'false'
	assert tsconfig_schema().contains('compilerOptions')
	assert package_json_schema().contains('dependencies')
}

fn test_dynamic_cache_invalidation_and_weak_lsp_pruning() {
	mut runtime := TestRuntime{}
	mut cache := SchemaCaches{}
	mut schemas := init(mut runtime)
	assert runtime.registrations == 4
	lsp := fixture_store()
	schemas.observe_lsp_store(&lsp)
	first := handle_schema_request(lsp.clone(), 'zed://schemas/settings', mut cache, mut runtime).resolve(mut cache, mut runtime) or { panic(err) }
	assert first.contains('FeatureFlagsMap') && first.contains('Rust')
	_ = handle_schema_request(lsp.clone(), 'zed://schemas/settings', mut cache, mut runtime).resolve(mut cache, mut runtime) or { panic(err) }
	assert runtime.settings_calls == 1
	cache.dynamic_schemas['zed://schemas/settings/lsp/available/settings'] = 'cached'
	cache.dynamic_schemas['zed://schemas/project_settings'] = 'cached'
	cache.dynamic_schemas['zed://schemas/debug_tasks'] = 'cached'
	schemas.on_extension_event(.extension_installed, mut cache, mut runtime)
	assert cache.dynamic_schemas.len == 4
	schemas.on_extension_event(.extensions_installed_changed, mut cache, mut runtime)
	assert cache.dynamic_schemas.len == 1 && runtime.notifications.len == 3
	schemas.on_dap_registry_changed(mut cache, mut runtime)
	assert cache.dynamic_schemas.len == 0 && runtime.notifications.len == 4
}

fn test_dynamic_lsp_loading_kinds_fallback_and_errors() {
	mut runtime := TestRuntime{}
	lsp := fixture_store()
	options := 'settings/lsp/rust-analyzer/initialization_options'
	assert resolve_dynamic_schema(&lsp, &options, mut runtime) or { panic(err) }.str() == '"initialization_options"'
	settings := 'settings/lsp/available/settings'
	runtime.missing_lsp_schema = true
	schema := resolve_dynamic_schema(&lsp, &settings, mut runtime) or { panic(err) }
	assert schema.str() == '{"type":"object","additionalProperties":true}'
	invalid := 'settings/lsp/available/bad'
	if _ := resolve_dynamic_schema(&lsp, &invalid, mut runtime) {
		assert false
	} else {
		assert err.msg().contains('Invalid LSP schema path')
	}
	missing := 'settings/lsp/no-adapter/settings'
	if _ := resolve_dynamic_schema(&lsp, &missing, mut runtime) {
		assert false
	} else {
		assert err.msg() == 'LSP adapter not found: no-adapter'
	}
}

fn test_project_parameters_exclude_global_only_fields_and_names_deduplicate() {
	mut runtime := TestRuntime{}
	lsp := fixture_store()
	path := 'project_settings'
	_ = resolve_dynamic_schema(&lsp, &path, mut runtime) or { panic(err) }
	parameters := &runtime.project_parameters[0]
	assert parameters.language_names == ['Rust']
	assert parameters.lsp_adapter_names == ['available', 'rust-analyzer']
	assert parameters.font_names.len == 0 && parameters.theme_names.len == 0 && parameters.action_names.len == 0
}

fn test_jsonc_flags_action_normalization_root_override_and_file_associations() {
	mut runtime := TestRuntime{}
	lsp := fixture_store()
	associations := all_schema_file_associations(&lsp.get().languages, none, mut runtime)
	assert associations.children.len == 11
	text := associations.str()
	assert text.contains('*.settings.json') && text.contains('*.overridden') && text.contains('snippets/*.json') && text.contains('editor__Move.json')
	name := 'editor::Move'
	assert normalized_action_file_name(&name) == 'editor__Move.json'
	windows := r'C:\Users\me\zed\settings.json'
	assert schema_file_match(&windows) == 'zed/settings.json'
	mut generator := SchemaGenerator{}
	mut action := json.json_object()
	action.put('allowTrailingCommas', json.json_bool(false))
	root := root_schema_from_action_schema(action, mut generator)
	assert root.str().contains('"allowTrailingCommas":false')
	assert generate_jsonc_schema().str().contains(draft2019_09)
}

fn test_invalid_uri_unknown_schema_and_release_inspector() {
	mut runtime := TestRuntime{ debug: false }
	mut cache := SchemaCaches{}
	lsp := fixture_store()
	request := handle_schema_request(lsp.clone(), 'file://bad', mut cache, mut runtime)
	if _ := request.resolve(mut cache, mut runtime) {
		assert false
	} else {
		assert err.msg() == 'Invalid schema URI: file://bad'
	}
	inspector := 'zed_inspector_style'
	assert resolve_static_schema(&inspector, mut cache, mut runtime) or { '' } == 'true'
	unknown := 'unknown'
	if _ := resolve_dynamic_schema(&lsp, &unknown, mut runtime) {
		assert false
	} else {
		assert err.msg() == 'Unrecognized schema: unknown'
	}
}
