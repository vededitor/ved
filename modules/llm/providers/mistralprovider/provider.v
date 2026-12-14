// SPDX-License-Identifier: GPL-3.0-or-later
module mistralprovider

import modules.llm.providers.googlecompletion as core
import sync.arc

pub struct ApiKeyState implements IClone {
pub:
	url          string
	key          ?string
	from_env     bool
	env_var_name string = api_key_env_var_name
}

pub struct State implements Owned {
	services arc.Arc[ServiceBox]
mut:
	api_key_state  ApiKeyState
	settings_value MistralSettings
}

pub struct ServiceBox {
	api Services
}

// Missing credentials, HTTP, GPUI global observer, rate-limiter and executor
// operations are explicit typed contracts. Services must own native resources.
pub interface Services {
	initial_key_state(url &string, env_name &string) ApiKeyState
	store_key(url &string, key ?string) !ApiKeyState
	load_key(url &string, current &ApiKeyState) !ApiKeyState
	handle_url_change(url &string, current &ApiKeyState) ApiKeyState
	observe_settings(provider arc.Weak[MistralLanguageModelProvider])
	notify()
	new_limiter_registry() u64
	drop_limiter_registry(id u64)
	acquire_limiter(registry u64, model_id &string) !u64
	release_limiter(permit u64)
	open_stream(url &string, key &string, request Request, affinity ?string, headers &map[string]string) !ResponseStream
	argument_parser() ToolArgumentParser
	stream_in_background(stream EventStream) !EventStream
}

pub struct MistralLanguageModelProvider implements Owned {
	services         arc.Arc[ServiceBox]
	state            SharedCell[State]
	request_limiters arc.Arc[LimiterRegistry]
}

struct LimiterRegistry implements Owned, Drop {
	services arc.Arc[ServiceBox]
	id       u64
}

fn (mut registry LimiterRegistry) drop() {
	registry.services.get().api.drop_limiter_registry(registry.id)
}

struct Permit implements Owned, Drop {
	services arc.Arc[ServiceBox]
	id       u64
mut:
	active bool = true
}

fn (mut permit Permit) drop() {
	if !permit.active { return }
	permit.active = false
	permit.services.get().api.release_limiter(permit.id)
}

pub struct App {
mut:
	providers []arc.Arc[MistralLanguageModelProvider]
}

pub fn try_global(app &App) ?arc.Arc[MistralLanguageModelProvider] {
	if app.providers.len > 0 { return app.providers[0].clone() }
	return none
}

fn owned_option[T](value ?T) ?T { return value }

pub fn global(services Services, settings_value MistralSettings, mut app App) arc.Arc[MistralLanguageModelProvider] {
	if existing := try_global(&app) { return existing }
	service := arc.new(ServiceBox{ api: services })
	url := api_url(&settings_value)
	env := api_key_env_var_name
	state := shared_cell(State{ services: service.clone(), api_key_state: service.get().api.initial_key_state(&url, &env), settings_value: settings_value })
	registry := arc.new(LimiterRegistry{ services: service.clone(), id: service.get().api.new_limiter_registry() })
	provider := arc.new(MistralLanguageModelProvider{ services: service.clone(), state: state, request_limiters: registry })
	service.get().api.observe_settings(provider.downgrade())
	app.providers << provider.clone()
	return provider
}

pub fn (state &State) is_authenticated() bool { return state.api_key_state.key != none }

pub enum KeyTaskKind {
	store
	load
}

pub struct KeyTask implements Owned {
	state SharedCell[State]
	url   string
	key   ?string
	kind  KeyTaskKind
}

pub fn state_set_api_key(state &SharedCell[State], key ?string) KeyTask {
	mut guard := read_recover(state)
	defer { guard.drop() }
	return KeyTask{ state: state.clone(), url: api_url(&guard.get().settings_value), key: key, kind: .store }
}

pub fn state_authenticate(state &SharedCell[State]) KeyTask {
	mut guard := read_recover(state)
	defer { guard.drop() }
	return KeyTask{ state: state.clone(), url: api_url(&guard.get().settings_value), kind: .load }
}

pub fn (task KeyTask) run() ! {
	mut read := read_recover(&task.state)
	service := read.get().services.clone()
	current := read.get().api_key_state.clone()
	read.drop()
	updated := if task.kind == .store {
		service.get().api.store_key(&task.url, task.key)!
	} else {
		service.get().api.load_key(&task.url, &current)!
	}
	mut write := write_recover(&task.state)
	defer { write.drop() }
	mut state := unsafe { write.get() }
	state.api_key_state = updated
}

pub fn (provider &MistralLanguageModelProvider) settings() MistralSettings {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().settings_value.clone()
}

pub fn api_url(settings_value &MistralSettings) string {
	return if settings_value.api_url.len == 0 {
		mistral_api_url.to_owned()
	} else {
		settings_value.api_url.clone()
	}
}

pub fn (provider &MistralLanguageModelProvider) settings_changed(value MistralSettings) {
	url := api_url(&value)
	mut read := read_recover(&provider.state)
	current := read.get().api_key_state.clone()
	read.drop()
	key := provider.services.get().api.handle_url_change(&url, &current)
	mut write := write_recover(&provider.state)
	mut state := unsafe { write.get() }
	state.settings_value = value
	state.api_key_state = key
	write.drop()
	provider.services.get().api.notify()
}

