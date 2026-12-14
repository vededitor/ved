// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import json2

pub fn deserialize_content(value &chatcompletion.JsonValue) !ChatMessageContent {
	if text := value.as_string() { return content_from_string(text) }
	mut parts := []ChatMessagePart{}
	for raw in value.array()! {
		fields := raw.object()!
		kind := text_field(&fields, 'type')!
		match kind {
			'text' { parts << ChatMessagePart{ kind: .text, text: text_field(&fields, 'text')! } }
			'image_url' {
				image_value := required(&fields, 'image_url')!
				image_fields := image_value.object()!
				parts << ChatMessagePart{ kind: .image, image_url: ImageUrl{ url: text_field(&image_fields, 'url')! } }
			}
			else { return error('unknown message content type ${kind}') }
		}
	}
	return ChatMessageContent{ multipart: true, parts: parts }
}

pub fn deserialize_tool_call(value &chatcompletion.JsonValue) !ToolCall {
	fields := value.object()!
	if text_field(&fields, 'type')! != 'function' { return error('unknown tool call type') }
	function_value := required(&fields, 'function')!
	function_fields := function_value.object()!
	return ToolCall{ id: text_field(&fields, 'id')!, function: FunctionContent{ name: text_field(&function_fields, 'name')!, arguments: text_field(&function_fields, 'arguments')!, thought_signature: (optional_string_value(&function_fields, 'thought_signature')!).value } }
}

pub fn deserialize_message(value &chatcompletion.JsonValue) !ChatMessage {
	fields := value.object()!
	role_text := text_field(&fields, 'role')!
	role := match role_text {
		'assistant' { MessageRole.assistant }
		'user' { .user }
		'system' { .system }
		'tool' { .tool }
		else { return error('unknown chat message role ${role_text}') }
	}
	raw_content := required(&fields, 'content')!
	content := if role == .system {
		content_from_string(raw_content.as_string() or { return error('system content must be a string') })
	} else {
		deserialize_content(&raw_content)!
	}
	mut calls := []ToolCall{}
	if role == .assistant {
		for raw in array_field(&fields, 'tool_calls', true)! {
			calls << deserialize_tool_call(&raw)!
		}
	}
	mut opaque := StringValue{}
	mut reasoning := StringValue{}
	if role == .assistant {
		opaque = optional_string_value(&fields, 'reasoning_opaque')!
		reasoning = optional_string_value(&fields, 'reasoning_text')!
	}
	call_id := if role == .tool { text_field(&fields, 'tool_call_id')! } else { '' }
	return ChatMessage{ role: role, content: content, tool_calls: calls, reasoning_opaque: opaque.value, reasoning_text: reasoning.value, tool_call_id: call_id }
}

pub fn deserialize_request(text &string) !Request {
	value := chatcompletion.parse_json(text)!
	fields := value.object()!
	mut messages := []ChatMessage{}
	for raw in array_field(&fields, 'messages', false)! { messages << deserialize_message(&raw)! }
	mut tools := []Tool{}
	for raw in array_field(&fields, 'tools', true)! {
		fs := raw.object()!
		if text_field(&fs, 'type')! != 'function' { return error('unknown tool type') }
		raw_function := required(&fs, 'function')!
		ff := raw_function.object()!
		tools << Tool{ function: Function{ name: text_field(&ff, 'name')!, description: text_field(&ff, 'description')!, parameters: required(&ff, 'parameters')! } }
	}
	mut choice := ?ToolChoice(none)
	raw_choice := optional_text(&fields, 'tool_choice')!
	if raw_choice.present {
		choice = match raw_choice.text {
			'auto' { ToolChoice.auto }
			'required' { .required }
			'none' { .none }
			else { return error('unknown tool choice') }
		}
	}
	temperature := required(&fields, 'temperature')!
	return Request{
		n:               unsigned(&fields, 'n', false)!
		stream:          boolean(&fields, 'stream', false)!
		temperature:     json2.decode[f32](temperature.text.clone(),
			strict: true
		)!
		model:           text_field(&fields, 'model')!
		messages:        messages
		max_tokens:      (optional_unsigned(&fields, 'max_tokens')!).value
		tools:           tools
		tool_choice:     choice
		thinking_budget: (optional_u32(&fields, 'thinking_budget')!).value
	}
}

