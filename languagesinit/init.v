// SPDX-License-Identifier: GPL-3.0-or-later
module languagesinit

import sync.arc
import vlang

pub struct Service {
pub:
	name string
}

// These owners stand in for concrete sibling LSP/context/toolchain providers.
// Node and filesystem resources are retained by their actual shared owners.
pub struct Provider {
pub:
	kind        string
	node        ?arc.Arc[Service]
	fs          ?arc.Arc[Service]
	registry_owner ?LanguageRegistry
}

// JSON's adapter retains the same live registry allocation as its constructor.
pub fn (provider &Provider) registry() ?LanguageRegistry {
	return (provider.registry_owner or { return none }).clone()
}

pub fn (provider &Provider) execute() ! {
	return error('${provider.kind} provider adapter unavailable')
}

pub struct LanguageConfig implements IClone {
pub:
	name    string
	grammar ?string
	matcher string
	hidden  bool
}

pub struct LoadedLanguage {
pub:
	config             LanguageConfig
	queries            map[string]string
	context_provider   ?arc.Arc[Provider]
	toolchain_provider ?arc.Arc[Provider]
	manifest_name      ?string
}

pub fn (loaded &LoadedLanguage) context() ?arc.Arc[Provider] {
	return (loaded.context_provider or { return none }).clone()
}

pub fn (loaded &LoadedLanguage) toolchain() ?arc.Arc[Provider] {
	return (loaded.toolchain_provider or { return none }).clone()
}

pub struct Subscription implements Drop {
pub:
	id     u64
	cancel fn (u64) = no_cancel
}

fn no_cancel(_ u64) {}

pub fn (mut subscription Subscription) drop() { subscription.cancel(subscription.id) }

pub struct Host {
pub:
	config             fn (&string, bool) !LanguageConfig = missing_config
	queries            fn (&string) !map[string]string    = missing_queries
	semantic_rules     fn (&string) !string               = missing_semantic_rules
	native_grammars    fn () !             = missing_native_grammars
	subscribe          fn (&LanguageRegistry) !Subscription = missing_subscribe
	initial_settings   fn (&LanguageRegistry) !string       = missing_initial_settings
	extension_settings fn (&string) !      = missing_extension_settings
	manifest_provider  fn (&string) !      = missing_manifest_provider
	log_error          fn (&string)        = ignore_log
}

fn missing_config(_ &string, _ bool) !LanguageConfig {
	return error('grammars.load_config_for_feature adapter unavailable')
}

fn missing_queries(_ &string) !map[string]string {
	return error('grammars.load_queries adapter unavailable')
}

fn missing_semantic_rules(_ &string) !string {
	return error('semantic token rules adapter unavailable')
}

fn missing_native_grammars() ! { return error('grammars.native_grammars adapter unavailable') }

fn missing_subscribe(_ &LanguageRegistry) !Subscription {
	return error('LanguageRegistry.subscribe adapter unavailable')
}

fn missing_initial_settings(_ &LanguageRegistry) !string {
	return error('LanguageRegistry.language_settings adapter unavailable')
}

fn missing_extension_settings(_ &string) ! {
	return error('SettingsStore.set_extension_settings adapter unavailable')
}

fn missing_manifest_provider(_ &string) ! {
	return error('ManifestProvidersStore.register adapter unavailable')
}

fn ignore_log(_ &string) {}

pub struct LanguageLoader {
pub:
	config        LanguageConfig
	directory     string
	context       ?arc.Arc[Provider]
	toolchain     ?arc.Arc[Provider]
	manifest_name ?string
	// A native language carries its queries; otherwise the host loads them.
	queries ?map[string]string
	host    arc.Arc[Host]
}

fn (loader &LanguageLoader) context_copy() ?arc.Arc[Provider] {
	return (loader.context or { return none }).clone()
}

fn (loader &LanguageLoader) toolchain_copy() ?arc.Arc[Provider] {
	return (loader.toolchain or { return none }).clone()
}

pub fn (loader &LanguageLoader) load() !LoadedLanguage {
	queries := if embedded := loader.queries { embedded.clone() } else { loader.host.get().queries(&loader.directory)! }
	return LoadedLanguage{ config: loader.config.clone(), queries: queries, context_provider: loader.context_copy(), toolchain_provider: loader.toolchain_copy(), manifest_name: loader.manifest_copy() }
}

pub struct Registration implements IClone {
pub:
	name          string
	grammar       ?string
	matcher       string
	hidden        bool
	manifest_name ?string
	loader        arc.Arc[LanguageLoader]
}

struct RegistryData {
mut:
	registrations      []Registration
	adapters           map[string][]arc.Arc[Provider]
	available_adapters map[string]arc.Arc[Provider]
}

