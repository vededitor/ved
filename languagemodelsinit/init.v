// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelsinit

import sync.arc

pub struct HttpClient {
pub:
	identity u64
}

pub struct CredentialsProvider {
pub:
	identity u64
}

pub struct UserStore {
pub:
	identity u64
}

pub struct Client {
pub:
	http        arc.Arc[HttpClient]
	credentials arc.Arc[CredentialsProvider]
}

// The native registry owns this token; observers keep only Weak references.
pub struct RegistryLifetime {
pub:
	identity u64
}

pub struct Settings implements IClone {
pub:
	disable_ai           ?bool
	openai_compatible    []string
	anthropic_compatible []string
}

pub struct Extension implements IClone {
pub:
	id                           string
	has_language_model_providers bool
}

pub enum ExtensionEventKind {
	installed
	uninstalled
	updated
	other
}

pub struct ExtensionEvent {
pub:
	kind ExtensionEventKind
	id   string
}

pub enum CompatibleProviderKind {
	open_ai
	anthropic
}

pub struct CompatibleProviders {
pub:
	providers map[string]CompatibleProviderKind
}

pub enum ProviderKind {
	cloud
	anthropic
	open_ai
	ollama
	lmstudio
	llama_cpp
	deepseek
	google
	mistral
	bedrock
	open_router
	vercel_ai_gateway
	x_ai
	x_ai_subscribed
	opencode
	copilot_chat
	openai_subscribed
	openai_compatible
	anthropic_compatible
}

// Constructor requests transfer shared owners to the native provider factory.
// The factory resolves built-in provider IDs; custom IDs are supplied unchanged.
pub struct ProviderRequest {
pub:
	kind        ProviderKind
	id          string
	client      ?arc.Arc[Client]
	http        ?arc.Arc[HttpClient]
	credentials ?arc.Arc[CredentialsProvider]
	user_store  ?arc.Arc[UserStore]
	use_global  bool
}

pub type CredentialsReadGate = fn (&Settings) bool

pub interface Runtime {
mut:
	set_credentials_read_gate(gate CredentialsReadGate)
	registry_owner() arc.Arc[RegistryLifetime]
	settings() Settings
	has_extension_store() bool
	installed_extensions() []Extension
	extension_manifest(id &string) ?Extension
	register_provider(provider ProviderRequest)
	unregister_provider(id string)
	extension_installed(id string)
	extension_uninstalled(id &string)
	sync_installed_llm_extensions(ids map[string]bool)
	subscribe_extensions(observer ExtensionObserver)
	observe_settings(observer SettingsObserver)
	warning(message string)
}

pub struct ExtensionObserver {
	registry arc.Weak[RegistryLifetime]
}

pub struct SettingsObserver {
	registry    arc.Weak[RegistryLifetime]
	client      arc.Arc[Client]
	credentials arc.Arc[CredentialsProvider]
mut:
	previous CompatibleProviders
}

pub fn ai_disabled(settings &Settings) bool {
	return settings.disable_ai or { false }
}

pub fn compatible_providers_from_settings(settings &Settings, mut runtime Runtime) CompatibleProviders {
	mut providers := map[string]CompatibleProviderKind{}
	for id in settings.openai_compatible { providers[id] = .open_ai }
	for id in settings.anthropic_compatible {
		// The registry has a single provider ID namespace, so a name can
		// only refer to one provider. OpenAI-compatible entries win
		// collisions because they predate Anthropic-compatible ones, so
		// existing configurations keep working.
		if id in providers {
			runtime.warning('ignoring `anthropic_compatible` provider `${id}`: an `openai_compatible` provider with the same name exists')
		} else {
			providers[id] = .anthropic
		}
	}
	return CompatibleProviders{ providers: providers }
}

pub fn register_compatible_providers(old &CompatibleProviders, next &CompatibleProviders,
	client &arc.Arc[Client], credentials &arc.Arc[CredentialsProvider], mut runtime Runtime) {
	for id, kind in old.providers {
		if new_kind := next.providers[id] {
			if new_kind == kind { continue }
		}
		runtime.unregister_provider(id.clone())
	}
	for id, kind in next.providers {
		if old_kind := old.providers[id] {
			if old_kind == kind { continue }
		}
		runtime.register_provider(ProviderRequest{
			kind:        if kind == .open_ai { .openai_compatible } else { .anthropic_compatible }
			id:          id.clone()
			http:        client.get().http.clone()
			credentials: credentials.clone()
		})
	}
}

