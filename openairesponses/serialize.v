// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

fn reasoning_json(value &ReasoningConfig) string {
	mut fields := {
		'effort': quoted_owned(value.effort.str())
	}
	if summary := value.summary { fields['summary'] = quoted_owned(summary.str()) }
	return json_object(&fields)
}

pub fn (format &CustomToolFormat) to_json() string {
	mut fields := {
		'type': quoted_owned(format.kind.str())
	}
	if format.kind == .grammar {
		fields['syntax'] = quoted_owned(format.syntax.str())
		fields['definition'] = quoted(&format.definition)
	}
	return json_object(&fields)
}

pub fn (tool &ToolDefinition) to_json() string {
	mut fields := {
		'type': quoted_owned(tool.kind.str())
		'name': quoted(&tool.name)
	}
	add_string(mut fields, 'description', tool.description)
	if tool.kind == .function {
		if parameters := tool.parameters { fields['parameters'] = parameters.text.clone() }
		add_bool(mut fields, 'strict', tool.strict)
	} else if format := tool.format {
		fields['format'] = format.to_json()
	}
	return json_object(&fields)
}

fn tools_json(tools &[]ToolDefinition) string {
	mut parts := []string{cap: tools.len}
	for i in 0 .. tools.len { parts << tools[i].to_json() }
	return '[' + parts.join(',') + ']'
}

fn input_contents_json(content &[]ResponseInputContent) string {
	mut parts := []string{cap: content.len}
	for i in 0 .. content.len { parts << content[i].to_json() }
	return '[' + parts.join(',') + ']'
}

pub fn (content &ResponseInputContent) to_json() string {
	mut fields := map[string]string{}
	match content.kind {
		.text {
			fields['type'] = '"input_text"'
			fields['text'] = quoted(&content.text)
		}
		.image {
			fields['type'] = '"input_image"'
			fields['image_url'] = quoted(&content.image_url)
		}
		.output_text {
			fields['type'] = '"output_text"'
			fields['text'] = quoted(&content.text)
			fields['annotations'] = json_values(&content.annotations)
		}
		.refusal {
			fields['type'] = '"refusal"'
			fields['refusal'] = quoted(&content.refusal)
		}
	}
	return json_object(&fields)
}

pub fn (content &ResponseFunctionCallOutputContent) to_json() string {
	return if content.is_list { input_contents_json(&content.list) } else { quoted(&content.text) }
}

pub fn (part &ReasoningContentPart) to_json() string {
	if part.kind == .other { return '{"type":"other"}' }
	fields := {
		'type': '"reasoning_text"'
		'text': quoted(&part.text)
	}
	return json_object(&fields)
}

fn reasoning_content_json(parts &[]ReasoningContentPart) string {
	mut output := []string{cap: parts.len}
	for i in 0 .. parts.len { output << parts[i].to_json() }
	return '[' + output.join(',') + ']'
}

fn input_reasoning_json(item &ResponseReasoningInputItem) string {
	mut summary := []string{cap: item.summary.len}
	for i in 0 .. item.summary.len {
		fields := {
			'type': '"summary_text"'
			'text': quoted(&item.summary[i].text)
		}
		summary << json_object(&fields)
	}
	mut fields := {
		'type':    '"reasoning"'
		'summary': '[' + summary.join(',') + ']'
	}
	add_string(mut fields, 'id', item.id)
	if item.content.len > 0 { fields['content'] = reasoning_content_json(&item.content) }
	add_string(mut fields, 'encrypted_content', item.encrypted_content)
	add_string(mut fields, 'status', item.status)
	return json_object(&fields)
}

pub fn (item &ResponseCompactionItem) to_json() string {
	mut fields := {
		'type':              '"compaction"'
		'encrypted_content': quoted(item.encrypted_content.get())
	}
	if id := item.id { fields['id'] = quoted(id.get()) }
	return json_object(&fields)
}

