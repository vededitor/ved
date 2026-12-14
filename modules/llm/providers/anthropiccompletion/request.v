// SPDX-License-Identifier: GPL-3.0-or-later
module anthropiccompletion

import math
import sync.arc

pub struct EncryptedContent implements IClone {
pub:
	present bool
	values  []arc.Arc[string]
}

pub fn provider_compaction_state_from_encrypted_content(owner string, encrypted_content arc.Arc[string]) ProviderCompactionState {
	return ProviderCompactionState{ provider_id: owner, format: compaction_state_format, payload: encrypted_content }
}

pub fn provider_compaction_encrypted_content(state &ProviderCompactionState, owner &string) !EncryptedContent {
	if state.provider_id != *owner { return EncryptedContent{} }
	if state.format != compaction_state_format {
		return error('unsupported Anthropic compaction state format: ${state.format}')
	}
	return EncryptedContent{ present: true, values: [state.payload.clone()] }
}

pub fn set_cache_control(mut content RequestContent, cache_control ?CacheControl) bool {
	if content.kind == .redacted_thinking { return false }
	content.cache_control = cache_control
	return true
}

pub fn mark_last_cacheable_content(mut content []RequestContent, cache_control CacheControl) {
	for index := content.len - 1; index >= 0; index-- {
		if set_cache_control(mut content[index], cache_control) { break }
	}
}

pub fn to_anthropic_content(content MessageContent, owner &string) !ContentConversion {
	borrowed := &content
	match borrowed.kind {
		.text {
			text := trim_unicode_end(&borrowed.text)
			if text.len == 0 { return ContentConversion{} }
			return ContentConversion{ present: true, content: RequestContent{ kind: .text, text: text } }
		}
		.thinking {
			if signature := owned_option(borrowed.signature) {
				return ContentConversion{ present: true, content: RequestContent{ kind: .thinking, text: borrowed.text.clone(), signature: signature.clone() } }
			}
			return ContentConversion{}
		}
		.redacted_thinking {
			if borrowed.text.len == 0 { return ContentConversion{} }
			return ContentConversion{ present: true, content: RequestContent{ kind: .redacted_thinking, text: borrowed.text.clone() } }
		}
		.image {
			return ContentConversion{ present: true, content: RequestContent{ kind: .image, text: borrowed.text.clone(), image_type: 'base64', media_type: 'image/png' } }
		}
		.tool_use {
			if borrowed.custom_input {
				return error('Anthropic does not support custom tool calls')
			}
			return ContentConversion{ present: true, content: RequestContent{ kind: .tool_use, id: borrowed.id.clone(), name: borrowed.name.clone(), json_input: borrowed.json_input.clone() } }
		}
		.tool_result {
			if borrowed.parts.len == 1 && borrowed.parts[0].kind == .text {
				return ContentConversion{ present: true, content: RequestContent{ kind: .tool_result, id: borrowed.id.clone(), is_error: borrowed.is_error, plain_result: borrowed.parts[0].text.clone() } }
			}
			return ContentConversion{ present: true, content: RequestContent{ kind: .tool_result, id: borrowed.id.clone(), is_error: borrowed.is_error, parts: borrowed.parts.clone() } }
		}
		.compaction_summary {
			mut encrypted := EncryptedContent{}
			if borrowed.context.provider_state.present {
				encrypted = provider_compaction_encrypted_content(&borrowed.context.provider_state.states[0], owner)!
			}
			return ContentConversion{ present: true, content: RequestContent{ kind: .compaction_summary, text: borrowed.context.content.clone(), encrypted_content: encrypted } }
		}
		.compaction_provider_state, .reasoning_effort { return ContentConversion{} }
	}
}

