module languagemodelregistry

import sync.arc

#include "@VMODROOT/modules/llm/languagemodelregistry/fixture.h"

fn C.lmr_record_release(u64)
fn C.lmr_release_count(u64) int

fn record_native_release(id u64) { C.lmr_record_release(id) }

struct TestRuntime {
mut:
	authenticated map[u64]bool
	catalogs      map[u64][]LanguageModel
	defaults      map[u64]string
	fast          map[u64]string
	recommended   map[u64][]LanguageModel
	outcomes      map[u64]AuthenticateErrorKind
	auth_calls    []u64
	refresh_calls []u64
	logs          []string
	observers     []ProviderObserver
	simulate      bool
}

fn (runtime &TestRuntime) is_authenticated(provider &LanguageModelProvider) bool {
	return runtime.authenticated[provider.native_id]
}

fn (runtime &TestRuntime) provided_models(provider &LanguageModelProvider) []LanguageModel {
	return runtime.catalogs[provider.native_id].clone()
}

fn (runtime &TestRuntime) provider_default_model(provider &LanguageModelProvider) ?LanguageModel {
	if provider.native_id in runtime.defaults {
		return fixture_model(provider.id.clone(), runtime.defaults[provider.native_id].clone())
	}
	return none
}

fn (runtime &TestRuntime) recommended_models(provider &LanguageModelProvider) []LanguageModel {
	return runtime.recommended[provider.native_id].clone()
}

fn (runtime &TestRuntime) provider_default_fast_model(provider &LanguageModelProvider) ?LanguageModel {
	if provider.native_id in runtime.fast {
		return fixture_model(provider.id.clone(), runtime.fast[provider.native_id].clone())
	}
	return none
}

fn (runtime &TestRuntime) debug_simulate_no_provider() bool { return runtime.simulate }

fn (mut runtime TestRuntime) subscribe_provider(provider arc.Arc[LanguageModelProvider], observer ProviderObserver) {
	drop_owned(provider)
	runtime.observers << observer
}

fn (mut runtime TestRuntime) authenticate(provider &LanguageModelProvider) AuthenticationOutcome {
	runtime.auth_calls << provider.native_id
	kind := runtime.outcomes[provider.native_id]
	if kind == .none { runtime.authenticated[provider.native_id] = true }
	return AuthenticationOutcome{ kind: kind, message: 'native error' }
}

fn (mut runtime TestRuntime) refresh_models(provider &LanguageModelProvider) {
	runtime.refresh_calls << provider.native_id
}

fn (mut runtime TestRuntime) log_error(message &string) { runtime.logs << message.clone() }

fn fixture_provider(id string, native_id u64) arc.Arc[LanguageModelProvider] {
	return arc.new(LanguageModelProvider{ id: id.clone(), name: id, native_id: native_id })
}

fn fixture_model(provider_id string, id string) LanguageModel {
	return LanguageModel{ provider_id: provider_id, id: id }
}

fn hiding(id &string) ?string {
	if *id == 'alpha' { return 'alpha-extension' }
	return none
}

fn drain_authentication(mut registry LanguageModelRegistry, mut runtime TestRuntime) {
	for {
		request := registry.take_authentication_request() or { break }
		registry.run_authentication(request, mut runtime)
	}
}

fn test_selected_model_parsing_identity_and_configuration_errors() {
	text := 'custom/organization/model'
	selected := selected_model_from_str(&text) or { panic(err) }
	assert *selected.provider_name() == 'custom' && *selected.model_name() == 'organization/model'
	for bad in ['missing', '/model', 'provider/'] {
		if _ := selected_model_from_str(&bad) {
			assert false
		}
	}
	assert fixture_model('zed.dev', 'model').is_provided_by_zed()
	same := fixture_model('a', 'same')
	assert fixture_model('a', 'same').is_same_as(&same)
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	no_provider := registry.configuration_error(none, &runtime) or { panic('error') }
	assert no_provider.debug_string() == 'NoProvider'
	registry.register_provider(fixture_provider('alpha', 1), mut runtime)
	unauthorized := registry.configuration_error(fixture_model('alpha', 'x'), &runtime) or { panic('error') }
	assert unauthorized.debug_string() == 'ProviderNotAuthenticated(alpha)'
	runtime.authenticated[1] = true
	assert registry.configuration_error(fixture_model('alpha', 'x'), &runtime) == none
	assert (registry.configuration_error(none, &runtime) or { panic('error') }).kind == .model_not_found
	missing := fixture_model('missing', 'id')
	if _ := registry.provider_for_model(&missing) {
		assert false
	} else {
		assert err.msg().contains('missing')
	}
}

