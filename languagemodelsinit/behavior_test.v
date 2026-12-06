// vtest vflags: -ownership
module languagemodelsinit

import sync.arc

struct TestRuntime {
mut:
	owner               arc.Arc[RegistryLifetime]
	config              Settings
	extensions          []Extension
	has_store           bool
	providers           []ProviderRequest
	removed             []string
	installed           []string
	uninstalled         []string
	synced              map[string]bool
	warnings            []string
	extension_observers []ExtensionObserver
	settings_observers  []SettingsObserver
	gate                CredentialsReadGate = ai_disabled
}

fn (mut host TestRuntime) set_credentials_read_gate(gate CredentialsReadGate) { host.gate = gate }

fn (mut host TestRuntime) registry_owner() arc.Arc[RegistryLifetime] { return host.owner.clone() }

fn (mut host TestRuntime) settings() Settings { return host.config.clone() }

fn (mut host TestRuntime) has_extension_store() bool { return host.has_store }

fn (mut host TestRuntime) installed_extensions() []Extension { return host.extensions.clone() }

fn (mut host TestRuntime) extension_manifest(id &string) ?Extension {
	for i in 0 .. host.extensions.len {
		if host.extensions[i].id == *id { return host.extensions[i].clone() }
	}
	return none
}

fn (mut host TestRuntime) register_provider(provider ProviderRequest) { host.providers << provider }

fn (mut host TestRuntime) unregister_provider(id string) { host.removed << id }

fn (mut host TestRuntime) extension_installed(id string) { host.installed << id }

fn (mut host TestRuntime) extension_uninstalled(id &string) { host.uninstalled << id.clone() }

fn (mut host TestRuntime) sync_installed_llm_extensions(ids map[string]bool) { host.synced = ids }

fn (mut host TestRuntime) subscribe_extensions(observer ExtensionObserver) {
	host.extension_observers << observer
}

fn (mut host TestRuntime) observe_settings(observer SettingsObserver) {
	host.settings_observers << observer
}

fn (mut host TestRuntime) warning(message string) { host.warnings << message }

fn client() arc.Arc[Client] {
	return arc.new(Client{ http: arc.new(HttpClient{ identity: 11 }), credentials: arc.new(CredentialsProvider{ identity: 22 }) })
}

fn runtime() TestRuntime { return TestRuntime{ owner: arc.new(RegistryLifetime{ identity: 1 }) } }

fn test_gate_and_compatible_collision_policy() {
	assert !ai_disabled(&Settings{})
	assert !ai_disabled(&Settings{ disable_ai: false })
	assert ai_disabled(&Settings{ disable_ai: true })
	mut host := runtime()
	settings := Settings{ openai_compatible: ['shared', 'open'], anthropic_compatible: [
		'shared',
		'anthropic',
	] }
	providers := compatible_providers_from_settings(&settings, mut host)
	assert providers.providers == {
		'shared':    CompatibleProviderKind.open_ai
		'open':      .open_ai
		'anthropic': .anthropic
	}
	assert host.warnings.len == 1 && host.warnings[0].contains('same name exists')
	assert settings.openai_compatible == ['shared', 'open']
}

fn test_compatible_kind_changes_remove_then_register_and_unchanged_noop() {
	mut host := runtime()
	connection := client()
	credentials := connection.get().credentials.clone()
	old := CompatibleProviders{ providers: {
		'same': CompatibleProviderKind.open_ai
		'gone': .anthropic
	} }
	next := CompatibleProviders{ providers: {
		'same': CompatibleProviderKind.anthropic
		'new':  .open_ai
	} }
	register_compatible_providers(&old, &next, &connection, &credentials, mut host)
	assert host.removed.len == 2 && 'same' in host.removed && 'gone' in host.removed
	assert host.providers.len == 2
	for i in 0 .. host.providers.len {
		request := &host.providers[i]
		assert request.kind == if request.id == 'same' {
			ProviderKind.anthropic_compatible
		} else {
			ProviderKind.openai_compatible
		}
	}
	register_compatible_providers(&next, &next, &connection, &credentials, mut host)
	assert host.providers.len == 2 && host.removed.len == 2
}

fn test_initialization_order_owners_and_extension_filter() {
	mut host := runtime()
	host.has_store = true
	host.extensions = [Extension{'llm', true}, Extension{'language', false}]
	host.config = Settings{ openai_compatible: ['custom'] }
	connection := client()
	init(arc.new(UserStore{ identity: 33 }), connection.clone(), mut host)
	assert host.providers.len == 18
	assert host.providers[0].kind == .cloud
	assert host.providers[8].kind == .mistral && host.providers[8].use_global
	assert host.providers[15].kind == .copilot_chat
	assert host.providers[16].kind == .openai_subscribed
	assert host.providers[17].kind == .openai_compatible
	cloud := (host.providers[0].client?).clone()
	assert arc.ptr_eq(&cloud, &connection)
	assert host.synced == {
		'llm': true
	}
	assert host.extension_observers.len == 1 && host.settings_observers.len == 1
	assert (host.gate)(&Settings{ disable_ai: true })
}

fn test_extension_events_filter_and_registry_identity() {
	mut host := runtime()
	host.extensions = [Extension{'llm', true}, Extension{'other', false}]
	observer := ExtensionObserver{ registry: host.owner.downgrade() }
	observer.on_event(&ExtensionEvent{.installed, 'llm'}, mut host)
	observer.on_event(&ExtensionEvent{.installed, 'other'}, mut host)
	observer.on_event(&ExtensionEvent{.installed, 'missing'}, mut host)
	assert host.installed == ['llm']
	observer.on_event(&ExtensionEvent{.uninstalled, 'llm'}, mut host)
	assert host.uninstalled == ['llm']
	observer.on_event(&ExtensionEvent{.updated, ''}, mut host)
	assert host.synced == {
		'llm': true
	}
	assert host.owner.strong_count() == 1
	mut unrelated := runtime()
	observer.on_event(&ExtensionEvent{.uninstalled, 'wrong'}, mut unrelated)
	assert unrelated.uninstalled.len == 0
}

fn test_settings_observer_diff_and_weak_expiry() {
	mut host := runtime()
	connection := client()
	mut observer := SettingsObserver{ registry: host.owner.downgrade(), client: connection.clone(), credentials: connection.get().credentials.clone() }
	host.config = Settings{ anthropic_compatible: ['new'] }
	observer.on_settings_changed(mut host)
	assert host.providers.len == 1
	observer.on_settings_changed(mut host)
	assert host.providers.len == 1
	host.config = Settings{}
	observer.on_settings_changed(mut host)
	assert host.removed == ['new']
	assert host.owner.strong_count() == 1
	old := host.owner.downgrade()
	host.owner = arc.new(RegistryLifetime{ identity: 2 })
	assert old.upgrade() == none
	host.config = Settings{ anthropic_compatible: ['ignored'] }
	observer.on_settings_changed(mut host)
	assert host.providers.len == 1
}
