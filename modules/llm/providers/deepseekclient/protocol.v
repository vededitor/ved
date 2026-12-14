// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekclient

import modules.llm.chatcompletion as core
import json2

pub enum PartKind { text image }

pub struct ImageUrl implements IClone {
pub:
	url string
	detail ?string
}
pub struct MessagePart implements IClone {
pub:
	kind PartKind
	text string
	image_url ImageUrl
}

pub struct MessageContent implements Owned, IClone {
pub mut:
	is_plain bool
	text string
	parts []MessagePart
}

pub fn plain_content(text string) MessageContent {
	return MessageContent{is_plain: true, text: text}
}

pub fn (mut content MessageContent) push_part(part MessagePart) {
	if content.is_plain {
		// Explicit clone across the mutable-borrow boundary, then clear the
		// old owner. An empty plain string still becomes the first text part.
		content.parts = [MessagePart{text: content.text.clone()}, part]
		content.text = ''
		content.is_plain = false
	} else {
		// Unlike normalization in From<Vec<_>>, push keeps multipart form.
		content.parts << part
	}
}

pub fn content_from_parts(parts []MessagePart) MessageContent {
	if parts.len == 1 && parts[0].kind == .text {
		return plain_content(parts[0].text.clone())
	}
	return MessageContent{parts: parts}
}

fn quote(value &string) string { return json2.encode(value.clone()) }

fn (part &MessagePart) to_json() string {
	if part.kind == .text { return '{"type":"text","text":${quote(&part.text)}}' }
	mut image := '{"url":${quote(&part.image_url.url)}'
	if detail := part.image_url.detail { image += ',"detail":${quote(&detail)}' }
	return '{"type":"image_url","image_url":${image}}}'
}

pub fn (content &MessageContent) to_json() string {
	if content.is_plain { return quote(&content.text) }
	mut parts := []string{cap: content.parts.len}
	for part in content.parts { parts << part.to_json() }
	return '[${parts.join(',')}]'
}

pub enum ThinkingType { enabled disabled }
pub struct Thinking { pub: kind ThinkingType }
pub enum ReasoningEffort { low high max }
pub enum ResponseFormat { text json_object }
pub enum ToolChoice { none auto required }

pub struct FunctionDefinition implements IClone {
pub:
	name string
	description ?string
	parameters ?core.JsonValue
}
pub struct ToolDefinition implements IClone { pub: function FunctionDefinition }
pub struct FunctionContent implements IClone { pub: name string arguments string }
pub struct ToolCallContent implements IClone { pub: function FunctionContent }
pub struct ToolCall implements IClone { pub: id string content ToolCallContent }

fn (tool &ToolDefinition) to_json() string {
	description := if value := tool.function.description { quote(&value) } else { 'null' }
	parameters := if value := tool.function.parameters { value.text.clone() } else { 'null' }
	return '{"type":"function","function":{"name":${quote(&tool.function.name)},"description":${description},"parameters":${parameters}}}'
}

fn (call &ToolCall) to_json() string {
	return '{"id":${quote(&call.id)},"type":"function","function":{"name":${quote(&call.content.function.name)},"arguments":${quote(&call.content.function.arguments)}}}'
}

// Fields used by the tagged wire union depend on role. Separate assistant
// and system text fields preserve their string-only Rust representations.
pub struct RequestMessage implements Owned, IClone {
pub:
	role Role
	content MessageContent
	assistant_content ?string
	system_content string
	tool_calls []ToolCall
	reasoning_content ?string
	tool_call_id string
}

pub fn (message &RequestMessage) to_json() string {
	mut output := '{"role":"${message.role.wire_name()}"'
	match message.role {
		.assistant {
			content := if value := message.assistant_content { quote(&value) } else { 'null' }
			output += ',"content":${content}'
			if message.tool_calls.len > 0 {
				mut calls := []string{cap: message.tool_calls.len}
				for call in message.tool_calls { calls << call.to_json() }
				output += ',"tool_calls":[${calls.join(',')}]'
			}
			if reasoning := message.reasoning_content { output += ',"reasoning_content":${quote(&reasoning)}' }
		}
		.system { output += ',"content":${quote(&message.system_content)}' }
		.user { output += ',"content":${message.content.to_json()}' }
		.tool { output += ',"content":${message.content.to_json()},"tool_call_id":${quote(&message.tool_call_id)}' }
	}
	return output + '}'
}

pub struct Request implements Owned {
pub:
	model string
	messages []RequestMessage
	stream bool
	max_tokens ?u64
	temperature ?f32
	thinking ?Thinking
	reasoning_effort ?ReasoningEffort
	response_format ?ResponseFormat
	tool_choice ?ToolChoice
	tools []ToolDefinition
}

