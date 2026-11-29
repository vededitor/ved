// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import crypto.sha256

pub fn auth_method_from_settings(value AuthMethod) AuthMethod { return value }

pub fn mantle_protocol_from_settings(value MantleProtocol) MantleProtocol { return value }

pub fn thinking_from_settings(value ?ThinkingSettings) ?ConverseThinking {
	if config := value {
		if config.is_enabled_value && !config.enabled { return none }
		if config.adaptive or { false } {
			mut efforts := ['low', 'medium', 'high']
			if config.has_xhigh or { false } { efforts << 'xhigh' }
			efforts << 'max'
			return ConverseThinking{ kind: .adaptive, efforts: efforts }
		}
		return ConverseThinking{ kind: .budget, budget_tokens: config.budget_tokens or { 4096 } }
	}
	return none
}

pub fn (thinking &ConverseThinking) is_always_on() bool {
	return match thinking.kind {
		.budget { false }
		.adaptive { thinking.always_on }
		.reasoning { !thinking.supports_none }
	}
}

pub fn (catalog &Catalog) model_for_request_id(id &string) ?ConverseModel {
	for model in catalog.models {
		if model.id == *id || model.request_id == *id || model.base_model_id == *id {
			return model.clone()
		}
	}
	return none
}

fn base_model_id(id &string) string {
	// Native bedrock::base_model_id strips cross-region route prefixes.
	for prefix in ['us.', 'eu.', 'apac.', 'global.'] {
		if id.starts_with(prefix) { return id[prefix.len..].clone() }
	}
	return id.clone()
}

pub fn converse_model_from_settings(model &AvailableModel, catalog ?Catalog, capabilities &Catalog) ConverseModel {
	mut known := ?ConverseModel(none)
	if account := catalog { known = account.model_for_request_id(&model.name) }
	if known == none { known = capabilities.model_for_request_id(&model.name) }
	mut result := ConverseModel{
		id:                   model.name.clone()
		request_id:           model.name.clone()
		base_model_id:        base_model_id(&model.name)
		route:                .pinned
		display_name:         model.display_name or { model.name.clone() }
		max_tokens:           model.max_tokens
		max_output_tokens:    model.max_output_tokens or { 4096 }
		default_temperature:  model.default_temperature
		supports_temperature: model.default_temperature != none
		supports_tool_use:    model.supports_tools or { false }
		supports_images:      model.supports_images or { false }
		supports_caching:     model.cache_configuration
		thinking:             thinking_from_settings(model.thinking)
	}
	if k := known {
		result.base_model_id = k.base_model_id.clone()
		result.foundation_model_known = k.foundation_model_known
		if model.display_name == none { result.display_name = k.display_name.clone() }
		if model.max_output_tokens == none { result.max_output_tokens = k.max_output_tokens }
		result.supports_temperature = k.supports_temperature
		if model.supports_tools == none { result.supports_tool_use = k.supports_tool_use }
		if model.supports_images == none { result.supports_images = k.supports_images }
		result.supports_caching = result.supports_caching || k.supports_caching
		if t := k.thinking {
			mut adjusted := t.clone()
			if settings := model.thinking {
				if !settings.is_enabled_value && adjusted.kind == .budget {
					if budget := settings.budget_tokens { adjusted.budget_tokens = budget }
				}
			}
			result.thinking = adjusted
		}
	}
	always_on := always_reasons(&result)
	result.supports_temperature = result.supports_temperature && !always_on
	if setting := model.thinking {
		result.thinking_disabled = setting.is_enabled_value && !setting.enabled && !always_on
	}
	return result
}

pub fn anthropic_model_id(model &ConverseModel) ?string {
	index := model.base_model_id.last_index('anthropic.') or { return none }
	return model.base_model_id[index + 'anthropic.'.len..].clone()
}

pub fn thinks_by_default(model &ConverseModel) bool {
	if id := anthropic_model_id(model) {
		return id in ['claude-opus-5', 'claude-sonnet-5', 'claude-haiku-5-5']
	}
	return false
}

pub fn is_openai_model(model &ConverseModel) bool {
	return model.base_model_id.starts_with('openai.')
}

pub fn reasoning_source(model &ConverseModel) string {
	if model.foundation_model_known { return model.base_model_id.clone() }
	// Keep undiscovered request identities opaque; do not replay signed history
	// after discovery identifies a different foundation model.
	return 'sha256:' + sha256.hexhash(model.request_id)
}

// These two small anthropic dependency predicates are translated from the same
// pinned upstream revision, rather than defaulting missing capabilities to true.
pub fn supports_forced_tool_use(model &ConverseModel) bool {
	if id := anthropic_model_id(model) {
		return id !in ['claude-fable-5-2', 'claude-mythos-5-2', 'claude-opus-5-5', 'claude-fable-5-1',
			'claude-mythos-5-1', 'claude-sonnet-5-5']
	}
	return true
}

