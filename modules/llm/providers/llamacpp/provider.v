// SPDX-License-Identifier: GPL-3.0-or-later
module llamacpp

pub struct Provider implements Owned, Drop {
pub:
	http_client      HttpClient
	state            SharedCell[State]
	capability_cells SharedCell[map[string]LiveCapabilities]
	loading_progress SharedCell[map[string]string]
}

pub fn new_provider(client HttpClient, credentials CredentialsProvider, settings_value Settings, disabled bool, host &Host) !Provider {
	cells := shared_cell(map[string]LiveCapabilities{})
	progress := shared_cell(map[string]string{})
	url := api_url(&settings_value)
	env := api_key_env_var_name
	key := host.initial_key_state(&url, &env)!
	state := shared_cell(State{ api_key_state: key, http_client: client.clone(), credentials_provider: credentials, settings_value: settings_value.clone(), ai_disabled: disabled, capability_cells: cells.clone(), loading_progress: progress.clone() })
	provider := Provider{ http_client: client, state: state, capability_cells: cells, loading_progress: progress }
	provider.refresh_models(host)
	return provider
}

pub fn settings(provider &Provider) Settings {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().settings_value.clone()
}

pub fn api_url(settings_value &Settings) string {
	return if settings_value.api_url.len == 0 {
		api_url_default.to_owned()
	} else {
		settings_value.api_url.clone()
	}
}

pub fn has_custom_url(settings_value &Settings) bool {
	return settings_value.api_url != api_url_default
}

pub fn (provider &Provider) llama_cpp_models() map[string]Model {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	state := guard.get()
	return compute_effective_models(&state.fetched_models, &state.settings_value)
}

pub fn (provider &Provider) capabilities(model &Model) LiveCapabilities {
	mut guard := read_recover(&provider.capability_cells)
	defer { guard.drop() }
	values := guard.get()
	if value := (*values)[model.name] { return value.clone() }
	return live_capabilities_of(model)
}

pub fn (provider &Provider) create_language_model(model &Model) LanguageModel {
	capabilities := provider.capabilities(model)
	display := copy_option(model.display_name) or { model.name.clone() }
	name := model_label(&provider.loading_progress, &model.name, &display)
	return LanguageModel{ id: model.name.clone(), name: name, telemetry_id: telemetry_id_for(&model.name), max_token_count: capabilities.max_tokens, preserve_request_prefix: true, supports_tools: capabilities.supports_tools, tool_choice_auto: capabilities.supports_tools, tool_choice_any: capabilities.supports_tools, tool_choice_none: capabilities.supports_tools, supports_images: model.supports_images, supports_thinking: capabilities.supports_thinking }
}

fn model_label(progress &SharedCell[map[string]string], id &string, display &string) string {
	mut guard := read_recover(progress)
	defer { guard.drop() }
	values := guard.get()
	if label := (*values)[*id] { return '${*display} · ${label}' }
	return display.clone()
}

pub fn (provider &Provider) config(model &LanguageModel) !(Model, LiveCapabilities) {
	available := provider.llama_cpp_models()
	row := available[model.id] or { return Failure{ kind: .unavailable, message: 'Language model ${model.id} is no longer available' } }
	return row.clone(), provider.capabilities(&row)
}

pub fn (provider &Provider) stream_llama_cpp_request(request ChatCompletionRequest, limiter &RateLimiter, host &Host) !CompletionStream {
	snapshot := completion_snapshot(&provider.state)
	return host.open_completion(&provider.http_client, limiter, snapshot, request)!
}

fn completion_snapshot(state &SharedCell[State]) NativeRequest {
	mut guard := read_recover(state)
	defer { guard.drop() }
	return operation_request(guard.get(), .models)
}

pub fn (provider &Provider) observable_entity() SharedCell[State] { return provider.state.clone() }

pub fn (_ &Provider) id() string { return provider_id }

pub fn (_ &Provider) name() string { return provider_name }

pub fn (_ &Provider) icon() string { return 'AiLlamaCpp' }

pub fn (_ &Provider) default_model() ?LanguageModel { return none }

pub fn (_ &Provider) default_fast_model() ?LanguageModel { return none }

pub fn (provider &Provider) provided_models() []LanguageModel {
	effective := provider.llama_cpp_models()
	sync_capability_cells(&provider.capability_cells, &effective)
	mut models := []LanguageModel{}
	for _, model in effective { models << provider.create_language_model(&model) }
	models.sort(a.name < b.name)
	return models
}

pub fn (provider &Provider) is_authenticated() bool {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().is_authenticated()
}

pub fn (provider &Provider) authenticate(host &Host) Task {
	mut guard := write_recover(&provider.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	return state.authenticate(host)
}

pub fn (provider &Provider) refresh_models(host &Host) {
	mut guard := write_recover(&provider.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.restart_fetch_models_task(host)
}

pub struct SettingsView implements Owned {
pub:
	description string
	state       SharedCell[State]
}

pub fn (settings_view &SettingsView) open() ConfigurationView {
	return new_configuration_view(settings_view.state.clone())
}

pub fn (provider &Provider) settings_view() SettingsView {
	return SettingsView{ description: 'Run local models on your machine with LlamaCpp.', state: provider.state.clone() }
}

pub fn (provider &Provider) stream_completion(model &LanguageModel, request LanguageModelRequest, host &Host) !CompletionStream {
	config, capabilities := provider.config(model)!
	mut limiter := host.limiter_for_model(&model.id)!
	defer { limiter.owner.drop() }
	converted := build_llama_cpp_request(&config.name, config.supports_images, capabilities, request)!
	return provider.stream_llama_cpp_request(converted, &limiter, host)!
}

pub fn (provider &Provider) poll(host &Host) {
	mut guard := write_recover(&provider.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.poll(host)
}

// This is the source SettingsStore observer closure, exposed for the external
// GPUI observer to call with its new global snapshot.
pub fn (provider &Provider) settings_changed(current Settings, disabled bool, host &Host) {
	mut guard := write_recover(&provider.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.settings_changed(current, disabled, host)
}

pub fn (mut state State) settings_changed(current Settings, disabled bool, host &Host) {
	changed := current != state.settings_value
	url_changed := state.settings_value.api_url != current.api_url
	disabled_changed := disabled != state.ai_disabled
	state.settings_value = current.clone()
	state.ai_disabled = disabled
	if changed {
		if url_changed {
			url := api_url(&current)
			if key := host.change_key_url(&state.credentials_provider, state.api_key_state.clone(), &url) {
				state.api_key_state = key
			} else {
				message := err.msg()
				host.log(&message)
			}
			state.fetched_models = []Model{}
			state.model_events = []EventLoop{}
			clear_progress(&state.loading_progress)
			_ = state.authenticate(host)
		}
		host.notify()
	}
	if disabled_changed { state.restart_fetch_models_task(host) }
}

@[markused]
pub fn (mut provider Provider) drop() {
	provider.http_client.owner.drop()
	provider.state.drop()
	provider.capability_cells.drop()
	provider.loading_progress.drop()
}