pub fn (request &Request) to_json() string {
	mut messages := []string{cap: request.messages.len}
	for message in request.messages { messages << message.to_json() }
	mut output := '{"model":${quote(&request.model)},"messages":[${messages.join(',')}],"stream":${request.stream}'
	if tokens := request.max_tokens { output += ',"max_tokens":${tokens}' }
	if temperature := request.temperature { output += ',"temperature":${json2.encode(temperature)}' }
	if thinking := request.thinking { output += ',"thinking":{"type":"${thinking.kind}"}' }
	if effort := request.reasoning_effort { output += ',"reasoning_effort":"${effort}"' }
	if format := request.response_format { output += ',"response_format":"${format}"' }
	if choice := request.tool_choice { output += ',"tool_choice":"${choice}"' }
	if request.tools.len > 0 {
		mut tools := []string{cap: request.tools.len}
		for tool in request.tools { tools << tool.to_json() }
		output += ',"tools":[${tools.join(',')}]'
	}
	return output + '}'
}

pub struct Usage implements Copy {
pub:
	prompt_tokens u64
	completion_tokens u64
	total_tokens u64
	prompt_cache_hit_tokens u64
	prompt_cache_miss_tokens u64
}
pub struct Choice implements IClone {
pub:
	index u32
	message RequestMessage
	finish_reason ?string
}
pub struct Response implements IClone {
pub:
	id string
	object string
	created u64
	model string
	choices []Choice
	usage Usage
	reasoning_content ?string
}
pub struct FunctionChunk implements IClone { pub: name ?string arguments ?string }
pub struct ToolCallChunk implements IClone { pub: index u64 id ?string function ?FunctionChunk }
pub struct StreamDelta implements IClone {
pub:
	role ?Role
	content ?string
	tool_calls ?[]ToolCallChunk
	reasoning_content ?string
}
pub struct StreamChoice implements IClone {
pub:
	index u32
	delta StreamDelta
	finish_reason ?string
}
pub struct StreamResponse implements IClone {
pub:
	id string
	object string
	created u64
	model string
	choices []StreamChoice
	usage ?Usage
}

