// SPDX-License-Identifier: GPL-3.0-or-later
module googlecompletion

pub fn into_google_with_support(request LanguageModelRequest, model_id string, mode GoogleModelMode, support &ModelSupport) !GenerateContentRequest {
	thinking := thinking_config_with_support(&request, mode, support)
	maximum := request.effective_max_output_tokens(none)
	$if x32 {
		if value := maximum {
			if value > u64(4294967295) {
				return error('Google max_output_tokens does not fit usize on this target')
			}
		}
	}
	mut system_parts := []Part{}
	has_system := request.messages.len > 0 && request.messages[0].role == .system
	if has_system {
		system_parts = map_content(request.messages[0].content.clone(), !support.uses_sibling_function_response_media)!
	}
	mut declarations := []FunctionDeclaration{}
	for tool in request.tools {
		if tool.kind == .custom { return error('Google AI does not support custom tools') }
		declarations << FunctionDeclaration{ name: tool.name.clone(), description: tool.description.clone(), parameters_json_schema: tool.input_schema.clone() }
	}
	mut contents := []Content{}
	for index, message in request.messages {
		if index == 0 && has_system { continue }
		parts := map_content(message.content.clone(), !support.uses_sibling_function_response_media)!
		if parts.len > 0 {
			contents << Content{ parts: parts, role: if message.role == .assistant {
				'model'
			} else {
				'user'
			} }
			// Google AI doesn't have a system role
		}
	}
	return GenerateContentRequest{
		model_id:               model_id
		has_system_instruction: has_system
		system_instruction:     system_parts
		contents:               contents
		generation_config:      GenerationConfig{
			stop_sequences:    request.stop.clone()
			max_output_tokens: maximum
			temperature:       if value := request.temperature { ?f64(f64(value)) } else { none }
			thinking_config:   thinking
		}
		tools:                  declarations
		tool_choice:            request.tool_choice
	}
}

fn map_content(content []MessageContent, nest_media bool) ![]Part {
	mut parts := []Part{}
	for item in content {
		match item.kind {
			.text {
				if item.text.len > 0 { parts << Part{ kind: .text, text: item.text.clone() } }
			}
			.thinking {
				if signature := copy_signature(item.signature) {
					parts << Part{ kind: .text, text: item.text.clone(), thought: true, thought_signature: signature }
				}
			}
			.redacted_thinking, .compaction, .reasoning_effort {}
			.image {
				parts << Part{ kind: .inline_data, inline_data: InlineData{ data: item.image_source.clone() } }
			}
			.tool_use {
				tool := &item.tool_use
				if tool.input_kind != .json {
					return error('Google AI does not support custom tool calls')
				}
				parts << Part{ kind: .function_call, name: tool.name.text(), id: tool.id.clone(), args: tool.input.clone(), thought_signature: copy_signature(tool.thought_signature) }
			}
			.tool_result {
				mut output := ''
				mut images := []InlineData{}
				for result in item.tool_result.content {
					if result.is_image {
						images << InlineData{ data: result.image_source.clone() }
					} else {
						output += result.text
					}
				}
				if output.len == 0 && images.len > 0 { output = 'Tool responded with an image' }
				// The API expects a valid JSON object
				response := JsonValue{ raw: '{"output":' + quote(&output) + '}' }
				parts << Part{
					kind:           .function_response
					name:           item.tool_result.tool_name.clone()
					id:             item.tool_result.tool_use_id.clone()
					response:       response
					response_parts: if nest_media {
						images.clone()
					} else {
						[]InlineData{}
					}
				}
				if !nest_media {
					for image in images {
						parts << Part{ kind: .inline_data, inline_data: image.clone() }
					}
				}
			}
		}
	}
	return parts
}

pub fn thinking_config_with_support(request &LanguageModelRequest, mode GoogleModelMode, support &ModelSupport) ?ThinkingConfig {
	if !mode.thinking { return none }
	mut config := ThinkingConfig{}
	if request.thinking_allowed {
		config.include_thoughts = true
		if effort := request.thinking_effort {
			config.thinking_level = thinking_level_from_effort(&effort)
		}
		if config.thinking_level == none { config.thinking_budget = mode.budget_tokens }
	} else if level := support.lowest_thinking_level {
		config.thinking_level = level
	} else if support.supports_disabling_thinking {
		config.thinking_budget = 0
	}
	if config.is_empty() { return none }
	return config
}

pub fn (config &ThinkingConfig) is_empty() bool {
	return config.thinking_budget == none && config.thinking_level == none && config.include_thoughts == none
}

fn thinking_level_from_effort(effort &string) ?ThinkingLevel {
	return match effort.to_lower() {
		'minimal' { ThinkingLevel.minimal }
		'low' { ThinkingLevel.low }
		'medium' { ThinkingLevel.medium }
		'high' { ThinkingLevel.high }
		'xhigh' { ThinkingLevel.xhigh }
		else { none }
	}
}

fn copy_signature(signature ?string) ?string {
	if text := signature {
		if text.len > 0 { return text.clone() }
	}
	return none
}

// Small pinned sibling helpers from google_ai.rs preserve the original entrypoint.
pub fn model_support(model_id &string) ModelSupport {
	budget := *model_id in ['gemini-2.5-pro', 'gemini-2.5-flash', 'gemini-2.5-flash-lite']
	minimal := *model_id in ['gemini-3-flash-preview', 'gemini-3.5-flash', 'gemini-3.5-flash-lite',
		'gemini-3.6-flash']
	return ModelSupport{
		uses_sibling_function_response_media: budget
		supports_disabling_thinking:          *model_id in ['gemini-2.5-flash', 'gemini-2.5-flash-lite']
		lowest_thinking_level:                if budget {
			?ThinkingLevel(none)
		} else if minimal {
			ThinkingLevel.minimal
		} else {
			ThinkingLevel.low
		}
	}
}

pub fn into_google(request LanguageModelRequest, model_id string, mode GoogleModelMode) !GenerateContentRequest {
	support := model_support(&model_id)
	return into_google_with_support(request, model_id, mode, &support)
}

pub fn thinking_config_for_request(request &LanguageModelRequest, model_id &string, mode GoogleModelMode) ?ThinkingConfig {
	support := model_support(model_id)
	return thinking_config_with_support(request, mode, &support)
}
