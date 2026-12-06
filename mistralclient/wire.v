// SPDX-License-Identifier: GPL-3.0-or-later
module mistralclient

import json2

struct WireDefinition { kind string @[json: 'type'; required] function FunctionDefinition @[required] }
struct WireToolCall { id string @[required] kind string @[json: 'type'; required] function FunctionContent @[required] }
struct WireMessage { role string @[required] content ?json2.Any tool_calls []WireToolCall tool_call_id ?string }
struct WireRequest {
	model string @[required]
	messages []WireMessage @[required]
	stream bool @[required]
	stream_options ?StreamOptions
	max_tokens ?u64
	temperature ?f32
	response_format ?string
	tool_choice ?json2.Any
	parallel_tool_calls ?bool
	tools []WireDefinition
	reasoning_effort ?string
}
fn decode_definition(value &json2.Any) !ToolDefinition {
	wire := json2.decode[WireDefinition](json2.encode(value))!
	if wire.kind != 'function' { return error('invalid tool definition type ${wire.kind}') }
	return ToolDefinition{function: wire.function}
}
pub fn decode_request(text &string) !Request {
	wire := json2.decode[WireRequest](*text)!
	mut messages := []RequestMessage{}
	for message in wire.messages {
		role := role_from_string(message.role.clone())!
		mut content := ?MessageContent(none)
		mut tool_content := ''
		mut tool_call_id := ''
		if role == .tool {
			value := message.content or { return error('tool message requires content') }
			if value is string { tool_content = value.clone() } else { return error('tool content must be text') }
			tool_call_id = message.tool_call_id or { return error('tool message requires tool_call_id') }
		} else {
			if value := message.content { content = decode_content(&value)! } else if role != .assistant { return error('user/system message requires content') }
		}
		mut calls := []ToolCall{}
		if role == .assistant {
			for call in message.tool_calls {
				if call.kind != 'function' { return error('invalid tool call type ${call.kind}') }
				calls << ToolCall{id: call.id.clone(), content: ToolCallContent{function: FunctionContent{name: call.function.name.clone(), arguments: call.function.arguments.clone()}}}
			}
		}
		messages << RequestMessage{role: role, content: content, tool_calls: calls, tool_content: tool_content, tool_call_id: tool_call_id}
	}
	mut tools := []ToolDefinition{}
	for tool in wire.tools { if tool.kind != 'function' { return error('invalid tool definition type ${tool.kind}') }; tools << ToolDefinition{function: FunctionDefinition{name: tool.function.name.clone(), description: if description := tool.function.description { description.clone() } else { none }, parameters: if parameters := tool.function.parameters { json2.decode[json2.Any](json2.encode(parameters))! } else { none }}} }
	mut choice := ?ToolChoice(none)
	if value := wire.tool_choice {
		if value is string {
			kind := match value { 'auto' { ToolChoiceKind.auto } 'required' { ToolChoiceKind.required } 'none' { ToolChoiceKind.none } 'any' { ToolChoiceKind.any } else { return error('invalid tool choice ${value}') } }
			choice = ToolChoice{kind: kind}
		} else { choice = ToolChoice{kind: .function, function: decode_definition(&value)!} }
	}
	mut format := ?ResponseFormat(none)
	if value := wire.response_format { format = ResponseFormat{kind: match value { 'text' { ResponseFormatKind.text } 'json_object' { ResponseFormatKind.json_object } else { return error('invalid response format ${value}') } }} }
	mut effort := ?ReasoningEffort(none)
	if value := wire.reasoning_effort { effort = match value { 'none' { ReasoningEffort.none } 'high' { ReasoningEffort.high } else { return error('invalid reasoning effort ${value}') } } }
	return Request{model: wire.model.clone(), messages: messages, stream: wire.stream, stream_options: wire.stream_options, max_tokens: wire.max_tokens, temperature: wire.temperature, response_format: format, tool_choice: choice, parallel_tool_calls: wire.parallel_tool_calls, tools: tools, reasoning_effort: effort}
}

struct WireCustomModel {
	name string @[required]
	display_name ?string @[json_null]
	max_tokens u64 @[required]
	max_output_tokens ?u64 @[json_null]
	max_completion_tokens ?u64 @[json_null]
	supports_tools ?bool @[json_null]
	supports_images ?bool @[json_null]
	supports_thinking ?bool @[json_null]
}
pub fn encode_model(model &Model) string {
	if model.kind != .custom { return json2.encode(model.id()) }
	return json2.encode({'custom': WireCustomModel{name: model.name.clone(), display_name: if name := model.custom_display_name { name.clone() } else { none }, max_tokens: model.max_tokens, max_output_tokens: model.custom_max_output_tokens, max_completion_tokens: model.max_completion_tokens, supports_tools: model.custom_supports_tools, supports_images: model.custom_supports_images, supports_thinking: model.custom_supports_thinking}})
}
pub fn decode_model(text &string) !Model {
	value := json2.decode[json2.Any](*text)!
	if value is string { return from_id(&value) }
	if value is map[string]json2.Any {
		if value.len != 1 { return error('model requires exactly one enum variant') }
		custom := value['custom'] or { return error('unknown model variant') }
		wire := json2.decode[WireCustomModel](json2.encode(custom))!
		return Model{kind: .custom, name: wire.name.clone(), custom_display_name: if name := wire.display_name { name.clone() } else { none }, max_tokens: wire.max_tokens, custom_max_output_tokens: wire.max_output_tokens, max_completion_tokens: wire.max_completion_tokens, custom_supports_tools: wire.supports_tools, custom_supports_images: wire.supports_images, custom_supports_thinking: wire.supports_thinking}
	}
	return error('invalid model representation')
}
pub fn encode_response(response &StreamResponse) string {
	mut choices := []json2.Any{}
	for choice in response.choices {
		mut delta := map[string]json2.Any{}
		delta['role'] = if role := choice.delta.role { json2.Any(role.str()) } else { json2.Any(json2.Null{}) }
		if content := choice.delta.content {
			if content.kind == .plain { delta['content'] = content.text.clone() } else { mut parts := []json2.Any{}; for part in content.parts { parts << part_value(&part) }; delta['content'] = parts }
		}
		if calls := choice.delta.tool_calls { delta['tool_calls'] = json2.decode[json2.Any](json2.encode(calls)) or { json2.Any(json2.Null{}) } }
		choices << json2.Any({'index': json2.Any(choice.index), 'delta': json2.Any(delta), 'finish_reason': if reason := choice.finish_reason { json2.Any(reason.clone()) } else { json2.Any(json2.Null{}) }})
	}
	usage_value := if token_usage := response.usage { json2.Any({'prompt_tokens': json2.Any(token_usage.prompt_tokens), 'completion_tokens': json2.Any(token_usage.completion_tokens), 'total_tokens': json2.Any(token_usage.total_tokens)}) } else { json2.Any(json2.Null{}) }
	return json2.encode({'id': json2.Any(response.id.clone()), 'object': json2.Any(response.object.clone()), 'created': json2.Any(response.created), 'model': json2.Any(response.model.clone()), 'choices': json2.Any(choices), 'usage': usage_value})
}
