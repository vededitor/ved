module languagesinit

import sync.arc

const update_count = arc.new_atomic(0)
const cancel_count = arc.new_atomic(0)
const manifest_count = arc.new_atomic(0)

fn fixture_host() arc.Arc[Host] {
	return arc.new(Host{
		config:             fn (name &string, _ bool) !LanguageConfig {
			return LanguageConfig{ name: name.clone(), grammar: 'grammar'.to_owned(), matcher: 'matcher'.to_owned() }
		}
		queries:            fn (name &string) !map[string]string {
			return {
				'highlights': name.clone()
			}
		}
		semantic_rules:     fn (name &string) !string { return name.clone() + '-rules' }
		native_grammars:    fn () ! {}
		subscribe:          fn () !Subscription {
			return Subscription{ id: 1, cancel: fn (_ u64) { cancel_count.add(1) } }
		}
		initial_settings:   fn () !string { return 'initial'.to_owned() }
		extension_settings: fn (_ &string) ! { update_count.add(1) }
		manifest_provider:  fn (_ &string) ! { manifest_count.add(1) }
	})
}

fn test_registration_catalog_and_shared_adapters() {
	mut registry := LanguageRegistry{ id: 10 }
	mut app := App{}
	fs := arc.new(Service{ name: 'filesystem' })
	node := arc.new(Service{ name: 'node' })
	init(mut registry, fs, node, fixture_host(), false, mut app) or { panic(err) }
	assert registry.registrations.len == 23
	assert registry.available_adapters.len == 5
	assert registry.adapters['python'].len == 6
	assert registry.adapters['javascript'].len == 2
	assert registry.adapters['JavaScript'].len == 2
	assert registry.adapters['diff'].len == 0
	assert app.semantic_token_rules.len == 4
	assert app.semantic_token_rules['cpp'] == 'cpp-rules'
	assert app.manifest_providers == ['CargoManifestProvider', 'PyprojectTomlManifestProvider']
	c_adapters := registry.adapters['c'] or { panic('c') }
	cpp_adapters := registry.adapters['cpp'] or { panic('cpp') }
	assert arc.ptr_eq(&c_adapters[0], &cpp_adapters[0])
	js := registry.adapters['javascript'] or { panic('js') }
	ts := registry.adapters['typescript'] or { panic('ts') }
	assert arc.ptr_eq(&js[0], &ts[0]) && arc.ptr_eq(&js[1], &ts[1])
}

fn test_deferred_loader_clones_capture_owners() {
	mut registry := LanguageRegistry{ id: 11 }
	mut app := App{}
	init(mut registry, arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }), fixture_host(), true, mut app) or { panic(err) }
	loader := registry.registrations[13].loader.clone()
	first := loader.get().load() or { panic(err) }
	second := loader.get().load() or { panic(err) }
	assert first.config.name == 'python'
	assert first.queries['highlights'] == 'python'
	assert (first.manifest_name or { panic('manifest') }) == 'pyproject.toml'
	a := first.context() or { panic('context') }
	b := second.context() or { panic('context') }
	assert arc.ptr_eq(&a, &b)
	assert loader.get().config.name == 'python'
}

fn test_settings_observer_only_writes_changed_snapshots() {
	update_count.store(0)
	mut registry := LanguageRegistry{ id: 12 }
	mut app := App{}
	init(mut registry, arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }), fixture_host(), false, mut app) or { panic(err) }
	app.subscriptions[0].on_change('initial')
	assert update_count.load() == 0
	app.subscriptions[0].on_change('changed')
	app.subscriptions[0].on_change('changed')
	assert update_count.load() == 1
	app.subscriptions[0].on_change('next')
	assert update_count.load() == 2
}

fn scoped_subscription() {
	mut registry := LanguageRegistry{ id: 13 }
	mut app := App{}
	init(mut registry, arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }), fixture_host(), false, mut app) or { panic(err) }
}

fn test_subscription_cancelled_on_owner_drop() {
	cancel_count.store(0)
	scoped_subscription()
	assert cancel_count.load() == 1
}

fn test_missing_adapter_is_explicit() {
	host := Host{}
	name := 'rust'
	load_config(&host, &name, false) or {
		assert err.msg().contains('adapter unavailable')
		return
	}
	assert false
}