fn (tier &ModelContextTier) to_json() string {
	return '{"max_prompt_tokens":' + tier.max_prompt_tokens.str() + ',"input_price":' + json2.encode(tier.input_cents_per_1m) + ',"output_price":' + json2.encode(tier.output_cents_per_1m) + ',"cache_read_price":' + json2.encode(tier.cache_read_cents_per_1m) + ',"cache_write_price":' + json2.encode(tier.cache_write_cents_per_1m) + '}'
}

fn (billing &ModelBilling) to_json() string {
	mut fields := {
		'is_premium':    billing.is_premium.str()
		'multiplier':    'null'
		'restricted_to': 'null'
		'token_prices':  'null'
	}
	if value := billing.multiplier { fields['multiplier'] = json2.encode(value) }
	if plans := billing.restricted_to { fields['restricted_to'] = json2.encode(plans) }
	if billing.token_prices.len > 0 {
		prices := &billing.token_prices[0]
		long_context := if prices.long_context.len > 0 {
			prices.long_context[0].to_json()
		} else {
			'null'
		}
		fields['token_prices'] = '{"default":' + prices.standard.to_json() + ',"long_context":' + long_context + '}'
	}
	return object_json(&fields)
}

fn (features &ModelSupportedFeatures) to_json() string {
	mut fields := {
		'streaming':           features.streaming.str()
		'tool_calls':          features.tool_calls.str()
		'parallel_tool_calls': features.parallel_tool_calls.str()
		'vision':              features.vision.str()
		'thinking':            features.thinking.str()
		'adaptive_thinking':   features.adaptive_thinking.str()
		'max_thinking_budget': 'null'
		'min_thinking_budget': 'null'
		'reasoning_effort':    json2.encode(features.reasoning_effort)
	}
	if value := features.max_thinking_budget { fields['max_thinking_budget'] = value.str() }
	if value := features.min_thinking_budget { fields['min_thinking_budget'] = value.str() }
	return object_json(&fields)
}

pub fn (model &Model) to_json() string {
	capabilities := &model.capabilities
	limits := &capabilities.limits
	tokenizer := if capabilities.tokenizer.present {
		quoted(&capabilities.tokenizer.text)
	} else {
		'null'
	}
	capabilities_json := '{"family":' + quoted(&capabilities.family) + ',"type":' + quoted(&capabilities.model_type) + ',"tokenizer":' + tokenizer + ',"supports":' + capabilities.supports.to_json() + ',"limits":{"max_context_window_tokens":' + limits.max_context_window_tokens.str() + ',"max_output_tokens":' + limits.max_output_tokens.str() + ',"max_prompt_tokens":' + limits.max_prompt_tokens.str() + '}}'
	policy := if model.policy.len > 0 {
		'{"state":' + quoted(&model.policy[0].state) + '}'
	} else {
		'null'
	}
	vendor := match model.model_vendor {
		.openai { 'OpenAI' }
		.google { 'Google' }
		.anthropic { 'Anthropic' }
		.xai { 'xAI' }
		.unknown { 'Unknown' }
	}
	mut endpoints := []string{}
	for endpoint in model.supported_endpoints {
		endpoints << match endpoint {
			.chat_completions { '/chat/completions' }
			.responses { '/responses' }
			.messages { '/v1/messages' }
			.unknown { 'Unknown' }
		}
	}
	fields := {
		'id':                   quoted(&model.model_id)
		'name':                 quoted(&model.name)
		'billing':              model.billing.to_json()
		'capabilities':         capabilities_json
		'policy':               policy
		'vendor':               quoted(&vendor)
		'is_chat_default':      model.is_chat_default.str()
		'is_chat_fallback':     model.is_chat_fallback.str()
		'model_picker_enabled': model.model_picker_enabled.str()
		'supported_endpoints':  json2.encode(endpoints)
	}
	return object_json(&fields)
}