pub fn into_anthropic(request LanguageModelRequest, model string, default_temperature f32, max_output_tokens u64, requested_mode ModelMode, thinking_types ?ThinkingTypes, allows_per_message_effort bool, cache_mode AnthropicPromptCacheMode, compaction_state_owner &string, host &Host) !Request {
	input_request := &request
	capabilities := host.model_capabilities(&model)!
	mut mode := requested_mode
	if types := thinking_types {
		if types.adaptive_supported {
			mode = ModelMode{ kind: .adaptive_thinking }
		} else if types.enabled_supported {
			if mode.kind != .thinking {
				mode = ModelMode{ kind: .thinking, budget_tokens: u64(4096) }
			}
		} else {
			mode = ModelMode{}
		}
	} else if capabilities.requires_adaptive_thinking {
		mode = ModelMode{ kind: .adaptive_thinking }
	}
	max_tokens := if limit := input_request.max_output_tokens {
		math.min(limit, max_output_tokens)
	} else {
		max_output_tokens
	}
	mut messages := []Message{}
	mut system_message := ''
	mut any_message_wants_cache := false
	mut opt_out := ?ThinkingKind(none)
	if !input_request.thinking_allowed {
		if types := thinking_types {
			if types.disabled_supported != none || types.between_tools_supported != none {
				if types.disabled_supported or { false } {
					opt_out = ThinkingKind.disabled
				} else if types.between_tools_supported or { false } {
					opt_out = ThinkingKind.between_tools
				}
			} else {
				opt_out = capabilities.thinking_opt_out
			}
		} else {
			opt_out = capabilities.thinking_opt_out
		}
	}
	between_tools := if option := opt_out { option == .between_tools } else { false }
	replay_effort := allows_per_message_effort && capabilities.supports_per_message_effort && (input_request.thinking_allowed || between_tools) && mode.kind == .adaptive_thinking
	mut baseline_effort := ?Effort(none)
	mut effective_effort := ?Effort(none)
	for message in input_request.messages {
		if message.role in [.user, .assistant] {
			if contents_empty(&message) { continue }
			any_message_wants_cache = any_message_wants_cache || message.cache
			mut content := []RequestContent{}
			for block in message.content {
				converted := to_anthropic_content(block.clone(), compaction_state_owner)!
				if converted.present { content << converted.content.clone() }
			}
			if content.len == 0 { continue }
			if cache_mode == .legacy && message.cache {
				mark_last_cacheable_content(mut content, CacheControl{})
			}
			if messages.len > 0 && messages.last().role == message.role {
				for block in content { messages[messages.len - 1].content << block.clone() }
				continue
			}
			messages << Message{ role: message.role, content: content }
			continue
		}
		if !capabilities.supports_system_updates || messages.len == 0 {
			if !contents_empty(&message) {
				any_message_wants_cache = any_message_wants_cache || message.cache
				if system_message.len > 0 { system_message += '\n\n' }
				system_message += string_contents(&message)
			}
			continue
		}
		mut text := ''
		mut effort := ?Effort(none)
		for block in message.content {
			match block.kind {
				.text { text += block.text }
				.reasoning_effort {
					if replay_effort && block.vendor == 'anthropic' {
						if value := parse_effort(&block.effort) {
							if baseline_effort == none { baseline_effort = value }
							effort = value
						}
					}
				}
				else { return error('Anthropic system updates must contain only text or effort') }
			}
		}
		mut output_effort := ?Effort(none)
		if value := effort {
			previous := effective_effort or { baseline_effort or { value } }
			effective_effort = value
			if previous != value { output_effort = value }
		}
		mut content := []RequestContent{}
		if !unicode_whitespace(&text) {
			any_message_wants_cache = any_message_wants_cache || message.cache
			content << RequestContent{ kind: .text, text: text.clone(), cache_control: if cache_mode == .legacy && message.cache {
				?CacheControl(CacheControl{})
			} else {
				?CacheControl(none)
			} }
		}
		if content.len > 0 || output_effort != none {
			messages << Message{ role: .system, content: content, output_effort: output_effort }
		}
	}
	long_lived_cache := if cache_mode == .automatic && any_message_wants_cache {
		?CacheControl(CacheControl{ ttl_one_hour: true })
	} else {
		?CacheControl(none)
	}
	mut tools := []Tool{}
	for tool in input_request.tools {
		if tool.custom { return error('Anthropic does not support custom tools') }
		tools << Tool{ name: tool.name.clone(), description: tool.description.clone(), input_schema: tool.input_schema.clone(), eager_input_streaming: tool.use_input_streaming }
	}
	if cache := long_lived_cache {
		if tools.len > 0 { tools[tools.len - 1].cache_control = cache }
	}
	mut thinking := ?Thinking(none)
	if input_request.thinking_allowed {
		match mode.kind {
			.thinking { thinking = Thinking{ kind: .enabled, budget_tokens: mode.budget_tokens } }
			.adaptive_thinking {
				thinking = Thinking{ kind: .adaptive, summarized_display: true, drop_block_on_prefix_mismatch: capabilities.binds_thinking_blocks }
			}
			.standard {}
		}
	} else if value := opt_out {
		thinking = Thinking{ kind: value }
	}
	mut temperature := ?f32(none)
	if !capabilities.rejects_custom_temperature {
		temperature = input_request.temperature or { default_temperature }
	}
	mut output_effort := baseline_effort
	if output_effort == none && input_request.thinking_allowed && mode.kind == .adaptive_thinking {
		if value := owned_option(input_request.thinking_effort) {
			output_effort = parse_effort(&value)
		}
	}
	system := if system_message.len == 0 { ?string(none) } else { ?string(system_message.clone()) }
	return Request{ model: model, messages: messages, max_tokens: max_tokens, system: system, system_cache_control: if system_message.len > 0 {
		long_lived_cache
	} else {
		none
	}, cache_control: if cache_mode == .automatic && any_message_wants_cache {
		?CacheControl(CacheControl{})
	} else {
		?CacheControl(none)
	}, thinking: thinking, tools: tools, tool_choice: if value := input_request.tool_choice {
		?ToolChoice(value)
	} else {
		?ToolChoice(none)
	}, output_effort: output_effort, speed: if value := input_request.speed {
		?Speed(if value == .fast { Speed.fast } else { Speed.standard })
	} else {
		?Speed(none)
	}, temperature: temperature, compact_at_tokens: if value := input_request.compact_at_tokens {
		?u64(value)
	} else {
		?u64(none)
	} }
}