pub struct RegistryState {
pub:
	id u64
mut:
	data shared RegistryData
}

// This handle represents the sibling Arc<LanguageRegistry>. The shared
// allocation contains the actual registrations, not only a registry identity.
pub struct LanguageRegistry implements IClone {
	owner arc.Arc[RegistryState] @[required]
}

pub fn new_registry(id u64) LanguageRegistry {
	return LanguageRegistry{owner: arc.new(RegistryState{id: id, data: RegistryData{}})}
}

pub fn (registry &LanguageRegistry) clone() LanguageRegistry {
	return LanguageRegistry{owner: registry.owner.clone()}
}

pub fn (registry &LanguageRegistry) id() u64 { return registry.owner.get().id }

pub fn (registry &'a LanguageRegistry) borrow['a]() &'a RegistryState {
	return registry.owner.get()
}

pub fn (registry &LanguageRegistry) registrations() []Registration {
	state := registry.owner.get()
	rlock state.data { return state.data.registrations.clone() }
}

pub fn (registry &LanguageRegistry) adapters_for(name &string) []arc.Arc[Provider] {
	state := registry.owner.get()
	rlock state.data {
		if adapters := state.data.adapters[*name] { return adapters.clone() }
	}
	return []arc.Arc[Provider]{}
}

pub fn (registry &LanguageRegistry) available_adapter_names() []string {
	state := registry.owner.get()
	rlock state.data { return state.data.available_adapters.keys() }
}

pub fn (registry &LanguageRegistry) available_adapter(name &string) ?arc.Arc[Provider] {
	state := registry.owner.get()
	rlock state.data {
		if adapter := state.data.available_adapters[*name] { return adapter.clone() }
	}
	return none
}

fn (registry &LanguageRegistry) register_adapter(name string, adapter arc.Arc[Provider]) {
	state := registry.owner.get()
	lock state.data { state.data.adapters[name] << adapter }
}

fn (registry &LanguageRegistry) register_available_adapter(name string, adapter arc.Arc[Provider]) {
	state := registry.owner.get()
	lock state.data { state.data.available_adapters[name] = adapter }
}

fn (registry &LanguageRegistry) add_registration(registration Registration) {
	state := registry.owner.get()
	lock state.data { state.data.registrations << registration }
}

pub struct SettingsObserver {
	// Cancel the native subscription while its registry and host are still alive.
	native Subscription
	registry_owner LanguageRegistry
	host   arc.Arc[Host]
mut:
	previous string
}

pub fn (observer &SettingsObserver) registry() LanguageRegistry {
	return observer.registry_owner.clone()
}

pub fn (mut observer SettingsObserver) on_change(settings string) {
	if settings == observer.previous { return }
	observer.host.get().extension_settings(&settings) or {
		message := err.msg()
		observer.host.get().log_error(&message)
	}
	observer.previous = settings
}

pub struct App {
pub mut:
	semantic_token_rules map[string]string
	subscriptions        []SettingsObserver
	manifest_providers   []string
}

pub struct LanguageInfo {
pub:
	name                 string
	adapters             []arc.Arc[Provider]
	context              ?arc.Arc[Provider]
	toolchain            ?arc.Arc[Provider]
	manifest_name        ?string
	semantic_token_rules ?string
	// Native languages embed their configuration and queries instead of asking
	// an extension host for them, so they work out of the box.
	native_config  ?LanguageConfig
	native_queries ?map[string]string
}

pub fn load_config(host &Host, name &string, load_grammars bool) !LanguageConfig {
	return host.config(name, load_grammars)!
}

fn (info &LanguageInfo) rules_copy() ?string {
	if rules := info.semantic_token_rules { return rules.clone() }
	return none
}

fn (info &LanguageInfo) manifest_copy() ?string {
	if name := info.manifest_name { return name.clone() }
	return none
}

fn (config &LanguageConfig) grammar_copy() ?string {
	if name := config.grammar { return name.clone() }
	return none
}

fn (loader &LanguageLoader) manifest_copy() ?string {
	if name := loader.manifest_name { return name.clone() }
	return none
}

fn (info &LanguageInfo) context_copy() ?arc.Arc[Provider] {
	return (info.context or { return none }).clone()
}

fn (info &LanguageInfo) toolchain_copy() ?arc.Arc[Provider] {
	return (info.toolchain or { return none }).clone()
}

pub fn register_language(languages &LanguageRegistry, info LanguageInfo, host arc.Arc[Host], load_grammars bool, mut app App) ! {
	// The input is consumed here; the loader acquires its own copies through a
	// borrowed helper, avoiding partial-field cleanup of the input aggregate.
	register_language_inputs(languages, &info, host, load_grammars, mut app)!
}

