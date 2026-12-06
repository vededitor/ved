module extensionhostproxy

import sync.arc

fn registration_action(payload string, mut app App) ! {
	assert payload == 'payload'
	app.notifications += 10
	drop_owned(payload)
}

fn fixture_set_extensions_loaded() ! {
}

fn fixture_list_theme_names(theme_path string, fs arc.Arc[Fs]) ![]string {
	assert theme_path.len > 0
	assert fs.get().identity == 'fs'
	drop_owned(theme_path)
	mut consumed_fs := fs
	consumed_fs.drop()
	return ['listed']
}

fn fixture_remove_user_themes(themes SharedStrings) ! {
	assert themes.values.len > 0
	mut consumed_themes := themes
	consumed_themes.drop()
}

fn fixture_load_user_theme(theme_path string, fs arc.Arc[Fs]) ! {
	assert theme_path.len > 0
	assert fs.get().identity == 'fs'
	drop_owned(theme_path)
	mut consumed_fs := fs
	consumed_fs.drop()
}

fn fixture_reload_current_theme(mut cx App) ! {
	cx.notifications++
}

fn fixture_list_icon_theme_names(icon_theme_path string, fs arc.Arc[Fs]) ![]string {
	assert icon_theme_path.len > 0
	assert fs.get().identity == 'fs'
	drop_owned(icon_theme_path)
	mut consumed_fs := fs
	consumed_fs.drop()
	return ['listed']
}

fn fixture_remove_icon_themes(icon_themes SharedStrings) ! {
	assert icon_themes.values.len > 0
	mut consumed_icon_themes := icon_themes
	consumed_icon_themes.drop()
}

fn fixture_load_icon_theme(icon_theme_path string, icons_root_dir string, fs arc.Arc[Fs]) ! {
	assert icon_theme_path.len > 0
	assert icons_root_dir.len > 0
	assert fs.get().identity == 'fs'
	drop_owned(icon_theme_path)
	drop_owned(icons_root_dir)
	mut consumed_fs := fs
	consumed_fs.drop()
}

fn fixture_reload_current_icon_theme(mut cx App) ! {
	cx.notifications++
}

