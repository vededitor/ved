// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import modules.llm.providers.googlecompletion as core
import sync.arc

pub fn api_url(settings &LmStudioSettings) string { return settings.api_url.clone() }

pub fn has_custom_url(settings &LmStudioSettings) bool {
	return settings.api_url != lmstudio_api_url
}

pub fn new_provider(api Services, settings LmStudioSettings, disable_ai bool) LmStudioLanguageModelProvider {
	services := arc.new(ServiceBox{ api: api })
	state := shared_cell(State{ services: services.clone(), settings_value: settings, disable_ai: disable_ai })
	subscription := services.get().api.observe_settings(state.downgrade())
	mut guard := write_recover(&state)
	mut data := unsafe { guard.get() }
	url := api_url(&data.settings_value)
	env := api_key_env_var_name
	data.api_key_state << services.get().api.initial_key_state(&url, &env, state.downgrade())
	data.subscription << subscription
	guard.drop()
	registry := arc.new(LimiterRegistry{ services: services.clone(), id: services.get().api.new_limiter_registry() })
	provider := LmStudioLanguageModelProvider{ services: services, state: state, registry: registry }
	state_restart_fetch_models(&provider.state)
	return provider
}

pub fn (state &State) is_authenticated() bool { return state.available_models.len > 0 }

pub fn state_set_api_key(owner &SharedCell[State], key ?string) KeyTask {
	mut read := read_recover(owner)
	url := api_url(&read.get().settings_value)
	current := read.get().api_key_state[0].clone()
	read.drop()
	future := current.owner.get().api.store(&url, key)
	task := KeyTask{ pending: [future] }
	state_restart_fetch_models(owner)
	return task
}

pub fn state_fetch_models(owner &SharedCell[State], sender ResultSender) FetchJob {
	mut read := read_recover(owner)
	defer { read.drop() }
	state := read.get()
	url := api_url(&state.settings_value)
	key := state.api_key_state[0].key(&url)
	return FetchJob{ services: state.services.clone(), state: owner.downgrade(), api_url: url, api_key: key, headers: state.settings_value.custom_headers.clone(), sender: sender }
}

pub fn state_start_fetch_models(owner &SharedCell[State]) FetchReceipt {
	mut read := read_recover(owner)
	disabled := read.get().disable_ai
	services := read.get().services.clone()
	read.drop()
	if disabled {
		cancel_fetch_models(owner)
		return ready_fetch()
	}
	mut pair := result_pair()
	job := state_fetch_models(owner, pair.sender.pop())
	scheduled := services.get().api.schedule_fetch(job)
	mut write := write_recover(owner)
	mut state := unsafe { write.get() }
	mut previous := []ScheduledTask{}
	for state.fetch_model_task.len > 0 { previous << state.fetch_model_task.pop() }
	state.fetch_model_task << scheduled
	write.drop()
	previous.clear()
	return pair.receiver.pop()
}

fn cancel_fetch_models(owner &SharedCell[State]) {
	mut disabled_guard := write_recover(owner)
	mut disabled_state := unsafe { disabled_guard.get() }
	// Cancel outside the entity lock: dropping a job closes its result sender.
	mut cancelled := []ScheduledTask{}
	for disabled_state.fetch_model_task.len > 0 {
		cancelled << disabled_state.fetch_model_task.pop()
	}
	disabled_guard.drop()
	cancelled.clear()
}

pub fn state_restart_fetch_models(owner &SharedCell[State]) {
	receipt := state_start_fetch_models(owner)
	mut read := read_recover(owner)
	services := read.get().services.clone()
	read.drop()
	services.get().api.detach_fetch(DetachedFetchTask{ services: services.clone(), receipt: receipt })
}

