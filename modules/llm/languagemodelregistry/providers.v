// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelregistry

import sync.arc

pub fn (mut registry LanguageModelRegistry) set_should_use_fallback(value bool) {
	registry.should_use_fallback = value
}

fn (mut registry LanguageModelRegistry) emit(kind EventKind, id string) {
	registry.events << Event{ kind: kind, provider_id: id }
}

pub fn (mut registry LanguageModelRegistry) register_provider(provider arc.Arc[LanguageModelProvider], mut runtime Runtime) {
	register_provider_owned(mut registry, provider, mut runtime)
}

fn register_provider_owned(mut registry LanguageModelRegistry, provider arc.Arc[LanguageModelProvider], mut runtime Runtime) {
	id := provider.get().id.clone()
	runtime.subscribe_provider(provider.clone(), ProviderObserver{ registry: registry.lifetime.downgrade(), provider_id: id.clone() })
	mut same := false
	if id in registry.provider_map {
		existing := registry.provider_map[id].clone()
		same = arc.ptr_eq(&existing, &provider)
	}
	if !same { registry.authentication_tasks.delete(id.clone()) }
	registry.provider_map[id.clone()] = provider
	registry.emit(.added_provider, id)
}

pub fn (mut registry LanguageModelRegistry) provider_state_changed(observer &ProviderObserver) {
	apply_provider_state_change(mut registry, observer)
}

fn apply_provider_state_change(mut registry LanguageModelRegistry, observer &ProviderObserver) {
	owner := observer.registry.upgrade() or { return }
	if arc.ptr_eq(&owner, &registry.lifetime) {
		registry.emit(.provider_state_changed, observer.provider_id.clone())
	}
}

pub fn (mut registry LanguageModelRegistry) unregister_provider(id string) {
	if id !in registry.provider_map { return }
	registry.provider_map.delete(id.clone())
	registry.authentication_tasks.delete(id.clone())
	registry.emit(.removed_provider, id)
}

pub fn (registry &LanguageModelRegistry) providers() []arc.Arc[LanguageModelProvider] {
	mut result := []arc.Arc[LanguageModelProvider]{}
	if zed_cloud_provider_id in registry.provider_map {
		result << registry.provider_map[zed_cloud_provider_id].clone()
	}
	mut ids := registry.provider_map.keys()
	ids.sort()
	for id in ids { if id != zed_cloud_provider_id { result << registry.provider_map[id].clone() } }
	return result
}

pub fn (registry &LanguageModelRegistry) visible_providers() []arc.Arc[LanguageModelProvider] {
	return visible_provider_owners(registry)
}

fn visible_provider_owners(registry &LanguageModelRegistry) []arc.Arc[LanguageModelProvider] {
	mut providers := registry.providers()
	mut result := []arc.Arc[LanguageModelProvider]{}
	for providers.len > 0 {
		provider := providers.pop_left()
		if registry.should_hide_provider(&provider.get().id) { continue }
		result << provider
	}
	return result
}

pub fn (mut registry LanguageModelRegistry) set_builtin_provider_hiding_fn(hiding_fn BuiltinProviderHidingFn) {
	registry.hiding_functions = [hiding_fn]
}

pub fn (mut registry LanguageModelRegistry) extension_installed(id string) {
	if id in registry.installed_extension_ids { return }
	registry.installed_extension_ids[id] = true
	registry.emit(.providers_changed, '')
	registry.notifications++
}

pub fn (mut registry LanguageModelRegistry) extension_uninstalled(id &string) {
	if *id !in registry.installed_extension_ids { return }
	registry.installed_extension_ids.delete(id.clone())
	registry.emit(.providers_changed, '')
	registry.notifications++
}

pub fn (mut registry LanguageModelRegistry) sync_installed_llm_extensions(ids []string) {
	mut updated := map[string]bool{}
	for id in ids { updated[id.clone()] = true }
	if updated == registry.installed_extension_ids { return }
	registry.installed_extension_ids = updated
	registry.emit(.providers_changed, '')
	registry.notifications++
}

pub fn (registry &LanguageModelRegistry) should_hide_provider(id &string) bool {
	if registry.hiding_functions.len == 0 { return false }
	if extension := registry.hiding_functions[0](id) {
		return extension in registry.installed_extension_ids
	}
	return false
}

pub fn (registry &LanguageModelRegistry) configuration_error(model ?LanguageModel, runtime &Runtime) ?ConfigurationError {
	return configuration_error_owned(registry, model, runtime)
}

fn configuration_error_owned(registry &LanguageModelRegistry, model ?LanguageModel, runtime &Runtime) ?ConfigurationError {
	value := model or {
		return ConfigurationError{
			kind: if registry.has_authenticated_provider(runtime) {
				.model_not_found
			} else {
				.no_provider
			}
		}
	}
	provider := registry.provider(&value.provider_id) or { return ConfigurationError{ kind: .model_not_found } }
	if !runtime.is_authenticated(provider.get()) {
		return ConfigurationError{ kind: .provider_not_authenticated, providers: [provider] }
	}
	return none
}