/// Every model this provider offers, keyed by id: the built-in models,
/// with settings entries added or overriding built-in ones.
pub fn (provider &MistralLanguageModelProvider) mistral_models() map[string]Model {
	mut models := map[string]Model{}
	for model in built_in_models() { models[model.name.clone()] = model.clone() }
	settings_value := provider.settings()
	for model in settings_value.available_models {
		display := clone_optional(model.display_name) or { model.name.clone() }
		key := model.name.clone()
		value := Model{ name: model.name.clone(), display_name: display, max_tokens: model.max_tokens, max_output_tokens: model.max_output_tokens, max_completion_tokens: model.max_completion_tokens, supports_tools: model.supports_tools or { false }, supports_images: model.supports_images or { false }, supports_thinking: model.supports_thinking or { false }, custom: true }
		models[key] = value
	}
	return models.clone()
}

/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &MistralLanguageModelProvider) config(model &LanguageModel) !Model {
	models := provider.mistral_models()
	if configured := models[model.id] { return configured.clone() }
	return error('Language model ${model.id} is no longer available')
}

pub fn (provider &MistralLanguageModelProvider) observable_entity() SharedCell[State] {
	return provider.state.clone()
}

pub fn (_ &MistralLanguageModelProvider) id() string { return provider_id }

pub fn (_ &MistralLanguageModelProvider) name() string { return provider_name }

pub fn (_ &MistralLanguageModelProvider) icon() string { return 'AiMistral' }

pub fn (provider &MistralLanguageModelProvider) default_model() ?LanguageModel {
	models := provider.mistral_models()
	if model := models['codestral-latest'] { return language_model(&model) }
	return none
}

pub fn (provider &MistralLanguageModelProvider) default_fast_model() ?LanguageModel {
	models := provider.mistral_models()
	if model := models['mistral-small-latest'] { return language_model(&model) }
	return none
}

pub fn (provider &MistralLanguageModelProvider) provided_models() []LanguageModel {
	models := provider.mistral_models()
	mut keys := models.keys()
	keys.sort()
	mut result := []LanguageModel{}
	for key in keys {
		model := models[key].clone()
		result << language_model(&model)
	}
	return result
}

pub fn (provider &MistralLanguageModelProvider) is_authenticated() bool {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().is_authenticated()
}

pub fn (provider &MistralLanguageModelProvider) authenticate() KeyTask {
	return state_authenticate(&provider.state)
}

pub fn (provider &MistralLanguageModelProvider) set_api_key(key ?string) KeyTask {
	return state_set_api_key(&provider.state, key)
}

pub struct SettingsView implements IClone {
pub:
	has_key         bool
	is_from_env_var bool
	env_var_name    string
	api_key_url     string = 'https://console.mistral.ai/api-keys'
}

pub fn (provider &MistralLanguageModelProvider) settings_view() SettingsView {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	key := &guard.get().api_key_state
	return SettingsView{ has_key: key.key != none, is_from_env_var: key.from_env, env_var_name: key.env_var_name.clone() }
}

pub struct CompletionTask implements Owned {
	services arc.Arc[ServiceBox]
	registry arc.Arc[LimiterRegistry]
	model_id string
	request  Request
	affinity ?string
	api_url  string
	api_key  ?string
	headers  map[string]string
}

pub fn (provider &MistralLanguageModelProvider) stream_mistral_request(model_id string, request Request, affinity ?string) CompletionTask {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	state := guard.get()
	url := api_url(&state.settings_value)
	key := if state.api_key_state.url == url {
		clone_optional(state.api_key_state.key)
	} else {
		?string(none)
	}
	return CompletionTask{ services: provider.services.clone(), registry: provider.request_limiters.clone(), model_id: model_id, request: request, affinity: affinity, api_url: url, api_key: key, headers: state.settings_value.custom_headers.clone() }
}

pub fn (provider &MistralLanguageModelProvider) stream_completion(model &LanguageModel, request core.LanguageModelRequest) !CompletionTask {
	config := provider.config(model)!
	converted := into_mistral(request, config.clone(), config.max_output_tokens)!
	return provider.stream_mistral_request(model.id.clone(), converted.request, converted.affinity)
}

pub struct CompletionStream implements Owned {
mut:
	source   EventStream
	permit   Permit
	registry arc.Arc[LimiterRegistry]
}

pub fn (task CompletionTask) start() !CompletionStream {
	id := task.services.get().api.acquire_limiter(task.registry.get().id, &task.model_id)!
	mut transferred := false
	defer { if !transferred { task.services.get().api.release_limiter(id) } }
	key := clone_optional(task.api_key) or { return error('NoApiKey: Mistral') }
	source := task.services.get().api.open_stream(&task.api_url, &key, task.request, task.affinity, &task.headers)!
	parser := task.services.get().api.argument_parser()
	mapped := new_mapper(parser).map_stream(source)
	background := task.services.get().api.stream_in_background(mapped)!
	transferred = true
	return CompletionStream{ source: background, permit: Permit{ services: task.services, id: id }, registry: task.registry }
}

pub fn (mut stream CompletionStream) next() ?core.CompletionEvent { return stream.source.next() }