pub fn (item &ResponseInputItem) to_json() string {
	mut fields := {
		'type': quoted_owned(item.kind.str())
	}
	match item.kind {
		.message {
			fields['role'] = quoted_owned(item.message.role.str())
			fields['content'] = input_contents_json(&item.message.content)
			add_string(mut fields, 'phase', item.message.phase)
		}
		.function_call {
			fields['call_id'] = quoted(&item.function_call.call_id)
			fields['name'] = quoted(&item.function_call.name)
			fields['arguments'] = quoted(&item.function_call.arguments)
		}
		.function_call_output {
			fields['call_id'] = quoted(&item.function_call_output.call_id)
			fields['output'] = item.function_call_output.output.to_json()
		}
		.custom_tool_call {
			add_string(mut fields, 'id', item.custom_tool_call.id)
			fields['call_id'] = quoted(&item.custom_tool_call.call_id)
			fields['name'] = quoted(&item.custom_tool_call.name)
			fields['input'] = quoted(&item.custom_tool_call.input)
		}
		.custom_tool_call_output {
			fields['call_id'] = quoted(&item.custom_tool_call_output.call_id)
			fields['output'] = item.custom_tool_call_output.output.to_json()
		}
		.reasoning { return input_reasoning_json(&item.reasoning) }
		.compaction { return item.compaction.to_json() }
		.compaction_trigger {}
	}
	return json_object(&fields)
}

fn add_request_tools(mut fields map[string]string, tools &[]ToolDefinition, choice ?ToolChoice, parallel ?bool) {
	if tools.len > 0 { fields['tools'] = tools_json(tools) }
	if value := choice { fields['tool_choice'] = quoted_owned(choice_name(value)) }
	add_bool(mut fields, 'parallel_tool_calls', parallel)
}

pub fn (request &CountTokensRequest) to_json() string {
	mut fields := {
		'model': quoted(&request.model)
		'input': request.input.to_json()
	}
	add_string(mut fields, 'instructions', request.instructions)
	add_request_tools(mut fields, &request.tools, request.tool_choice, request.parallel_tool_calls)
	if value := request.reasoning { fields['reasoning'] = reasoning_json(&value) }
	return json_object(&fields)
}

pub fn (request &CompactRequest) to_json() string {
	mut fields := {
		'model': quoted(&request.model)
		'input': request.input.to_json()
	}
	add_string(mut fields, 'instructions', request.instructions)
	add_string(mut fields, 'prompt_cache_key', request.prompt_cache_key)
	if tier := request.service_tier { fields['service_tier'] = quoted_owned(tier_name(tier)) }
	return json_object(&fields)
}

pub fn (request &Request) to_json() string {
	mut fields := {
		'model':  quoted(&request.model)
		'stream': request.stream.str()
	}
	add_string(mut fields, 'instructions', request.instructions)
	if !request.input.is_empty() { fields['input'] = request.input.to_json() }
	if request.include.len > 0 {
		mut names := []string{cap: request.include.len}
		for _ in request.include { names << '"reasoning.encrypted_content"' }
		fields['include'] = '[' + names.join(',') + ']'
	}
	add_float(mut fields, 'temperature', request.temperature)
	add_float(mut fields, 'top_p', request.top_p)
	add_number(mut fields, 'max_output_tokens', request.max_output_tokens)
	add_request_tools(mut fields, &request.tools, request.tool_choice, request.parallel_tool_calls)
	if value := request.reasoning { fields['reasoning'] = reasoning_json(&value) }
	add_string(mut fields, 'prompt_cache_key', request.prompt_cache_key)
	add_bool(mut fields, 'store', request.store)
	if tier := request.service_tier { fields['service_tier'] = quoted_owned(tier_name(tier)) }
	if management := request.context_management {
		mut entries := []string{cap: management.len}
		for item in management {
			entries << '{"type":"compaction","compact_threshold":${item.compact_threshold}}'
		}
		fields['context_management'] = '[' + entries.join(',') + ']'
	}
	return json_object(&fields)
}

