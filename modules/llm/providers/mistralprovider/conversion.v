// SPDX-License-Identifier: GPL-3.0-or-later
module mistralprovider

import modules.llm.providers.googlecompletion as core

pub fn into_mistral(request core.LanguageModelRequest, model Model, max_output_tokens ?u64) !ConvertedRequest {
	maximum := request.effective_max_output_tokens(max_output_tokens)
	if request.contains_custom_tool_input() {
		return error('Mistral does not support custom tools')
	}
	mut messages := []RequestMessage{}
	for message in request.messages {
		match message.role {
			.user {
				mut content := MessageContent{}
				for item in message.content {
					match item.kind {
						.text { content.push_part(MessagePart{ text: item.text.clone() }) }
						.image {
							if model.supports_images {
								content.push_part(MessagePart{ kind: .image_url, image_url: 'data:image/png;base64,' + item.image_source })
							}
						}
						.thinking {
							if model.supports_thinking {
								content.push_part(MessagePart{ kind: .thinking, thinking: [item.text.clone()] })
							}
						}
						.redacted_thinking, .compaction, .reasoning_effort {}
						.tool_use {
							// Tool use is not supported in User messages for Mistral
						}
						.tool_result {
							mut text := []string{}
							for part in item.tool_result.content {
								text << if part.is_image {
									"[Tool responded with an image, but Zed doesn't support these in Mistral models yet]"
								} else {
									part.text.clone()
								}
							}
							messages << RequestMessage{ role: .tool, content: MessageContent{ text: text.join('\n') }, tool_call_id: item.tool_result.tool_use_id.clone() }
						}
					}
				}
				if content.multipart || content.text.len > 0 {
					messages << RequestMessage{ role: .user, content: content }
				}
			}
			.assistant {
				for item in message.content {
					match item.kind {
						.text {
							if item.text.len == 0 {
								// Mistral API returns a 400 if there's neither content nor tool_calls
							} else {
								messages << RequestMessage{ role: .assistant, content: MessageContent{ text: item.text.clone() } }
							}
						}
						.thinking {
							if model.supports_thinking {
								messages << RequestMessage{ role: .assistant, content: MessageContent{ multipart: true, parts: [MessagePart{ kind: .thinking, thinking: [item.text.clone()] }] } }
							}
						}
						.redacted_thinking, .image, .compaction, .reasoning_effort {}
						.tool_use {
							tool := &item.tool_use
							if tool.input_kind != .json {
								return error('Mistral does not support custom tool calls')
							}
							call := ToolCall{ id: tool.id.clone(), name: tool.name.text(), arguments: tool.input.raw.clone() }
							if messages.len > 0 && messages.last().role == .assistant {
								messages[messages.len - 1].tool_calls << call
							} else {
								messages << RequestMessage{ role: .assistant, has_content: false, tool_calls: [call] }
							}
						}
						.tool_result {
							// Tool results are not supported in Assistant messages
						}
					}
				}
			}
			.system {
				for item in message.content {
					match item.kind {
						.text {
							messages << RequestMessage{ role: .system, content: MessageContent{ text: item.text.clone() } }
						}
						.thinking {
							if model.supports_thinking {
								messages << RequestMessage{ role: .system, content: MessageContent{ multipart: true, parts: [MessagePart{ kind: .thinking, thinking: [item.text.clone()] }] } }
							}
						}
						.redacted_thinking, .compaction, .reasoning_effort {}
						.image, .tool_use, .tool_result {
							// Images and tools are not supported in System messages
						}
					}
				}
			}
		}
	}
	mut choice := ?core.ToolChoice(none)
	if selected := request.tool_choice {
		if selected == .none || request.tools.len > 0 { choice = selected }
	} else if request.tools.len > 0 {
		choice = core.ToolChoice.auto
	}
	mut tools := []FunctionDefinition{}
	for tool in request.tools {
		if tool.kind == .custom { return error('Mistral does not support custom tools') }
		tools << FunctionDefinition{ name: tool.name.clone(), description: tool.description.clone(), parameters: tool.input_schema.clone() }
	}
	mut effort := ?ReasoningEffort(none)
	if model.supports_thinking {
		if request.thinking_allowed {
			effort = ReasoningEffort.high
		} else if model.supports_disabling_thinking {
			// Explicitly disable thinking rather than relying on the API's
			// default.
			effort = ReasoningEffort.none
		} else {
			// Models for which thinking can't be disabled will reject
			// "none" as the `reasoning_effort` value. Omitting the field is
			// the only way to request the API's default effort.
		}
	}
	return ConvertedRequest{ request: Request{ model: model.name.clone(), messages: messages, max_tokens: maximum, temperature: request.temperature, tool_choice: choice, parallel_tool_calls: if tools.len > 0 {
		?bool(false)
	} else {
		none
	}, tools: tools, reasoning_effort: effort }, affinity: clone_optional(request.thread_id) }
}

pub fn clone_optional(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

pub fn language_model(model &Model) LanguageModel {
	return LanguageModel{ id: model.name.clone(), name: model.display_name.clone(), provider_id: provider_id, provider_name: provider_name, telemetry_id: 'mistral/' + model.name, max_token_count: model.max_tokens, max_output_tokens: model.max_output_tokens, supports_tools: model.supports_tools, supports_streaming_tools: true, tool_choice_auto: model.supports_tools, tool_choice_any: model.supports_tools, tool_choice_none: model.supports_tools, preserve_request_prefix: true, supports_images: model.supports_images, supports_thinking: model.supports_thinking, supports_disabling_thinking: model.supports_disabling_thinking }
}

pub fn built_in_models() []Model {
	mut models := []Model{}
	for name in ['codestral-latest', 'mistral-large-latest', 'mistral-medium-latest',
		'mistral-small-latest', 'ministral-3b-latest', 'ministral-8b-latest', 'ministral-14b-latest',
		'zai-glm-latest'] {
		models << Model{ name: name.clone(), display_name: name.clone(), max_tokens: if name == 'codestral-latest' {
			u64(128000)
		} else if name == 'zai-glm-latest' {
			u64(1048576)
		} else {
			u64(256000)
		}, supports_tools: true, supports_images: name !in ['codestral-latest', 'zai-glm-latest'], supports_thinking: name in [
			'mistral-medium-latest',
			'mistral-small-latest',
			'zai-glm-latest',
		], supports_disabling_thinking: name != 'zai-glm-latest' }
	}
	return models
}