fn parse_effort(value &string) ?Effort {
	return match *value {
		'low' { Effort.low }
		'medium' { Effort.medium }
		'high' { Effort.high }
		'xhigh' { Effort.xhigh }
		'max' { Effort.max }
		else { return none }
	}
}

fn whitespace(ch rune) bool {
	return ch in [rune(9), 10, 11, 12, 13, 32, 133, 160, 5760, 8232, 8233, 8239, 8287, 12288] || (ch >= 8192 && ch <= 8202)
}

fn unicode_whitespace(text &string) bool {
	for ch in text.runes() { if !whitespace(ch) { return false } }
	return true
}

fn trim_unicode_end(text &string) string {
	mut end := text.len
	chars := text.runes()
	for index := chars.len - 1; index >= 0; index-- {
		if !whitespace(chars[index]) { break }
		end -= chars[index].length_in_bytes()
	}
	return text[..end]
}

fn contents_empty(message &RequestMessage) bool {
	for content in message.content {
		match content.kind {
			.text {
				if !unicode_whitespace(&content.text) { return false }
			}
			.thinking {
				if content.signature != none || !unicode_whitespace(&content.text) { return false }
			}
			.tool_result {
				for part in content.parts {
					if part.kind == .image || !unicode_whitespace(&part.text) { return false }
				}
			}
			.reasoning_effort {}
			else { return false }
		}
	}
	return true
}

fn string_contents(message &RequestMessage) string {
	mut result := ''
	for content in message.content {
		if content.kind in [.text, .thinking] {
			result += content.text
		} else if content.kind == .tool_result {
			for part in content.parts { if part.kind == .text { result += part.text } }
		}
	}
	return result
}

fn trim_unicode(text &string) string {
	trimmed := trim_unicode_end(text)
	mut start := 0
	for ch in trimmed.runes() {
		if !whitespace(ch) { break }
		start += ch.length_in_bytes()
	}
	return trimmed[start..]
}

pub fn (encrypted &EncryptedContent) clone() EncryptedContent {
	if !encrypted.present { return EncryptedContent{} }
	return EncryptedContent{ present: true, values: [encrypted.values[0].clone()] }
}