fn register_language_inputs(languages &LanguageRegistry, info &LanguageInfo, host arc.Arc[Host], load_grammars bool, mut app App) ! {
	mut config := LanguageConfig{}
	if native := info.native_config {
		config = native.clone()
	} else {
		config = load_config(host.get(), &info.name, load_grammars)!
	}
	if rules := info.rules_copy() { app.semantic_token_rules[config.name.clone()] = rules }
	for adapter in info.adapters {
		languages.register_adapter(config.name.clone(), adapter.clone())
	}
	name := config.name.clone()
	grammar := config.grammar_copy()
	matcher := config.matcher.clone()
	hidden := config.hidden
	manifest := info.manifest_copy()
	queries := if embedded := info.native_queries { ?map[string]string(embedded.clone()) } else { ?map[string]string(none) }
	loader := arc.new(LanguageLoader{ config: config, directory: info.name.clone(), context: info.context_copy(), toolchain: info.toolchain_copy(), manifest_name: info.manifest_copy(), queries: queries, host: host })
	languages.add_registration(Registration{ name: name, grammar: grammar, matcher: matcher, hidden: hidden, manifest_name: manifest, loader: loader })
}

fn retained_service(value &arc.Arc[Service], present bool) ?arc.Arc[Service] {
	if present { return value.clone() }
	return none
}

fn provider(kind string, node &arc.Arc[Service], fs &arc.Arc[Service], registry &LanguageRegistry) arc.Arc[Provider] {
	node_needed := kind in ['bash', 'css', 'eslint', 'json', 'pyright', 'basedpyright', 'tailwind',
		'tailwindcss', 'typescript', 'vtsls', 'yaml']
	fs_needed := kind in ['eslint', 'ty', 'ruff', 'pyrefly', 'python_toolchain', 'typescript_context',
		'typescript', 'vtsls']
	registry_owner := if kind == 'json' { ?LanguageRegistry(registry.clone()) } else { ?LanguageRegistry(none) }
	return arc.new(Provider{ kind: kind, node: retained_service(node, node_needed), fs: retained_service(fs, fs_needed), registry_owner: registry_owner })
}

fn lookup_provider(providers &map[string]arc.Arc[Provider], name &string) !arc.Arc[Provider] {
	if *name !in *providers { return error('missing provider ${*name}') }
	return (*providers)[*name].clone()
}

fn optional_provider(providers &map[string]arc.Arc[Provider], name &string) ?arc.Arc[Provider] {
	if *name == '' { return none }
	return lookup_provider(providers, name) or { panic(err) }
}

fn optional_semantic_rules(host &Host, name &string) ?string {
	if *name == '' { return none }
	return host.semantic_rules(name) or { panic(err) }
}

fn info_for_catalog(row &CatalogEntry, providers &map[string]arc.Arc[Provider], host &Host) !LanguageInfo {
	mut adapters := []arc.Arc[Provider]{}
	for name in row.adapters { adapters << lookup_provider(providers, &name)! }
	// V is the editor's own language: its configuration and queries are
	// embedded in the `vlang` module rather than supplied by a host.
	mut native_config := ?LanguageConfig(none)
	mut native_queries := ?map[string]string(none)
	if row.name == 'v' {
		native_config = LanguageConfig{
			name:    vlang.language_name
			grammar: vlang.grammar_name
			matcher: vlang.matcher_description()
		}
		native_queries = vlang.queries()
	}
	return LanguageInfo{ name: row.name.clone(), adapters: adapters, context: optional_provider(providers, &row.context), toolchain: optional_provider(providers, &row.toolchain), manifest_name: if row.manifest == '' {
		none
	} else {
		row.manifest.clone()
	}, semantic_token_rules: optional_semantic_rules(host, &row.semantic), native_config: native_config, native_queries: native_queries }
}