fn test_provider_order_extension_visibility_and_events() {
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	registry.register_provider(fixture_provider('zeta', 3), mut runtime)
	registry.register_provider(fixture_provider('alpha', 1), mut runtime)
	registry.register_provider(fixture_provider('zed.dev', 2), mut runtime)
	providers := registry.providers()
	assert providers[0].get().id == 'zed.dev' && providers[1].get().id == 'alpha' && providers[2].get().id == 'zeta'
	registry.set_builtin_provider_hiding_fn(hiding)
	registry.extension_installed('alpha-extension')
	registry.extension_installed('alpha-extension')
	assert registry.notifications == 1 && registry.visible_providers().len == 2 && registry.providers().len == 3
	extension := 'alpha-extension'
	registry.extension_uninstalled(&extension)
	assert registry.notifications == 2 && registry.visible_providers().len == 3
	registry.sync_installed_llm_extensions(['alpha-extension', 'alpha-extension'])
	assert registry.notifications == 3
	registry.sync_installed_llm_extensions(['alpha-extension'])
	assert registry.notifications == 3
	registry.provider_state_changed(&runtime.observers[0])
	assert registry.events.last().kind == .provider_state_changed
	registry.unregister_provider('zeta')
	assert registry.providers().len == 2 && registry.events.last().kind == .removed_provider
}

fn test_selections_identity_event_suppression_and_alternatives() {
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	runtime.catalogs[1] = [fixture_model('alpha', 'one'), fixture_model('alpha', 'two')]
	registry.register_provider(fixture_provider('alpha', 1), mut runtime)
	selection := selected_model('alpha', 'one')
	registry.select_default_model(&selection, &runtime)
	count := registry.events.len
	registry.set_default_model([fixture_model('alpha', 'one')], &runtime)
	assert registry.events.len == count
	registry.select_inline_assistant_model(&selection, &runtime)
	registry.select_commit_message_model(&selection, &runtime)
	registry.select_thread_summary_model(&selection, &runtime)
	registry.select_compaction_model(&selection, &runtime)
	assert registry.events.len == count + 4
	registry.select_inline_alternative_models([
		selected_model('alpha', 'two'),
		selected_model('missing', 'no'),
	], &runtime)
	alternatives := registry.inline_alternative_models()
	assert alternatives.len == 1 && (*alternatives)[0].id == 'two'
	assert registry.available_models(&runtime).len == 0
	runtime.authenticated[1] = true
	assert registry.available_models(&runtime).len == 2
}

fn test_fallback_priority_fast_models_and_compaction_does_not_fallback() {
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	registry.register_provider(fixture_provider('alpha', 1), mut runtime)
	registry.register_provider(fixture_provider('zed.dev', 2), mut runtime)
	runtime.authenticated[1] = true
	runtime.authenticated[2] = true
	runtime.defaults[1] = 'alpha-default'
	runtime.defaults[2] = 'zed-default'
	runtime.fast[2] = 'fast'
	registry.set_should_use_fallback(true)
	registry.refresh_fallback_model(&runtime)
	assert (registry.default_model(&runtime) or { panic('default') }).id == 'zed-default'
	assert (registry.inline_assistant_model(&runtime) or { panic('inline') }).id == 'zed-default'
	assert (registry.commit_message_model(&runtime) or { panic('commit') }).id == 'fast'
	assert (registry.thread_summary_model(&runtime) or { panic('summary') }).id == 'fast'
	assert registry.compaction_model(&runtime) == none
	runtime.defaults[2] = 'changed'
	registry.refresh_fallback_model(&runtime)
	assert (registry.default_model(&runtime) or { panic('default') }).id == 'zed-default'
	registry.set_should_use_fallback(false)
	assert registry.default_model(&runtime) == none
	registry.set_default_model([fixture_model('alpha', 'explicit')], &runtime)
	assert (registry.commit_message_model(&runtime) or { panic('commit') }).id == 'explicit'
	runtime.simulate = true
	assert registry.default_model(&runtime) == none && registry.inline_assistant_model(&runtime) == none && registry.compaction_model(&runtime) == none
}