pub fn register_language_model_providers(user_store arc.Arc[UserStore], client arc.Arc[Client],
	credentials arc.Arc[CredentialsProvider], mut runtime Runtime) {
	runtime.register_provider(ProviderRequest{ kind: .cloud, user_store: user_store, client: client.clone() })
	for kind in [ProviderKind.anthropic, .open_ai, .ollama, .lmstudio, .llama_cpp, .deepseek, .google,
		.mistral, .bedrock, .open_router, .vercel_ai_gateway, .x_ai, .x_ai_subscribed, .opencode] {
		runtime.register_provider(ProviderRequest{
			kind:        kind
			http:        client.get().http.clone()
			credentials: credentials.clone()
			use_global:  kind == .mistral
		})
	}
	runtime.register_provider(ProviderRequest{ kind: .copilot_chat })
	runtime.register_provider(ProviderRequest{
		kind:        .openai_subscribed
		http:        client.get().http.clone()
		credentials: credentials
	})
}

pub fn init(user_store arc.Arc[UserStore], client arc.Arc[Client], mut runtime Runtime) {
	runtime.set_credentials_read_gate(ai_disabled)
	credentials := client.get().credentials.clone()
	registry := runtime.registry_owner()
	register_language_model_providers(user_store, client.clone(), credentials.clone(), mut runtime)
	// Subscribe to extension store events to track LLM extension installations
	if runtime.has_extension_store() {
		runtime.subscribe_extensions(ExtensionObserver{ registry: registry.downgrade() })
		// Initialize with currently installed extensions
		extensions := runtime.installed_extensions()
		runtime.sync_installed_llm_extensions(extension_ids(&extensions))
	}
	settings := runtime.settings()
	compatible := compatible_providers_from_settings(&settings, mut runtime)
	empty := CompatibleProviders{}
	register_compatible_providers(&empty, &compatible, &client, &credentials, mut runtime)
	runtime.observe_settings(SettingsObserver{
		registry:    registry.downgrade()
		client:      client
		credentials: credentials
		previous:    compatible
	})
}

fn extension_ids(extensions &[]Extension) map[string]bool {
	mut ids := map[string]bool{}
	for i in 0 .. extensions.len {
		if (*extensions)[i].has_language_model_providers { ids[(*extensions)[i].id] = true }
	}
	return ids
}

// The host delivers these callbacks under the native registry's mutable UI
// borrow. A retained weak token both checks liveness and identifies that registry.
pub fn (observer &ExtensionObserver) on_event(event &ExtensionEvent, mut runtime Runtime) {
	mut guard := observer.registry.upgrade() or { return }
	defer { guard.drop() }
	mut current := runtime.registry_owner()
	defer { current.drop() }
	if !arc.ptr_eq(&guard, &current) { return }
	match event.kind {
		.installed {
			if manifest := runtime.extension_manifest(&event.id) {
				if manifest.has_language_model_providers {
					runtime.extension_installed(event.id.clone())
				}
			}
		}
		.uninstalled { runtime.extension_uninstalled(&event.id) }
		.updated {
			extensions := runtime.installed_extensions()
			runtime.sync_installed_llm_extensions(extension_ids(&extensions))
		}
		.other {}
	}
}

pub fn (mut observer SettingsObserver) on_settings_changed(mut runtime Runtime) {
	mut guard := observer.registry.upgrade() or { return }
	defer { guard.drop() }
	mut current := runtime.registry_owner()
	defer { current.drop() }
	if !arc.ptr_eq(&guard, &current) { return }
	settings := runtime.settings()
	next := compatible_providers_from_settings(&settings, mut runtime)
	if next.providers != observer.previous.providers {
		register_compatible_providers(&observer.previous, &next, &observer.client,
			&observer.credentials, mut runtime)
		observer.previous = next
	}
}
