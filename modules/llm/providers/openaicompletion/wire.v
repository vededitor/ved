// SPDX-License-Identifier: GPL-3.0-or-later
// Executable sibling-wire adapters used to inspect the translated requests.
module openaicompletion

pub fn chat_request_to_json(request &ChatRequest) string {
	mut messages := []string{}
	for message in request.messages { messages << chat_message_to_json(&message) }
	mut fields := {
		'model':    quoted(&request.model)
		'messages': json_array(&messages)
		'stream':   request.stream.str()
	}
	if request.stream_options { fields['stream_options'] = '{"include_usage":true}' }
	if request.stop.len > 0 { fields['stop'] = string_json_array(&request.stop) }
	add_optional_f32(mut fields, 'temperature', request.temperature)
	add_optional_u64(mut fields, 'max_completion_tokens', request.max_completion_tokens)
	add_optional_u64(mut fields, 'max_tokens', request.max_tokens)
	add_optional_bool(mut fields, 'parallel_tool_calls', request.parallel_tool_calls)
	add_optional_string(mut fields, 'prompt_cache_key', (if retained := owned_optional(request.prompt_cache_key) {
		?string(retained.clone())
	} else {
		none
	}))
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in request.tools { tools << wire_tool_chat_json(&tool) }
		fields['tools'] = json_array(&tools)
	}
	if choice := request.tool_choice { fields['tool_choice'] = quoted_owned(choice_name(choice)) }
	if effort := request.reasoning_effort {
		fields['reasoning_effort'] = quoted_owned(effort.str())
	}
	if tier := request.service_tier { fields['service_tier'] = quoted_owned(tier_name(tier)) }
	return json_object(&fields)
}

pub fn chat_message_to_json(message &ChatMessage) string {
	mut fields := {
		'role': quoted_owned(message.role.str())
	}
	if content := owned_optional(message.content) {
		if message.plain_content && content.len == 1 && content[0].kind == .text {
			fields['content'] = quoted(&content[0].text)
		} else {
			mut parts := []string{}
			for part in content { parts << content_part_chat_json(&part) }
			fields['content'] = json_array(&parts)
		}
	} else {
		fields['content'] = 'null'
	}
	if message.role == .assistant {
		if message.tool_calls.len > 0 {
			mut calls := []string{}
			for call in message.tool_calls {
				mut function := {
					'name':      quoted(&call.name)
					'arguments': quoted(&call.arguments)
				}
				add_optional_string(mut function, 'thought_signature', (if retained := owned_optional(call.thought_signature) {
					?string(retained.clone())
				} else {
					none
				}))
				fields_for_call := {
					'id':       quoted(&call.id)
					'type':     '"function"'
					'function': json_object(&function)
				}
				calls << json_object(&fields_for_call)
			}
			fields['tool_calls'] = json_array(&calls)
		}
		add_optional_string(mut fields, 'reasoning_content', (if retained := message.reasoning_content {
			?string(retained.clone())
		} else {
			none
		}))
		if message.reasoning_details.len > 0 {
			details := &message.reasoning_details[0]
			fields['reasoning_details'] = shared_json_copy(details).json_text.clone()
		}
	} else if message.role == .tool {
		fields['tool_call_id'] = quoted(&message.tool_call_id)
	}
	return json_object(&fields)
}

fn content_part_chat_json(part &ContentPart) string {
	if part.kind == .image {
		image := {
			'url': quoted(&part.image_url)
		}
		fields := {
			'type':      '"image_url"'
			'image_url': json_object(&image)
		}
		return json_object(&fields)
	}
	fields := {
		'type': '"text"'
		'text': quoted(&part.text)
	}
	return json_object(&fields)
}

