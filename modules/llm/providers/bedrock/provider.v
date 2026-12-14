// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import sync.arc

pub struct BedrockLanguageModelProvider implements Owned, IClone {
pub:
	state StateHandle
}

pub fn new_provider(settings Settings, services NativeServices, environment map[string]string, cache_root string) BedrockLanguageModelProvider {
	return new_provider_with_cache(settings, services, environment, cache_root.trim_right('/') + '/bedrock/models.json')
}

pub fn new_provider_with_cache(settings Settings, services NativeServices, environment map[string]string, cache_path string) BedrockLanguageModelProvider {
	return BedrockLanguageModelProvider{ state: new_state_handle(new_state(settings, arc.new(services), cache_path, environment)) }
}

pub fn (provider &BedrockLanguageModelProvider) id() string { return provider_id }

pub fn (provider &BedrockLanguageModelProvider) name() string { return provider_name }

pub fn (provider &BedrockLanguageModelProvider) icon() string { return 'AiBedrock' }

pub fn (provider &BedrockLanguageModelProvider) observable_entity() StateHandle {
	return provider.state.clone()
}

pub fn (provider &BedrockLanguageModelProvider) is_authenticated() bool {
	return provider.state.snapshot().auth != none
}

pub fn (provider &BedrockLanguageModelProvider) authenticate(now i64) TaskTicket {
	return provider.state.update[TaskTicket](fn [now] (mut state State) TaskTicket {
		return state.authenticate(now)
	})
}

pub fn (provider &BedrockLanguageModelProvider) refresh_models(now i64) {
	provider.state.update[bool](fn [now] (mut state State) bool {
		// Replacing this owner cancels the previous hourly catalog loop.
		state.refresh_capability_catalog_task = none
		if state.is_authenticated() { state.refresh_capability_catalog(true, now) }
		state.restart_fetch_models_task(now)
		state.notifications++
		return true
	})
}

pub fn (provider &BedrockLanguageModelProvider) bedrock_models() []ModelConfig {
	state := provider.state.snapshot()
	allow_global := state.settings.allow_global or { false }
	mut converse := map[string]ConverseModel{}
	if catalog := state.model_catalog_copy() {
		for model in catalog.models {
			if !model.global || allow_global { converse[model.id.clone()] = model.clone() }
		}
	} else {
		custom_endpoint := if endpoint := state.settings.endpoint {
			endpoint.len > 0
		} else {
			false
		}
		if state.auth != none && (custom_endpoint || state.list_models_error != none) {
			region := bedrock_region(&state.settings, &state.environment)
			for model in state.capability_catalog.models {
				if (!model.global || allow_global) && (model.regions.len == 0 || region in model.regions) {
					converse[model.id.clone()] = model.clone()
				}
			}
		}
	}
	for model in state.settings.available_models {
		converse[model.name.clone()] = converse_model_from_settings(&model, state.model_catalog_copy(), &state.capability_catalog)
	}
	mut keys := converse.keys()
	keys.sort()
	mut result := []ModelConfig{}
	for key in keys { result << ModelConfig{ kind: .converse, converse: converse[key].clone() } }
	mut mantle := map[string]MantleModel{}
	for model in state.settings.mantle_available_models {
		mut known := ?ConverseModel(none)
		if catalog := state.model_catalog_copy() {
			known = catalog.model_for_request_id(&model.name)
		}
		if known == none { known = state.capability_catalog.model_for_request_id(&model.name) }
		mut foundation := ?string(none)
		if value := known { foundation = value.base_model_id.clone() }
		mantle[model.name.clone()] = MantleModel{ name: model.name.clone(), known_foundation_model_id: foundation, display_name: model.display_name, max_tokens: model.max_tokens, max_output_tokens: model.max_output_tokens, protocol: mantle_protocol_from_settings(model.protocol), supports_tools: model.supports_tools or { false }, supports_images: model.supports_images or { false }, supports_thinking: model.supports_thinking or { false } }
	}
	mut mantle_keys := mantle.keys()
	mantle_keys.sort()
	for key in mantle_keys {
		config := ModelConfig{ kind: .mantle, mantle: mantle[key].clone() }
		mut found := false
		for i, existing in result {
			if existing.converse.id == key {
				result[i] = config.clone()
				found = true
				break
			}
		}
		if !found { result << config.clone() }
	}
	return result
}

