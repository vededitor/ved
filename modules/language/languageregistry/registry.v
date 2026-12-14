// SPDX-License-Identifier: GPL-3.0-or-later
module languageregistry

import sync.arc

pub fn new_registry(executor arc.Arc[Resource], host &Host) LanguageRegistry {
	registry := LanguageRegistry{ state: cell(RegistryState{available:host.new_available_languages(),watch:host.new_watch()}),executor:executor }
	registry.add(host.plain_text(), host)
	return registry
}
/// Clears out all of the loaded languages and reload them from scratch.
pub fn (registry &LanguageRegistry) reload(host &Host) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	state.reload(host)
}
fn (mut state RegistryState) reload(host &Host) {
	state.languages.clear()
	state.version++
	state.reload_count++
	host.mark_all_unloaded(&state.available)
	host.notify(&state.watch.tx)
}
/// Reorders the list of language servers for the given language.
///
/// Uses the provided list of ordered [`CachedLspAdapters`] as the desired order.
///
/// Any existing language servers not present in `ordered_lsp_adapters` will be
/// appended to the end.
pub fn (registry &LanguageRegistry) reorder_language_servers(language &string, ordered []arc.Arc[CachedAdapter]) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	state.reorder_language_servers(language, ordered)
}
fn (mut state RegistryState) reorder_language_servers(language &string, ordered []arc.Arc[CachedAdapter]) {
	if *language !in state.lsp_by_language { return }
	mut names := map[string]bool{}
	for adapter in ordered { names[adapter.get().name] = true }
	mut result := ordered.clone()
	for adapter in state.lsp_by_language[*language] { if adapter.get().name !in names { result << adapter.clone() } }
	state.lsp_by_language[*language] = result
}
/// Removes the specified languages and grammars from the registry.
pub fn (registry &LanguageRegistry) remove_languages(languages &[]string, grammars &[]string, host &Host) { registry.update_extension_languages(languages, grammars, []LanguageRegistration{}, host) }
pub fn (registry &LanguageRegistry) remove_lsp_adapter(language &string, name &string, host &Host) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	if *language in state.lsp_by_language {
		mut retained := []arc.Arc[CachedAdapter]{}
		for adapter in state.lsp_by_language[*language] { if adapter.get().name != *name { retained << adapter.clone() } }
		state.lsp_by_language[*language] = retained
	}
	state.all_adapters.delete(*name)
	state.available_adapters.delete(*name)
	state.version++
	state.reload_count++
	host.notify(&state.watch.tx)
}
/// Registers an available language server adapter.
///
/// The language server is registered under the language server name, but
/// not bound to a particular language.
///
/// When a language wants to load this particular language server, it will
/// invoke the `load` function.
pub fn (registry &LanguageRegistry) register_available_lsp_adapter(name string, adapter arc.Arc[Adapter], host &Host) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	if adapter.get().extension && name in state.all_adapters && !state.all_adapters[name].get().adapter.get().extension {
		host.log('warn','not registering extension-provided language server ${name}, since a builtin language server exists with that name')
		return
	}
	state.available_adapters[name] = adapter
}
/// Loads the language server adapter for the language server with the given name.
pub fn (registry &LanguageRegistry) load_available_lsp_adapter(name &string, host &Host) ?arc.Arc[CachedAdapter] {
	mut guard:= registry.state.read(); defer { guard.drop() };
	state := guard.value()
	if *name !in state.available_adapters { return none }
	return host.new_cached_adapter(state.available_adapters[*name].clone())
}
/// Returns the names of all available LSP adapters (registered via `register_available_lsp_adapter`).
/// These are adapters that are not bound to a specific language but can be enabled via settings.
pub fn (registry &LanguageRegistry) available_lsp_adapter_names() []string { mut guard:=registry.state.read(); defer { guard.drop() };; return guard.value().available_adapters.keys() }
pub fn (registry &LanguageRegistry) register_lsp_adapter(language string, adapter arc.Arc[Adapter], host &Host) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	name := adapter.get().name.clone()
	if adapter.get().extension && name in state.all_adapters && !state.all_adapters[name].get().adapter.get().extension {
		host.log('warn','not registering extension-provided language server ${name} for language ${language}, since a builtin language server exists with that name')
		return
	}
	state.add_cached_adapter(&language,host.new_cached_adapter(adapter),host)
}
fn (mut state RegistryState) add_cached_adapter(language &string, adapter arc.Arc[CachedAdapter], host &Host) {
	mut adapters := if *language in state.lsp_by_language { state.lsp_by_language[*language].clone() } else { []arc.Arc[CachedAdapter]{} }
	adapters << adapter.clone()
	state.lsp_by_language[*language] = adapters
	state.all_adapters[adapter.get().name] = adapter.clone()
	state.version++
	host.notify(&state.watch.tx)
}
/// Adds a language to the registry, which can be loaded if needed.
// Native registrations are never rejected, so this is only `None` for extensions.
pub fn (registry &LanguageRegistry) register_language(registration LanguageRegistration, manifest ?string, host &Host) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	name := registration.name.clone()
	was_loaded := host.available_register(&state.available,registration,manifest,.native)
	if was_loaded == ?bool(true) {
		mut retained := []arc.Arc[Language]{}
		for language in state.languages { if language.get().config.name != name { retained << language.clone() } }
		state.languages = retained
	}
	state.version++
	state.reload_count++
	host.notify(&state.watch.tx)
}
/// Removes and registers extension languages and removes grammars as a single
/// update, so that observers are only notified once.
///
/// A registration is rejected if a language with the same name is registered
/// outside of extensions.
pub fn (registry &LanguageRegistry) update_extension_languages(languages &[]string, grammars &[]string, registrations []LanguageRegistration, host &Host) ExtensionLanguagesUpdateOutcome {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	removed := host.remove_extension_languages(&state.available,languages)
	mut reloaded := []string{}
	mut statuses := []LanguageRegistrationStatus{}
	for registration in registrations {
		name := registration.name.clone()
		// Consuming each registration transfers its loader and matcher to native availability.
		if was_loaded := host.available_register(&state.available,clone_registration(&registration),none,.extension) {
			if was_loaded { reloaded << name.clone() }
			statuses << .registered
		} else {
			host.log('warn','not registering extension language ${name}: a language with this name is already registered outside of extensions')
			statuses << .rejected
		}
	}
	mut retained := []arc.Arc[Language]{}
	for language in state.languages { if language.get().config.name !in removed && language.get().config.name !in reloaded { retained << language.clone() } }
	state.languages = retained
	for name in state.grammars.keys() { if state.grammars[name].kind != .native && name in *grammars { state.grammars.delete(name) } }
	if languages.len > 0 || grammars.len > 0 || LanguageRegistrationStatus.registered in statuses {
		state.version++
		state.reload_count++
		host.notify(&state.watch.tx)
	}
	return ExtensionLanguagesUpdateOutcome{removed_names:removed,statuses:statuses}
}
fn clone_registration(value &LanguageRegistration) LanguageRegistration {
	return LanguageRegistration{name:value.name.clone(),grammar:value.grammar.clone(),matcher:value.matcher.clone(),hidden:value.hidden,loader:value.loader.clone()}
}
/// Adds grammars to the registry. Language configurations reference a grammar by name. The
/// grammar controls how the source code is parsed.
pub fn (registry &LanguageRegistry) register_native_grammars(grammars []NativeGrammar) {
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	for grammar in grammars { state.grammars[grammar.name.get().value] = AvailableGrammar{name:if grammar.name.get().value in state.grammars {state.grammars[grammar.name.get().value].name.clone()} else {grammar.name.clone()},kind:.native,grammar:[grammar.grammar.clone()]} }
}
/// Adds paths to WASM grammar files, which can be loaded if needed.
pub fn (registry &LanguageRegistry) register_wasm_grammars(grammars []WasmGrammar, host &Host) {
	if grammars.len == 0 { return }
	mut guard:= registry.state.write(); defer { guard.drop() };
	mut state := unsafe { guard.value() }
	for grammar in grammars {
		name := grammar.name.get().value.clone()
		if name in state.grammars && state.grammars[name].kind == .native { host.log('warn','not registering extension grammar ${name}: a native grammar with this name is already registered'); continue }
		state.grammars[name] = AvailableGrammar{name:if name in state.grammars {state.grammars[name].name.clone()} else {grammar.name.clone()},kind:.unloaded,paths:[grammar.path.clone()]}
	}
	state.version++
	state.reload_count++
	host.notify(&state.watch.tx)
}
pub fn (registry &LanguageRegistry) language_settings() AllLanguageSettings { mut guard:=registry.state.read(); defer { guard.drop() };; return guard.value().settings.clone() }
pub fn (registry &LanguageRegistry) language_names(host &Host) []string {
	mut guard:=registry.state.read(); defer { guard.drop() };
	state:=guard.value()
	mut names:=host.unloaded_names(&state.available)
	for language in state.languages { names<<language.get().config.name.clone() }
	return sorted_language_names(names,host)
}
struct NameOrder { key string; name string }
fn sorted_language_names(names []string,host &Host) []string {
 mut ordered:=[]NameOrder{}
 for name in names {ordered<<NameOrder{key:host.unicode_lowercase(&name),name:name.clone()}}
 ordered.sort(a.key<b.key)
 mut result:=[]string{cap:ordered.len}
 for item in ordered {result<<item.name.clone()}
 return result
}
struct GrammarOrder { key string; name arc.Arc[Text] @[required] }
pub fn (registry &LanguageRegistry) grammar_names(host &Host) []arc.Arc[Text] {
 mut guard:=registry.state.read(); defer { guard.drop() }
 mut ordered:=[]GrammarOrder{}
 for _,grammar in guard.value().grammars {ordered<<GrammarOrder{key:host.unicode_lowercase(&grammar.name.get().value),name:grammar.name.clone()}}
 ordered.sort(a.key<b.key)
 mut result:=[]arc.Arc[Text]{cap:ordered.len}
 for item in ordered {result<<item.name.clone()}
 return result
}
/// Add a pre-loaded language to the registry.
pub fn (registry &LanguageRegistry) add(language arc.Arc[Language],host &Host) {
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe {guard.value()}
	data:=language.get()
	host.available_add(&state.available,AvailableLanguage{id:data.id,name:data.config.name.clone(),grammar:data.config.grammar.clone(),matcher:data.config.matcher.clone(),hidden:data.config.hidden,loader:host.already_loaded_loader(),loaded:true,origin:.native})
	state.add(language,host)
}
fn (mut state RegistryState) add(language arc.Arc[Language],host &Host) {
	if state.themes.len>0 {host.set_language_theme(&language,resource_at(&state.themes))}
	config:=&language.get().config
	defaults:=host.default_settings()
	wrap:=if value:=config.soft_wrap {?int(host.settings_soft_wrap(value))} else {none}
	state.settings.languages[config.name]=LanguageSettings{...defaults,tab_size:config.tab_size,hard_tabs:config.hard_tabs,soft_wrap:wrap,auto_indent_on_paste:config.auto_indent_on_paste}
	state.languages<<language
	state.version++
	host.notify(&state.watch.tx)
}
pub fn (registry &LanguageRegistry) subscribe() arc.Arc[Resource] {mut guard:=registry.state.read(); defer { guard.drop() };;return guard.value().watch.rx.clone()}
/// Returns the number of times that the registry has been changed,
/// by adding languages or reloading.
pub fn (registry &LanguageRegistry) version() u64 {mut guard:=registry.state.read(); defer { guard.drop() };;return guard.value().version}
/// Returns the number of times that the registry has been reloaded.
pub fn (registry &LanguageRegistry) reload_count() u64 {mut guard:=registry.state.read(); defer { guard.drop() };;return guard.value().reload_count}
pub fn (registry &LanguageRegistry) set_theme(theme arc.Arc[Resource],host &Host) {
	mut guard:=registry.state.write(); defer { guard.drop() };
	mut state:=unsafe{guard.value()}
	state.themes=[theme.clone()]
	for language in state.languages {host.set_language_theme(&language,&theme)}
}
pub fn (mut registry LanguageRegistry) set_language_server_download_dir(path arc.Arc[NativePath]) {registry.download_directories=[path]}
pub fn (registry &LanguageRegistry) language_server_download_dir(name &string,host &Host) ?arc.Arc[NativePath] {
	if registry.download_directories.len==0 {return none}
	return arc.new(host.path_join(registry.download_directories[0].get(),name))
}
pub fn (registry &LanguageRegistry) to_vec() []arc.Arc[Language] {mut guard:=registry.state.read(); defer { guard.drop() };;return guard.value().languages.clone()}
pub fn (registry &LanguageRegistry) lsp_adapters(language &string) []arc.Arc[CachedAdapter] {mut guard:=registry.state.read(); defer { guard.drop() };;return guard.value().lsp_by_language[*language].clone()}
pub fn (registry &LanguageRegistry) lsp_adapter(language &string,name &string) ?arc.Arc[CachedAdapter] {
	mut guard:=registry.state.read(); defer { guard.drop() };
	for adapter in guard.value().lsp_by_language[*language] {if adapter.get().name==*name {return adapter.clone()}}
	return none
}
pub fn (registry &LanguageRegistry) all_lsp_adapters() []arc.Arc[CachedAdapter] {
	mut guard:=registry.state.read(); defer { guard.drop() };;mut values:=[]arc.Arc[CachedAdapter]{}
	for _,adapter in guard.value().all_adapters {values<<adapter.clone()}
	return values
}
pub fn (registry &LanguageRegistry) adapter_for_name(name &string) ?arc.Arc[CachedAdapter] {
	mut guard:=registry.state.read(); defer { guard.drop() };;state:=guard.value()
	if *name in state.all_adapters {return state.all_adapters[*name].clone()};return none
}
pub fn (registry &LanguageRegistry) next_language_server_id() u64 {mut guard:=registry.state.write(); defer { guard.drop() };;mut state:=unsafe{guard.value()};return state.next_language_server_id()}
fn (mut state RegistryState) next_language_server_id() u64 {id:=state.next_server_id;state.next_server_id++;return id}
/// Mark the given language as having been loaded, so that the
/// language registry won't try to load it again.
fn (mut state RegistryState) mark_language_loaded(id u64,host &Host) {host.mark_loaded(&state.available,id)}
