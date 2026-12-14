// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.agent.copilotmodel

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub enum ModelSupportedEndpoint {
	chat_completions
	responses
	messages
	unknown
}

pub enum ModelVendor {
	openai
	google
	anthropic
	xai
	unknown
}

pub struct ModelContextTier implements Copy {
pub:
	max_prompt_tokens        u64
	input_cents_per_1m       f64
	output_cents_per_1m      f64
	cache_read_cents_per_1m  f64
	cache_write_cents_per_1m f64
}

pub struct ModelTokenPrices implements IClone {
pub:
	standard     ModelContextTier
	long_context []ModelContextTier
}

pub struct ModelBilling implements IClone {
pub:
	is_premium    bool
	multiplier    ?f64
	restricted_to ?[]string
	token_prices  []ModelTokenPrices
}

pub fn (billing &ModelBilling) max_prompt_tokens_before_surcharge() ?u64 {
	if billing.token_prices.len == 0 { return none }
	prices := &billing.token_prices[0]
	if prices.long_context.len == 0 { return none }
	long_context := &prices.long_context[0]
	standard := &prices.standard
	surcharge := long_context.input_cents_per_1m > standard.input_cents_per_1m || long_context.output_cents_per_1m > standard.output_cents_per_1m || long_context.cache_read_cents_per_1m > standard.cache_read_cents_per_1m || long_context.cache_write_cents_per_1m > standard.cache_write_cents_per_1m
	if surcharge && standard.max_prompt_tokens > 0 { return standard.max_prompt_tokens }
	return none
}

pub struct ModelTokenCost implements Copy {
pub:
	input_dollars_per_1m  f64
	output_dollars_per_1m f64
}

pub struct ModelLimits implements Copy {
pub:
	max_context_window_tokens u64
	max_output_tokens         u64
	max_prompt_tokens         u64
}

pub struct ModelSupportedFeatures implements IClone {
pub:
	streaming           bool
	tool_calls          bool
	parallel_tool_calls bool
	vision              bool
	thinking            bool
	adaptive_thinking   bool
	max_thinking_budget ?u32
	min_thinking_budget ?u32
	reasoning_effort    []string
}

pub struct ModelCapabilities implements IClone {
pub:
	family     string
	limits     ModelLimits
	supports   ModelSupportedFeatures
	model_type string
	tokenizer  OptionalText
}

pub struct ModelPolicy implements IClone {
pub:
	state string
}

pub struct Model implements IClone {
pub:
	billing              ModelBilling
	capabilities         ModelCapabilities
	model_id             string
	name                 string
	policy               []ModelPolicy
	model_vendor         ModelVendor
	is_chat_default      bool
	is_chat_fallback     bool
	model_picker_enabled bool
	supported_endpoints  []ModelSupportedEndpoint
}

pub fn (model &Model) uses_streaming() bool { return model.capabilities.supports.streaming }

pub fn (model &'a Model) id['a]() &'a string { return &model.model_id }

pub fn (model &'a Model) display_name['a]() &'a string { return &model.name }

pub fn (model &Model) max_token_count() u64 {
	full_window := model.capabilities.limits.max_context_window_tokens
	if standard := model.billing.max_prompt_tokens_before_surcharge() {
		output := model.capabilities.limits.max_output_tokens
		sum := if standard > u64(0xffffffffffffffff) - output {
			u64(0xffffffffffffffff)
		} else {
			standard + output
		}
		return if sum < full_window { sum } else { full_window }
	}
	return full_window
}

pub fn (model &Model) max_prompt_tokens() ?u64 {
	// The advertised prompt limit can describe the long-context tier.
	limit := model.capabilities.limits.max_prompt_tokens
	if standard := model.billing.max_prompt_tokens_before_surcharge() {
		return if limit > 0 && limit < standard { limit } else { standard }
	}
	if limit > 0 { return limit }
	return none
}

pub fn (model &Model) max_output_tokens() ?u64 {
	value := model.capabilities.limits.max_output_tokens
	if value > 0 { return value }
	return none
}

pub fn (model &Model) supports_tools() bool { return model.capabilities.supports.tool_calls }

