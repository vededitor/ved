// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaprovider

pub fn merge_settings_into_models(mut models map[string]Model, available_models &[]AvailableModel, context_window ?u64) {
	for setting in available_models {
		if setting.name in models {
			mut model := models[setting.name].clone()
			if context_window == none { model.max_tokens = setting.max_tokens }
			model.display_name = setting.display_name.clone()
			model.keep_alive = setting.keep_alive.clone()
			model.supports_tools = setting.supports_tools
			model.supports_vision = setting.supports_images
			model.supports_thinking = setting.supports_thinking
			models[setting.name] = model
		} else {
			models[setting.name] = Model{
				name: setting.name.clone(), display_name: setting.display_name.clone()
				max_tokens: context_window or { setting.max_tokens }
				keep_alive: setting.keep_alive.clone(), supports_tools: setting.supports_tools
				supports_vision: setting.supports_images, supports_thinking: setting.supports_thinking
			}
		}
	}
}

pub fn ollama_supports_disabling_thinking(model &Model) bool {
	if thinking := model.thinking {
		for value in thinking.values { if !value.is_level && !value.enabled { return true } }
		return false
	}
	return true
}

// Models whose advertised values can't turn thinking on (e.g. only `"none"`)
// are treated as non-thinking
pub fn ollama_supports_thinking(model &Model) bool {
	if !(model.supports_thinking or { false }) { return false }
	if thinking := model.thinking {
		for value in thinking.values {
			if value.is_level { if is_selectable_ollama_effort(&value.level) { return true } }
			else if value.enabled { return true }
		}
		return false
	}
	return true
}

pub fn ollama_effort_levels(model &Model) []EffortLevel {
	if !ollama_supports_thinking(model) { return []EffortLevel{} }
	thinking := model.thinking or { return []EffortLevel{} }
	mut levels := []EffortLevel{}
	for value in thinking.values {
		if !value.is_level || !is_selectable_ollama_effort(&value.level) { continue }
		name := match value.level {
			'minimal' { 'Minimal' } 'low' { 'Low' } 'medium' { 'Medium' }
			'high' { 'High' } 'xhigh' { 'Extra High' } 'max' { 'Max' }
			else { value.level.clone() }
		}
		levels << EffortLevel{ name: name, value: value.level.clone()
			is_default: thinking.default_value.is_level && thinking.default_value.level == value.level }
	}
	return levels
}

// A "none" level disables thinking, so the picker shouldn't offer it while thinking is on.
// Ollama still accepts it, so requests pass it through unchanged.
pub fn is_selectable_ollama_effort(value &string) bool { return *value != 'none' }

pub fn ollama_thinking_value(model &Model, request &LanguageModelRequest) ?ThinkingValue {
	if model.supports_thinking == none { return none }
	if !ollama_supports_thinking(model) || !request.thinking_allowed { return ThinkingValue{} }
	if thinking := model.thinking {
		if effort := request.thinking_effort {
			for value in thinking.values {
				if value.is_level && value.level == effort {
					return ThinkingValue{ is_level: true, level: effort.clone() }
				}
			}
		}
		if thinking.default_value.is_level { return thinking.default_value.clone() }
	}
	return ThinkingValue{ enabled: true }
}

pub fn language_model(model &Model) LanguageModel {
	return LanguageModel{
		id: model.name.clone()
		name: if model.display_name.len > 0 { model.display_name.clone() } else { model.name.clone() }
		provider_id: provider_id, provider_name: provider_name
		telemetry_id: 'ollama/${model.name}', max_token_count: model.max_tokens
		supports_tools: model.supports_tools or { false }
		supports_images: model.supports_vision or { false }
		supports_thinking: ollama_supports_thinking(model)
		supports_disabling_thinking: ollama_supports_disabling_thinking(model)
		supported_effort_levels: ollama_effort_levels(model)
		disabled_reason: model.disabled.clone()
	}
}

pub fn tool_into_ollama(tool RequestTool) !OllamaTool {
	if tool.custom { return error('Ollama does not support custom tools') }
	return OllamaTool{ name: tool.name, description: tool.description, parameters: tool.input_schema }
}

fn string_contents(contents &[]Content) string {
	mut result := ''
	for content in contents {
		if content.kind == .text || content.kind == .thinking { result += content.text }
	}
	return result
}