fn test_authentication_pending_retry_and_provider_replacement_guards() {
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	alpha := fixture_provider('alpha', 1)
	registry.register_provider(alpha.clone(), mut runtime)
	registry.register_provider(fixture_provider('zed.dev', 2), mut runtime)
	registry.authenticate_providers(mut runtime)
	assert registry.authentication_requests.len == 2
	registry.retry_authentication(mut runtime)
	assert registry.authentication_requests.len == 2
	registry.register_provider(alpha.clone(), mut runtime)
	assert registry.authentication_tasks.len == 2
	registry.authenticate_providers(mut runtime)
	registry.register_provider(fixture_provider('alpha', 3), mut runtime)
	assert registry.authentication_tasks.len == 1
	registry.run_deferred_refreshes(mut runtime)
	assert runtime.refresh_calls == [u64(2)]
	drain_authentication(mut registry, mut runtime)
	assert runtime.auth_calls == [u64(2)]
	registry.retry_authentication(mut runtime)
	drain_authentication(mut registry, mut runtime)
	assert runtime.auth_calls == [u64(2), 3]
}

fn test_authentication_error_suppression_and_recommendation_fallback() {
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	ids := ['lmstudio', 'ollama', 'copilot_chat', 'credentials', 'connection', 'real-error']
	for index, id in ids {
		registry.register_provider(fixture_provider(id.clone(), u64(index + 1)), mut runtime)
		runtime.outcomes[u64(index + 1)] = .other
	}
	runtime.outcomes[4] = .credentials_not_found
	runtime.outcomes[5] = .connection_refused
	registry.authenticate_providers(mut runtime)
	drain_authentication(mut registry, mut runtime)
	assert runtime.logs == ['Failed to authenticate provider: real-error: native error']
	runtime.authenticated[1] = true
	runtime.recommended[1] = [fixture_model('lmstudio', 'recommended')]
	registry.set_should_use_fallback(true)
	registry.refresh_fallback_model(&runtime)
	assert (registry.default_model(&runtime) or { panic('fallback') }).id == 'recommended'
}

fn test_authenticated_default_model_checks_visibility_and_global_borrows() {
	mut app := init_registry()
	mut runtime := TestRuntime{}
	app.registry.register_provider(fixture_provider('alpha', 1), mut runtime)
	app.registry.set_default_model([fixture_model('alpha', 'one')], &runtime)
	assert app.registry.authenticated_default_model(&runtime) == none
	runtime.authenticated[1] = true
	assert app.registry.authenticated_default_model(&runtime) != none
	app.registry.set_builtin_provider_hiding_fn(hiding)
	app.registry.extension_installed('alpha-extension')
	assert app.registry.authenticated_default_model(&runtime) == none
	entity := global(&app)
	assert entity.strong_count() == 2
	assert read_global(&app).providers().len == 1
}

fn retained_provider(id string, native_id u64, lease &arc.Arc[NativeLease]) arc.Arc[LanguageModelProvider] {
	return arc.new(LanguageModelProvider{ id: id.clone(), name: id, native_id: native_id, retained: [lease.clone()] })
}

fn retained_model(provider_id string, id string, lease &arc.Arc[NativeLease]) LanguageModel {
	return LanguageModel{ provider_id: provider_id, id: id, retained: [lease.clone()] }
}