fn binds_thinking_blocks(id &string) bool {
	if !id.starts_with('claude-') { return false }
	parts := id[7..].split('-')
	if parts.len < 2 || parts.len > 3 { return false }
	if parts[1].len == 0 || !parts[1].bytes().all(it >= `0` && it <= `9`) { return false }
	major := parts[1].int()
	mut minor := 0
	if parts.len == 3 {
		if parts[2].len == 0 || !parts[2].bytes().all(it >= `0` && it <= `9`) { return false }
		minor = parts[2].int()
	}
	if major > 255 || minor > 255 { return false }
	threshold := match parts[0] {
		'opus', 'sonnet', 'haiku' { 5 }
		'fable', 'mythos' { 1 }
		else { return false }
	}
	return major > 5 || (major == 5 && minor >= threshold)
}

pub fn always_reasons(model &ConverseModel) bool {
	if value := model.thinking { return value.is_always_on() }
	return false
}

pub fn converse_telemetry_id(model &ConverseModel) string {
	return 'bedrock/' + if model.foundation_model_known {
		model.base_model_id.clone()
	} else {
		'custom'
	}
}

fn effort_label(value &string) string {
	return match *value {
		'xhigh' { 'XHigh' }
		'low' { 'Low' }
		'medium' { 'Medium' }
		'high' { 'High' }
		'max' { 'Max' }
		else { value.clone() }
	}
}

pub fn converse_language_model(model &ConverseModel) LanguageModel {
	mut efforts := []EffortLevel{}
	if thinking := model.thinking {
		if !model.thinking_disabled && thinking.kind != .budget {
			for effort in thinking.efforts {
				efforts << EffortLevel{ name: effort_label(&effort), value: effort.clone(), is_default: effort == thinking.default_effort }
			}
		}
	}
	return LanguageModel{
		id:                          model.id.clone()
		name:                        model.display_name.clone()
		telemetry_id:                converse_telemetry_id(model)
		max_tokens:                  model.max_tokens
		max_output_tokens:           model.max_output_tokens
		supports_tools:              model.supports_tool_use
		supports_images:             model.supports_images
		supports_thinking:           model.thinking != none && !model.thinking_disabled
		supports_disabling_thinking: !always_reasons(model)
		supported_effort_levels:     efforts
		tool_auto:                   model.supports_tool_use
		tool_any:                    model.supports_tool_use && supports_forced_tool_use(model)
		tool_none:                   model.supports_tool_use
	}
}

pub fn mantle_default_reasoning_effort(model &MantleModel) ?string {
	if model.supports_thinking { return 'medium' }
	return none
}

pub fn mantle_selected_reasoning_effort(request &LanguageModelRequest, model &MantleModel) ?string {
	if !model.supports_thinking { return none }
	if !request.thinking_allowed { return 'none' }
	if effort := request.thinking_effort {
		if effort in ['minimal', 'low', 'medium', 'high', 'xhigh'] { return effort.clone() }
	}
	return mantle_default_reasoning_effort(model)
}

pub fn mantle_supported_effort_levels(model &MantleModel) []EffortLevel {
	mut result := []EffortLevel{}
	default_effort := mantle_default_reasoning_effort(model) or { return result }
	for effort in ['low', 'medium', 'high', 'xhigh'] {
		result << EffortLevel{ name: effort_label(&effort), value: effort.clone(), is_default: effort == default_effort }
	}
	return result
}

pub fn (model &MantleModel) resolved_display_name() string {
	return model.display_name or { model.name.clone() }
}

pub fn (model &MantleModel) resolved_max_output_tokens() u64 {
	return model.max_output_tokens or { 4096 }
}

pub fn mantle_language_model(model &MantleModel) LanguageModel {
	foundation := model.known_foundation_model_id or { 'custom' }
	return LanguageModel{
		id:                           model.name.clone()
		name:                         model.resolved_display_name()
		telemetry_id:                 'bedrock-mantle/${foundation}'
		max_tokens:                   model.max_tokens or { 0 }
		max_output_tokens:            model.resolved_max_output_tokens()
		supports_tools:               model.supports_tools
		supports_images:              model.supports_images
		supports_thinking:            model.supports_thinking
		supported_effort_levels:      mantle_supported_effort_levels(model)
		supports_split_token_display: true
		tool_auto:                    model.supports_tools
		tool_any:                     model.supports_tools
		tool_none:                    true
	}
}

pub fn language_model(config &ModelConfig) LanguageModel {
	return match config.kind {
		.converse { converse_language_model(&config.converse) }
		.mantle { mantle_language_model(&config.mantle) }
	}
}
