// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhostproxy

import sync.arc

pub struct ThemeProxy implements Owned, Drop {
pub:
	lifetime                  arc.Arc[string]                    = arc.new('')
	set_extensions_loaded     fn () !                            = missing_set_extensions_loaded
	list_theme_names          fn (string, arc.Arc[Fs]) ![]string = missing_list_theme_names
	remove_user_themes        fn (SharedStrings) !               = missing_remove_user_themes
	load_user_theme           fn (string, arc.Arc[Fs]) !         = missing_load_user_theme
	reload_current_theme      fn (mut App) !                     = missing_reload_current_theme
	list_icon_theme_names     fn (string, arc.Arc[Fs]) ![]string = missing_list_icon_theme_names
	remove_icon_themes        fn (SharedStrings) !               = missing_remove_icon_themes
	load_icon_theme           fn (string, string, arc.Arc[Fs]) ! = missing_load_icon_theme
	reload_current_icon_theme fn (mut App) !                     = missing_reload_current_icon_theme
}

pub fn (mut proxy ThemeProxy) drop() { proxy.lifetime.drop() }

fn missing_set_extensions_loaded() ! {
	return error('extension set_extensions_loaded service is not connected')
}

fn missing_list_theme_names(theme_path string, fs arc.Arc[Fs]) ![]string {
	drop_owned(theme_path)
	mut consumed_fs := fs
	consumed_fs.drop()
	return error('extension list_theme_names service is not connected')
}

fn missing_remove_user_themes(themes SharedStrings) ! {
	mut consumed_themes := themes
	consumed_themes.drop()
	return error('extension remove_user_themes service is not connected')
}

fn missing_load_user_theme(theme_path string, fs arc.Arc[Fs]) ! {
	drop_owned(theme_path)
	mut consumed_fs := fs
	consumed_fs.drop()
	return error('extension load_user_theme service is not connected')
}

fn missing_reload_current_theme(mut _ App) ! {
	return error('extension reload_current_theme service is not connected')
}

fn missing_list_icon_theme_names(icon_theme_path string, fs arc.Arc[Fs]) ![]string {
	drop_owned(icon_theme_path)
	mut consumed_fs := fs
	consumed_fs.drop()
	return error('extension list_icon_theme_names service is not connected')
}

fn missing_remove_icon_themes(icon_themes SharedStrings) ! {
	mut consumed_icon_themes := icon_themes
	consumed_icon_themes.drop()
	return error('extension remove_icon_themes service is not connected')
}

fn missing_load_icon_theme(icon_theme_path string, icons_root_dir string, fs arc.Arc[Fs]) ! {
	drop_owned(icon_theme_path)
	drop_owned(icons_root_dir)
	mut consumed_fs := fs
	consumed_fs.drop()
	return error('extension load_icon_theme service is not connected')
}

fn missing_reload_current_icon_theme(mut _ App) ! {
	return error('extension reload_current_icon_theme service is not connected')
}

pub struct GrammarProxy implements Owned, Drop {
pub:
	lifetime          arc.Arc[string]             = arc.new('')
	register_grammars fn (GrammarRegistrations) ! = missing_register_grammars
}

pub fn (mut proxy GrammarProxy) drop() { proxy.lifetime.drop() }

fn missing_register_grammars(grammars GrammarRegistrations) ! {
	mut consumed_grammars := grammars
	consumed_grammars.drop()
	return error('extension register_grammars service is not connected')
}

pub struct LanguageProxy implements Owned, Drop {
pub:
	lifetime         arc.Arc[string] = arc.new('')
	update_languages fn (&[]string, &[]arc.Arc[string], LanguageRegistrations) !ExtensionLanguagesUpdateOutcome = missing_update_languages
}

pub fn (mut proxy LanguageProxy) drop() { proxy.lifetime.drop() }

fn missing_update_languages(_ &[]string, _ &[]arc.Arc[string], registrations LanguageRegistrations) !ExtensionLanguagesUpdateOutcome {
	mut consumed_registrations := registrations
	consumed_registrations.drop()
	return error('extension update_languages service is not connected')
}

pub struct LanguageServerProxy implements Owned, Drop {
pub:
	lifetime                      arc.Arc[string] = arc.new('')
	register_language_server      fn (arc.Arc[Extension], string, string) ! = missing_register_language_server
	remove_language_server        fn (&string, &string, mut App) !          = missing_remove_language_server
	update_language_server_status fn (?u64, string, BinaryStatus) !         = missing_update_language_server_status
}

pub fn (mut proxy LanguageServerProxy) drop() { proxy.lifetime.drop() }

fn missing_register_language_server(extension arc.Arc[Extension], language_server_id string, language string) ! {
	mut consumed_extension := extension
	consumed_extension.drop()
	drop_owned(language_server_id)
	drop_owned(language)
	return error('extension register_language_server service is not connected')
}