fn test_provider_registration_visibility_and_catalog_release_native_owners() {
	lease := arc.new(NativeLease{ id: 1, release: record_native_release })
	provider := retained_provider('alpha', 1, &lease)
	weak := provider.downgrade()
	mut registry := new_registry()
	registry_weak := registry.lifetime.downgrade()
	mut runtime := TestRuntime{}
	registry.register_provider(provider.clone(), mut runtime)
	registry.register_provider(provider.clone(), mut runtime)
	assert provider.strong_count() == 2
	registry.provider_state_changed(&runtime.observers[0])
	assert registry.lifetime.strong_count() == 1
	visible := registry.visible_providers()
	assert visible.len == 1 && provider.strong_count() == 3
	drop_owned(visible)
	assert provider.strong_count() == 2
	registry.set_builtin_provider_hiding_fn(hiding)
	registry.extension_installed('alpha-extension')
	hidden := registry.visible_providers()
	assert hidden.len == 0
	assert provider.strong_count() == 2
	drop_owned(hidden)
	unauthenticated := registry.available_models(&runtime)
	assert unauthenticated.len == 0 && provider.strong_count() == 2
	drop_owned(unauthenticated)
	runtime.authenticated[1] = true
	available := registry.available_models(&runtime)
	assert available.len == 0 && provider.strong_count() == 2
	drop_owned(available)
	registry.unregister_provider('alpha')
	assert provider.strong_count() == 1
	drop_owned(registry)
	assert registry_weak.upgrade() == none
	drop_owned(runtime)
	drop_owned(provider)
	assert weak.upgrade() == none && lease.strong_count() == 1
	drop_owned(lease)
	assert C.lmr_release_count(1) == 1
}

fn test_model_selection_configuration_and_fallback_release_native_owners() {
	provider_lease := arc.new(NativeLease{ id: 2, release: record_native_release })
	model_lease := arc.new(NativeLease{ id: 3, release: record_native_release })
	provider := retained_provider('alpha', 1, &provider_lease)
	provider_weak := provider.downgrade()
	mut registry := new_registry()
	mut runtime := TestRuntime{}
	registry.register_provider(provider.clone(), mut runtime)
	runtime.catalogs[1] = [retained_model('alpha', 'one', &model_lease),
		retained_model('alpha', 'two', &model_lease)]
	assert model_lease.strong_count() == 3
	selected := selected_model('alpha', 'two')
	model := registry.select_model(&selected, &runtime) or { panic('selected model') }
	assert model.id == 'two' && provider.strong_count() == 2
	drop_owned(model)
	assert model_lease.strong_count() == 3
	first_selected := selected_model('alpha', 'one')
	first_model := registry.select_model(&first_selected, &runtime) or { panic('first selected model') }
	assert first_model.id == 'one' && provider.strong_count() == 2
	drop_owned(first_model)
	assert model_lease.strong_count() == 3
	missing := selected_model('alpha', 'absent')
	assert registry.select_model(&missing, &runtime) == none
	assert provider.strong_count() == 2 && model_lease.strong_count() == 3
	missing_provider := registry.configuration_error(retained_model('missing', 'one', &model_lease), &runtime) or { panic('missing provider') }
	assert missing_provider.kind == .model_not_found && model_lease.strong_count() == 3
	drop_owned(missing_provider)
	unauthorized := registry.configuration_error(retained_model('alpha', 'one', &model_lease), &runtime) or { panic('authentication error') }
	assert unauthorized.kind == .provider_not_authenticated
	assert provider.strong_count() == 3 && model_lease.strong_count() == 3
	drop_owned(unauthorized)
	runtime.authenticated[1] = true
	assert registry.configuration_error(retained_model('alpha', 'one', &model_lease), &runtime) == none
	assert provider.strong_count() == 2 && model_lease.strong_count() == 3
	registry.set_default_model([retained_model('alpha', 'one', &model_lease)], &runtime)
	registry.set_default_model([retained_model('alpha', 'one', &model_lease)], &runtime)
	assert model_lease.strong_count() == 4
	runtime.authenticated[1] = false
	assert registry.authenticated_default_model(&runtime) == none
	assert model_lease.strong_count() == 4 && provider.strong_count() == 2
	runtime.authenticated[1] = true
	authenticated := registry.authenticated_default_model(&runtime) or { panic('authenticated model') }
	drop_owned(authenticated)
	assert model_lease.strong_count() == 4 && provider.strong_count() == 2
	runtime.fast[1] = 'fast'
	fast := registry.default_fast_model(&runtime) or { panic('fast model') }
	assert fast.id == 'fast'
	drop_owned(fast)
	assert model_lease.strong_count() == 4 && provider.strong_count() == 2
	registry.set_default_model([]LanguageModel{}, &runtime)
	assert model_lease.strong_count() == 3
	runtime.recommended[1] = [retained_model('alpha', 'recommended', &model_lease)]
	registry.set_should_use_fallback(true)
	registry.refresh_fallback_model(&runtime)
	assert model_lease.strong_count() == 5 && provider.strong_count() == 2
	registry.set_default_model([]LanguageModel{}, &runtime)
	assert model_lease.strong_count() == 5
	drop_owned(registry)
	drop_owned(runtime)
	assert model_lease.strong_count() == 1 && provider.strong_count() == 1
	drop_owned(provider)
	assert provider_weak.upgrade() == none && provider_lease.strong_count() == 1
	drop_owned(provider_lease)
	drop_owned(model_lease)
	assert C.lmr_release_count(2) == 1 && C.lmr_release_count(3) == 1
}

