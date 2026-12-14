// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

import sync.arc

@[noinit]
pub struct Provider implements Drop {
mut:
	http             arc.Arc[Resource]
	state            StateHandle
	request_limiters arc.Arc[Resource]
}

pub fn new_provider(http arc.Arc[Resource], credentials arc.Arc[Resource], mut runtime Runtime) Provider {
	url := api_url(&runtime)
	keys := runtime.new_api_key_state(url.clone(), api_key_env_var_name.to_owned())
	id := runtime.new_state_id()
	state := StateHandle{
		inner: arc.new(StateCell{
			identity: arc.new(StateIdentity{ id: id })
			busy:     arc.new_atomic(false)
			value:    State{ keys: [keys], credentials: credentials, http: http.clone() }
		})
	}
	runtime.observe_settings(SettingsObserver{ target: state.downgrade(), last_url: url })
	return Provider{ http: http, state: state, request_limiters: runtime.new_rate_limiters() }
}

@[markused]
pub fn (mut provider Provider) drop() {
	provider.http.drop()
	provider.state.drop()
	provider.request_limiters.drop()
}

/// Every model this provider offers, keyed by id: the fetched list, with
/// settings entries added or overriding fetched ones.
pub fn (provider &Provider) anthropic_models(runtime &Runtime) ModelMap {
	mut models := map[string]Model{}
	// Models reported by Anthropic's `/v1/models` endpoint are the
	// primary source. The list will be empty until authentication has
	// succeeded and the first fetch completes.
	mut fetched := provider.state.fetched_models()
	fetched.reverse_in_place()
	for fetched.len > 0 {
		model := fetched.pop()
		models[model.id.clone()] = model
	}
	// User-defined `available_models` from settings can either add
	// entirely new entries or override fields on a fetched model with
	// the same id (e.g. enable Fast mode or set a tool override).
	configured := settings(runtime)
	services := RuntimeModels{ runtime: runtime }
	for index in 0 .. configured.available_models.len {
		model := available_model_to_anthropic_model(&configured.available_models[index], &services)
		models[model.id.clone()] = model
	}
	return ModelMap{ values: models }
}

/// Describes the offered model with `id`.
pub fn (provider &Provider) offered_model(id &string, runtime &Runtime) ?LanguageModel {
	models := provider.anthropic_models(runtime)
	if *id !in models.values { return none }
	model := unsafe { &models.values[*id] }
	return language_model(model, &RuntimeModels{ runtime: runtime })
}

/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &Provider) config(model &LanguageModel, runtime &Runtime) !Model {
	models := provider.anthropic_models(runtime)
	if model.id !in models.values { return runtime.unavailable_error(model) }
	value := unsafe { &models.values[model.id] }
	return value.clone()
}

pub fn (provider &Provider) observable_entity() ?StateHandle { return provider.state.clone() }

pub fn (provider &Provider) id() string { return provider_id.to_owned() }

pub fn (provider &Provider) name() string { return provider_name.to_owned() }

pub fn (provider &Provider) icon() Icon { return .ai_anthropic }

pub fn (provider &Provider) default_model(runtime &Runtime) ?LanguageModel {
	fetched := provider.state.fetched_models()
	// Pick the highest-version Sonnet we know about; otherwise the first
	// Claude model returned. Returning `None` until the fetch completes
	// matches the Ollama provider's behavior.
	preferred := pick_preferred_model(&fetched, &['claude-sonnet-', 'claude-opus-', 'claude-']) or { return none }
	return provider.offered_model(&preferred.id, runtime)
}

pub fn (provider &Provider) default_fast_model(runtime &Runtime) ?LanguageModel {
	fetched := provider.state.fetched_models()
	preferred := pick_preferred_model(&fetched, &['claude-haiku-', 'claude-']) or { return none }
	return provider.offered_model(&preferred.id, runtime)
}

pub fn (provider &Provider) recommended_models(runtime &Runtime) []LanguageModel {
	fetched := provider.state.fetched_models()
	preferred := pick_preferred_model(&fetched, &['claude-sonnet-']) or { return []LanguageModel{} }
	model := provider.offered_model(&preferred.id, runtime) or { return []LanguageModel{} }
	return [model]
}

pub fn (provider &Provider) provided_models(runtime &Runtime) []LanguageModel {
	models := provider.anthropic_models(runtime)
	mut ids := models.values.keys()
	ids.sort()
	mut values := []LanguageModel{}
	services := RuntimeModels{ runtime: runtime }
	for id in ids {
		model := unsafe { &models.values[id] }
		values << language_model(model, &services)
	}
	return values
}

pub fn (provider &Provider) is_authenticated() bool { return provider.state.is_authenticated() }

pub fn (provider &Provider) authenticate(mut runtime Runtime) AuthTask {
	return provider.state.authenticate(mut runtime)
}

pub fn (provider &Provider) refresh_models(mut runtime Runtime) {
	if provider.state.is_authenticated() { provider.state.restart_fetch_models_task(mut runtime) }
}

pub fn (provider &Provider) settings_view() ?ApiKeyConfiguration {
	cell := acquire(&provider.state)
	defer { cell.release() }
	return ApiKeyConfiguration{
		has_key:      cell.value.keys[0].has_key()
		from_env:     cell.value.keys[0].is_from_env_var()
		env_var_name: cell.value.keys[0].env_var_name()
		settings_url: 'https://console.anthropic.com/settings/keys'.to_owned()
	}
}

pub fn (provider &Provider) set_api_key(key ?string, mut runtime Runtime) AuthTask {
	return provider.state.set_api_key(key, mut runtime)
}

pub fn (provider &Provider) fast_mode_confirmation() ?FastModeConfirmation {
	return FastModeConfirmation{
		title:   'Enable Fast Mode for Anthropic?'.to_owned()
		message: 'Fast mode lets requests use your Anthropic Priority Tier capacity, which Anthropic prioritizes over standard requests during peak load. Requires a Priority Tier commitment with Anthropic; without one, requests behave the same as the standard tier.'.to_owned()
	}
}

pub fn (provider &Provider) api_key(runtime &Runtime) ?string {
	url := api_url(runtime)
	cell := acquire(&provider.state)
	defer { cell.release() }
	return cell.value.keys[0].key(&url)
}

fn failure_from(err IError) Failure {
	if err is Failure { return copy_failure(&err) }
	return Failure{ message: err.msg() }
}

fn copy_failure(failure &Failure) Failure {
	return Failure{ kind: failure.kind, message: failure.message.clone(), provider: failure.provider.clone(), alternate_message: clone_text(failure.alternate_message) }
}

fn conversion(config &Model, request_id string, thinking ?ThinkingTypes, runtime &Runtime) RequestConversion {
	return RequestConversion{
		request_id:                  request_id
		temperature:                 config.default_temperature
		max_output_tokens:           config.max_output_tokens
		mode:                        config.mode
		thinking_types:              thinking
		supports_per_message_effort: runtime.supports_per_message_effort(&config.id)
		automatic_prompt_cache:      true
		provider_id:                 provider_id.to_owned()
	}
}