fn wire_tool_chat_json(tool &WireTool) string {
	mut function := {
		'name':        quoted(&tool.name)
		'description': 'null'
		'parameters':  'null'
	}
	add_optional_string(mut function, 'description', (if retained := owned_optional(tool.description) {
		?string(retained.clone())
	} else {
		none
	}))
	if parameters := owned_optional(tool.parameters) {
		function['parameters'] = parameters.json_text.clone()
	}
	fields := {
		'type':     '"function"'
		'function': json_object(&function)
	}
	return json_object(&fields)
}

pub fn response_request_to_json(request &ResponseRequest) string {
	mut fields := {
		'model':  quoted(&request.model)
		'stream': request.stream.str()
	}
	add_optional_string(mut fields, 'instructions', (if retained := owned_optional(request.instructions) {
		?string(retained.clone())
	} else {
		none
	}))
	if request.input.leading_items.len + request.input.provider_items.len + request.input.items.len > 0 {
		fields['input'] = response_input_to_json(&request.input)
	}
	if request.include_reasoning_encrypted_content {
		fields['include'] = '["reasoning.encrypted_content"]'
	}
	add_optional_f32(mut fields, 'temperature', request.temperature)
	add_optional_f32(mut fields, 'top_p', request.top_p)
	add_optional_u64(mut fields, 'max_output_tokens', request.max_output_tokens)
	add_optional_bool(mut fields, 'parallel_tool_calls', request.parallel_tool_calls)
	if choice := request.tool_choice { fields['tool_choice'] = quoted_owned(choice_name(choice)) }
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in request.tools { tools << wire_tool_response_json(&tool) }
		fields['tools'] = json_array(&tools)
	}
	add_optional_string(mut fields, 'prompt_cache_key', (if retained := owned_optional(request.prompt_cache_key) {
		?string(retained.clone())
	} else {
		none
	}))
	if config := request.reasoning {
		mut reasoning := {
			'effort': quoted_owned(config.effort.str())
		}
		if config.summary_auto { reasoning['summary'] = '"auto"' }
		fields['reasoning'] = json_object(&reasoning)
	}
	add_optional_bool(mut fields, 'store', request.store)
	if tier := request.service_tier { fields['service_tier'] = quoted_owned(tier_name(tier)) }
	if threshold := request.compact_at_tokens {
		fields['context_management'] = '[{"type":"compaction","compact_threshold":${threshold}}]'
	}
	return json_object(&fields)
}

pub fn response_input_to_json(input &ResponseInput) string {
	mut items := []string{}
	for item in input.leading_items { items << response_input_item_to_json(&item) }
	for item in input.provider_items { items << item.json_text.clone() }
	for item in input.items { items << response_input_item_to_json(&item) }
	return json_array(&items)
}

pub fn response_input_item_to_json(item &ResponseInputItem) string {
	mut fields := {
		'type': quoted_owned(item.kind.str())
	}
	match item.kind {
		.message {
			fields['role'] = quoted_owned(item.role.str())
			fields['content'] = response_parts_json(&item.parts)
			add_optional_string(mut fields, 'phase', (if retained := owned_optional(item.phase) {
				?string(retained.clone())
			} else {
				none
			}))
		}
		.function_call {
			fields['call_id'] = quoted(&item.call_id)
			fields['name'] = quoted(&item.name)
			fields['arguments'] = quoted(&item.arguments)
		}
		.custom_tool_call {
			add_optional_string(mut fields, 'id', (if retained := owned_optional(item.id) {
				?string(retained.clone())
			} else {
				none
			}))
			fields['call_id'] = quoted(&item.call_id)
			fields['name'] = quoted(&item.name)
			fields['input'] = quoted(&item.input)
		}
		.function_call_output, .custom_tool_call_output {
			fields['call_id'] = quoted(&item.call_id)
			fields['output'] = if text := owned_optional(item.output_text) {
				quoted(&text)
			} else {
				response_parts_json(&item.output_parts)
			}
		}
		.reasoning {
			fields = response_reasoning_input_item_json_fields(&item.reasoning)
			fields['type'] = '"reasoning"'
		}
		.compaction {
			add_optional_string(mut fields, 'id', (if retained := owned_optional(item.id) {
				?string(retained.clone())
			} else {
				none
			}))
			fields['encrypted_content'] = quoted(&item.encrypted_content)
		}
		.compaction_trigger {}
	}
	return json_object(&fields)
}

