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
		subscribe:          fn (_ &LanguageRegistry) !Subscription {
			return Subscription{ id: 1, cancel: fn (_ u64) { cancel_count.add(1) } }
		}
		initial_settings:   fn (_ &LanguageRegistry) !string { return 'initial'.to_owned() }
		extension_settings: fn (_ &string) ! { update_count.add(1) }
		manifest_provider:  fn (_ &string) ! { manifest_count.add(1) }
	})
}

fn test_registration_catalog_and_shared_adapters() {
	registry := new_registry(10)
	mut app := App{}
	fs := arc.new(Service{ name: 'filesystem' })
	node := arc.new(Service{ name: 'node' })
	init(registry.clone(), fs, node, fixture_host(), false, mut app) or { panic(err) }
	assert registry.registrations().len == 24
	assert registry.available_adapter_names() == ['tailwindcss-language-server', 'tailwindcss-intellisense-css', 'eslint', 'vtsls', 'typescript-language-server']
	assert named_adapters(&registry, 'python').len == 6
	assert named_adapters(&registry, 'javascript').len == 2
	assert named_adapters(&registry, 'JavaScript').len == 2
	assert named_adapters(&registry, 'diff').len == 0
	assert app.semantic_token_rules.len == 4
	assert app.semantic_token_rules['cpp'] == 'cpp-rules'
	assert app.manifest_providers == ['CargoManifestProvider', 'PyprojectTomlManifestProvider']
	c_adapters := named_adapters(&registry, 'c')
	cpp_adapters := named_adapters(&registry, 'cpp')
	assert arc.ptr_eq(&c_adapters[0], &cpp_adapters[0])
	js := named_adapters(&registry, 'javascript')
	ts := named_adapters(&registry, 'typescript')
	assert arc.ptr_eq(&js[0], &ts[0]) && arc.ptr_eq(&js[1], &ts[1])
	json := named_adapters(&registry, 'json')
	json_registry := json[0].get().registry() or { panic('json registry') }
	observer_registry := app.subscriptions[0].registry()
	assert arc.ptr_eq(&registry.owner, &json_registry.owner)
	assert arc.ptr_eq(&registry.owner, &observer_registry.owner)
}

fn named_adapters(registry &LanguageRegistry, name string) []arc.Arc[Provider] {
	return registry.adapters_for(&name)
}

fn test_deferred_loader_clones_capture_owners() {
	registry := new_registry(11)
	mut app := App{}
	init(registry.clone(), arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }), fixture_host(), true, mut app) or { panic(err) }
	registrations := registry.registrations()
	loader := registrations[13].loader.clone()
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
	registry := new_registry(12)
	mut app := App{}
	init(registry, arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }), fixture_host(), false, mut app) or { panic(err) }
	app.subscriptions[0].on_change('initial')
	assert update_count.load() == 0
	app.subscriptions[0].on_change('changed')
	app.subscriptions[0].on_change('changed')
	assert update_count.load() == 1
	app.subscriptions[0].on_change('next')
	assert update_count.load() == 2
}

fn scoped_subscription() {
	registry := new_registry(13)
	mut app := App{}
	init(registry, arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }), fixture_host(), false, mut app) or { panic(err) }
}

fn test_subscription_cancelled_on_owner_drop() {
	cancel_count.store(0)
	scoped_subscription()
	assert cancel_count.load() == 1
}

fn test_v_is_a_native_language() {
	registry := new_registry(14)
	mut app := App{}
	init(registry.clone(), arc.new(Service{ name: 'fs' }), arc.new(Service{ name: 'node' }),
		fixture_host(), false, mut app) or { panic(err) }
	registrations := registry.registrations()
	v_languages := registrations.filter(it.name == 'V')
	assert v_languages.len == 1
	assert (v_languages[0].grammar or { '' }) == 'v'
	v_name := 'V'
	assert registry.adapters_for(&v_name).len == 1
	loaded := v_languages[0].loader.get().load() or { panic(err) }
	assert loaded.config.name == 'V'
	assert loaded.queries.len == 8
	assert loaded.queries['highlights'].contains('(function_declaration')
	assert loaded.queries['indents'].len > 0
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

struct RetainedRegistryOwners {
	json arc.Arc[Provider]
	observer SettingsObserver
	weak arc.Weak[RegistryState]
}

fn retain_registry_owners() RetainedRegistryOwners {
	registry := new_registry(42)
	mut app := App{}
	register_language(&registry, LanguageInfo{name: 'before'}, fixture_host(), false, mut app) or { panic(err) }
	node := arc.new(Service{name: 'node'})
	fs := arc.new(Service{name: 'fs'})
	return RetainedRegistryOwners{
		json: provider('json', &node, &fs, &registry)
		observer: SettingsObserver{native: Subscription{id: 42}, registry_owner: registry.clone(), host: fixture_host(), previous: 'initial'}
		weak: registry.owner.downgrade()
	}
}

fn verify_retained_registry() arc.Weak[RegistryState] {
	owners := retain_registry_owners()
	json_registry := owners.json.get().registry() or { panic('json registry') }
	observer_registry := owners.observer.registry()
	assert json_registry.id() == 42
	assert observer_registry.registrations().len == 1
	assert arc.ptr_eq(&json_registry.owner, &observer_registry.owner)
	mut app := App{}
	register_language(&observer_registry, LanguageInfo{name: 'after'}, fixture_host(), false, mut app) or { panic(err) }
	registrations := json_registry.registrations()
	assert registrations.len == 2
	assert registrations[1].name == 'after'
	upgraded := owners.weak.upgrade() or { panic('live registry expired') }
	assert upgraded.get().id == 42
	return owners.weak.clone()
}

fn test_json_and_observer_retain_one_live_registry_allocation() {
	weak := verify_retained_registry()
	assert weak.upgrade() == none
}

fn test_initial_settings_failure_cancels_created_subscription() {
	cancel_count.store(0)
	registry := new_registry(99)
	mut app := App{}
	host := arc.new(Host{
		config: fn (name &string, _ bool) !LanguageConfig { return LanguageConfig{name: name.clone()} }
		semantic_rules: fn (name &string) !string { return name.clone() }
		subscribe: fn (registry &LanguageRegistry) !Subscription {
			assert registry.id() == 99
			return Subscription{id: 99, cancel: fn (_ u64) { cancel_count.add(1) }}
		}
		initial_settings: fn (registry &LanguageRegistry) !string {
			assert registry.registrations().len == 24
			return error('initial settings unavailable')
		}
	})
	init(registry, arc.new(Service{name: 'fs'}), arc.new(Service{name: 'node'}), host, false, mut app) or {
		assert err.msg() == 'initial settings unavailable'
		assert cancel_count.load() == 1
		assert app.subscriptions.len == 0
		return
	}
	assert false
}
