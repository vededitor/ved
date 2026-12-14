// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import json2

fn field(fields &map[string]chatcompletion.JsonValue, name string) ?chatcompletion.JsonValue {
	if name in fields { return fields[name].clone() }
	return none
}

fn required(fields &map[string]chatcompletion.JsonValue, name string) !chatcompletion.JsonValue {
	return field(fields, name.clone()) or { error('missing field ${name}') }
}

fn text_field(fields &map[string]chatcompletion.JsonValue, name string) !string {
	value := required(fields, name.clone())!
	return value.as_string() or { error('expected string field ${name}') }
}

fn optional_text(fields &map[string]chatcompletion.JsonValue, name string) !OptionalText {
	value := field(fields, name.clone()) or { return OptionalText{} }
	if value.is_null() { return OptionalText{} }
	return OptionalText{ present: true, text: value.as_string() or { return error('expected string field ${name}') } }
}

fn boolean(fields &map[string]chatcompletion.JsonValue, name string, defaulted bool) !bool {
	value := field(fields, name.clone()) or {
		if defaulted { return false }
		return error('missing field ${name}')
	}
	if value.text == 'true' { return true }
	if value.text == 'false' { return false }
	return error('expected boolean field ${name}')
}

fn unsigned(fields &map[string]chatcompletion.JsonValue, name string, defaulted bool) !u64 {
	value := field(fields, name.clone()) or {
		if defaulted { return 0 }
		return error('missing field ${name}')
	}
	return value.as_u64() or { error('expected unsigned integer field ${name}') }
}

struct OptionalU64 {
	value ?u64
}

fn optional_unsigned(fields &map[string]chatcompletion.JsonValue, name string) !OptionalU64 {
	value := field(fields, name.clone()) or { return OptionalU64{} }
	if value.is_null() { return OptionalU64{} }
	return OptionalU64{ value: value.as_u64() or { return error('expected unsigned integer field ${name}') } }
}

struct OptionalU32 {
	value ?u32
}

fn optional_u32(fields &map[string]chatcompletion.JsonValue, name string) !OptionalU32 {
	result := optional_unsigned(fields, name)!
	if number := result.value {
		if number > 0xffffffff { return error('integer exceeds u32') }
		return OptionalU32{ value: u32(number) }
	}
	return OptionalU32{}
}

fn float_field(fields &map[string]chatcompletion.JsonValue, name string) !f64 {
	value := field(fields, name) or { return 0 }
	return json2.decode[f64](value.text.clone(), strict: true)
}

fn array_field(fields &map[string]chatcompletion.JsonValue, name string, defaulted bool) ![]chatcompletion.JsonValue {
	value := field(fields, name.clone()) or {
		if defaulted { return []chatcompletion.JsonValue{} }
		return error('missing field ${name}')
	}
	return value.array()
}

fn string_array(value &chatcompletion.JsonValue) ![]string {
	mut result := []string{}
	for item in value.array()! {
		result << item.as_string() or { return error('expected string array') }
	}
	return result
}

fn quoted(text &string) string { return json2.encode(text.clone()) }

fn object_json(fields &map[string]string) string {
	mut keys := fields.keys()
	keys.sort()
	mut entries := []string{}
	for key in keys { entries << quoted(&key) + ':' + fields[key] }
	return '{' + entries.join(',') + '}'
}

fn string_option(value &OptionalText) ?string {
	if value.present { return value.text.clone() }
	return none
}

fn decode_tier(value &chatcompletion.JsonValue) !ModelContextTier {
	fields := value.object()!
	return ModelContextTier{ max_prompt_tokens: unsigned(&fields, 'max_prompt_tokens', true)!, input_cents_per_1m: float_field(&fields, 'input_price')!, output_cents_per_1m: float_field(&fields, 'output_price')!, cache_read_cents_per_1m: float_field(&fields, 'cache_read_price')!, cache_write_cents_per_1m: float_field(&fields, 'cache_write_price')! }
}

