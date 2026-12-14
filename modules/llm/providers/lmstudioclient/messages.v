// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioclient

import modules.llm.chatcompletion as core
import json2

pub type JsonValue = core.JsonValue
pub enum PartKind { text image }
pub struct ImageUrl implements IClone {
pub:
	url string
	detail ?string
}
pub struct MessagePart implements Owned {
pub:
	kind PartKind
	text string
	image_url ImageUrl
}
pub fn (part &MessagePart) to_json() string {
	if part.kind == .text { return '{"type":"text","text":${json2.encode(part.text.clone())}}' }
	mut image := '{"url":${json2.encode(part.image_url.url.clone())}'
	if detail := part.image_url.detail { image += ',"detail":${json2.encode(detail.clone())}' }
	return '{"type":"image_url","image_url":${image}}}'
}

pub struct MessageContent implements Owned {
pub mut:
	is_plain bool
	text string
	parts []MessagePart
}
pub fn empty_message_content() MessageContent { return MessageContent{} }
pub fn plain_content(text string) MessageContent { return MessageContent{is_plain: true, text: text} }
pub fn (mut content MessageContent) push_part(part MessagePart) {
	if content.is_plain {
		content.parts = [MessagePart{text: content.text.clone()}, part]
		content.text = ''
		content.is_plain = false
	} else if content.parts.len == 0 && part.kind == .text {
		content.text = part.text.clone()
		content.is_plain = true
	} else { content.parts << part }
}
pub fn content_from_parts(parts []MessagePart) MessageContent {
	if parts.len == 1 && parts[0].kind == .text { return plain_content(parts[0].text.clone()) }
	return MessageContent{parts: parts}
}
pub fn (content &MessageContent) to_json() string {
	if content.is_plain { return json2.encode(content.text.clone()) }
	mut parts := []string{cap: content.parts.len}
	for part in content.parts { parts << part.to_json() }
	return '[${parts.join(',')}]'
}

pub struct FunctionDefinition implements IClone {
pub:
	name string
	description ?string
	parameters ?core.JsonValue
}
pub struct ToolDefinition implements IClone { pub: function FunctionDefinition }
pub fn (definition &ToolDefinition) to_json() string {
	description := if text := definition.function.description { json2.encode(text.clone()) } else { 'null' }
	parameters := if value := definition.function.parameters { value.text.clone() } else { 'null' }
	return '{"type":"function","function":{"name":${json2.encode(definition.function.name.clone())},"description":${description},"parameters":${parameters}}}'
}
pub enum ToolChoiceKind { auto required none other }
pub struct ToolChoice implements Owned { pub: kind ToolChoiceKind definition ToolDefinition }
pub fn (choice &ToolChoice) to_json() string {
	if choice.kind == .other { return choice.definition.to_json() }
	return json2.encode(choice.kind.str())
}
pub struct FunctionContent implements Owned { pub: name string arguments string }
pub struct ToolCallContent implements Owned { pub: function FunctionContent }
pub struct ToolCall implements Owned { pub: id string content ToolCallContent }
pub fn (call &ToolCall) to_json() string {
	return '{"id":${json2.encode(call.id.clone())},"type":"function","function":{"name":${json2.encode(call.content.function.name.clone())},"arguments":${json2.encode(call.content.function.arguments.clone())}}}'
}
pub enum ChatRole { assistant user system tool }
pub struct ChatMessage implements Owned {
pub:
	role ChatRole
	content ?MessageContent
	tool_calls []ToolCall
	tool_call_id string
}
pub fn (message &ChatMessage) to_json() string {
	mut output := '{"role":${json2.encode(message.role.str())},"content":'
	output += if content := message.content { content.to_json() } else { 'null' }
	if message.role == .assistant && message.tool_calls.len > 0 {
		mut calls := []string{cap: message.tool_calls.len}
		for call in message.tool_calls { calls << call.to_json() }
		output += ',"tool_calls":[${calls.join(',')}]'
	}
	if message.role == .tool { output += ',"tool_call_id":${json2.encode(message.tool_call_id.clone())}' }
	return output + '}'
}

pub struct StreamOptions implements Copy { pub: include_usage bool }
pub struct ChatCompletionRequest implements Owned {
pub:
	model string
	messages []ChatMessage
	stream bool
	stream_options ?StreamOptions
	max_tokens ?i32
	stop ?[]string
	temperature ?f32
	tools []ToolDefinition
	tool_choice ?ToolChoice
}
pub fn (request &ChatCompletionRequest) to_json() string {
	mut messages := []string{cap: request.messages.len}
	for message in request.messages { messages << message.to_json() }
	mut result := '{"model":${json2.encode(request.model.clone())},"messages":[${messages.join(',')}],"stream":${request.stream}'
	if options := request.stream_options { result += ',"stream_options":{"include_usage":${options.include_usage}}' }
	if tokens := request.max_tokens { result += ',"max_tokens":${tokens}' }
	if stop := request.stop { result += ',"stop":${json2.encode(stop.clone())}' }
	if temperature := request.temperature { result += ',"temperature":${json2.encode(temperature)}' }
	if request.tools.len > 0 {
		mut tools := []string{cap: request.tools.len}
		for tool in request.tools { tools << tool.to_json() }
		result += ',"tools":[${tools.join(',')}]'
	}
	if choice := request.tool_choice { result += ',"tool_choice":${choice.to_json()}' }
	return result + '}'
}

