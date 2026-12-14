// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

import modules.llm.languagemodelcore as core
import sync.arc

pub fn api_url(settings &OpenRouterSettings) string {
	return if settings.api_url.len == 0 { open_router_api_url } else { settings.api_url.clone() }
}

pub fn new_provider(api Services, settings OpenRouterSettings) OpenRouterLanguageModelProvider {
	services := arc.new(ServiceBox{ api: api })
	state := shared_cell(State{ services: services.clone(), settings_value: settings })
	subscription := services.get().api.observe_settings(state.downgrade())
	mut guard := write_recover(&state)
	mut data := unsafe { guard.get() }
	url := api_url(&data.settings_value)
	env := api_key_env_var_name
	data.key_state << services.get().api.initial_key_state(&url, &env, state.downgrade())
	data.subscriptions << subscription
	guard.drop()
	registry := arc.new(LimiterRegistry{ services: services.clone(), id: services.get().api.new_limiter_registry() })
	return OpenRouterLanguageModelProvider{ services: services, state: state, registry: registry }
}

pub fn (state &State) is_authenticated() bool {
	return state.key_state.len > 0 && state.key_state[0].snapshot().has_key
}

pub fn state_set_api_key(owner &SharedCell[State], key ?string) KeyTask {
	mut guard := read_recover(owner)
	url := api_url(&guard.get().settings_value)
	key_owner := guard.get().key_state[0].clone()
	guard.drop()
	future := key_owner.owner.get().api.store(&url, key)
	return KeyTask{ state: owner.downgrade(), key_owner: key_owner, pending: [future] }
}

pub fn state_authenticate(owner &SharedCell[State]) KeyTask {
	mut guard := read_recover(owner)
	url := api_url(&guard.get().settings_value)
	key_owner := guard.get().key_state[0].clone()
	guard.drop()
	future := key_owner.owner.get().api.load_if_needed(&url)
	return KeyTask{ state: owner.downgrade(), key_owner: key_owner, pending: [future], restart_on_error: true }
}

pub fn state_fetch_models(owner &SharedCell[State]) FetchJob {
	mut guard := read_recover(owner)
	defer { guard.drop() }
	data := guard.get()
	url := api_url(&data.settings_value)
	return FetchJob{ state: owner.downgrade(), services: data.services.clone(), api_key: data.key_state[0].key(&url), api_url: url, headers: data.settings_value.custom_headers.clone() }
}

pub fn state_restart_fetch_models(owner &SharedCell[State]) {
	mut guard := read_recover(owner)
	authenticated := guard.get().is_authenticated()
	services := guard.get().services.clone()
	guard.drop()
	if !authenticated {
		mut write := write_recover(owner)
		mut data := unsafe { write.get() }
		data.available_models.clear()
		data.last_fetch_models_error = none
		write.drop()
		return
	}
	mut job := state_fetch_models(owner)
	job.record_error = true
	scheduled := services.get().api.schedule_fetch(job)
	mut write := write_recover(owner)
	mut data := unsafe { write.get() }
	mut previous := []ScheduledTask{}
	for data.fetch_models_task.len > 0 { previous << data.fetch_models_task.pop() }
	data.fetch_models_task << scheduled
	write.drop()
	previous.clear()
}

pub fn state_settings_changed(owner &SharedCell[State], settings OpenRouterSettings) {
	mut read := read_recover(owner)
	changed := read.get().settings_value != settings
	services := read.get().services.clone()
	read.drop()
	if !changed { return }
	mut write := write_recover(owner)
	mut state := unsafe { write.get() }
	state.settings_value = settings
	write.drop()
	services.get().api.detach_key(state_authenticate(owner))
	services.get().api.notify()
}

pub fn (provider &OpenRouterLanguageModelProvider) settings_changed(settings OpenRouterSettings) {
	state_settings_changed(&provider.state, settings)
}

pub fn (provider &OpenRouterLanguageModelProvider) settings() OpenRouterSettings {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().settings_value.clone()
}

pub fn (provider &OpenRouterLanguageModelProvider) open_router_models() []Model {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	data := guard.get()
	mut models := data.available_models.clone()
	for entry in &data.settings_value.available_models {
		mode := entry.mode or { ModelMode{} }
		mut efforts := []core.ReasoningEffort{}
		mut default_effort := ?core.ReasoningEffort(none)
		if mode.kind == .adaptive {
			if effort := entry.reasoning_effort {
				efforts << effort
				default_effort = effort
			}
		}
		model := Model{ name: entry.name.clone(), display_name: clone_optional(entry.display_name), max_tokens: entry.max_tokens, supports_tools: entry.supports_tools, supports_images: entry.supports_images, mode: mode, supported_efforts: efforts, default_effort: default_effort, provider: clone_json(entry.provider) }
		mut index := -1
		for i, old in &models {
			if old.name == model.name {
				index = i
				break
			}
		}
		if index >= 0 { models[index] = model } else { models << model }
	}
	return models.clone()
}

pub fn (provider &OpenRouterLanguageModelProvider) open_router_model(id &string) ?Model {
	models := provider.open_router_models()
	for model in &models { if model.name == *id { return model.clone() } }
	default_model := default_router_model()
	if default_model.name == *id { return default_model }
	return none
}