pub fn (response &ResponseError) to_json() string {
	mut fields := {
		'code':    nullable_string(response.code)
		'type':    nullable_string(response.error_type)
		'message': quoted(&response.message)
		'param':   'null'
	}
	if param := response.param { fields['param'] = param.text.clone() }
	return json_object(&fields)
}

pub fn (usage &ResponseUsage) to_json() string {
	fields := {
		'input_tokens':          nullable_number(usage.input_tokens)
		'input_tokens_details':  '{"cached_tokens":${usage.input_tokens_details.cached_tokens}}'
		'output_tokens':         nullable_number(usage.output_tokens)
		'output_tokens_details': '{"reasoning_tokens":${usage.output_tokens_details.reasoning_tokens}}'
		'total_tokens':          nullable_number(usage.total_tokens)
	}
	return json_object(&fields)
}

pub fn (item &ResponseOutputItem) to_json() string {
	mut fields := {
		'type': quoted_owned(item.kind.str())
	}
	match item.kind {
		.message {
			fields['id'] = nullable_string(item.message.id)
			fields['content'] = json_values(&item.message.content)
			fields['role'] = nullable_string(item.message.role)
			fields['status'] = nullable_string(item.message.status)
			fields['phase'] = nullable_string(item.message.phase)
		}
		.function_call {
			fields['id'] = nullable_string(item.function_call.id)
			fields['arguments'] = quoted(&item.function_call.arguments)
			fields['call_id'] = nullable_string(item.function_call.call_id)
			fields['name'] = nullable_string(item.function_call.name)
			fields['status'] = nullable_string(item.function_call.status)
		}
		.custom_tool_call {
			fields['id'] = nullable_string(item.custom_tool_call.id)
			fields['input'] = quoted(&item.custom_tool_call.input)
			fields['call_id'] = nullable_string(item.custom_tool_call.call_id)
			fields['name'] = nullable_string(item.custom_tool_call.name)
			fields['status'] = nullable_string(item.custom_tool_call.status)
		}
		.reasoning {
			fields['id'] = nullable_string(item.reasoning.id)
			mut summary := []string{cap: item.reasoning.summary.len}
			for i in 0 .. item.reasoning.summary.len {
				part := &item.reasoning.summary[i]
				if part.kind == .unknown {
					summary << '{"type":"unknown"}'
				} else {
					entry := {
						'type': '"summary_text"'
						'text': quoted(&part.text)
					}
					summary << json_object(&entry)
				}
			}
			fields['summary'] = '[' + summary.join(',') + ']'
			fields['content'] = reasoning_content_json(&item.reasoning.content)
			fields['encrypted_content'] = nullable_string(item.reasoning.encrypted_content)
			fields['status'] = nullable_string(item.reasoning.status)
		}
		.compaction { return item.compaction.to_json() }
		// Deserialization-only catch-all; callers must not replay it to the API.
		.unknown {}
	}
	return json_object(&fields)
}

pub fn (summary &ResponseSummary) to_json() string {
	mut fields := {
		'id':                 nullable_string(summary.id)
		'status':             nullable_string(summary.status)
		'incomplete_details': 'null'
		'error':              'null'
		'usage':              'null'
		'service_tier':       'null'
	}
	if details := summary.incomplete_details {
		entry := {
			'reason': nullable_string(details.reason)
		}
		fields['incomplete_details'] = json_object(&entry)
	}
	if failure := summary.error_value { fields['error'] = failure.to_json() }
	if usage := summary.usage { fields['usage'] = usage.to_json() }
	if tier := summary.service_tier { fields['service_tier'] = quoted_owned(tier_name(tier)) }
	mut output := []string{cap: summary.output.len}
	for i in 0 .. summary.output.len { output << summary.output[i].to_json() }
	fields['output'] = '[' + output.join(',') + ']'
	return json_object(&fields)
}