fn config_id(config &ModelConfig) string {
	return if config.kind == .converse {
		config.converse.id.clone()
	} else {
		config.mantle.name.clone()
	}
}

pub fn (provider &BedrockLanguageModelProvider) offered_language_model(config &ModelConfig, models &[]ModelConfig) LanguageModel {
	mut model := language_model(config)
	if config.kind == .converse && config.converse.route == .automatic {
		if id := anthropic_model_id(&config.converse) {
			if id.starts_with('claude-fable-5') {
				for target in models {
					if target.kind == .converse && target.converse.id == fable_fallback_model_id && target.converse.route == .automatic {
						model.refusal_fallback_model_id = fable_fallback_model_id
						break
					}
				}
			}
		}
	}
	return model
}

pub fn (provider &BedrockLanguageModelProvider) preferred_model(prefix &string) ?LanguageModel {
	models := provider.bedrock_models()
	state := provider.state.snapshot()
	mut selected := -1
	mut selected_id := ''
	for i, config in models {
		id := config_id(&config)
		if !id.starts_with(*prefix) { continue }
		mut active := true
		if catalog := state.model_catalog_copy() {
			if model := catalog.model_for_request_id(&id) { active = model.active }
		}
		if active && (selected < 0 || id > selected_id) {
			selected = i
			selected_id = id.clone()
		}
	}
	if selected < 0 { return none }
	return provider.offered_language_model(&models[selected], &models)
}

pub fn (provider &BedrockLanguageModelProvider) default_model() ?LanguageModel {
	prefix := 'anthropic.claude-sonnet-'
	return provider.preferred_model(&prefix)
}

pub fn (provider &BedrockLanguageModelProvider) default_fast_model() ?LanguageModel {
	prefix := 'anthropic.claude-haiku-'
	return provider.preferred_model(&prefix)
}

pub fn (provider &BedrockLanguageModelProvider) provided_models() []LanguageModel {
	models := provider.bedrock_models()
	mut result := []LanguageModel{}
	for model in models { result << provider.offered_language_model(&model, &models) }
	return result
}

pub fn (provider &BedrockLanguageModelProvider) config(model &LanguageModel) !ModelConfig {
	for config in provider.bedrock_models() {
		if config_id(&config) == model.id { return config.clone() }
	}
	return error('Amazon Bedrock model `${model.id}` is no longer available')
}

pub fn (provider &BedrockLanguageModelProvider) resolve_request_auth(now i64) AuthResolution {
	return provider.state.update[AuthResolution](fn [now] (mut state State) AuthResolution {
		environment := state.environment.clone()
		return state.resolve_cached_request_auth(&environment, now)
	})
}

pub fn (provider &BedrockLanguageModelProvider) resolve_request_auth_with(environment map[string]string, now i64) AuthResolution {
	return provider.state.update[AuthResolution](fn [environment, now] (mut state State) AuthResolution {
		return state.resolve_cached_request_auth(&environment, now)
	})
}

pub fn example_summary() string {
	model := ConverseModel{ id: 'example', request_id: 'example', display_name: 'Example', max_tokens: 4096 }
	request := LanguageModelRequest{ messages: [RequestMessage{ role: .user, content: [Content{ kind: .text, text: 'Hello' }] }] }
	converted := into_bedrock(request, &model, none, none) or { return 'Bedrock conversion failed: ${err}' }
	return 'Bedrock: ${converted.messages.len} Converse message; credential and transport adapters explicit'
}
