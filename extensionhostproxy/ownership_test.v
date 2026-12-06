// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhostproxy

import sync.arc

fn completed() ! {}

fn replace_during_callback(mut app App) ! {
	proxy := global(&app)!
	proxy.register_theme_proxy(ThemeProxy{ set_extensions_loaded: completed })
	app.notifications++
}

fn dropped_global_proxy() arc.Weak[string] {
	mut app := App{}
	host := default_global(mut app)
	lifetime := arc.new('old'.to_owned())
	weak := lifetime.downgrade()
	host.register_theme_proxy(ThemeProxy{ lifetime: lifetime, set_extensions_loaded: completed })
	alias := global(&app) or { panic(err) }
	alias.set_extensions_loaded() or { panic(err) }
	return weak
}

fn test_globals_replacement_and_final_owner_release() {
	mut app := App{}
	global(&app) or { assert err.msg().contains('not been initialized') }
	host := default_global(mut app)
	alias := default_global(mut app)
	old := arc.new('old'.to_owned())
	weak := old.downgrade()
	host.register_theme_proxy(ThemeProxy{ lifetime: old, set_extensions_loaded: completed })
	alias.set_extensions_loaded() or { panic(err) }
	mut held := weak.upgrade() or { panic('proxy released too early') }
	held.drop()
	alias.register_theme_proxy(ThemeProxy{})
	assert weak.upgrade() == none
	host.set_extensions_loaded() or { assert err.msg().contains('not connected') }
	expired := dropped_global_proxy()
	assert expired.upgrade() == none
}

fn test_callbacks_execute_after_releasing_registration_lock() {
	mut app := App{}
	host := default_global(mut app)
	old := arc.new('replace'.to_owned())
	weak := old.downgrade()
	host.register_theme_proxy(ThemeProxy{ lifetime: old, reload_current_theme: replace_during_callback })
	host.reload_current_theme(mut app) or { panic(err) }
	assert app.notifications == 1
	assert weak.upgrade() == none
	host.set_extensions_loaded() or { panic(err) }
}

fn absent_grammar_inputs() arc.Weak[string] {
	host := new_proxy()
	name := arc.new('grammar'.to_owned())
	weak := name.downgrade()
	host.register_grammars(grammar_registrations([GrammarRegistration{ name: name, path: '/grammar'.to_owned() }])) or { panic(err) }
	return weak
}

fn test_absent_proxy_drops_consumed_registration_values() {
	weak := absent_grammar_inputs()
	assert weak.upgrade() == none
}
