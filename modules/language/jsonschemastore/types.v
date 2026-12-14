// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/json_schema_store/src/json_schema_store.rs.
module jsonschemastore

import modules.settings.settingsjson as json
import sync.arc

pub const schema_uri_prefix = 'zed://schemas/'
pub const jsonc_language_name = 'JSONC'
pub const draft2019_09 = 'https://json-schema.org/draft/2019-09/schema'

pub enum ChangedSchemas {
	settings
	debug_tasks
}

pub enum ExtensionEvent {
	extensions_installed_changed
	extension_uninstalled
	extension_installed
	configure_extension_requested
}

pub enum StaticSchemaKind {
	tasks
	snippets
	keymap
}

pub enum LspSchemaKind {
	initialization_options
	settings
}

pub struct LspAdapter implements Owned {
pub:
	name      string
	native_id u64
}

pub struct LanguageRegistry implements Owned {
pub:
	language_names          []string
	initialized_adapters    []arc.Arc[LspAdapter]
	available_adapter_names []string
	jsonc_suffixes          []string
}

pub struct LspStore implements Owned {
pub:
	id        u64
	languages arc.Arc[LanguageRegistry] @[required]
	is_local  bool
	worktrees []u64
}

pub struct LspAdapterDelegate implements Owned {
pub:
	store    arc.Arc[LspStore] @[required]
	worktree u64
}

pub struct SchemaGenerator implements Owned {
pub mut:
	meta_schema           ?string        = draft2019_09
	definitions           json.JsonValue = json.json_object()
	deny_unknown_fields   bool
	allow_trailing_commas bool
}

pub struct SchemaParameters implements IClone {
pub mut:
	language_names       []string
	font_names           []string
	theme_names          []string
	icon_theme_names     []string
	lsp_adapter_names    []string
	action_names         []string
	action_documentation map[string]string
	deprecations         map[string]string
	deprecation_messages map[string]string
}

pub struct SettingsLocation implements Owned {
pub:
	worktree_id u64
	path        string
}

pub struct SchemaPaths implements Owned {
pub:
	settings        string
	local_settings  string
	keymap          string
	tasks           string
	local_tasks     string
	debug_scenarios string
	local_debug     string
	snippets_dir    string
}

// These calls belong to GPUI, settings, task, snippet, DAP, feature_flags and
// language adapters, not the selected source. The host supplies their bodies.
pub interface Runtime {
	debug_assertions() bool
	extension_events_available() bool
	settings_parameters() SchemaParameters
	all_action_names() []string
	paths() SchemaPaths
	jsonc_file_type_overrides(location ?&SettingsLocation) []string
	action_schema_generator() SchemaGenerator
	feature_flags_schema_name() string
	feature_flags_schema() json.JsonValue
mut:
	register_schema_handler()
	observe_new_lsp_stores()
	subscribe_extension_events()
	observe_dap_registry()
	notify_schemas_changed(store &arc.Arc[LspStore], uris &[]string)
	static_schema(kind StaticSchemaKind) !json.JsonValue
	inspector_style_schema(generator &SchemaGenerator) json.JsonValue
	action_schema(name string, registered_only bool, mut generator SchemaGenerator) ?json.JsonValue
	load_available_lsp_adapter(name string) ?arc.Arc[LspAdapter]
	lsp_schema(adapter arc.Arc[LspAdapter], delegate arc.Arc[LspAdapterDelegate], kind LspSchemaKind) ?json.JsonValue
	settings_schema(parameters &SchemaParameters, project_only bool) json.JsonValue
	debug_tasks_schema() json.JsonValue
	registered_keymap_schema() json.JsonValue
}

// The app owns one cache aggregate. Exclusive mutable borrows replace the
// Rust RwLock write guard while asynchronous continuations are resumed on it.
pub struct SchemaCaches implements Owned {
pub mut:
	static_schemas  map[string]string
	action_schemas  map[string]string
	dynamic_schemas map[string]string
}

pub struct SchemaStore implements Owned {
mut:
	lsp_stores []arc.Weak[LspStore]
}

pub struct SchemaRequest implements Owned {
pub:
	uri  string
	path string
pub mut:
	stores  []arc.Arc[LspStore]
	ready   ?string
	failure ?string
}

pub fn (request &'a SchemaRequest) schema_uri['a]() &'a string { return &request.uri }

pub fn tsconfig_schema() string { return $embed_file('schemas/tsconfig.json').to_string() }

pub fn package_json_schema() string { return $embed_file('schemas/package.json').to_string() }
