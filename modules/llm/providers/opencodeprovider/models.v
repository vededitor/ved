// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire

pub fn reasoning_effort_display(effort wire.ReasoningEffort) (string, string) {
	return match effort {
		.none { 'None', 'none' }
		.minimal { 'Minimal', 'minimal' }
		.low { 'Low', 'low' }
		.medium { 'Medium', 'medium' }
		.high { 'High', 'high' }
		.xhigh { 'XHigh', 'xhigh' }
		.max { 'Max', 'max' }
	}
}

pub fn model_supports_thinking(model &Model) bool {
	if levels := model.reasoning_effort_levels {
		for effort in levels { if effort != .none { return true } }
	}
	return false
}

pub fn settings(mut host Host) OpenCodeSettings { return host.settings() }

pub fn subscription_enabled(subscription Subscription, settings &OpenCodeSettings) bool {
	return if subscription == .zen { settings.show_zen_models } else { settings.show_go_models }
}

pub fn api_url(settings &OpenCodeSettings) string {
	return if settings.api_url.len == 0 { opencode_api_url } else { settings.api_url.clone() }
}

pub fn model_id(model &Model, subscription Subscription) string { return '${subscription.id_prefix()}/${model.name}' }

pub fn language_model(discovered &DiscoveredModel, subscription Subscription, mut host Host) LanguageModel {
	model := &discovered.model
	mut effort_levels := []core.LanguageModelEffortLevel{}
	mut disabling := false
	if source_levels := model.reasoning_effort_levels {
		mut levels := []wire.ReasoningEffort{}
		for effort in source_levels {
			if effort == .none { disabling = true } else { levels << effort }
		}
		if levels.len > 0 {
			mut default_index := levels.len - 1
			if wire.ReasoningEffort.max in levels {
				for preferred in [wire.ReasoningEffort.high, .medium, .low, .minimal] {
					index := levels.index(preferred)
					if index >= 0 { default_index = index; break }
				}
			}
			for index, effort in levels {
				name, value := reasoning_effort_display(effort)
				effort_levels << core.LanguageModelEffortLevel{ name: core.shared_string(name), value: core.shared_string(value), is_default: index == default_index }
			}
		}
	}
	display := if model.display_name.present { model.display_name.value.clone() } else { model.name.clone() }
	mut result := host.new_language_model(ModelInit{ id: model_id(model, subscription), name: '${subscription.display_name()}: ${display}', provider_id: provider_id, provider_name: provider_name, telemetry_id: 'opencode/${subscription.id_prefix()}/${model.name}', max_tokens: model.max_tokens })
	result.supports_tools = true
	result.supports_images = discovered.supports_images
	result.supports_thinking = discovered.supports_thinking
	result.supports_disabling_thinking = disabling
	result.supported_effort_levels = effort_levels
	result.tool_choice_auto = true
	result.tool_choice_any = true
	// Google models don't support None tool choice
	result.tool_choice_none = model.protocol != .google
	result.max_output_tokens = if limit := model.max_output_tokens { limit } else { none }
	return result
}

/// Every model this provider offers, keyed by id: discovered models of
/// enabled subscriptions, with settings entries added or overriding them.
pub fn (provider &Provider) opencode_models(mut host Host) []ModelConfig {
	config := settings(mut host)
	mut models := map[string]ModelConfig{}
	mut guard := provider.state.read()
	for subscription in [Subscription.zen, .go] {
		if !subscription_enabled(subscription, &config) { continue }
		for entry in guard.get().discovered_models {
			if entry.subscription == subscription && entry.present {
				for model in entry.models {
					key := model_id(&model.model, subscription)
					models[key] = ModelConfig{ id: key.clone(), model: model.clone(), subscription: subscription }
				}
			}
		}
	}
	guard.drop()
	for configured in config.available_models {
		protocol := configured.protocol or { ApiProtocol.open_ai_chat } // default fallback
		subscription := configured.subscription or { Subscription.zen }
		if !subscription_enabled(subscription, &config) { continue }
		custom := Model{ name: configured.name.clone(), display_name: configured.display_name.clone(), max_tokens: configured.max_tokens, max_output_tokens: configured.max_output_tokens, protocol: protocol, reasoning_effort_levels: if levels := configured.reasoning_effort_levels { levels.clone() } else { none }, custom_model_api_url: configured.custom_model_api_url.clone(), interleaved_reasoning: configured.interleaved_reasoning }
		key := model_id(&custom, subscription)
		thinking := model_supports_thinking(&custom)
		models[key] = ModelConfig{ id: key.clone(), model: DiscoveredModel{ model: custom, supports_images: true, supports_thinking: thinking }, subscription: subscription }
	}
	mut keys := models.keys()
	keys.sort()
	mut result := []ModelConfig{}
	for key in keys { result << models[key].clone() }
	return result
}

/// The current configuration of `model` and the subscription serving it,
/// if this provider still offers it.
pub fn (provider &Provider) config(model &LanguageModel, mut host Host) !ModelConfig {
	for entry in provider.opencode_models(mut host) {
		if entry.id == model.id { return entry.clone() }
	}
	return core.LanguageModelCompletionError{ kind: .model_unavailable, provider: model.provider_name.clone(), model_name: model.id.clone() }
}

pub fn (provider &Provider) base_api_url(config &DiscoveredModel, subscription Subscription, mut host Host) string {
	if config.model.custom_model_api_url.present && config.model.custom_model_api_url.value.len > 0 {
		return config.model.custom_model_api_url.value.clone()
	}
	// Combine base URL with subscription path suffix
	current := settings(mut host)
	base := api_url(&current)
	return base.trim_right('/') + subscription.api_path_suffix()
}

pub fn (provider &Provider) current_api_key(mut host Host) KeyValues {
	current := settings(mut host)
	url := api_url(&current)
	mut guard := provider.state.read()
	defer { guard.drop() }
	return host.key_for_url(&guard.get().api_key_state, &url)
}

pub fn (_ &Provider) custom_headers(mut host Host) []wire.Header {
	current := settings(mut host)
	return current.custom_headers.clone()
}

pub fn (provider &Provider) provided_models(mut host Host) []LanguageModel {
	mut models := []LanguageModel{}
	for entry in provider.opencode_models(mut host) { models << language_model(&entry.model, entry.subscription, mut host) }
	return models
}
