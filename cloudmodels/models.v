// SPDX-License-Identifier: GPL-3.0-or-later
module cloudmodels

import sync.arc

pub fn provider_name(provider Provider) string {
	return match provider {
		.anthropic { 'Anthropic' }
		.open_ai { 'OpenAI' }
		.google { 'Google AI' }
		.x_ai { 'xAI' }
	}
}

pub fn upstream_provider_id(provider Provider) string {
	return match provider {
		.anthropic { 'anthropic' }
		.open_ai { 'openai' }
		.google { 'google' }
		.x_ai { 'x_ai' }
	}
}

// BEGIN translated source comments L582-L582
// Anthropic cannot offer Fable models with Zero Data Retention.
// END translated source comments
pub fn requires_data_retention(model &CloudModel) bool {
	// Anthropic cannot offer Fable models with Zero Data Retention.
	return model.id.starts_with(fable_model_prefix)
}

pub fn supports_explicit_compaction(model &CloudModel) bool {
	return model.provider in [.open_ai, .anthropic] && model.supports_server_side_compaction
}

// BEGIN translated source comments L500-L500
// Describe a model from the Zed cloud model list.
// END translated source comments
pub fn language_model(model &CloudModel, host &Host) LanguageModel {
	core := host.core.get()
	explicit := supports_explicit_compaction(model)
	mut levels := []LanguageModelEffortLevel{}
	for level in model.supported_effort_levels {
		levels << LanguageModelEffortLevel{
			name:                        level.name.clone()
			value:                       level.value.clone()
			is_default:                  level.is_default.present && level.is_default.value
			supports_disabling_thinking: level.supports_disabling_thinking
		}
	}
	mut reason := Text{}
	if model.is_disabled { reason = model.disabled_reason.clone() }
	mut fallback := Text{}
	if model.id.starts_with(fable_model_prefix) { fallback = some_text(fable_fallback_model_id) }
	mut minimum := Number{}
	if model.provider == .anthropic && explicit { minimum = some_number(50000) }
	updates := match model.provider {
		.anthropic { core.api.anthropic_system_messages(core.id, &model.id) }
		.open_ai { true }
		.google, .x_ai { false }
	}
	return LanguageModel{
		id:                                        model.id.clone()
		name:                                      model.display_name.clone()
		upstream_provider_id:                      upstream_provider_id(model.provider)
		upstream_provider_name:                    provider_name(model.provider)
		telemetry_id:                              'zed.dev/${model.id}'
		max_token_count:                           model.max_token_count
		is_latest:                                 model.is_latest
		disabled_reason:                           reason
		requires_data_retention:                   requires_data_retention(model)
		refusal_fallback_model_id:                 fallback
		supports_tools:                            model.supports_tools
		supports_images:                           model.supports_images
		supports_thinking:                         model.supports_thinking
		supports_disabling_thinking:               model.supports_disabling_thinking
		supports_fast_mode:                        model.supports_fast_mode
		supports_ultrafast_mode:                   false
		supports_system_prompt_updates:            updates
		supports_server_side_compaction:           model.supports_server_side_compaction
		supports_explicit_compaction:              explicit
		supports_explicit_compaction_output_limit: model.provider == .anthropic && explicit
		minimum_explicit_compaction_input_tokens:  minimum
		supported_effort_levels:                   levels
		supports_streaming_tools:                  model.supports_streaming_tools
		tool_choice_support:                       ToolChoiceSupport{ any: model.provider != .anthropic || core.api.anthropic_forced_tools(core.id, &model.id) }
		// Anthropic invalidates cached messages when tool_choice changes.
		// BEGIN translated source comments L563-L563
		// Anthropic invalidates cached messages when tool_choice changes.
		// END translated source comments
		prompt_compaction_strategy:                if model.provider in [.open_ai, .x_ai] {
			.preserve_request_prefix
		} else {
			.rebuild_prompt
		}
		supports_split_token_display:              model.provider in [.open_ai, .x_ai]
		max_output_tokens:                         some_number(model.max_output_tokens)
	}
}

pub fn new_model_lease(model CloudModel) ModelLease { return ModelLease{ core: arc.new(model) } }

pub fn (model &ModelLease) clone() ModelLease { return ModelLease{ core: model.core.clone() } }

@[markused]
pub fn (mut model ModelLease) drop() { model.core.drop() }

// Public reads own a snapshot, so the view remains valid after its Arc lease drops.
pub fn (model &ModelLease) get() CloudModel { return model.core.get().clone() }

fn model_ref(model &ModelLease) &CloudModel { return model.core.get() }

pub fn (model &ModelLease) strong_count() u64 { return model.core.strong_count() }

