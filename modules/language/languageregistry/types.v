// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/language/src/language_registry.rs
module languageregistry

import sync.arc

/// Whether a [`LanguageRegistration`] passed to
/// [`LanguageRegistry::update_extension_languages`] took effect.
/// A language with the same name is registered outside of extensions.
pub enum LanguageRegistrationStatus { registered rejected }
pub fn (status LanguageRegistrationStatus) is_registered() bool { return status == .registered }
/// The outcome of [`LanguageRegistry::update_extension_languages`].
pub struct ExtensionLanguagesUpdateOutcome implements Owned { pub: removed_names []string; statuses []LanguageRegistrationStatus }
/// An outcome in which nothing was removed and every registration was rejected.
pub fn rejected(count int) ExtensionLanguagesUpdateOutcome { return ExtensionLanguagesUpdateOutcome{statuses:[]LanguageRegistrationStatus{len:count,init:.rejected}} }
/// The extension languages that were removed from the registry.
pub fn (outcome &'a ExtensionLanguagesUpdateOutcome) removed['a]() &'a []string { return &outcome.removed_names[..] }
/// The status of each registration, in the order they were passed.
pub fn (outcome &'a ExtensionLanguagesUpdateOutcome) registrations['a]() &'a []LanguageRegistrationStatus { return &outcome.statuses[..] }
pub struct LanguageNotFound {}
pub fn (value LanguageNotFound) fmt() string { return 'language not found'.to_owned() }

pub struct LanguageConfig implements IClone {
pub:
	name string
	grammar []arc.Arc[Text]
	matcher arc.Arc[Resource] @[required]
	hidden bool
	tab_size ?u32
	hard_tabs ?bool
	soft_wrap ?int
	auto_indent_on_paste ?bool
	native []arc.Arc[Resource]
}
pub struct Language { pub: id u64; config LanguageConfig; native arc.Arc[Resource] @[required] }
pub struct LoadedLanguage {
pub:
	config LanguageConfig
	queries []arc.Arc[Resource]
	context_provider []arc.Arc[Resource]
	toolchain_provider []arc.Arc[Resource]
	manifest_name ?string
}
/// A language to register with [`LanguageRegistry::update_extension_languages`].
pub struct LanguageRegistration {
pub:
	name string
	grammar []arc.Arc[Text]
	matcher arc.Arc[Resource] @[required]
	hidden bool
	loader arc.Arc[Resource] @[required]
}
pub enum Origin { native extension }
pub struct AvailableLanguage implements IClone {
pub:
	id u64
	name string
	grammar []arc.Arc[Text]
	matcher arc.Arc[Resource] @[required]
	hidden bool
	manifest_name ?string
	loader arc.Arc[Resource] @[required]
	loaded bool
	origin Origin
}
pub struct Adapter { pub: name string; extension bool; native arc.Arc[Resource] @[required] }
pub struct CachedAdapter { pub: name string; adapter arc.Arc[Adapter] @[required]; native arc.Arc[Resource] @[required] }
pub struct LanguageSettings implements IClone { pub: tab_size ?u32; hard_tabs ?bool; soft_wrap ?int; auto_indent_on_paste ?bool; native []arc.Arc[Resource] }
pub struct AllLanguageSettings implements IClone { pub mut: languages map[string]LanguageSettings; native []arc.Arc[Resource] }
pub enum GrammarKind { native loaded loading unloaded failed }
pub struct AvailableGrammar implements IClone {
pub:
	name arc.Arc[Text] @[required]
	kind GrammarKind
	paths []NativePath
	grammar []arc.Arc[Resource]
	waiters []arc.Arc[Resource]
	errors []arc.Arc[Failure]
}
pub struct NativeGrammar { pub: name arc.Arc[Text] @[required]; grammar arc.Arc[Resource] @[required] }
pub struct WasmGrammar { pub: name arc.Arc[Text] @[required]; path NativePath }
pub struct Channel { pub: tx arc.Arc[Resource] @[required]; rx arc.Arc[Resource] @[required] }
pub struct LanguageResult implements IClone { pub: languages []arc.Arc[Language]; errors []arc.Arc[Failure] }
pub struct GrammarResult implements IClone { pub: grammars []arc.Arc[Resource]; errors []arc.Arc[Failure] }
pub struct ServerStatus implements IClone { pub: source ?u64; name string; status arc.Arc[Resource] @[required] }
pub struct FakeServerEntry implements IClone { pub: capabilities arc.Arc[Resource] @[required]; initializer []arc.Arc[Resource]; tx arc.Arc[Resource] @[required]; servers []arc.Arc[Resource] }
pub struct FakeServerPair { pub: server arc.Arc[Resource] @[required]; fake arc.Arc[Resource] @[required] }
pub struct FakeAdapterParts { pub: adapter arc.Arc[Adapter] @[required]; capabilities arc.Arc[Resource] @[required]; initializer []arc.Arc[Resource] }
pub struct FileProbe implements IClone { pub: filename ?string; paths []NativePath; windows bool; content []arc.Arc[Resource]; file_types []arc.Arc[Resource] }