pub fn to_ollama_request(config &Model, incoming LanguageModelRequest) !ChatRequest {
	mut request := incoming
	for tool in request.tools { if tool.custom { return error('Ollama does not support custom tools') } }
	for msg in request.messages {
		for content in msg.content {
			if content.kind == .tool_use && content.custom_input {
				return error('Ollama does not support custom tools')
			}
		}
	}
	supports_vision := config.supports_vision or { false }
	think := ollama_thinking_value(config, &request)
	mut messages := []ChatMessage{ cap: request.messages.len }
	for mut msg in request.messages {
		mut images := []string{}
		if supports_vision {
			for content in msg.content { if content.kind == .image { images << content.image_source.clone() } }
		}
		match msg.role {
			.user {
				mut remaining := []Content{}
				for msg.content.len > 0 {
					content := msg.content.pop_left()
					if content.kind == .tool_result {
						messages << ChatMessage{ role: .tool, tool_name: content.tool_name, content: content.text, images: content.result_images }
					} else { remaining << content }
				}
				if remaining.len > 0 { messages << ChatMessage{ role: .user, content: string_contents(&remaining), images: images } }
			}
			.assistant {
				mut text := ''
				mut thinking := ?string(none)
				mut calls := []ToolCall{}
				for msg.content.len > 0 {
					content := msg.content.pop_left()
					match content.kind {
						.text { text += content.text }
						.thinking { if content.text.len > 0 { thinking = content.text } }
						.tool_use {
							if content.custom_input { return error('Ollama does not support custom tool calls') }
							calls << ToolCall{ id: content.tool_id, name: content.tool_name, arguments: content.input }
						}
						else {}
					}
				}
				messages << ChatMessage{ role: .assistant, content: text, thinking: thinking, images: images, tool_calls: calls }
			}
			.system { messages << ChatMessage{ role: .system, content: string_contents(&msg.content) } }
			.tool { return error('Tool messages must be carried by user tool results') }
		}
	}
	mut num_predict := ?i64(none)
	if n := request.max_output_tokens {
		if n > u64(9223372036854775807) { return error('output token count does not fit isize') }
		num_predict = i64(n)
	}
	// Only send stop tokens if explicitly provided. When empty/None,
	// Ollama will use the model's default stop tokens from its Modelfile.
	// Sending an empty array would override and disable the defaults.
	mut stop := ?[]string(none)
	if request.stop.len > 0 { stop = request.stop }
	mut tools := []OllamaTool{}
	if config.supports_tools or { false } {
		for request.tools.len > 0 { tools << tool_into_ollama(request.tools.pop_left())! }
	}
	return ChatRequest{ model: config.name.clone(), messages: messages, keep_alive: config.keep_alive.clone()
		options: ChatOptions{ num_ctx: config.max_tokens, num_predict: num_predict, stop: stop, temperature: request.temperature or { 1.0 } }
		think: think, tools: tools }
}

pub struct EventMapper implements Owned {
pub mut:
	used_tools bool
}

// We need to create a ToolUse and Stop event from a single
// response from the original stream
pub fn map_to_language_model_completion_events(mut mapper EventMapper, delta ChatResponseDelta, mut output_events []CompletionEvent) {
	message := delta.message
	match message.role {
		.user, .system, .tool { output_events << CompletionEvent{ kind: .text, text: message.content } }
		.assistant {
			if text := message.thinking { output_events << CompletionEvent{ kind: .thinking, text: text } }
			if message.tool_calls.len > 0 {
				call := message.tool_calls[0].clone()
				output_events << CompletionEvent{ kind: .tool_use, raw_input: call.arguments.json.clone(), tool: call, is_input_complete: true }
				mapper.used_tools = true
			} else if message.content.len > 0 { output_events << CompletionEvent{ kind: .text, text: message.content } }
		}
	}
	if delta.done {
		output_events << CompletionEvent{ kind: .usage_update, input_tokens: delta.prompt_eval_count or { 0 }, output_tokens: delta.eval_count or { 0 } }
		reason := if mapper.used_tools { StopReason.tool_use } else { StopReason.end_turn }
		mapper.used_tools = false
		output_events << CompletionEvent{ kind: .stop, stop_reason: reason }
	}
}