pub fn new_provider(host Host, app_version Text) CloudModelProvider {
	limiters := new_limiter_set(host.clone())
	return CloudModelProvider{ host: host, app_version: app_version, limiters: limiters }
}

pub fn (mut provider CloudModelProvider) refresh_models() ! {
	response := fetch_models_request(&provider.host, provider.host.auth_context())!
	provider.update_models(response)
	core := provider.host.core.get()
	core.api.notify(core.id)
}

pub fn fetch_models_request(host &Host, auth_context AuthContext) !ListModelsResponse {
	core := host.core.get()
	path := '/models'
	url := core.api.build_url(core.id, &path)!
	template := RequestTemplate{
		method:  'GET'
		url:     url.serialized.clone()
		headers: [Header{ name: 'x-zed-client-supports-x-ai', value: 'true' }]
	}
	response := authenticated_llm_request(host, auth_context, template) or {
		return error('failed to send list models request: ${err.msg()}')
	}
	body := read_body(&response)!
	if response.status >= 200 && response.status < 300 {
		return core.api.decode_models(core.id, &body)
	}
	return error('error listing models.\nStatus: ${response.status}\nBody: ${body}')
}

pub fn (mut provider CloudModelProvider) update_models(response ListModelsResponse) {
	mut incoming := response
	mut building_models := []ModelLease{}
	for incoming.models.len > 0 { building_models << new_model_lease(incoming.models.pop_left()) }
	models := building_models
	mut defaults := []ModelLease{}
	mut fast := []ModelLease{}
	mut recommended := []ModelLease{}
	if incoming.default_model.present {
		for index in 0 .. models.len {
			model := &models[index]
			if model_ref(model).id == incoming.default_model.value {
				defaults << model.clone()
				break
			}
		}
	}
	if incoming.default_fast_model.present {
		for index in 0 .. models.len {
			model := &models[index]
			if model_ref(model).id == incoming.default_fast_model.value {
				fast << model.clone()
				break
			}
		}
	}
	for id in incoming.recommended_models {
		for index in 0 .. models.len {
			model := &models[index]
			if model_ref(model).id == id {
				recommended << model.clone()
				break
			}
		}
	}
	provider.default_models = defaults
	provider.default_fast_models = fast
	provider.recommendations = recommended
	provider.model_list = models
}

pub fn (mut provider CloudModelProvider) clear_models() {
	provider.model_list.clear()
	provider.default_models.clear()
	provider.default_fast_models.clear()
	provider.recommendations.clear()
}

// BEGIN translated source comments L706-L706
// Return the current model configuration if the model list still contains it.
// The returned Arc lease owns a shared reference to that immutable configuration.
// END translated source comments
pub fn (provider &CloudModelProvider) config(model &LanguageModel) !ModelLease {
	for index in 0 .. provider.model_list.len {
		config := &provider.model_list[index]
		if model_ref(config).id == model.id { return config.clone() }
	}
	return CompletionError{ kind: .unavailable, detail: 'language model ${model.name} is unavailable' }
}

pub fn (provider &CloudModelProvider) check_data_retention_consent(config &CloudModel) ! {
	if requires_data_retention(config) && !provider.host.has_data_retention_consent() {
		return CompletionError{ kind: .data_retention_consent_required, detail: config.display_name.clone() }
	}
}

// A returned catalog owns additional Arc leases; the immutable models themselves
// remain shared. This keeps returned views valid after catalog refresh/clear.
pub fn (provider &CloudModelProvider) models() []ModelLease {
	mut result := []ModelLease{}
	for index in 0 .. provider.model_list.len { result << provider.model_list[index].clone() }
	return result
}

pub fn (provider &CloudModelProvider) default_model() ?ModelLease {
	if provider.default_models.len == 0 { return none }
	return provider.default_models[0].clone()
}

pub fn (provider &CloudModelProvider) default_fast_model() ?ModelLease {
	if provider.default_fast_models.len == 0 { return none }
	return provider.default_fast_models[0].clone()
}

pub fn (provider &CloudModelProvider) recommended_models() []ModelLease {
	mut result := []ModelLease{}
	for index in 0 .. provider.recommendations.len {
		result << provider.recommendations[index].clone()
	}
	return result
}

pub fn into_anthropic_model_mode(mode ModelMode) AnthropicModelMode {
	return AnthropicModelMode{ kind: if mode.kind == .thinking { .thinking } else { .default_mode }, budget_tokens: mode.budget_tokens }
}

@[markused]
pub fn (mut provider CloudModelProvider) drop() {
	provider.clear_models()
	provider.limiters.drop()
	provider.host.drop()
}