pub struct LanguageRegistry implements IClone {
	state Cell[RegistryState] @[required]
	executor arc.Arc[Resource] @[required]
	status ServerStatusSender
pub mut:
	download_directories []arc.Arc[NativePath]
}
struct RegistryState {
mut:
	next_server_id u64
	languages []arc.Arc[Language]
	settings AllLanguageSettings
	available arc.Arc[Resource] @[required]
	grammars map[string]AvailableGrammar
	lsp_by_language map[string][]arc.Arc[CachedAdapter]
	all_adapters map[string]arc.Arc[CachedAdapter]
	available_adapters map[string]arc.Arc[Adapter]
	loading map[u64][]arc.Arc[Resource]
	watch Channel
	themes []arc.Arc[Resource]
	version u64
	reload_count u64
	fake_servers map[string]FakeServerEntry
}
struct StatusState { mut: next_id u64; senders map[u64]arc.Arc[Resource] }
pub struct ServerStatusSender implements IClone { state Cell[StatusState] = cell(StatusState{}) }
pub struct StatusSubscription implements Drop { state Cell[StatusState] @[required]; id u64; mut: released bool }
pub struct StatusStream { pub: receiver arc.Arc[Resource] @[required]; subscription StatusSubscription }

// Required native operations correspond only to imported modules. The registry
// update/load/race/fan-out decisions remain in the V implementation.
pub interface Host {
	new_available_languages() arc.Arc[Resource]
	new_watch() Channel
	plain_text() arc.Arc[Language]
	available_add(available &arc.Arc[Resource], value AvailableLanguage)
	available_register(available &arc.Arc[Resource], registration LanguageRegistration, manifest ?string, origin Origin) ?bool
	remove_extension_languages(available &arc.Arc[Resource], names &[]string) []string
	unloaded_names(available &arc.Arc[Resource]) []string
	mark_all_unloaded(available &arc.Arc[Resource])
	mark_loaded(available &arc.Arc[Resource], id u64)
	available_get(available &arc.Arc[Resource], id u64) ?AvailableLanguage
	find_name(available &arc.Arc[Resource], name &string) ?u64
	find_name_or_extension(available &arc.Arc[Resource], name &string) ?u64
	find_extension(available &arc.Arc[Resource], extension &string) ?string
	find_exact_name(available &arc.Arc[Resource], name &string) ?AvailableLanguage
	find_modeline(available &arc.Arc[Resource], name &string) ?AvailableLanguage
	find_for_file(available &arc.Arc[Resource], probe &FileProbe) ?u64
	file_probe(file &arc.Arc[Resource], content &[]arc.Arc[Resource]) FileProbe
	path_filename(path &NativePath) ?string
	path_utf8(path &NativePath) ?string
	path_from_utf8(path string) NativePath
	path_join(path &NativePath, name &string) NativePath
	notify(sender &arc.Arc[Resource])
	log(level string, message string)
	set_language_theme(language &arc.Arc[Language], theme &arc.Arc[Resource])
	settings_soft_wrap(value int) int
	unicode_lowercase(value &string) string
	default_settings() LanguageSettings
	new_cached_adapter(adapter arc.Arc[Adapter]) arc.Arc[CachedAdapter]
	already_loaded_loader() arc.Arc[Resource]
	new_language_channel() Channel
	new_grammar_channel() Channel
	new_status_channel() Channel
	send_language(sender &arc.Arc[Resource], result LanguageResult) bool
	send_grammar(sender &arc.Arc[Resource], result GrammarResult) bool
	send_status(sender &arc.Arc[Resource], status ServerStatus) bool
	await_language(receiver &arc.Arc[Resource]) !LanguageResult
	await_grammar(receiver &arc.Arc[Resource]) !GrammarResult
	load_language(loader &arc.Arc[Resource]) !LoadedLanguage
	construct_language(id u64, loaded LoadedLanguage, grammar []arc.Arc[Resource], with_queries bool) !arc.Arc[Language]
	spawn_language(work LanguageLoadWork)
	spawn_grammar(work GrammarLoadWork)
	read_file(path &NativePath) ![]u8
	path_stem(path &NativePath) ?string
	parser() arc.Arc[Resource]
	take_wasm_store(parser &arc.Arc[Resource]) arc.Arc[Resource]
	load_wasm(store &arc.Arc[Resource], name &string, bytes &[]u8) !arc.Arc[Resource]
	put_wasm_store(parser &arc.Arc[Resource], store arc.Arc[Resource])
	error_failure(error IError) arc.Arc[Failure]
	wrap_config_loader(loader ConfigLoader) arc.Arc[Resource]
	new_fake_channel() Channel
	fake_adapter_parts(adapter arc.Arc[Resource]) FakeAdapterParts
	new_fake_server(id u64,binary arc.Arc[Resource],name &string,capabilities &arc.Arc[Resource]) FakeServerPair
	initialize_fake(initializer &arc.Arc[Resource],server &arc.Arc[Resource])
	send_fake(sender &arc.Arc[Resource],server arc.Arc[Resource]) bool
}
