// SPDX-License-Identifier: GPL-3.0-or-later
module llamacpp

pub fn compute_effective_models(fetched &[]Model, settings &Settings) map[string]Model {
	mut models := map[string]Model{}
	if settings.auto_discover {
		for row in fetched {
			mut model := row.clone()
			if maximum := settings.context_window { model.max_tokens = maximum }
			models[model.name.clone()] = model
		}
	}
	merge_settings_into_models(mut models, &settings.available_models, settings.context_window)
	return models
}

pub fn sync_capability_cells(cells &SharedCell[map[string]LiveCapabilities], effective &map[string]Model) {
	mut guard := write_recover(cells)
	defer { guard.drop() }
	mut values := unsafe { guard.get() }
	for _, model in effective { (*values)[model.name.clone()] = live_capabilities_of(model) }
}

pub fn model_from_entry(entry &ModelEntry, props ?&Props) Model {
	mut maximum := ?u64(none)
	mut tools := !entry.loaded
	mut images := entry.images_hint
	mut thinking := false
	if value := props {
		maximum = copy_option(value.context_length)
		tools = value.tools
		images = images || value.images
		thinking = value.thinking
	}
	if maximum == none {
		if meta := entry.meta {
			maximum = copy_option(meta.n_ctx)
			if maximum == none { maximum = copy_option(meta.n_ctx_train) }
		}
	}
	return Model{ name: entry.id.clone(), display_name: display_name_for(&entry.id), max_tokens: maximum or { assumed_unloaded_context }, supports_tools: tools, supports_images: images, supports_thinking: thinking }
}

pub fn display_name_for(id &string) string {
	mut start := 0
	for index, byte in id.bytes() { if byte == `/` || byte == `\\` { start = index + 1 } }
	base := &id[start..]
	end := if base.ends_with('.gguf') { base.len - 5 } else { base.len }
	return base[..end].clone()
}

pub fn telemetry_id_for(id &string) string { return '${provider_id}/${display_name_for(id)}' }

pub fn merge_settings_into_models(mut models map[string]Model, available &[]AvailableModel, context_window ?u64) {
	for setting in available {
		if existing := models[setting.name] {
			mut model := existing.clone()
			if context_window == none { model.max_tokens = setting.max_tokens }
			if setting.display_name != none {
				model.display_name = copy_option(setting.display_name)
			}
			if tools := setting.supports_tools { model.supports_tools = tools }
			if images := setting.supports_images { model.supports_images = images }
			if thinking := setting.supports_thinking { model.supports_thinking = thinking }
			models[setting.name.clone()] = model
		} else {
			models[setting.name.clone()] = Model{ name: setting.name.clone(), display_name: copy_option(setting.display_name), max_tokens: context_window or { setting.max_tokens }, supports_tools: setting.supports_tools or { false }, supports_images: setting.supports_images or { false }, supports_thinking: setting.supports_thinking or { false } }
		}
	}
}