pub fn state_authenticate(owner &SharedCell[State]) AuthenticateTask {
	mut read := read_recover(owner)
	data := read.get()
	url := api_url(&data.settings_value)
	current := data.api_key_state[0].clone()
	disabled := data.disable_ai
	read.drop()
	future := current.owner.get().api.load_if_needed(&url, disabled)
	mut check := read_recover(owner)
	authenticated := check.get().is_authenticated()
	check.drop()
	load := KeyTask{ pending: [future] }
	if authenticated {
		// The source starts load_if_needed before its authenticated early return.
		drop_owned(load)
		return AuthenticateTask{ state: owner.downgrade(), result: AuthenticationOutcome{ status: .success } }
	}
	return AuthenticateTask{ state: owner.downgrade(), load: [load] }
}

pub fn (provider &LmStudioLanguageModelProvider) settings_changed(settings LmStudioSettings, disable_ai bool) {
	state_settings_changed(&provider.state, settings, disable_ai)
}

pub fn state_settings_changed(owner &SharedCell[State], settings LmStudioSettings, disable_ai bool) {
	mut read := read_recover(owner)
	changed := read.get().settings_value != settings
	ai_changed := read.get().disable_ai != disable_ai
	services := read.get().services.clone()
	current := read.get().api_key_state[0].clone()
	read.drop()
	url := api_url(&settings)
	mut write := write_recover(owner)
	mut state := unsafe { write.get() }
	state.settings_value = settings
	state.disable_ai = disable_ai
	write.drop()
	if changed {
		current.owner.get().api.handle_url_change(&url)
		state_restart_fetch_models(owner)
		services.get().api.notify()
	}
	if ai_changed { state_restart_fetch_models(owner) }
}

pub fn (provider &LmStudioLanguageModelProvider) settings() LmStudioSettings {
	mut read := read_recover(&provider.state)
	defer { read.drop() }
	return read.get().settings_value.clone()
}

pub fn (provider &LmStudioLanguageModelProvider) lmstudio_models() map[string]Model {
	mut read := read_recover(&provider.state)
	defer { read.drop() }
	state := read.get()
	mut models := map[string]Model{}
	for model in &state.available_models { models[model.name.clone()] = model.clone() }
	for model in &state.settings_value.available_models {
		key := model.name.clone()
		value := Model{ name: model.name.clone(), display_name: clone_optional(model.display_name), max_tokens: model.max_tokens, supports_tool_calls: model.supports_tool_calls, supports_images: model.supports_images }
		models[key] = value
	}
	return models.clone()
}

pub fn (provider &LmStudioLanguageModelProvider) config(model &LanguageModel) !Model {
	models := provider.lmstudio_models()
	if found := models[model.id] { return found.clone() }
	return CompletionError{ kind: .model_unavailable, provider: model.provider_name.clone(), model: model.id.clone() }
}

pub fn (provider &LmStudioLanguageModelProvider) observable_entity() SharedCell[State] {
	return provider.state.clone()
}

pub fn (_ &LmStudioLanguageModelProvider) id() string { return provider_id }

pub fn (_ &LmStudioLanguageModelProvider) name() string { return provider_name }

pub fn (_ &LmStudioLanguageModelProvider) icon() string { return 'AiLmStudio' }

pub fn (_ &LmStudioLanguageModelProvider) default_model() ?LanguageModel { return none }

pub fn (_ &LmStudioLanguageModelProvider) default_fast_model() ?LanguageModel { return none }

pub fn (provider &LmStudioLanguageModelProvider) provided_models() []LanguageModel {
	models := provider.lmstudio_models()
	mut keys := models.keys()
	keys.sort()
	mut result := []LanguageModel{}
	for key in keys {
		model := models[key].clone()
		result << language_model(&model)
	}
	return result
}

pub fn (provider &LmStudioLanguageModelProvider) is_authenticated() bool {
	mut read := read_recover(&provider.state)
	defer { read.drop() }
	return read.get().is_authenticated()
}

pub fn (provider &LmStudioLanguageModelProvider) authenticate() AuthenticateTask {
	return state_authenticate(&provider.state)
}