pub fn (provider &OpenRouterLanguageModelProvider) config(model &LanguageModel) !Model {
	return provider.open_router_model(&model.id) or { return core.LanguageModelCompletionError{ kind: .model_unavailable, provider: model.provider_name.clone(), model_name: model.id.clone() } }
}

pub fn (provider &OpenRouterLanguageModelProvider) observable_entity() SharedCell[State] {
	return provider.state.clone()
}

pub fn (_ &OpenRouterLanguageModelProvider) id() string { return provider_id }

pub fn (_ &OpenRouterLanguageModelProvider) name() string { return provider_name }

pub fn (_ &OpenRouterLanguageModelProvider) icon() string { return 'AiOpenRouter' }

pub fn (provider &OpenRouterLanguageModelProvider) default_model() ?LanguageModel {
	default_model := default_router_model()
	if model := provider.open_router_model(&default_model.name) { return language_model(&model) }
	return none
}

pub fn (_ &OpenRouterLanguageModelProvider) default_fast_model() ?LanguageModel { return none }

pub fn (provider &OpenRouterLanguageModelProvider) provided_models() []LanguageModel {
	models := provider.open_router_models()
	mut result := []LanguageModel{}
	for model in &models { result << language_model(model) }
	return result
}

pub fn (provider &OpenRouterLanguageModelProvider) is_authenticated() bool {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().is_authenticated()
}

pub fn (provider &OpenRouterLanguageModelProvider) authenticate() KeyTask {
	return state_authenticate(&provider.state)
}

pub fn (provider &OpenRouterLanguageModelProvider) refresh_models() {
	state_restart_fetch_models(&provider.state)
}

pub fn (provider &OpenRouterLanguageModelProvider) set_api_key(key ?string) KeyTask {
	return state_set_api_key(&provider.state, key)
}

pub struct SettingsView implements IClone {
pub:
	has_key  bool
	from_env bool
	env_name string
	keys_url string = 'https://openrouter.ai/keys'
}

pub fn (provider &OpenRouterLanguageModelProvider) settings_view() SettingsView {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	snapshot := guard.get().key_state[0].snapshot()
	return SettingsView{ has_key: snapshot.has_key, from_env: snapshot.from_env, env_name: snapshot.env_name.clone() }
}

struct LimiterRegistry implements Owned, Drop {
	services arc.Arc[ServiceBox]
	id       u64
}

fn (mut owner LimiterRegistry) drop() {
	owner.services.get().api.drop_limiter_registry(owner.id)
	owner.services.drop()
}

struct Limiter implements Owned, Drop {
	services arc.Arc[ServiceBox]
	registry arc.Arc[LimiterRegistry]
	id       u64
}

fn (mut owner Limiter) drop() {
	owner.services.get().api.drop_limiter(owner.id)
	owner.registry.drop()
	owner.services.drop()
}

struct Permit implements Owned, Drop {
	services arc.Arc[ServiceBox]
	id       u64
}

fn (mut owner Permit) drop() {
	owner.services.get().api.release_limiter(owner.id)
	owner.services.drop()
}

pub struct CompletionTask implements Owned {
	services arc.Arc[ServiceBox]
	limiter  arc.Arc[Limiter]
	api_url  string
	api_key  ?string
	headers  map[string]string
	request  Request
}

pub fn (provider &OpenRouterLanguageModelProvider) stream_completion(model &LanguageModel, request LanguageModelRequest) !CompletionTask {
	configured := provider.config(model)!
	mut limiter := arc.new(Limiter{ services: provider.services.clone(), registry: provider.registry.clone(), id: provider.services.get().api.limiter_for_model(provider.registry.get().id, &model.id) })
	converted := into_open_router(request, &configured, configured.max_output_tokens()) or {
		limiter.drop()
		return err
	}
	return provider.stream_open_router_request(converted, limiter)
}

fn (provider &OpenRouterLanguageModelProvider) stream_open_router_request(request Request, limiter arc.Arc[Limiter]) CompletionTask {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	data := guard.get()
	url := api_url(&data.settings_value)
	return CompletionTask{ services: provider.services.clone(), limiter: limiter, api_url: url, api_key: data.key_state[0].key(&url), headers: data.settings_value.custom_headers.clone(), request: request }
}

pub struct CompletionStream implements Owned {
mut:
	source  []EventStream
	permit  []Permit
	limiter arc.Arc[Limiter]
}

pub fn (task CompletionTask) start() !CompletionStream {
	id := task.services.get().api.acquire_limiter(task.limiter.get().id)!
	key := task.api_key or {
		task.services.get().api.release_limiter(id)
		return core.LanguageModelCompletionError{ kind: .no_api_key, provider: provider_name }
	}
	source := task.services.get().api.open_stream(&task.api_url, &key, task.request, &task.headers) or {
		task.services.get().api.release_limiter(id)
		return err
	}
	mapped := task.services.get().api.map_chat_completion_stream(source)
	background := task.services.get().api.stream_in_background(mapped)
	return CompletionStream{ source: [background], permit: [Permit{ services: task.services, id: id }], limiter: task.limiter }
}

pub fn (mut stream CompletionStream) next() !core.CompletionEventOption {
	if stream.source.len == 0 { return core.CompletionEventOption{} }
	result := stream.source[0].next()!
	if result.event == none {
		stream.source.clear()
		stream.permit.clear()
	}
	return result
}