pub fn build_llama_cpp_request(model_name &string, supports_images bool, capabilities LiveCapabilities, request LanguageModelRequest) !ChatCompletionRequest {
	input := &request
	for tool in input.tools {
		if tool.input_kind == .custom { return error('llama.cpp does not support custom tools') }
	}
	for message in input.messages {
		for content in message.content {
			if content.kind == .tool_use && !content.input_is_json {
				return error('llama.cpp does not support custom tools')
			}
		}
	}
	mut messages := []ChatMessage{}
	for message in input.messages {
		mut reasoning := []string{}
		for content in message.content {
			match content.kind {
				.text {
					take := if capabilities.supports_thinking && message.role == .assistant {
						reasoning.clone()
					} else {
						[]string{}
					}
					if capabilities.supports_thinking && message.role == .assistant {
						reasoning = []string{}
					}
					add_message_content_part(MessagePart{ kind: .text, text: content.text.clone() }, message.role, mut messages, take)
				}
				.thinking {
					if capabilities.supports_thinking && message.role == .assistant && content.text.len > 0 {
						append_reasoning_content(mut reasoning, [content.text.clone()])
					}
				}
				.redacted_thinking, .compaction, .reasoning_effort {}
				.image {
					if supports_images {
						take := if capabilities.supports_thinking && message.role == .assistant {
							reasoning.clone()
						} else {
							[]string{}
						}
						if capabilities.supports_thinking && message.role == .assistant {
							reasoning = []string{}
						}
						add_message_content_part(MessagePart{ kind: .image, image_url: content.image.base64_url.clone() }, message.role, mut messages, take)
					}
				}
				.tool_use {
					if !content.input_is_json {
						return error('llama.cpp does not support custom tool calls')
					}
					call := ToolCall{
						id:        content.tool_id.clone()
						name:      content.tool_name.clone()
						arguments: if content.input_serialization_error {
							''.to_owned()
						} else {
							content.input_compact_json.clone()
						}
					}
					if messages.len > 0 && messages.last().role == .assistant {
						append_reasoning_content(mut messages[messages.len - 1].reasoning, reasoning.clone())
						messages[messages.len - 1].tool_calls << call
					} else {
						messages << ChatMessage{ role: .assistant, content_present: false, reasoning: reasoning.clone(), tool_calls: [call] }
					}
					reasoning = []string{}
				}
				.tool_result {
					mut parts := []MessagePart{}
					for part in content.tool_result {
						if part.kind == .text {
							parts << MessagePart{ kind: .text, text: part.text.clone() }
						} else if supports_images {
							parts << MessagePart{ kind: .image, image_url: part.image.base64_url.clone() }
						}
					}
					plain := parts.len == 1 && parts[0].kind == .text
					messages << ChatMessage{ role: .tool, content: parts, plain_content: plain, tool_call_id: content.tool_id.clone() }
				}
			}
		}
	}
	mut tools := []ToolDefinition{}
	if capabilities.supports_tools {
		for tool in input.tools {
			if tool.input_kind == .custom {
				return error('llama.cpp does not support custom tools')
			}
			tools << ToolDefinition{ name: tool.name.clone(), description: tool.description.clone(), parameters_json: tool.input_schema_json.clone() }
		}
	}
	mut choice := ?WireToolChoice(none)
	if tools.len > 0 {
		if value := input.tool_choice {
			choice = match value {
				.auto { WireToolChoice.auto }
				.any { .required }
				.none { .none }
			}
		}
	}
	mut maximum := ?i32(none)
	if value := input.max_output_tokens {
		if value > 2147483647 { return error('out of range integral type conversion attempted') }
		maximum = i32(value)
	}
	return ChatCompletionRequest{
		model:         model_name.clone()
		messages:      messages
		stream:        true
		max_tokens:    maximum
		stop:          if input.stop.len == 0 {
			none
		} else {
			?[]string(input.stop.clone())
		}
		temperature:   copy_option(input.temperature)
		tools:         tools
		tool_choice:   choice
		include_usage: true
	}
}

pub fn add_message_content_part(part MessagePart, role Role, mut messages []ChatMessage, reasoning []string) {
	wire_role := match role {
		.user { ChatRole.user }
		.assistant { .assistant }
		.system { .system }
	}
	if messages.len > 0 && messages.last().role == wire_role && (role != .assistant || messages.last().content_present) {
		index := messages.len - 1
		if role == .assistant { append_reasoning_content(mut messages[index].reasoning, reasoning) }
		messages[index].content << part
		messages[index].plain_content = messages[index].content.len == 1 && messages[index].content[0].kind == .text
		return
	}
	messages << ChatMessage{
		role:            wire_role
		content:         [part]
		content_present: true
		plain_content:   part.kind == .text
		reasoning:       if role == .assistant {
			reasoning
		} else {
			[]string{}
		}
	}
}

pub fn append_reasoning_content(mut target []string, content []string) {
	if content.len == 0 || content[0].len == 0 { return }
	if target.len == 0 { target << content[0].clone() } else { target[0] += content[0] }
}