pub fn (provider &LmStudioLanguageModelProvider) refresh_models() {
	state_restart_fetch_models(&provider.state)
}

pub struct SettingsView implements Owned {
	state SharedCell[State]
pub:
	description string = 'Run local LLMs like Llama, Phi, and Qwen with LM Studio.'
}

pub fn (provider &LmStudioLanguageModelProvider) settings_view() SettingsView {
	return SettingsView{ state: provider.state.clone() }
}

pub fn (view &SettingsView) open() SharedCell[ConfigurationView] {
	return new_configuration_view(view.state.clone())
}

struct LimiterRegistry implements Owned, Drop {
	services arc.Arc[ServiceBox]
	id       u64
}

fn (mut registry LimiterRegistry) drop() {
	registry.services.get().api.drop_limiter_registry(registry.id)
	registry.services.drop()
}

struct Limiter implements Owned, Drop {
	services arc.Arc[ServiceBox]
	registry arc.Arc[LimiterRegistry]
	id       u64
}

fn (mut limiter Limiter) drop() {
	limiter.services.get().api.drop_limiter(limiter.id)
	limiter.registry.drop()
	limiter.services.drop()
}

struct Permit implements Owned, Drop {
	services arc.Arc[ServiceBox]
	id       u64
}

fn (mut permit Permit) drop() {
	permit.services.get().api.release_limiter(permit.id)
	permit.services.drop()
}

pub struct CompletionTask implements Owned {
	services arc.Arc[ServiceBox]
	limiter  arc.Arc[Limiter]
	api_url  string
	api_key  ?string
	headers  map[string]string
	request  ChatCompletionRequest
}

pub fn (provider &LmStudioLanguageModelProvider) stream_completion(model &LanguageModel, request core.LanguageModelRequest) !CompletionTask {
	configured := provider.config(model)!
	mut limiter := arc.new(Limiter{ services: provider.services.clone(), registry: provider.registry.clone(), id: provider.services.get().api.limiter_for_model(provider.registry.get().id, &model.id) })
	converted := to_lmstudio_request(&configured, request) or {
		limiter.drop()
		return CompletionError{ kind: .other, cause: err.msg() }
	}
	return provider.stream_lmstudio_request(converted, limiter)
}

pub fn (provider &LmStudioLanguageModelProvider) stream_lmstudio_request(request ChatCompletionRequest, limiter arc.Arc[Limiter]) CompletionTask {
	mut read := read_recover(&provider.state)
	defer { read.drop() }
	data := read.get()
	url := api_url(&data.settings_value)
	key := data.api_key_state[0].key(&url)
	return CompletionTask{ services: provider.services.clone(), limiter: limiter, api_url: url, api_key: key, headers: data.settings_value.custom_headers.clone(), request: request }
}

pub struct CompletionStream implements Owned {
mut:
	source  []EventStream
	permit  []Permit
	limiter arc.Arc[Limiter]
}

pub fn (task CompletionTask) start() !CompletionStream {
	id := task.services.get().api.acquire_limiter(task.limiter.get().id) or {
		cause := err.msg()
		drop_owned(task.limiter)
		drop_owned(task.services)
		return CompletionError{ kind: .other, cause: cause }
	}
	source := task.services.get().api.open_stream(&task.api_url, clone_optional(task.api_key), task.request, &task.headers) or {
		cause := err.msg()
		task.services.get().api.release_limiter(id)
		drop_owned(task.limiter)
		drop_owned(task.services)
		return CompletionError{ kind: .other, cause: cause }
	}
	mapped := task.services.get().api.map_chat_completion_stream(source)
	return CompletionStream{ source: [mapped], permit: [Permit{ services: task.services, id: id }], limiter: task.limiter }
}

pub fn (mut stream CompletionStream) next() ?core.CompletionEvent {
	if stream.source.len == 0 { return none }
	if event := stream.source[0].next() { return event }
	stream.source.clear()
	stream.permit.clear()
	return none
}