fn test_authentication_refresh_and_cancellation_release_request_owners() {
	lease := arc.new(NativeLease{ id: 4, release: record_native_release })
	provider := retained_provider('alpha', 1, &lease)
	weak := provider.downgrade()
	mut registry := new_registry()
	registry_weak := registry.lifetime.downgrade()
	mut runtime := TestRuntime{}
	registry.register_provider(provider.clone(), mut runtime)
	registry.authenticate_providers(mut runtime)
	assert provider.strong_count() == 3
	state := registry.authentication_tasks['alpha'].clone()
	registry.retry_authentication(mut runtime)
	assert provider.strong_count() == 3 && state.strong_count() == 2
	registry.authenticate_providers(mut runtime)
	assert provider.strong_count() == 4
	registry.run_deferred_refreshes(mut runtime)
	assert provider.strong_count() == 3 && registry.lifetime.strong_count() == 1
	request := registry.take_authentication_request() or { panic('authentication request') }
	completed_task := request.task.clone()
	registry.run_authentication(request, mut runtime)
	assert provider.strong_count() == 2 && state.strong_count() == 2
	assert registry.lifetime.strong_count() == 1 && runtime.auth_calls == [u64(1)]
	registry.retry_authentication(mut runtime)
	assert provider.strong_count() == 2
	drop_owned(state)
	registry.unregister_provider('alpha')
	assert completed_task.upgrade() == none && provider.strong_count() == 1
	registry.register_provider(provider.clone(), mut runtime)
	runtime.authenticated[1] = false
	registry.authenticate_providers(mut runtime)
	cancelled := registry.take_authentication_request() or { panic('cancelled request') }
	cancelled_task := cancelled.task.clone()
	registry.unregister_provider('alpha')
	registry.run_authentication(cancelled, mut runtime)
	assert provider.strong_count() == 1 && cancelled_task.upgrade() == none
	assert runtime.auth_calls == [u64(1)]
	registry.register_provider(provider.clone(), mut runtime)
	registry.authenticate_providers(mut runtime)
	registry.authenticate_providers(mut runtime)
	assert provider.strong_count() == 4
	registry.unregister_provider('alpha')
	registry.run_deferred_refreshes(mut runtime)
	assert provider.strong_count() == 2
	stale := registry.take_authentication_request() or { panic('stale completion') }
	registry.complete_authentication(stale, AuthenticationOutcome{}, mut runtime)
	assert provider.strong_count() == 1 && registry.lifetime.strong_count() == 1
	other := new_registry()
	foreign_state := arc.new(AuthenticationState{ ready: arc.new_atomic(false) })
	foreign := AuthenticationRequest{ provider: provider.clone(), registry: other.lifetime.downgrade(), task: foreign_state.downgrade() }
	registry.complete_authentication(foreign, AuthenticationOutcome{}, mut runtime)
	assert provider.strong_count() == 1 && foreign_state.strong_count() == 1
	assert other.lifetime.strong_count() == 1
	drop_owned(other)
	drop_owned(foreign_state)
	drop_owned(registry)
	assert registry_weak.upgrade() == none
	drop_owned(runtime)
	drop_owned(provider)
	assert weak.upgrade() == none && lease.strong_count() == 1
	drop_owned(lease)
	assert C.lmr_release_count(4) == 1
}