pub fn init(languages LanguageRegistry, fs arc.Arc[Service], node arc.Arc[Service], host arc.Arc[Host], load_grammars bool, mut app App) ! {
	if load_grammars { host.get().native_grammars()! }
	mut providers := map[string]arc.Arc[Provider]{}
	for kind in ['bash_task_context', 'bash', 'c', 'css', 'eslint', 'go_context', 'go', 'json_context',
		'json', 'node_version', 'pylsp', 'ty', 'python_context', 'pyright', 'basedpyright', 'ruff',
		'pyrefly', 'python_toolchain', 'rust_context', 'rust', 'tailwind', 'tailwindcss',
		'typescript_context', 'typescript', 'v_context', 'vls', 'vtsls', 'yaml'] {
		providers[kind.clone()] = provider(kind.clone(), &node, &fs, &languages)
	}
	entries := catalog()
	for row in entries {
		info := info_for_catalog(&row, &providers, host.get())!
		register_language(&languages, info, host.clone(), load_grammars, mut app)!
	}

	// Register globally available language servers.
	//
	// This will allow users to add support for a built-in language server (e.g., Tailwind)
	// for a given language via the `language_servers` setting:
	//
	// ```json
	// {
	//   "languages": {
	//     "My Language": {
	//       "language_servers": ["tailwindcss-language-server", "..."]
	//     }
	//   }
	// }
	// ```
	for name, kind in {
		'tailwindcss-language-server':  'tailwind'
		'tailwindcss-intellisense-css': 'tailwindcss'
		'eslint':                       'eslint'
		'vtsls':                        'vtsls'
		'typescript-language-server':   'typescript'
	} {
		languages.register_available_adapter(name.clone(), lookup_provider(&providers, &kind)!)
	}
	// Register Tailwind for the existing languages that should have it by default.
	//
	// This can be driven by the `language_servers` setting once we have a way for
	// extensions to provide their own default value for that setting.
	tailwind_name := 'tailwind'
	for name in ['Astro', 'CSS', 'ERB', 'HTML+ERB', 'HEEx', 'HTML', 'JavaScript', 'TypeScript',
		'PHP', 'Svelte', 'TSX', 'Vue.js'] {
		languages.register_adapter(name.clone(), lookup_provider(&providers, &tailwind_name)!)
	}
	eslint_name := 'eslint'
	for name in ['TSX', 'TypeScript', 'JavaScript', 'Vue.js', 'Svelte'] {
		languages.register_adapter(name.clone(), lookup_provider(&providers, &eslint_name)!)
	}
	native := host.get().subscribe(&languages)!
	previous := host.get().initial_settings(&languages)!
	app.subscriptions << SettingsObserver{ host: host.clone(), native: native, registry_owner: languages, previous: previous }
	for name in ['CargoManifestProvider', 'PyprojectTomlManifestProvider'] {
		host.get().manifest_provider(&name)!
		app.manifest_providers << name.clone()
	}
}

struct CatalogEntry {
	name      string
	adapters  []string
	context   string
	toolchain string
	manifest  string
	semantic  string
}

fn catalog() []CatalogEntry {
	return [
		CatalogEntry{ name: 'bash', adapters: ['bash'], context: 'bash_task_context' },
		CatalogEntry{ name: 'c', adapters: ['c'] },
		CatalogEntry{ name: 'cpp', adapters: ['c'], semantic: 'cpp' },
		CatalogEntry{ name: 'css', adapters: ['css'] },
		CatalogEntry{ name: 'diff' },
		CatalogEntry{ name: 'env' },
		CatalogEntry{ name: 'go', adapters: ['go'], context: 'go_context', semantic: 'go' },
		CatalogEntry{ name: 'gomod', adapters: ['go'], context: 'go_context' },
		CatalogEntry{ name: 'gowork', adapters: ['go'], context: 'go_context' },
		CatalogEntry{ name: 'json', adapters: ['json', 'node_version'], context: 'json_context' },
		CatalogEntry{ name: 'jsonc', adapters: ['json'], context: 'json_context' },
		CatalogEntry{ name: 'markdown' },
		CatalogEntry{ name: 'markdown-inline' },
		CatalogEntry{ name: 'python', adapters: ['basedpyright', 'ruff', 'ty', 'pylsp', 'pyright',
			'pyrefly'], context: 'python_context', toolchain: 'python_toolchain', manifest: 'pyproject.toml', semantic: 'python' },
		CatalogEntry{ name: 'rust', adapters: ['rust'], context: 'rust_context', manifest: 'Cargo.toml', semantic: 'rust' },
		CatalogEntry{ name: 'tsx', adapters: ['typescript', 'vtsls'], context: 'typescript_context' },
		CatalogEntry{ name: 'typescript', adapters: ['typescript', 'vtsls'], context: 'typescript_context' },
		CatalogEntry{ name: 'javascript', adapters: ['typescript', 'vtsls'], context: 'typescript_context' },
		CatalogEntry{ name: 'v', adapters: ['vls'], context: 'v_context' },
		CatalogEntry{ name: 'jsdoc', adapters: ['typescript', 'vtsls'] },
		CatalogEntry{ name: 'regex' },
		CatalogEntry{ name: 'yaml', adapters: ['yaml'] },
		CatalogEntry{ name: 'gitcommit' },
		CatalogEntry{ name: 'zed-keybind-context' },
	]
}
