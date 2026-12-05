// SPDX-License-Identifier: GPL-3.0-or-later
module openaiclient

import json2

fn boolean_field(fields &map[string]string, name string) !bool {
	return json2.decode[bool](required(fields, name)!, strict: true)!
}

struct OptionalBoolean {
	value ?bool
}

struct OptionalFloat {
	value ?f32
}

fn optional_boolean_field(fields &map[string]string, name string) !OptionalBoolean {
	if name !in *fields || (*fields)[name] == 'null' { return OptionalBoolean{} }
	return OptionalBoolean{ value: json2.decode[bool]((*fields)[name].clone(), strict: true)! }
}

fn optional_float_field(fields &map[string]string, name string) !OptionalFloat {
	if name !in *fields || (*fields)[name] == 'null' { return OptionalFloat{} }
	return OptionalFloat{ value: json2.decode[f32]((*fields)[name].clone(), strict: true)! }
}

fn effort_from_string(value &string) !ReasoningEffort {
	return match *value {
		'none' { ReasoningEffort.none }
		'minimal' { ReasoningEffort.minimal }
		'low' { ReasoningEffort.low }
		'medium' { ReasoningEffort.medium }
		'high' { ReasoningEffort.high }
		'xhigh' { ReasoningEffort.xhigh }
		'max' { ReasoningEffort.max }
		else { return error('unknown reasoning effort `${*value}`') }
	}
}

pub fn (model &Model) to_json() string {
	if model.kind != .custom { return json2.encode(model.id()) }
	c := &model.custom
	effort := if value := c.reasoning_effort { json2.encode(value.str()) } else { 'null' }
	return '{"custom":{"name":' + quoted(&c.name) + ',"display_name":' + optional_string(c.display_name) + ',"max_tokens":' + c.max_tokens.str() + ',"max_output_tokens":' + optional_u64(c.max_output_tokens) + ',"max_completion_tokens":' + optional_u64(c.max_completion_tokens) + ',"reasoning_effort":' + effort + ',"supports_chat_completions":' + c.supports_chat_completions.str() + ',"supports_images":' + c.supports_images.str() + '}}'
}

pub fn model_from_json(source &string) !Model {
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		id := json2.decode[string](*source, strict: true)!
		return model_from_id(&id)!
	}
	_ = json_value(source)!
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one model variant') }
	name := members[0].name.clone()
	raw := (*source)[members[0].value.start..members[0].value.end]
	if name != 'custom' {
		if raw != 'null' { return error('unit model variant requires null') }
		return model_from_id(&name)!
	}
	fields := raw_fields(&raw, &['name', 'display_name', 'max_tokens', 'max_output_tokens',
		'max_completion_tokens', 'reasoning_effort', 'supports_chat_completions', 'supports_images'])!
	max_tokens := required(&fields, 'max_tokens')!
	mut effort := ?ReasoningEffort(none)
	if value := (optional_string_field(&fields, 'reasoning_effort')!).value {
		effort = effort_from_string(&value)!
	}
	chat := if 'supports_chat_completions' in fields {
		boolean_field(&fields, 'supports_chat_completions')!
	} else {
		default_supports_chat_completions()
	}
	images := if 'supports_images' in fields {
		boolean_field(&fields, 'supports_images')!
	} else {
		default_supports_images()
	}
	return Model{ kind: .custom, custom: CustomModel{ name: string_field(&fields, 'name')!, display_name: (optional_string_field(&fields, 'display_name')!).value, max_tokens: unsigned_json(&max_tokens)!, max_output_tokens: (optional_unsigned_field(&fields, 'max_output_tokens')!).value, max_completion_tokens: (optional_unsigned_field(&fields, 'max_completion_tokens')!).value, reasoning_effort: effort, supports_chat_completions: chat, supports_images: images } }
}

pub fn parse_tool(source &string) !ToolDefinition {
	fields := tagged_fields(source, &['type', 'function'])!
	if string_field(&fields, 'type')! != 'function' { return error('unknown tool definition type') }
	raw := required(&fields, 'function')!
	function := raw_fields(&raw, &['name', 'description', 'parameters'])!
	mut parameters := ?JsonValue(none)
	if 'parameters' in function && function['parameters'] != 'null' {
		value := function['parameters'].clone()
		parameters = json_value(&value)!
	}
	return ToolDefinition{ function: FunctionDefinition{ name: string_field(&function, 'name')!, description: (optional_string_field(&function, 'description')!).value, parameters: parameters } }
}

pub fn parse_tool_choice(source &string) !ToolChoice {
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		name := json2.decode[string](*source, strict: true)!
		return match name {
			'auto' { ToolChoice{ kind: .auto } }
			'required' { ToolChoice{ kind: .required } }
			'none' { ToolChoice{ kind: .none } }
			else { return error('unknown tool choice `${name}`') }
		}
	}
	return ToolChoice{ kind: .other, other: parse_tool(source)! }
}

pub fn request_from_json(source &string) !Request {
	fields := raw_fields(source, &['model', 'messages', 'stream', 'stream_options',
		'max_completion_tokens', 'max_tokens', 'stop', 'temperature', 'tool_choice',
		'parallel_tool_calls', 'tools', 'prompt_cache_key', 'reasoning_effort', 'service_tier'])!
	mut messages := []RequestMessage{}
	messages_raw := required(&fields, 'messages')!
	for raw in array_values(&messages_raw)! { messages << parse_message(&raw)! }
	mut stream_options := ?StreamOptions(none)
	if 'stream_options' in fields && fields['stream_options'] != 'null' {
		raw := fields['stream_options'].clone()
		options := raw_fields(&raw, &['include_usage'])!
		stream_options = StreamOptions{ include_usage: boolean_field(&options, 'include_usage')! }
	}
	mut tools := []ToolDefinition{}
	if 'tools' in fields {
		raw := fields['tools'].clone()
		for tool in array_values(&raw)! { tools << parse_tool(&tool)! }
	}
	mut choice := ?ToolChoice(none)
	if 'tool_choice' in fields && fields['tool_choice'] != 'null' {
		raw := fields['tool_choice'].clone()
		choice = parse_tool_choice(&raw)!
	}
	mut stop := []string{}
	if 'stop' in fields { stop = json2.decode[[]string](fields['stop'].clone(), strict: true)! }
	mut effort := ?ReasoningEffort(none)
	if value := (optional_string_field(&fields, 'reasoning_effort')!).value {
		effort = effort_from_string(&value)!
	}
	mut tier := ?ServiceTier(none)
	if value := (optional_string_field(&fields, 'service_tier')!).value {
		tier = service_tier_from_string(&value)!
	}
	return Request{ model: string_field(&fields, 'model')!, messages: messages, stream: boolean_field(&fields, 'stream')!, stream_options: stream_options, max_completion_tokens: (optional_unsigned_field(&fields, 'max_completion_tokens')!).value, max_tokens: (optional_unsigned_field(&fields, 'max_tokens')!).value, stop: stop, temperature: (optional_float_field(&fields, 'temperature')!).value, tool_choice: choice, parallel_tool_calls: (optional_boolean_field(&fields, 'parallel_tool_calls')!).value, tools: tools, prompt_cache_key: (optional_string_field(&fields, 'prompt_cache_key')!).value, reasoning_effort: effort, service_tier: tier }
}
