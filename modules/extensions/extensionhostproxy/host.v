// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhostproxy

import sync.arc

struct ProxyState implements Drop {
mut:
	lock                    MutexOwner
	theme                   []arc.Arc[ThemeProxy]
	grammar                 []arc.Arc[GrammarProxy]
	language                []arc.Arc[LanguageProxy]
	language_server         []arc.Arc[LanguageServerProxy]
	snippet                 []arc.Arc[SnippetProxy]
	context_server          []arc.Arc[ContextServerProxy]
	debug_adapter           []arc.Arc[DebugAdapterProviderProxy]
	language_model_provider []arc.Arc[LanguageModelProviderProxy]
}

fn (mut state ProxyState) drop() {
	for state.theme.len > 0 {
		mut proxy := state.theme.pop()
		proxy.drop()
	}
	unsafe { state.theme.free() }
	for state.grammar.len > 0 {
		mut proxy := state.grammar.pop()
		proxy.drop()
	}
	unsafe { state.grammar.free() }
	for state.language.len > 0 {
		mut proxy := state.language.pop()
		proxy.drop()
	}
	unsafe { state.language.free() }
	for state.language_server.len > 0 {
		mut proxy := state.language_server.pop()
		proxy.drop()
	}
	unsafe { state.language_server.free() }
	for state.snippet.len > 0 {
		mut proxy := state.snippet.pop()
		proxy.drop()
	}
	unsafe { state.snippet.free() }
	for state.context_server.len > 0 {
		mut proxy := state.context_server.pop()
		proxy.drop()
	}
	unsafe { state.context_server.free() }
	for state.debug_adapter.len > 0 {
		mut proxy := state.debug_adapter.pop()
		proxy.drop()
	}
	unsafe { state.debug_adapter.free() }
	for state.language_model_provider.len > 0 {
		mut proxy := state.language_model_provider.pop()
		proxy.drop()
	}
	unsafe { state.language_model_provider.free() }
	state.lock.drop()
}