pub fn (model &Model) vendor() ModelVendor { return model.model_vendor }

pub fn (model &Model) supports_vision() bool { return model.capabilities.supports.vision }

pub fn (model &Model) supports_parallel_tool_calls() bool {
	return model.capabilities.supports.parallel_tool_calls
}

pub fn (model &'a Model) tokenizer['a]() ?&'a string {
	if model.capabilities.tokenizer.present { return &model.capabilities.tokenizer.text }
	return none
}

pub fn (model &Model) supports_response() bool {
	return ModelSupportedEndpoint.responses in model.supported_endpoints
}

pub fn (model &Model) supports_messages() bool {
	return ModelSupportedEndpoint.messages in model.supported_endpoints
}

pub fn (model &Model) supports_thinking() bool { return model.capabilities.supports.thinking }

pub fn (model &Model) supports_adaptive_thinking() bool {
	return model.capabilities.supports.adaptive_thinking
}

pub fn (model &Model) can_think() bool {
	return model.supports_thinking() || model.supports_adaptive_thinking() || model.max_thinking_budget() != none || model.capabilities.supports.reasoning_effort.len > 0
}

pub fn (model &Model) max_thinking_budget() ?u32 {
	return model.capabilities.supports.max_thinking_budget
}

pub fn (model &Model) min_thinking_budget() ?u32 {
	return model.capabilities.supports.min_thinking_budget
}

pub fn (model &'a Model) reasoning_effort_levels['a]() &'a []string {
	return &model.capabilities.supports.reasoning_effort
}

pub fn (model &'a Model) family['a]() &'a string { return &model.capabilities.family }

pub fn (model &Model) multiplier() ?f64 { return model.billing.multiplier }

pub fn (model &Model) token_cost() ?ModelTokenCost {
	if model.billing.token_prices.len == 0 { return none }
	prices := model.billing.token_prices[0].standard
	return ModelTokenCost{ input_dollars_per_1m: prices.input_cents_per_1m / 100.0, output_dollars_per_1m: prices.output_cents_per_1m / 100.0 }
}

// Bridge to the already translated provider without changing its public API.
pub fn (model &Model) provider_model() copilotmodel.Model {
	mut token_cost := ?copilotmodel.TokenCost(none)
	if cost := model.token_cost() {
		token_cost = copilotmodel.TokenCost{ input_dollars_per_1m: cost.input_dollars_per_1m, output_dollars_per_1m: cost.output_dollars_per_1m }
	}
	return copilotmodel.Model{ id: model.model_id.clone(), display_name: model.name.clone(), supports_tools: model.supports_tools(), supports_vision: model.supports_vision(), can_think: model.can_think(), supports_messages: model.supports_messages(), supports_response: model.supports_response(), supports_thinking: model.supports_thinking(), supports_adaptive_thinking: model.supports_adaptive_thinking(), uses_streaming: model.uses_streaming(), reasoning_effort_levels: model.capabilities.supports.reasoning_effort.clone(), token_cost: token_cost, multiplier: model.multiplier(), max_token_count: model.max_token_count(), max_prompt_tokens: model.max_prompt_tokens(), max_output_tokens: model.max_output_tokens(), min_thinking_budget: model.min_thinking_budget(), max_thinking_budget: model.max_thinking_budget() }
}

fn usable_chat_model(model &Model) bool {
	return model.capabilities.model_type == 'chat' && (model.policy.len == 0 || model.policy[0].state == 'enabled')
}

pub fn chat_models(all_models []Model) []Model {
	mut any_picker := false
	for model in all_models {
		if model.model_picker_enabled && usable_chat_model(&model) {
			any_picker = true
			break
		}
	}
	mut result := []Model{}
	for model in all_models {
		if usable_chat_model(&model) && (if any_picker {
			model.model_picker_enabled
		} else {
			model.is_chat_default
		}) {
			result << model.clone()
		}
	}
	for i, model in result {
		if model.is_chat_default {
			if i > 0 {
				first := result[i].clone()
				result.delete(i)
				result.insert(0, first)
			}
			break
		}
	}
	return result
}
