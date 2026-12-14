// SPDX-License-Identifier: GPL-3.0-or-later
module jsonschemastore

import modules.settings.settingsjson as json
import sync.arc

pub fn init(mut runtime Runtime) SchemaStore {
	runtime.register_schema_handler()
	runtime.observe_new_lsp_stores()
	if runtime.extension_events_available() { runtime.subscribe_extension_events() }
	runtime.observe_dap_registry()
	return SchemaStore{}
}

pub fn (mut store SchemaStore) observe_lsp_store(lsp_store &arc.Arc[LspStore]) {
	store.lsp_stores << lsp_store.downgrade()
}

pub fn (mut store SchemaStore) on_extension_event(event ExtensionEvent, mut caches SchemaCaches, mut runtime Runtime) {
	if event == .extensions_installed_changed {
		store.notify_schema_changed(.settings, mut caches, mut runtime)
	}
}

pub fn (mut store SchemaStore) on_dap_registry_changed(mut caches SchemaCaches, mut runtime Runtime) {
	store.notify_schema_changed(.debug_tasks, mut caches, mut runtime)
}

pub fn (mut store SchemaStore) notify_schema_changed(changed ChangedSchemas, mut caches SchemaCaches, mut runtime Runtime) {
	notify_schema_owners(mut store, changed, mut caches, mut runtime)
}

fn notify_schema_owners(mut store SchemaStore, changed ChangedSchemas, mut caches SchemaCaches, mut runtime Runtime) {
	mut uris := []string{}
	match changed {
		.settings {
			settings_prefix := '${schema_uri_prefix}settings'
			project_uri := '${schema_uri_prefix}project_settings'
			for uri in caches.dynamic_schemas.keys() {
				if uri == project_uri || uri.starts_with(settings_prefix) {
					uris << uri.clone()
					caches.dynamic_schemas.delete(uri)
				}
			}
		}
		.debug_tasks {
			uri := '${schema_uri_prefix}debug_tasks'
			if uri in caches.dynamic_schemas {
				uris << uri.clone()
				caches.dynamic_schemas.delete(uri)
			}
		}
	}
	if uris.len == 0 { return }
	mut retained := []arc.Weak[LspStore]{}
	for store.lsp_stores.len > 0 {
		weak := store.lsp_stores.pop_left()
		strong := weak.upgrade() or { continue }
		runtime.notify_schemas_changed(&strong, &uris)
		retained << weak
	}
	store.lsp_stores = retained
}

pub fn handle_schema_request(lsp_store arc.Arc[LspStore], uri string, mut caches SchemaCaches, mut runtime Runtime) SchemaRequest {
	if !uri.starts_with(schema_uri_prefix) {
		return SchemaRequest{ uri: uri.clone(), failure: 'Invalid schema URI: ${uri}' }
	}
	path := uri[schema_uri_prefix.len..]
	if value := resolve_static_schema(&path, mut caches, mut runtime) {
		return SchemaRequest{ uri: uri.clone(), path: path.clone(), ready: value }
	}
	if uri in caches.dynamic_schemas {
		return SchemaRequest{ uri: uri.clone(), path: path.clone(), ready: caches.dynamic_schemas[uri].clone() }
	}
	return SchemaRequest{ uri: uri, path: path, stores: [lsp_store] }
}

// The owned continuation retains the Entity until native asynchronous work is
// resumed. Completion performs exactly the source's serialize/cache sequence.
pub fn (request SchemaRequest) resolve(mut caches SchemaCaches, mut runtime Runtime) !string {
	return resolve_schema_request(request, mut caches, mut runtime)!
}

fn resolve_schema_request(request SchemaRequest, mut caches SchemaCaches, mut runtime Runtime) !string {
	mut owned := request
	if failure := schema_request_failure(&owned) { return error(failure) }
	if ready := schema_request_ready(&owned) { return ready }
	store := owned.stores.pop()
	schema := resolve_dynamic_schema(&store, &owned.path, mut runtime)!
	text := schema.str()
	caches.dynamic_schemas[owned.uri.clone()] = text.clone()
	return text
}

fn schema_request_failure(request &SchemaRequest) ?string {
	if failure := request.failure { return failure.clone() }
	return none
}

fn schema_request_ready(request &SchemaRequest) ?string {
	if ready := request.ready { return ready.clone() }
	return none
}

fn schema_parts(path &string) (string, ?string) {
	if split := path.index('/') { return (*path)[..split], (*path)[split + 1..] }
	return path.clone(), none
}

pub fn resolve_static_schema(path &string, mut caches SchemaCaches, mut runtime Runtime) ?string {
	name, rest := schema_parts(path)
	match name {
		'tsconfig' { return tsconfig_schema() }
		'package_json' { return package_json_schema() }
		'tasks', 'snippets', 'keymap', 'jsonc', 'zed_inspector_style' {
			if name in caches.static_schemas { return caches.static_schemas[name].clone() }
			mut schema := json.json_null()
			match name {
				'tasks' {
					value := runtime.static_schema(.tasks) or { panic('TaskTemplates schema should serialize: ${err}') }
					schema = value
				}
				'snippets' {
					value := runtime.static_schema(.snippets) or { panic('VsSnippetsFile schema should serialize: ${err}') }
					schema = value
				}
				'keymap' {
					value := runtime.static_schema(.keymap) or { panic('Keymap schema should serialize: ${err}') }
					schema = value
				}
				'jsonc' { schema = generate_jsonc_schema() }
				else {
					if runtime.debug_assertions() {
						schema = generate_inspector_style_schema(mut runtime)
					} else {
						schema = json.json_bool(true)
					}
				}
			}
			text := schema.str()
			caches.static_schemas[name.clone()] = text.clone()
			return text
		}
		'action' {
			return cached_action_schema(rest or { return none }, mut caches, mut runtime)
		}
		else { return none }
	}
}