fn missing_remove_language_server(_ &string, _ &string, mut _ App) ! {
	return error('extension remove_language_server service is not connected')
}

fn missing_update_language_server_status(_ ?u64, language_server_id string, status BinaryStatus) ! {
	drop_owned(language_server_id)
	drop_owned(status)
	return error('extension update_language_server_status service is not connected')
}

pub struct SnippetProxy implements Owned, Drop {
pub:
	lifetime         arc.Arc[string]         = arc.new('')
	register_snippet fn (&string, &string) ! = missing_register_snippet
}

pub fn (mut proxy SnippetProxy) drop() { proxy.lifetime.drop() }

fn missing_register_snippet(_ &string, _ &string) ! {
	return error('extension register_snippet service is not connected')
}

pub struct ContextServerProxy implements Owned, Drop {
pub:
	lifetime                  arc.Arc[string] = arc.new('')
	register_context_server   fn (arc.Arc[Extension], arc.Arc[string], mut App) ! = missing_register_context_server
	unregister_context_server fn (arc.Arc[string], mut App) !                     = missing_unregister_context_server
}

pub fn (mut proxy ContextServerProxy) drop() { proxy.lifetime.drop() }

fn missing_register_context_server(extension arc.Arc[Extension], server_id arc.Arc[string], mut _ App) ! {
	mut consumed_extension := extension
	consumed_extension.drop()
	mut consumed_server_id := server_id
	consumed_server_id.drop()
	return error('extension register_context_server service is not connected')
}

fn missing_unregister_context_server(server_id arc.Arc[string], mut _ App) ! {
	mut consumed_server_id := server_id
	consumed_server_id.drop()
	return error('extension unregister_context_server service is not connected')
}

pub struct DebugAdapterProviderProxy implements Owned, Drop {
pub:
	lifetime                 arc.Arc[string] = arc.new('')
	register_debug_adapter   fn (arc.Arc[Extension], arc.Arc[string], &string) ! = missing_register_debug_adapter
	register_debug_locator   fn (arc.Arc[Extension], arc.Arc[string]) !          = missing_register_debug_locator
	unregister_debug_adapter fn (arc.Arc[string]) ! = missing_unregister_debug_adapter
	unregister_debug_locator fn (arc.Arc[string]) ! = missing_unregister_debug_locator
}

pub fn (mut proxy DebugAdapterProviderProxy) drop() { proxy.lifetime.drop() }

fn missing_register_debug_adapter(extension arc.Arc[Extension], debug_adapter_name arc.Arc[string], _ &string) ! {
	mut consumed_extension := extension
	consumed_extension.drop()
	mut consumed_debug_adapter_name := debug_adapter_name
	consumed_debug_adapter_name.drop()
	return error('extension register_debug_adapter service is not connected')
}

fn missing_register_debug_locator(extension arc.Arc[Extension], locator_name arc.Arc[string]) ! {
	mut consumed_extension := extension
	consumed_extension.drop()
	mut consumed_locator_name := locator_name
	consumed_locator_name.drop()
	return error('extension register_debug_locator service is not connected')
}

fn missing_unregister_debug_adapter(debug_adapter_name arc.Arc[string]) ! {
	mut consumed_debug_adapter_name := debug_adapter_name
	consumed_debug_adapter_name.drop()
	return error('extension unregister_debug_adapter service is not connected')
}

fn missing_unregister_debug_locator(locator_name arc.Arc[string]) ! {
	mut consumed_locator_name := locator_name
	consumed_locator_name.drop()
	return error('extension unregister_debug_locator service is not connected')
}

pub struct LanguageModelProviderProxy implements Owned, Drop {
pub:
	lifetime                           arc.Arc[string] = arc.new('')
	register_language_model_provider   fn (arc.Arc[string], LanguageModelProviderRegistration, mut App) ! = missing_register_language_model_provider
	unregister_language_model_provider fn (arc.Arc[string], mut App) ! = missing_unregister_language_model_provider
}

pub fn (mut proxy LanguageModelProviderProxy) drop() { proxy.lifetime.drop() }

fn missing_register_language_model_provider(provider_id arc.Arc[string], register_fn LanguageModelProviderRegistration, mut _ App) ! {
	mut consumed_provider_id := provider_id
	consumed_provider_id.drop()
	mut consumed_register_fn := register_fn
	consumed_register_fn.drop()
	return error('extension register_language_model_provider service is not connected')
}

fn missing_unregister_language_model_provider(provider_id arc.Arc[string], mut _ App) ! {
	mut consumed_provider_id := provider_id
	consumed_provider_id.drop()
	return error('extension unregister_language_model_provider service is not connected')
}
