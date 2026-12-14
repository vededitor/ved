// SPDX-License-Identifier: GPL-3.0-or-later
module googleprovider

import modules.llm.providers.googleaiclient as google
import sync.arc

pub struct GoogleLanguageModelProvider {
	http_client      arc.Arc[Resource]
	state            StateHandle
	request_limiters arc.Arc[Resource]
}

pub fn new_provider(http_client arc.Arc[Resource], credentials_provider arc.Arc[Resource], mut host Host) GoogleLanguageModelProvider {
	state := StateHandle{
		owner: arc.new(StateCell{
			value: State{
				id:                   host.new_state_id()
				credentials_provider: credentials_provider
				http_client:          http_client.clone()
			}
			busy:  arc.new_atomic(false)
		})
	}
	initial := host.settings()
	url := api_url(&initial)
	// The observer is registered before ApiKeyState construction, as in cx.new.
	host.observe_settings(SettingsObserver{ state: state.downgrade(), last_api_url: url.clone(), last_custom_headers: initial.custom_headers.clone() })
	key_settings := settings(mut host)
	key_url := api_url(&key_settings)
	key := host.new_key_state(&key_url, &api_key_env_vars)
	mut guard := state.read()
	mut data := unsafe { guard.get() }
	data.api_key_state << key
	guard.drop()
	return GoogleLanguageModelProvider{ http_client: http_client, state: state, request_limiters: host.new_limiter_registry() }
}

/// Every model this provider offers, keyed by id: the fetched catalog,
/// with settings entries added or overriding fetched ones.
pub fn (provider &GoogleLanguageModelProvider) google_models(mut host Host) map[string]google.Model {
	mut models := map[string]google.Model{}
	mut guard := provider.state.read()
	// Empty until authentication succeeds and the first catalog fetch completes.
	for model in guard.get().fetched_models { models[model.id] = model.clone() }
	guard.drop()
	current := settings(mut host)
	for available in current.available_models {
		model := available_model_to_google_model(&available)
		key := model.id.clone()
		insert_model(mut models, key, model)
	}
	return models
}

fn insert_model(mut models map[string]google.Model, key string, model google.Model) {
	models[key] = model
}

/// The newest offered Flash-Lite model, else the newest Flash model.
pub fn (provider &GoogleLanguageModelProvider) preferred_model(mut host Host) ?LanguageModel {
	models := provider.google_models(mut host)
	mut ids := models.keys()
	ids.sort()
	for family in ['-flash-lite', '-flash'] {
		mut i := ids.len
		for i > 0 {
			i--
			if ids[i].contains(family) {
				model := models[ids[i]] or { continue }
				return language_model(&model)
			}
		}
	}
	return none
}

/// The current configuration of model, if this provider still offers it.
pub fn (provider &GoogleLanguageModelProvider) config(model &LanguageModel, mut host Host) !google.Model {
	models := provider.google_models(mut host)
	if available := models[model.id] { return available.clone() }
	return CompletionError{ kind: .model_unavailable, model: model.id.clone() }
}

pub fn settings(mut host Host) GoogleSettings { return host.settings() }

pub fn api_url(settings &GoogleSettings) string {
	return if settings.api_url.len == 0 { google.api_url } else { settings.api_url.clone() }
}

pub fn (provider &GoogleLanguageModelProvider) observable_entity() ?StateHandle {
	return provider.state.clone()
}

pub fn (_ &GoogleLanguageModelProvider) id() string { return provider_id }

pub fn (_ &GoogleLanguageModelProvider) name() string { return provider_name }

pub fn (_ &GoogleLanguageModelProvider) icon() string { return 'AiGoogle' }

pub fn (provider &GoogleLanguageModelProvider) default_model(mut host Host) ?LanguageModel {
	return provider.preferred_model(mut host)
}

pub fn (provider &GoogleLanguageModelProvider) default_fast_model(mut host Host) ?LanguageModel {
	return provider.preferred_model(mut host)
}

pub fn (provider &GoogleLanguageModelProvider) provided_models(mut host Host) []LanguageModel {
	models := provider.google_models(mut host)
	mut ids := models.keys()
	ids.sort()
	mut result := []LanguageModel{}
	for id in ids {
		model := models[id] or { continue }
		result << language_model(&model)
	}
	return result
}

pub fn (provider &GoogleLanguageModelProvider) is_authenticated(mut host Host) bool {
	mut guard := provider.state.read()
	defer { guard.drop() }
	return guard.get().is_authenticated(mut host)
}

pub fn (provider &GoogleLanguageModelProvider) authenticate(mut host Host) KeyTask {
	return provider.state.authenticate(mut host)
}

pub fn (provider &GoogleLanguageModelProvider) refresh_models(mut host Host) {
	provider.state.restart_fetch_models_task(mut host)
}

pub fn (provider &GoogleLanguageModelProvider) settings_view(mut host Host) ?ApiKeyConfiguration {
	mut guard := provider.state.read()
	info := host.key_info(guard.get().api_key_state[0].get())
	guard.drop()
	return ApiKeyConfiguration{ has_key: info.has_key, is_from_env_var: info.is_from_env_var, env_var_name: info.env_var_name.clone() }
}

pub fn (provider &GoogleLanguageModelProvider) set_api_key(api_key ?string, mut host Host) KeyTask {
	return provider.state.set_api_key(api_key, mut host)
}

pub fn language_model(model &google.Model) LanguageModel {
	mut levels := []EffortLevel{}
	for level in model.supported_thinking_levels {
		levels << EffortLevel{ name: level.name(), value: level.value(), is_default: model.default_thinking_level == ?google.ThinkingLevel(level) }
	}
	return LanguageModel{
		id:                          model.id.clone()
		name:                        model.display_name.clone()
		telemetry_id:                'google/${model.id}'
		max_token_count:             model.max_input_tokens
		max_output_tokens:           model.max_output_tokens
		supports_tools:              true
		supports_images:             true
		supports_thinking:           model.supports_thinking()
		supports_disabling_thinking: model.supports_disabling_thinking()
		supported_effort_levels:     levels
	}
}

/// Converts a settings-defined available_models entry into a google_ai::Model.
pub fn available_model_to_google_model(available &AvailableModel) google.Model {
	return google.Model{
		id:                        available.name.clone()
		display_name:              if value := available.display_name {
			value.clone()
		} else {
			available.name.clone()
		}
		max_input_tokens:          available.max_tokens
		max_output_tokens:         none
		mode:                      available.mode or { google.GoogleModelMode{} }
		supported_thinking_levels: []
		default_thinking_level:    none
	}
}