fn cached_action_schema(normalized string, mut caches SchemaCaches, mut runtime Runtime) string {
	action_name := denormalize_action_name(&normalized)
	if action_name in caches.action_schemas { return caches.action_schemas[action_name].clone() }
	mut generator := runtime.action_schema_generator()
	schema := runtime.action_schema(action_name.clone(), false, mut generator)
	root := root_schema_from_action_schema(schema, mut generator)
	text := root.str()
	cache_action(mut caches, &action_name, &text)
	return text
}

fn cache_action(mut caches SchemaCaches, name &string, text &string) {
	caches.action_schemas[name.clone()] = text.clone()
}

pub fn resolve_dynamic_schema(store &arc.Arc[LspStore], path &string, mut runtime Runtime) !json.JsonValue {
	languages := store.get().languages.get()
	name, rest := schema_parts(path)
	match name {
		'settings' {
			if suffix := rest {
				if suffix.starts_with('lsp/') {
					return resolve_lsp_schema(store, suffix[4..], mut runtime)
				}
			}
			mut parameters := runtime.settings_parameters()
			parameters.language_names = languages.language_names.clone()
			parameters.lsp_adapter_names = all_lsp_adapter_names(languages)
			mut schema := runtime.settings_schema(&parameters, false)
			inject_feature_flags_schema(mut schema, mut runtime)
			return schema
		}
		'project_settings' {
			parameters := SchemaParameters{ language_names: languages.language_names.clone(), lsp_adapter_names: all_lsp_adapter_names(languages) }
			mut schema := runtime.settings_schema(&parameters, true)
			inject_feature_flags_schema(mut schema, mut runtime)
			return schema
		}
		'debug_tasks' { return runtime.debug_tasks_schema() }
		'keymap' { return runtime.registered_keymap_schema() }
		'action' {
			return registered_action_schema(rest or { return error('No Action name provided') }, mut runtime)
		}
		'tasks' { return runtime.static_schema(.tasks)! }
		else { return error('Unrecognized schema: ${name}') }
	}
}

// Each resolver consumes its path component, keeping asynchronous adapter handles
// and generated schema values in a single ownership scope.
fn resolve_lsp_schema(store &arc.Arc[LspStore], lsp_path string, mut runtime Runtime) !json.JsonValue {
	languages := store.get().languages.get()
	mut adapter_name := ''
	mut kind := LspSchemaKind.settings
	if lsp_path.ends_with('/initialization_options') {
		adapter_name = lsp_path[..lsp_path.len - '/initialization_options'.len]
		kind = .initialization_options
	} else if lsp_path.ends_with('/settings') {
		adapter_name = lsp_path[..lsp_path.len - '/settings'.len]
	} else {
		return error("Invalid LSP schema path: Expected '{adapter}/initialization_options' or '{adapter}/settings', got '${lsp_path}'")
	}
	mut found := []arc.Arc[LspAdapter]{}
	for index in 0 .. languages.initialized_adapters.len {
		if languages.initialized_adapters[index].get().name == adapter_name {
			found << languages.initialized_adapters[index].clone()
			break
		}
	}
	if found.len == 0 {
		if loaded := runtime.load_available_lsp_adapter(adapter_name.clone()) {
			found << loaded
		}
	}
	if found.len == 0 { return error('LSP adapter not found: ${adapter_name}') }
	adapter := found.pop()
	if !store.get().is_local || store.get().worktrees.len == 0 {
		return error('Failed to create adapter delegate - either LSP store is not in local mode or no worktree is available')
	}
	delegate := arc.new(LspAdapterDelegate{ store: store.clone(), worktree: store.get().worktrees[0] })
	if schema := runtime.lsp_schema(adapter, delegate, kind) { return schema }
	mut schema := json.json_object()
	schema.put('type', json.json_string('object'))
	schema.put('additionalProperties', json.json_bool(true))
	return schema
}

fn registered_action_schema(normalized string, mut runtime Runtime) json.JsonValue {
	action_name := denormalize_action_name(&normalized)
	mut generator := runtime.action_schema_generator()
	schema := runtime.action_schema(action_name, true, mut generator)
	return root_schema_from_action_schema(schema, mut generator)
}

pub fn all_lsp_adapter_names(languages &LanguageRegistry) []string {
	mut names := languages.available_adapter_names.clone()
	for index in 0 .. languages.initialized_adapters.len {
		names << languages.initialized_adapters[index].get().name.clone()
	}
	names.sort()
	mut result := []string{}
	for name in names { if result.len == 0 || result.last() != name { result << name.clone() } }
	return result
}