fn test_theme_absent_defaults_and_forwarding() {
	host := new_proxy()
	mut app := App{}
	host.set_extensions_loaded() or { panic(err) }
	assert (host.list_theme_names('value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }) == []string{}
	host.remove_user_themes(shared_strings([arc.new('value'.to_owned())])) or { panic(err) }
	host.load_user_theme('value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }
	host.reload_current_theme(mut app) or { panic(err) }
	assert (host.list_icon_theme_names('value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }) == []string{}
	host.remove_icon_themes(shared_strings([arc.new('value'.to_owned())])) or { panic(err) }
	host.load_icon_theme('value'.to_owned(), 'value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }
	host.reload_current_icon_theme(mut app) or { panic(err) }
	host.register_theme_proxy(ThemeProxy{ set_extensions_loaded: fixture_set_extensions_loaded, list_theme_names: fixture_list_theme_names, remove_user_themes: fixture_remove_user_themes, load_user_theme: fixture_load_user_theme, reload_current_theme: fixture_reload_current_theme, list_icon_theme_names: fixture_list_icon_theme_names, remove_icon_themes: fixture_remove_icon_themes, load_icon_theme: fixture_load_icon_theme, reload_current_icon_theme: fixture_reload_current_icon_theme })
	host.set_extensions_loaded() or { panic(err) }
	assert (host.list_theme_names('value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }) == ['listed']
	host.remove_user_themes(shared_strings([arc.new('value'.to_owned())])) or { panic(err) }
	host.load_user_theme('value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }
	host.reload_current_theme(mut app) or { panic(err) }
	assert (host.list_icon_theme_names('value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }) == ['listed']
	host.remove_icon_themes(shared_strings([arc.new('value'.to_owned())])) or { panic(err) }
	host.load_icon_theme('value'.to_owned(), 'value'.to_owned(), arc.new(Fs{ identity: 'fs'.to_owned() })) or { panic(err) }
	host.reload_current_icon_theme(mut app) or { panic(err) }
	assert app.notifications > 0
}

fn fixture_register_grammars(grammars GrammarRegistrations) ! {
	assert grammars.values.len > 0
	mut consumed_grammars := grammars
	consumed_grammars.drop()
}

fn test_grammar_absent_defaults_and_forwarding() {
	host := new_proxy()
	host.register_grammars(grammar_registrations([GrammarRegistration{ name: arc.new('value'), path: 'path'.to_owned() }])) or { panic(err) }
	host.register_grammar_proxy(GrammarProxy{ register_grammars: fixture_register_grammars })
	host.register_grammars(grammar_registrations([GrammarRegistration{ name: arc.new('value'), path: 'path'.to_owned() }])) or { panic(err) }
}

fn fixture_update_languages(languages_to_remove &[]string, grammars_to_remove &[]arc.Arc[string], registrations LanguageRegistrations) !ExtensionLanguagesUpdateOutcome {
	assert languages_to_remove.len == 1
	assert grammars_to_remove.len == 1
	assert registrations.values.len > 0
	mut consumed_registrations := registrations
	consumed_registrations.drop()
	return ExtensionLanguagesUpdateOutcome{ statuses: [.accepted, .accepted] }
}

fn test_language_absent_defaults_and_forwarding() {
	host := new_proxy()
	texts := ['old']
	names := [arc.new('grammar')]
	assert (host.update_languages(&texts, &names, language_registrations([
		LanguageRegistration{ name: 'a'.to_owned() },
		LanguageRegistration{ name: 'b'.to_owned() },
	])) or { panic(err) }).statuses == [RegistrationStatus.rejected, .rejected]
	host.register_language_proxy(LanguageProxy{ update_languages: fixture_update_languages })
	assert (host.update_languages(&texts, &names, language_registrations([
		LanguageRegistration{ name: 'a'.to_owned() },
		LanguageRegistration{ name: 'b'.to_owned() },
	])) or { panic(err) }).statuses == [RegistrationStatus.accepted, .accepted]
}

fn fixture_register_language_server(extension arc.Arc[Extension], language_server_id string, language string) ! {
	assert extension.get().id == 'extension'
	assert language_server_id.len > 0
	assert language.len > 0
	mut consumed_extension := extension
	consumed_extension.drop()
	drop_owned(language_server_id)
	drop_owned(language)
}

fn fixture_remove_language_server(language &string, language_server_id &string, mut cx App) ! {
	assert language.len > 0
	assert language_server_id.len > 0
	cx.notifications++
}

fn fixture_update_language_server_status(source ?u64, language_server_id string, status BinaryStatus) ! {
	assert (source or { panic('source') }) == 7
	assert language_server_id.len > 0
	assert status.state == 'ready'
	drop_owned(language_server_id)
	drop_owned(status)
}

fn test_language_server_absent_defaults_and_forwarding() {
	host := new_proxy()
	text := 'value'
	mut app := App{}
	host.register_language_server(arc.new(Extension{ id: 'extension'.to_owned() }), 'value'.to_owned(), 'value'.to_owned()) or { panic(err) }
	host.remove_language_server(&text, &text, mut app) or { panic(err) }
	host.update_language_server_status(u64(7), 'value'.to_owned(), BinaryStatus{ state: 'ready'.to_owned() }) or { panic(err) }
	host.register_language_server_proxy(LanguageServerProxy{ register_language_server: fixture_register_language_server, remove_language_server: fixture_remove_language_server, update_language_server_status: fixture_update_language_server_status })
	host.register_language_server(arc.new(Extension{ id: 'extension'.to_owned() }), 'value'.to_owned(), 'value'.to_owned()) or { panic(err) }
	host.remove_language_server(&text, &text, mut app) or { panic(err) }
	host.update_language_server_status(u64(7), 'value'.to_owned(), BinaryStatus{ state: 'ready'.to_owned() }) or { panic(err) }
	assert app.notifications > 0
}

fn fixture_register_snippet(path &string, snippet_contents &string) ! {
	assert path.len > 0
	assert snippet_contents.len > 0
}

fn test_snippet_absent_defaults_and_forwarding() {
	host := new_proxy()
	text := 'value'
	host.register_snippet(&text, &text) or { panic(err) }
	host.register_snippet_proxy(SnippetProxy{ register_snippet: fixture_register_snippet })
	host.register_snippet(&text, &text) or { panic(err) }
}

fn fixture_register_context_server(extension arc.Arc[Extension], server_id arc.Arc[string], mut cx App) ! {
	assert extension.get().id == 'extension'
	assert server_id.get().len > 0
	cx.notifications++
	mut consumed_extension := extension
	consumed_extension.drop()
	mut consumed_server_id := server_id
	consumed_server_id.drop()
}

fn fixture_unregister_context_server(server_id arc.Arc[string], mut cx App) ! {
	assert server_id.get().len > 0
	cx.notifications++
	mut consumed_server_id := server_id
	consumed_server_id.drop()
}

fn test_context_server_absent_defaults_and_forwarding() {
	host := new_proxy()
	mut app := App{}
	host.register_context_server(arc.new(Extension{ id: 'extension'.to_owned() }), arc.new('value'.to_owned()), mut app) or { panic(err) }
	host.unregister_context_server(arc.new('value'.to_owned()), mut app) or { panic(err) }
	host.register_context_server_proxy(ContextServerProxy{ register_context_server: fixture_register_context_server, unregister_context_server: fixture_unregister_context_server })
	host.register_context_server(arc.new(Extension{ id: 'extension'.to_owned() }), arc.new('value'.to_owned()), mut app) or { panic(err) }
	host.unregister_context_server(arc.new('value'.to_owned()), mut app) or { panic(err) }
	assert app.notifications > 0
}

fn fixture_register_debug_adapter(extension arc.Arc[Extension], debug_adapter_name arc.Arc[string], schema_path &string) ! {
	assert extension.get().id == 'extension'
	assert debug_adapter_name.get().len > 0
	assert schema_path.len > 0
	mut consumed_extension := extension
	consumed_extension.drop()
	mut consumed_debug_adapter_name := debug_adapter_name
	consumed_debug_adapter_name.drop()
}

fn fixture_register_debug_locator(extension arc.Arc[Extension], locator_name arc.Arc[string]) ! {
	assert extension.get().id == 'extension'
	assert locator_name.get().len > 0
	mut consumed_extension := extension
	consumed_extension.drop()
	mut consumed_locator_name := locator_name
	consumed_locator_name.drop()
}

fn fixture_unregister_debug_adapter(debug_adapter_name arc.Arc[string]) ! {
	assert debug_adapter_name.get().len > 0
	mut consumed_debug_adapter_name := debug_adapter_name
	consumed_debug_adapter_name.drop()
}

fn fixture_unregister_debug_locator(locator_name arc.Arc[string]) ! {
	assert locator_name.get().len > 0
	mut consumed_locator_name := locator_name
	consumed_locator_name.drop()
}

fn test_debug_adapter_absent_defaults_and_forwarding() {
	host := new_proxy()
	text := 'value'
	host.register_debug_adapter(arc.new(Extension{ id: 'extension'.to_owned() }), arc.new('value'.to_owned()), &text) or { panic(err) }
	host.register_debug_locator(arc.new(Extension{ id: 'extension'.to_owned() }), arc.new('value'.to_owned())) or { panic(err) }
	host.unregister_debug_adapter(arc.new('value'.to_owned())) or { panic(err) }
	host.unregister_debug_locator(arc.new('value'.to_owned())) or { panic(err) }
	host.register_debug_adapter_proxy(DebugAdapterProviderProxy{ register_debug_adapter: fixture_register_debug_adapter, register_debug_locator: fixture_register_debug_locator, unregister_debug_adapter: fixture_unregister_debug_adapter, unregister_debug_locator: fixture_unregister_debug_locator })
	host.register_debug_adapter(arc.new(Extension{ id: 'extension'.to_owned() }), arc.new('value'.to_owned()), &text) or { panic(err) }
	host.register_debug_locator(arc.new(Extension{ id: 'extension'.to_owned() }), arc.new('value'.to_owned())) or { panic(err) }
	host.unregister_debug_adapter(arc.new('value'.to_owned())) or { panic(err) }
	host.unregister_debug_locator(arc.new('value'.to_owned())) or { panic(err) }
}

fn fixture_register_language_model_provider(provider_id arc.Arc[string], register_fn LanguageModelProviderRegistration, mut cx App) ! {
	assert provider_id.get().len > 0
	cx.notifications++
	run_registration(register_fn, mut cx)!
	mut consumed_provider_id := provider_id
	consumed_provider_id.drop()
}

fn fixture_unregister_language_model_provider(provider_id arc.Arc[string], mut cx App) ! {
	assert provider_id.get().len > 0
	cx.notifications++
	mut consumed_provider_id := provider_id
	consumed_provider_id.drop()
}

fn test_language_model_provider_absent_defaults_and_forwarding() {
	host := new_proxy()
	mut app := App{}
	host.register_language_model_provider(arc.new('value'.to_owned()), LanguageModelProviderRegistration{ payload: 'payload'.to_owned(), call: registration_action }, mut app) or { panic(err) }
	host.unregister_language_model_provider(arc.new('value'.to_owned()), mut app) or { panic(err) }
	host.register_language_model_provider_proxy(LanguageModelProviderProxy{ register_language_model_provider: fixture_register_language_model_provider, unregister_language_model_provider: fixture_unregister_language_model_provider })
	host.register_language_model_provider(arc.new('value'.to_owned()), LanguageModelProviderRegistration{ payload: 'payload'.to_owned(), call: registration_action }, mut app) or { panic(err) }
	host.unregister_language_model_provider(arc.new('value'.to_owned()), mut app) or { panic(err) }
	assert app.notifications > 0
}