fn required_value(fields &map[string]core.JsonValue, name string) !core.JsonValue {
	value := (*fields)[name] or { return error('missing ${name}') }
	return value.clone()
}
fn required_text(fields &map[string]core.JsonValue, name string) !string {
	value := required_value(fields, name)!
	return value.as_string() or { return error('expected string ${name}') }
}
fn optional_text(fields &map[string]core.JsonValue, name string) ![]string {
	if value := (*fields)[name] {
		if !value.is_null() { return [value.as_string() or { return error('expected string ${name}') }] }
	}
	return []string{}
}
fn decode_part(value &core.JsonValue) !MessagePart {
	fields := value.object()!
	kind := required_text(&fields, 'type')!
	if kind == 'text' { return MessagePart{text: required_text(&fields, 'text')!} }
	if kind != 'image_url' { return error('unknown message part ${kind}') }
	image := required_value(&fields, 'image_url')!
	image_fields := image.object()!
	labels := optional_text(&image_fields, 'detail')!
	return MessagePart{kind: .image, image_url: ImageUrl{url: required_text(&image_fields, 'url')!, detail: if labels.len > 0 { labels[0].clone() } else { none }}}
}
fn decode_content(value &core.JsonValue) !MessageContent {
	if text := value.as_string() { return plain_content(text) }
	values := value.array()!
	mut parts := []MessagePart{cap: values.len}
	for item in values { parts << decode_part(&item)! }
	// Deserialize preserves an explicit array; only From<Vec<_>> normalizes it.
	return MessageContent{parts: parts}
}
pub fn decode_message_content(text &string) !MessageContent { value := core.parse_json(text)!; return decode_content(&value) }
pub fn decode_message_part(text &string) !MessagePart { value := core.parse_json(text)!; return decode_part(&value) }
fn decode_definition(value &core.JsonValue) !ToolDefinition {
	fields := value.object()!
	if required_text(&fields, 'type')! != 'function' { return error('unknown tool definition') }
	function := required_value(&fields, 'function')!
	data := function.object()!
	descriptions := optional_text(&data, 'description')!
	mut parameters := ?core.JsonValue(none)
	if item := data['parameters'] { if !item.is_null() { parameters = item.clone() } }
	return ToolDefinition{function: FunctionDefinition{name: required_text(&data, 'name')!, description: if descriptions.len > 0 { descriptions[0].clone() } else { none }, parameters: parameters}}
}
pub fn decode_tool_choice(text &string) !ToolChoice {
	value := core.parse_json(text)!
	if name := value.as_string() {
		kind := match name { 'auto' { ToolChoiceKind.auto } 'required' { ToolChoiceKind.required } 'none' { ToolChoiceKind.none } else { return error('unknown tool choice ${name}') } }
		return ToolChoice{kind: kind}
	}
	return ToolChoice{kind: .other, definition: decode_definition(&value)!}
}
fn decode_call(value &core.JsonValue) !ToolCall {
	fields := value.object()!
	if required_text(&fields, 'type')! != 'function' { return error('unknown tool call type') }
	function := required_value(&fields, 'function')!
	data := function.object()!
	return ToolCall{id: required_text(&fields, 'id')!, content: ToolCallContent{function: FunctionContent{name: required_text(&data, 'name')!, arguments: required_text(&data, 'arguments')!}}}
}
pub fn decode_chat_message(text &string) !ChatMessage {
	value := core.parse_json(text)!
	fields := value.object()!
	name := required_text(&fields, 'role')!
	role := match name { 'assistant' { ChatRole.assistant } 'user' { ChatRole.user } 'system' { ChatRole.system } 'tool' { ChatRole.tool } else { return error('unknown chat role ${name}') } }
	mut content := ?MessageContent(none)
	if item := fields['content'] { if !item.is_null() || role != .assistant { content = decode_content(&item)! } }
	if role != .assistant && content == none { return error('missing content') }
	mut calls := []ToolCall{}
	if role == .assistant {
		if items := fields['tool_calls'] { for item in items.array()! { calls << decode_call(&item)! } }
	}
	return ChatMessage{role: role, content: content, tool_calls: calls, tool_call_id: if role == .tool { required_text(&fields, 'tool_call_id')! } else { '' }}
}