fn response_parts_json(parts &[]ContentPart) string {
	mut result := []string{cap: parts.len}
	for part in parts {
		fields := match part.kind {
			.text {
				{
					'type': '"input_text"'
					'text': quoted(&part.text)
				}
			}
			.image {
				{
					'type':      '"input_image"'
					'image_url': quoted(&part.image_url)
				}
			}
			.output_text {
				{
					'type':        '"output_text"'
					'text':        quoted(&part.text)
					'annotations': raw_json_array(&part.annotations)
				}
			}
			.refusal {
				{
					'type':    '"refusal"'
					'refusal': quoted(&part.text)
				}
			}
		}
		result << json_object(&fields)
	}
	return json_array(&result)
}

fn wire_tool_response_json(tool &WireTool) string {
	mut fields := {
		'type': quoted_owned(tool.kind.str())
		'name': quoted(&tool.name)
	}
	add_optional_string(mut fields, 'description', (if retained := owned_optional(tool.description) {
		?string(retained.clone())
	} else {
		none
	}))
	if tool.kind == .function {
		if parameters := owned_optional(tool.parameters) {
			fields['parameters'] = parameters.json_text.clone()
		}
		add_optional_bool(mut fields, 'strict', tool.strict)
	} else if format := owned_optional(tool.format) {
		mut format_fields := {
			'type': quoted_owned(format.kind.str())
		}
		if format.kind == .grammar {
			format_fields['syntax'] = quoted_owned(format.syntax.str())
			format_fields['definition'] = quoted(&format.definition)
		}
		fields['format'] = json_object(&format_fields)
	}
	return json_object(&fields)
}

fn response_reasoning_input_item_json_fields(item &ResponseReasoningInputItem) map[string]string {
	mut summary := []string{}
	for part in item.summary {
		fields := {
			'type': '"summary_text"'
			'text': quoted(&part.text)
		}
		summary << json_object(&fields)
	}
	mut fields := {
		'summary': json_array(&summary)
	}
	add_optional_string(mut fields, 'id', (if retained := owned_optional(item.id) {
		?string(retained.clone())
	} else {
		none
	}))
	if item.content.len > 0 {
		mut content := []string{}
		for part in item.content {
			part_fields := if part.kind == .reasoning_text {
				{
					'type': '"reasoning_text"'
					'text': quoted(&part.text)
				}
			} else {
				{
					'type': '"other"'
				}
			}
			content << json_object(&part_fields)
		}
		fields['content'] = json_array(&content)
	}
	add_optional_string(mut fields, 'encrypted_content', (if retained := owned_optional(item.encrypted_content) {
		?string(retained.clone())
	} else {
		none
	}))
	add_optional_string(mut fields, 'status', (if retained := owned_optional(item.status) {
		?string(retained.clone())
	} else {
		none
	}))
	return fields
}

pub fn response_message_metadata_to_json(metadata &ResponseMessageMetadata) string {
	mut fields := map[string]string{}
	add_optional_string(mut fields, 'phase', (if retained := owned_optional(metadata.phase) {
		?string(retained.clone())
	} else {
		none
	}))
	if metadata.reasoning_items.len > 0 {
		mut items := []string{}
		for item in metadata.reasoning_items {
			value := response_reasoning_input_item_json_fields(&item)
			items << json_object(&value)
		}
		fields['reasoning_items'] = json_array(&items)
	}
	return json_object(&fields)
}

fn choice_name(choice ToolChoice) string {
	return if choice == .any { 'required' } else { choice.str() }
}

fn tier_name(tier ServiceTier) string {
	return if tier == .default_ { 'default' } else { tier.str() }
}