pub fn (host &ExtensionHostProxy) register_theme_proxy(proxy ThemeProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.theme.len > 0 {
		mut previous := state.theme.pop()
		previous.drop()
	}
	state.theme << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_theme() ?arc.Arc[ThemeProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.theme.len == 0 { return none }
	return state.theme[0].clone()
}

pub fn (host &ExtensionHostProxy) set_extensions_loaded() ! {
	mut proxy := host.snapshot_theme() or {
		return
	}
	defer { proxy.drop() }
	proxy.get().set_extensions_loaded()!
}

pub fn (host &ExtensionHostProxy) list_theme_names(theme_path string, fs arc.Arc[Fs]) ![]string {
	mut proxy := host.snapshot_theme() or {
		drop_owned(theme_path)
		mut consumed_fs := fs
		consumed_fs.drop()
		return []string{}
	}
	defer { proxy.drop() }
	return proxy.get().list_theme_names(theme_path, fs)!
}

pub fn (host &ExtensionHostProxy) remove_user_themes(themes SharedStrings) ! {
	mut proxy := host.snapshot_theme() or {
		mut consumed_themes := themes
		consumed_themes.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().remove_user_themes(themes)!
}

pub fn (host &ExtensionHostProxy) load_user_theme(theme_path string, fs arc.Arc[Fs]) ! {
	mut proxy := host.snapshot_theme() or {
		drop_owned(theme_path)
		mut consumed_fs := fs
		consumed_fs.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().load_user_theme(theme_path, fs)!
}

pub fn (host &ExtensionHostProxy) reload_current_theme(mut cx App) ! {
	mut proxy := host.snapshot_theme() or {
		return
	}
	defer { proxy.drop() }
	proxy.get().reload_current_theme(mut cx)!
}

pub fn (host &ExtensionHostProxy) list_icon_theme_names(icon_theme_path string, fs arc.Arc[Fs]) ![]string {
	mut proxy := host.snapshot_theme() or {
		drop_owned(icon_theme_path)
		mut consumed_fs := fs
		consumed_fs.drop()
		return []string{}
	}
	defer { proxy.drop() }
	return proxy.get().list_icon_theme_names(icon_theme_path, fs)!
}

pub fn (host &ExtensionHostProxy) remove_icon_themes(icon_themes SharedStrings) ! {
	mut proxy := host.snapshot_theme() or {
		mut consumed_icon_themes := icon_themes
		consumed_icon_themes.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().remove_icon_themes(icon_themes)!
}

pub fn (host &ExtensionHostProxy) load_icon_theme(icon_theme_path string, icons_root_dir string, fs arc.Arc[Fs]) ! {
	mut proxy := host.snapshot_theme() or {
		drop_owned(icon_theme_path)
		drop_owned(icons_root_dir)
		mut consumed_fs := fs
		consumed_fs.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().load_icon_theme(icon_theme_path, icons_root_dir, fs)!
}

pub fn (host &ExtensionHostProxy) reload_current_icon_theme(mut cx App) ! {
	mut proxy := host.snapshot_theme() or {
		return
	}
	defer { proxy.drop() }
	proxy.get().reload_current_icon_theme(mut cx)!
}

pub fn (host &ExtensionHostProxy) register_grammar_proxy(proxy GrammarProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.grammar.len > 0 {
		mut previous := state.grammar.pop()
		previous.drop()
	}
	state.grammar << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_grammar() ?arc.Arc[GrammarProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.grammar.len == 0 { return none }
	return state.grammar[0].clone()
}

pub fn (host &ExtensionHostProxy) register_grammars(grammars GrammarRegistrations) ! {
	mut proxy := host.snapshot_grammar() or {
		mut consumed_grammars := grammars
		consumed_grammars.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().register_grammars(grammars)!
}

pub fn (host &ExtensionHostProxy) register_language_proxy(proxy LanguageProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.language.len > 0 {
		mut previous := state.language.pop()
		previous.drop()
	}
	state.language << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_language() ?arc.Arc[LanguageProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.language.len == 0 { return none }
	return state.language[0].clone()
}

pub fn (host &ExtensionHostProxy) update_languages(languages_to_remove &[]string, grammars_to_remove &[]arc.Arc[string], registrations LanguageRegistrations) !ExtensionLanguagesUpdateOutcome {
	mut proxy := host.snapshot_language() or {
		count := registrations.values.len
		mut consumed_registrations := registrations
		consumed_registrations.drop()
		return rejected(count)
	}
	defer { proxy.drop() }
	return proxy.get().update_languages(languages_to_remove, grammars_to_remove, registrations)!
}

pub fn (host &ExtensionHostProxy) register_language_server_proxy(proxy LanguageServerProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.language_server.len > 0 {
		mut previous := state.language_server.pop()
		previous.drop()
	}
	state.language_server << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_language_server() ?arc.Arc[LanguageServerProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.language_server.len == 0 { return none }
	return state.language_server[0].clone()
}

pub fn (host &ExtensionHostProxy) register_language_server(extension arc.Arc[Extension], language_server_id string, language string) ! {
	mut proxy := host.snapshot_language_server() or {
		mut consumed_extension := extension
		consumed_extension.drop()
		drop_owned(language_server_id)
		drop_owned(language)
		return
	}
	defer { proxy.drop() }
	proxy.get().register_language_server(extension, language_server_id, language)!
}

pub fn (host &ExtensionHostProxy) remove_language_server(language &string, language_server_id &string, mut cx App) ! {
	mut proxy := host.snapshot_language_server() or {
		return
	}
	defer { proxy.drop() }
	proxy.get().remove_language_server(language, language_server_id, mut cx)!
}

pub fn (host &ExtensionHostProxy) update_language_server_status(source ?u64, language_server_id string, status BinaryStatus) ! {
	mut proxy := host.snapshot_language_server() or {
		drop_owned(language_server_id)
		drop_owned(status)
		return
	}
	defer { proxy.drop() }
	proxy.get().update_language_server_status(source, language_server_id, status)!
}

pub fn (host &ExtensionHostProxy) register_snippet_proxy(proxy SnippetProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.snippet.len > 0 {
		mut previous := state.snippet.pop()
		previous.drop()
	}
	state.snippet << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_snippet() ?arc.Arc[SnippetProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.snippet.len == 0 { return none }
	return state.snippet[0].clone()
}

pub fn (host &ExtensionHostProxy) register_snippet(path &string, snippet_contents &string) ! {
	mut proxy := host.snapshot_snippet() or {
		return
	}
	defer { proxy.drop() }
	proxy.get().register_snippet(path, snippet_contents)!
}

pub fn (host &ExtensionHostProxy) register_context_server_proxy(proxy ContextServerProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.context_server.len > 0 {
		mut previous := state.context_server.pop()
		previous.drop()
	}
	state.context_server << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_context_server() ?arc.Arc[ContextServerProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.context_server.len == 0 { return none }
	return state.context_server[0].clone()
}

pub fn (host &ExtensionHostProxy) register_context_server(extension arc.Arc[Extension], server_id arc.Arc[string], mut cx App) ! {
	mut proxy := host.snapshot_context_server() or {
		mut consumed_extension := extension
		consumed_extension.drop()
		mut consumed_server_id := server_id
		consumed_server_id.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().register_context_server(extension, server_id, mut cx)!
}

pub fn (host &ExtensionHostProxy) unregister_context_server(server_id arc.Arc[string], mut cx App) ! {
	mut proxy := host.snapshot_context_server() or {
		mut consumed_server_id := server_id
		consumed_server_id.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().unregister_context_server(server_id, mut cx)!
}

pub fn (host &ExtensionHostProxy) register_debug_adapter_proxy(proxy DebugAdapterProviderProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.debug_adapter.len > 0 {
		mut previous := state.debug_adapter.pop()
		previous.drop()
	}
	state.debug_adapter << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_debug_adapter() ?arc.Arc[DebugAdapterProviderProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.debug_adapter.len == 0 { return none }
	return state.debug_adapter[0].clone()
}

pub fn (host &ExtensionHostProxy) register_debug_adapter(extension arc.Arc[Extension], debug_adapter_name arc.Arc[string], schema_path &string) ! {
	mut proxy := host.snapshot_debug_adapter() or {
		mut consumed_extension := extension
		consumed_extension.drop()
		mut consumed_debug_adapter_name := debug_adapter_name
		consumed_debug_adapter_name.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().register_debug_adapter(extension, debug_adapter_name, schema_path)!
}

pub fn (host &ExtensionHostProxy) register_debug_locator(extension arc.Arc[Extension], locator_name arc.Arc[string]) ! {
	mut proxy := host.snapshot_debug_adapter() or {
		mut consumed_extension := extension
		consumed_extension.drop()
		mut consumed_locator_name := locator_name
		consumed_locator_name.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().register_debug_locator(extension, locator_name)!
}

pub fn (host &ExtensionHostProxy) unregister_debug_adapter(debug_adapter_name arc.Arc[string]) ! {
	mut proxy := host.snapshot_debug_adapter() or {
		mut consumed_debug_adapter_name := debug_adapter_name
		consumed_debug_adapter_name.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().unregister_debug_adapter(debug_adapter_name)!
}

pub fn (host &ExtensionHostProxy) unregister_debug_locator(locator_name arc.Arc[string]) ! {
	mut proxy := host.snapshot_debug_adapter() or {
		mut consumed_locator_name := locator_name
		consumed_locator_name.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().unregister_debug_locator(locator_name)!
}

pub fn (host &ExtensionHostProxy) register_language_model_provider_proxy(proxy LanguageModelProviderProxy) {
	mut state := unsafe { host.inner.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	for state.language_model_provider.len > 0 {
		mut previous := state.language_model_provider.pop()
		previous.drop()
	}
	state.language_model_provider << arc.new(proxy)
}

fn (host &ExtensionHostProxy) snapshot_language_model_provider() ?arc.Arc[LanguageModelProviderProxy] {
	state := host.inner.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.language_model_provider.len == 0 { return none }
	return state.language_model_provider[0].clone()
}

pub fn (host &ExtensionHostProxy) register_language_model_provider(provider_id arc.Arc[string], register_fn LanguageModelProviderRegistration, mut cx App) ! {
	mut proxy := host.snapshot_language_model_provider() or {
		mut consumed_provider_id := provider_id
		consumed_provider_id.drop()
		mut consumed_register_fn := register_fn
		consumed_register_fn.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().register_language_model_provider(provider_id, register_fn, mut cx)!
}

pub fn (host &ExtensionHostProxy) unregister_language_model_provider(provider_id arc.Arc[string], mut cx App) ! {
	mut proxy := host.snapshot_language_model_provider() or {
		mut consumed_provider_id := provider_id
		consumed_provider_id.drop()
		return
	}
	defer { proxy.drop() }
	proxy.get().unregister_language_model_provider(provider_id, mut cx)!
}