fn required(fields &map[string]core.JsonValue, name string) !core.JsonValue {
	value := (*fields)[name] or { return error('missing ${name}') }
	return value.clone()
}
fn required_text(fields &map[string]core.JsonValue, name string) !string {
	value := required(fields, name)!
	return value.as_string() or { return error('expected string ${name}') }
}
fn required_u64(fields &map[string]core.JsonValue, name string) !u64 {
	value := required(fields, name)!
	return value.as_u64() or { return error('expected unsigned integer ${name}') }
}
fn required_u32(fields &map[string]core.JsonValue, name string) !u32 {
	value := required_u64(fields, name)!
	if value > 0xffffffff { return error('${name} exceeds u32') }
	return u32(value)
}
// V's Result and Option are separate types. Carry the optional value in a
// result payload so invalid JSON is distinguishable from a missing string.
struct OptionalWireText {
	value ?string
}
fn (text OptionalWireText) into_option() ?string { return text.value }
fn optional_text(fields &map[string]core.JsonValue, name string) !OptionalWireText {
	if value := (*fields)[name] {
		if !value.is_null() {
			decoded := value.as_string() or { return error('expected string ${name}') }
			return OptionalWireText{value: decoded}
		}
	}
	return OptionalWireText{}
}
fn default_u64(fields &map[string]core.JsonValue, name string) !u64 {
	if value := (*fields)[name] {
		return value.as_u64() or { return error('expected unsigned integer ${name}') }
	}
	return 0
}
fn decode_part(value &core.JsonValue) !MessagePart {
	fields := value.object()!
	kind := required_text(&fields, 'type')!
	if kind == 'text' { return MessagePart{text: required_text(&fields, 'text')!} }
	if kind != 'image_url' { return error('unknown message part ${kind}') }
	image := required(&fields, 'image_url')!
	data := image.object()!
	return MessagePart{kind: .image, image_url: ImageUrl{url: required_text(&data, 'url')!, detail: optional_text(&data, 'detail')!.into_option()}}
}
fn decode_content(value &core.JsonValue) !MessageContent {
	if text := value.as_string() { return plain_content(text) }
	items := value.array()!
	mut parts := []MessagePart{cap: items.len}
	for item in items { parts << decode_part(&item)! }
	return MessageContent{parts: parts}
}
pub fn decode_message_content(payload &string) !MessageContent {
	value := core.parse_json(payload)!
	return decode_content(&value)
}
fn decode_call(value &core.JsonValue) !ToolCall {
	fields := value.object()!
	if required_text(&fields, 'type')! != 'function' { return error('unknown tool call type') }
	function := required(&fields, 'function')!
	data := function.object()!
	return ToolCall{id: required_text(&fields, 'id')!, content: ToolCallContent{function: FunctionContent{name: required_text(&data, 'name')!, arguments: required_text(&data, 'arguments')!}}}
}
fn decode_message(value &core.JsonValue) !RequestMessage {
	fields := value.object()!
	role := role_from_string(required_text(&fields, 'role')!)!
	match role {
		.assistant {
			mut calls := []ToolCall{}
			if items := fields['tool_calls'] {
				for item in items.array()! { calls << decode_call(&item)! }
			}
			return RequestMessage{role: role, assistant_content: optional_text(&fields, 'content')!.into_option(), tool_calls: calls, reasoning_content: optional_text(&fields, 'reasoning_content')!.into_option()}
		}
		.system { return RequestMessage{role: role, system_content: required_text(&fields, 'content')!} }
		.user, .tool {
			content := required(&fields, 'content')!
			return RequestMessage{role: role, content: decode_content(&content)!, tool_call_id: if role == .tool { required_text(&fields, 'tool_call_id')! } else { '' }}
		}
	}
}
fn decode_usage(value &core.JsonValue) !Usage {
	fields := value.object()!
	return Usage{
		prompt_tokens: required_u64(&fields, 'prompt_tokens')!
		completion_tokens: required_u64(&fields, 'completion_tokens')!
		total_tokens: required_u64(&fields, 'total_tokens')!
		prompt_cache_hit_tokens: default_u64(&fields, 'prompt_cache_hit_tokens')!
		prompt_cache_miss_tokens: default_u64(&fields, 'prompt_cache_miss_tokens')!
	}
}
fn decode_function_chunk(value &core.JsonValue) !FunctionChunk {
	fields := value.object()!
	return FunctionChunk{name: optional_text(&fields, 'name')!.into_option(), arguments: optional_text(&fields, 'arguments')!.into_option()}
}
fn decode_tool_chunk(value &core.JsonValue) !ToolCallChunk {
	fields := value.object()!
	mut function := ?FunctionChunk(none)
	if item := fields['function'] {
		if !item.is_null() { function = decode_function_chunk(&item)! }
	}
	return ToolCallChunk{index: required_u64(&fields, 'index')!, id: optional_text(&fields, 'id')!.into_option(), function: function}
}
fn decode_delta(value &core.JsonValue) !StreamDelta {
	fields := value.object()!
	mut role := ?Role(none)
	if item := fields['role'] {
		if !item.is_null() {
			name := item.as_string() or { return error('expected role string') }
			role = role_from_string(name)!
		}
	}
	mut calls := ?[]ToolCallChunk(none)
	if items := fields['tool_calls'] {
		if !items.is_null() {
			mut chunks := []ToolCallChunk{}
			for item in items.array()! { chunks << decode_tool_chunk(&item)! }
			calls = chunks
		}
	}
	return StreamDelta{role: role, content: optional_text(&fields, 'content')!.into_option(), reasoning_content: optional_text(&fields, 'reasoning_content')!.into_option(), tool_calls: calls}
}

pub fn decode_stream_response(payload &string) !StreamResponse {
	value := core.parse_json(payload)!
	fields := value.object()!
	choices_value := required(&fields, 'choices')!
	mut choices := []StreamChoice{}
	for item in choices_value.array()! {
		entry := item.object()!
		delta := required(&entry, 'delta')!
		choices << StreamChoice{index: required_u32(&entry, 'index')!, delta: decode_delta(&delta)!, finish_reason: optional_text(&entry, 'finish_reason')!.into_option()}
	}
	mut usage := ?Usage(none)
	if item := fields['usage'] { if !item.is_null() { usage = decode_usage(&item)! } }
	return StreamResponse{id: required_text(&fields, 'id')!, object: required_text(&fields, 'object')!, created: required_u64(&fields, 'created')!, model: required_text(&fields, 'model')!, choices: choices, usage: usage}
}

pub fn decode_response(payload &string) !Response {
	value := core.parse_json(payload)!
	fields := value.object()!
	choices_value := required(&fields, 'choices')!
	mut choices := []Choice{}
	for item in choices_value.array()! {
		entry := item.object()!
		message := required(&entry, 'message')!
		choices << Choice{index: required_u32(&entry, 'index')!, message: decode_message(&message)!, finish_reason: optional_text(&entry, 'finish_reason')!.into_option()}
	}
	usage := required(&fields, 'usage')!
	return Response{id: required_text(&fields, 'id')!, object: required_text(&fields, 'object')!, created: required_u64(&fields, 'created')!, model: required_text(&fields, 'model')!, choices: choices, usage: decode_usage(&usage)!, reasoning_content: optional_text(&fields, 'reasoning_content')!.into_option()}
}
