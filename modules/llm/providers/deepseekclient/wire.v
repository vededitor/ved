// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekclient

import modules.llm.chatcompletion as core
import json2

fn nullable_text(value ?string) string {
	if text := value { return quote(&text) }
	return 'null'
}

pub fn (model &Model) to_json() string {
	if model.kind != .custom { return json2.encode(model.id()) }
	limit := if n := model.custom_max_output_tokens { n.str() } else { 'null' }
	return '{"custom":{"name":${quote(&model.name)},"display_name":${nullable_text(model.custom_display_name)},"max_tokens":${model.max_tokens},"max_output_tokens":${limit}}}'
}

pub fn decode_model(payload &string) !Model {
	value := core.parse_json(payload)!
	if id := value.as_string() { return model_from_id(&id) }
	outer := value.object()!
	if outer.len != 1 { return error('expected a single model variant') }
	custom := required(&outer, 'custom')!
	fields := custom.object()!
	mut limit := ?u64(none)
	if item := fields['max_output_tokens'] {
		if !item.is_null() { limit = required_u64(&fields, 'max_output_tokens')! }
	}
	return Model{
		kind: .custom
		name: required_text(&fields, 'name')!
		custom_display_name: optional_text(&fields, 'display_name')!.into_option()
		max_tokens: required_u64(&fields, 'max_tokens')!
		custom_max_output_tokens: limit
	}
}

fn decode_definition(value &core.JsonValue) !ToolDefinition {
	fields := value.object()!
	if required_text(&fields, 'type')! != 'function' { return error('unknown tool definition') }
	function := required(&fields, 'function')!
	data := function.object()!
	mut parameters := ?core.JsonValue(none)
	if item := data['parameters'] {
		if !item.is_null() { parameters = item.clone() }
	}
	return ToolDefinition{function: FunctionDefinition{
		name: required_text(&data, 'name')!
		description: optional_text(&data, 'description')!.into_option()
		parameters: parameters
	}}
}

pub fn decode_request(payload &string) !Request {
	value := core.parse_json(payload)!
	fields := value.object()!
	stream := required(&fields, 'stream')!
	if stream.text !in ['true', 'false'] { return error('expected boolean stream') }
	items := required(&fields, 'messages')!
	mut messages := []RequestMessage{}
	for item in items.array()! { messages << decode_message(&item)! }
	mut tools := []ToolDefinition{}
	if definitions := fields['tools'] {
		for item in definitions.array()! { tools << decode_definition(&item)! }
	}
	mut limit := ?u64(none)
	if item := fields['max_tokens'] {
		if !item.is_null() { limit = required_u64(&fields, 'max_tokens')! }
	}
	mut temperature := ?f32(none)
	if item := fields['temperature'] {
		if !item.is_null() { temperature = json2.decode[f32](item.text.clone())! }
	}
	mut thinking := ?Thinking(none)
	if item := fields['thinking'] {
		if !item.is_null() {
			data := item.object()!
			kind := match required_text(&data, 'type')! {
				'enabled' { ThinkingType.enabled }
				'disabled' { ThinkingType.disabled }
				else { return error('invalid thinking type') }
			}
			thinking = Thinking{kind: kind}
		}
	}
	mut effort := ?ReasoningEffort(none)
	if name := optional_text(&fields, 'reasoning_effort')!.into_option() {
		effort = match name {
			'low' { ReasoningEffort.low }
			'high' { ReasoningEffort.high }
			'max' { ReasoningEffort.max }
			else { return error('invalid reasoning effort') }
		}
	}
	mut format := ?ResponseFormat(none)
	if name := optional_text(&fields, 'response_format')!.into_option() {
		format = match name {
			'text' { ResponseFormat.text }
			'json_object' { ResponseFormat.json_object }
			else { return error('invalid response format') }
		}
	}
	mut choice := ?ToolChoice(none)
	if name := optional_text(&fields, 'tool_choice')!.into_option() {
		choice = match name {
			'none' { ToolChoice.none }
			'auto' { ToolChoice.auto }
			'required' { ToolChoice.required }
			else { return error('invalid tool choice') }
		}
	}
	return Request{
		model: required_text(&fields, 'model')!
		messages: messages
		stream: stream.text == 'true'
		max_tokens: limit
		temperature: temperature
		thinking: thinking
		reasoning_effort: effort
		response_format: format
		tool_choice: choice
		tools: tools
	}
}

pub fn (response &Response) to_json() string {
	mut choices := []string{}
	for choice in response.choices {
		choices << '{"index":${choice.index},"message":${choice.message.to_json()},"finish_reason":${nullable_text(choice.finish_reason)}}'
	}
	mut output := '{"id":${quote(&response.id)},"object":${quote(&response.object)},"created":${response.created},"model":${quote(&response.model)},"choices":[${choices.join(',')}],"usage":${json2.encode(response.usage)}'
	if reasoning := response.reasoning_content { output += ',"reasoning_content":${quote(&reasoning)}' }
	return output + '}'
}

fn (chunk &ToolCallChunk) to_json() string {
	function := if f := chunk.function {
		'{"name":${nullable_text(f.name)},"arguments":${nullable_text(f.arguments)}}'
	} else { 'null' }
	return '{"index":${chunk.index},"id":${nullable_text(chunk.id)},"function":${function}}'
}

fn (delta &StreamDelta) to_json() string {
	role := if r := delta.role { json2.encode(r.wire_name()) } else { 'null' }
	mut output := '{"role":${role},"content":${nullable_text(delta.content)}'
	if calls := delta.tool_calls {
		mut chunks := []string{}
		for call in calls { chunks << call.to_json() }
		output += ',"tool_calls":[${chunks.join(',')}]'
	}
	if reasoning := delta.reasoning_content { output += ',"reasoning_content":${quote(&reasoning)}' }
	return output + '}'
}

pub fn (response &StreamResponse) to_json() string {
	mut choices := []string{}
	for choice in response.choices {
		choices << '{"index":${choice.index},"delta":${choice.delta.to_json()},"finish_reason":${nullable_text(choice.finish_reason)}}'
	}
	usage := if u := response.usage { json2.encode(u) } else { 'null' }
	return '{"id":${quote(&response.id)},"object":${quote(&response.object)},"created":${response.created},"model":${quote(&response.model)},"choices":[${choices.join(',')}],"usage":${usage}}'
}