fn decode_billing(value &chatcompletion.JsonValue) !ModelBilling {
	fields := value.object()!
	mut multiplier := ?f64(none)
	if raw := field(&fields, 'multiplier') {
		if !raw.is_null() { multiplier = json2.decode[f64](raw.text.clone(), strict: true)! }
	}
	mut restricted := ?[]string(none)
	if raw := field(&fields, 'restricted_to') {
		if !raw.is_null() { restricted = string_array(&raw)! }
	}
	mut prices := []ModelTokenPrices{}
	if raw := field(&fields, 'token_prices') {
		if !raw.is_null() {
			price_fields := raw.object()!
			standard := required(&price_fields, 'default')!
			mut long_context := []ModelContextTier{}
			if tier := field(&price_fields, 'long_context') {
				if !tier.is_null() { long_context << decode_tier(&tier)! }
			}
			prices << ModelTokenPrices{ standard: decode_tier(&standard)!, long_context: long_context }
		}
	}
	return ModelBilling{ is_premium: boolean(&fields, 'is_premium', true)!, multiplier: multiplier, restricted_to: restricted, token_prices: prices }
}

fn decode_capabilities(value &chatcompletion.JsonValue) !ModelCapabilities {
	fields := value.object()!
	raw_supports := required(&fields, 'supports')!
	supports := raw_supports.object()!
	mut limits := ModelLimits{}
	if raw := field(&fields, 'limits') {
		fs := raw.object()!
		limits = ModelLimits{ max_context_window_tokens: unsigned(&fs, 'max_context_window_tokens', true)!, max_output_tokens: unsigned(&fs, 'max_output_tokens', true)!, max_prompt_tokens: unsigned(&fs, 'max_prompt_tokens', true)! }
	}
	mut effort := []string{}
	if raw := field(&supports, 'reasoning_effort') { effort = string_array(&raw)! }
	return ModelCapabilities{ family: text_field(&fields, 'family')!, limits: limits, model_type: text_field(&fields, 'type')!, tokenizer: optional_text(&fields, 'tokenizer')!, supports: ModelSupportedFeatures{ streaming: boolean(&supports, 'streaming', true)!, tool_calls: boolean(&supports, 'tool_calls', true)!, parallel_tool_calls: boolean(&supports, 'parallel_tool_calls', true)!, vision: boolean(&supports, 'vision', true)!, thinking: boolean(&supports, 'thinking', true)!, adaptive_thinking: boolean(&supports, 'adaptive_thinking', true)!, max_thinking_budget: (optional_u32(&supports, 'max_thinking_budget')!).value, min_thinking_budget: (optional_u32(&supports, 'min_thinking_budget')!).value, reasoning_effort: effort } }
}

pub fn deserialize_model(value &chatcompletion.JsonValue) !Model {
	fields := value.object()!
	billing := required(&fields, 'billing')!
	capabilities := required(&fields, 'capabilities')!
	vendor := text_field(&fields, 'vendor')!
	mut policy := []ModelPolicy{}
	if raw := field(&fields, 'policy') {
		if !raw.is_null() {
			fs := raw.object()!
			policy << ModelPolicy{ state: text_field(&fs, 'state')! }
		}
	}
	mut endpoints := []ModelSupportedEndpoint{}
	for item in array_field(&fields, 'supported_endpoints', true)! {
		endpoint := item.as_string() or { return error('expected endpoint string') }
		endpoints << match endpoint {
			'/chat/completions' { ModelSupportedEndpoint.chat_completions }
			'/responses' { .responses }
			'/v1/messages' { .messages }
			else { .unknown }
		}
	}
	return Model{
		billing:              decode_billing(&billing)!
		capabilities:         decode_capabilities(&capabilities)!
		model_id:             text_field(&fields, 'id')!
		name:                 text_field(&fields, 'name')!
		policy:               policy
		model_vendor:         match vendor {
			'OpenAI', 'Azure OpenAI' { .openai }
			'Google' { .google }
			'Anthropic' { .anthropic }
			'xAI' { .xai }
			else { .unknown }
		}
		is_chat_default:      boolean(&fields, 'is_chat_default', false)!
		is_chat_fallback:     boolean(&fields, 'is_chat_fallback', false)!
		model_picker_enabled: boolean(&fields, 'model_picker_enabled', false)!
		supported_endpoints:  endpoints
	}
}

pub fn deserialize_models_skip_errors(value &chatcompletion.JsonValue, host &Host) ![]Model {
	mut models := []Model{}
	for raw in value.array()! {
		model := deserialize_model(&raw) or {
			message := 'GitHub Copilot Chat model failed to deserialize: ${err.msg()}'
			host.log(.warning, &message)
			continue
		}
		models << model
	}
	return models
}

struct StringValue implements IClone {
	value ?string
}

fn optional_string_value(fields &map[string]chatcompletion.JsonValue, name string) !StringValue {
	text := optional_text(fields, name)!
	return StringValue{ value: string_option(&text) }
}