pub fn (registry &LanguageModelRegistry) has_authenticated_provider(runtime &Runtime) bool {
	for id in registry.provider_map.keys() {
		if runtime.is_authenticated(registry.provider_map[id].get()) { return true }
	}
	return false
}

pub fn (registry &LanguageModelRegistry) available_models(runtime &Runtime) []LanguageModel {
	return available_model_owners(registry, runtime)
}

fn available_model_owners(registry &LanguageModelRegistry, runtime &Runtime) []LanguageModel {
	mut ids := registry.provider_map.keys()
	ids.sort()
	mut models := []LanguageModel{}
	for id in ids {
		provider := registry.provider_map[id].clone()
		if !runtime.is_authenticated(provider.get()) { continue }
		mut provided := runtime.provided_models(provider.get())
		for provided.len > 0 { models << provided.pop_left() }
	}
	return models
}

pub fn (registry &LanguageModelRegistry) provider(id &string) ?arc.Arc[LanguageModelProvider] {
	if *id in registry.provider_map { return registry.provider_map[*id].clone() }
	return none
}

pub fn (registry &LanguageModelRegistry) provider_for_model(model &LanguageModel) !arc.Arc[LanguageModelProvider] {
	return registry.provider(&model.provider_id) or { return ModelUnavailableError{ provider_id: model.provider_id.clone(), model_id: model.id.clone() } }
}

pub fn (mut registry LanguageModelRegistry) authenticate_providers(mut runtime Runtime) {
	registry.authenticate_providers_with_retry(false, mut runtime)
}

pub fn (mut registry LanguageModelRegistry) retry_authentication(mut runtime Runtime) {
	registry.authenticate_providers_with_retry(true, mut runtime)
}

pub fn (mut registry LanguageModelRegistry) authenticate_providers_with_retry(retry bool, mut runtime Runtime) {
	authenticate_provider_owners(mut registry, retry, mut runtime)
}

fn authenticate_provider_owners(mut registry LanguageModelRegistry, retry bool, mut runtime Runtime) {
	mut providers := registry.visible_providers()
	for providers.len > 0 {
		provider := providers.pop_left()
		id := provider.get().id.clone()
		if id in registry.authentication_tasks {
			if !retry {
				registry.refresh_requests << RefreshRequest{ provider: provider, registry: registry.lifetime.downgrade() }
				continue
			}
			if !registry.authentication_tasks[id].get().ready.load() { continue }
		}
		if retry && runtime.is_authenticated(provider.get()) { continue }
		state := arc.new(AuthenticationState{ ready: arc.new_atomic(false) })
		task := state.downgrade()
		registry.authentication_tasks[id.clone()] = state
		registry.authentication_requests << AuthenticationRequest{ provider: provider, registry: registry.lifetime.downgrade(), task: task }
	}
}

pub fn (mut registry LanguageModelRegistry) run_deferred_refreshes(mut runtime Runtime) {
	run_deferred_refresh_owners(mut registry, mut runtime)
}

fn run_deferred_refresh_owners(mut registry LanguageModelRegistry, mut runtime Runtime) {
	for registry.refresh_requests.len > 0 {
		request := registry.refresh_requests.pop_left()
		owner := request.registry.upgrade() or { continue }
		if !arc.ptr_eq(&owner, &registry.lifetime) { continue }
		id := request.provider.get().id.clone()
		registered := registry.provider(&id) or { continue }
		if arc.ptr_eq(&registered, &request.provider) {
			runtime.refresh_models(request.provider.get())
		}
	}
}

pub fn (mut registry LanguageModelRegistry) take_authentication_request() ?AuthenticationRequest {
	if registry.authentication_requests.len == 0 { return none }
	return registry.authentication_requests.pop_left()
}

pub fn (mut registry LanguageModelRegistry) complete_authentication(request AuthenticationRequest, outcome AuthenticationOutcome, mut runtime Runtime) {
	complete_authentication_owned(mut registry, request, outcome, mut runtime)
}

fn complete_authentication_owned(mut registry LanguageModelRegistry, request AuthenticationRequest, outcome AuthenticationOutcome, mut runtime Runtime) {
	state := request.task.upgrade() or { return }
	owner := request.registry.upgrade() or { return }
	if !arc.ptr_eq(&owner, &registry.lifetime) { return }
	if outcome.kind == .other && request.provider.get().id !in ['lmstudio', 'ollama', 'copilot_chat'] {
		message := 'Failed to authenticate provider: ${request.provider.get().name}: ${outcome.message}'
		runtime.log_error(&message)
	}
	registry.refresh_fallback_model(runtime)
	state.get().ready.store(true)
}

pub fn (mut registry LanguageModelRegistry) run_authentication(request AuthenticationRequest, mut runtime Runtime) {
	run_authentication_owned(mut registry, request, mut runtime)
}

fn run_authentication_owned(mut registry LanguageModelRegistry, request AuthenticationRequest, mut runtime Runtime) {
	state := request.task.upgrade() or { return }
	owner := request.registry.upgrade() or { return }
	drop_owned(state)
	drop_owned(owner)
	outcome := runtime.authenticate(request.provider.get())
	registry.complete_authentication(request, outcome, mut runtime)
}
