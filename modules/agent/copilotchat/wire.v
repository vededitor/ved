// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import json2

pub enum Role {
	user
	assistant
	system
}

pub enum ToolChoice {
	auto
	required
	none
}

pub enum PartKind {
	text
	image
}

pub struct ImageUrl implements IClone {
pub:
	url string
}

pub struct ChatMessagePart implements IClone {
pub:
	kind      PartKind
	text      string
	image_url ImageUrl
}

pub struct ChatMessageContent implements IClone {
pub:
	multipart bool
	plain     string
	parts     []ChatMessagePart
}

pub fn empty_content() ChatMessageContent { return ChatMessageContent{ multipart: true } }

struct ContentParts implements Owned {
mut:
	parts []ChatMessagePart
}

pub fn content_from_parts(parts []ChatMessagePart) ChatMessageContent {
	mut owned := ContentParts{ parts: parts }
	if owned.parts.len == 1 && owned.parts[0].kind == .text {
		part := owned.parts.pop()
		return ChatMessageContent{ plain: part.text }
	}
	return ChatMessageContent{ multipart: true, parts: owned.parts }
}

pub fn content_from_string(text string) ChatMessageContent {
	return ChatMessageContent{ plain: text }
}

pub enum MessageRole {
	assistant
	user
	system
	tool
}

pub struct ChatMessage implements IClone {
pub:
	role             MessageRole
	content          ChatMessageContent
	tool_calls       []ToolCall
	reasoning_opaque ?string
	reasoning_text   ?string
	tool_call_id     string
}

pub struct Function implements IClone {
pub:
	name        string
	description string
	parameters  chatcompletion.JsonValue
}

pub struct Tool implements IClone {
pub:
	function Function
}

pub struct FunctionContent implements IClone {
pub:
	name              string
	arguments         string
	thought_signature ?string
}

pub struct ToolCall implements IClone {
pub:
	id       string
	function FunctionContent
}

pub struct Request implements Owned {
pub:
	n               u64
	stream          bool
	temperature     f32
	model           string
	messages        []ChatMessage
	max_tokens      ?u64
	tools           []Tool
	tool_choice     ?ToolChoice
	thinking_budget ?u32
}

pub struct Usage implements Copy {
pub:
	completion_tokens u64
	prompt_tokens     u64
	total_tokens      u64
}

pub struct FunctionChunk implements IClone {
pub:
	name              ?string
	arguments         ?string
	thought_signature ?string
}

pub struct ToolCallChunk implements IClone {
pub:
	index    ?u64
	id       ?string
	function []FunctionChunk
}

pub struct ResponseDelta implements IClone {
pub:
	content          ?string
	role             ?Role
	tool_calls       []ToolCallChunk
	reasoning_opaque ?string
	reasoning_text   ?string
}

pub struct ResponseChoice implements IClone {
pub:
	index         ?u64
	finish_reason ?string
	delta         []ResponseDelta
	message       []ResponseDelta
}

pub struct ResponseEvent implements IClone {
pub:
	choices []ResponseChoice
	id      string
	usage   ?Usage
}

pub fn (content &ChatMessageContent) to_json() string {
	if !content.multipart { return quoted(&content.plain) }
	mut parts := []string{}
	for part in content.parts {
		if part.kind == .text {
			parts << '{"type":"text","text":' + quoted(&part.text) + '}'
		} else {
			parts << '{"type":"image_url","image_url":{"url":' + quoted(&part.image_url.url) + '}}'
		}
	}
	return '[' + parts.join(',') + ']'
}

pub fn (call &ToolCall) to_json() string {
	mut fields := {
		'name':      quoted(&call.function.name)
		'arguments': quoted(&call.function.arguments)
	}
	if signature := call.function.thought_signature {
		fields['thought_signature'] = quoted(&signature)
	}
	return '{"id":' + quoted(&call.id) + ',"type":"function","function":' + object_json(&fields) + '}'
}

pub fn (message &ChatMessage) to_json() string {
	mut fields := {
		'role':    json2.encode(message.role.str())
		'content': message.content.to_json()
	}
	if message.role == .system { fields['content'] = quoted(&message.content.plain) }
	if message.role == .assistant {
		if message.tool_calls.len > 0 {
			mut calls := []string{}
			for call in message.tool_calls { calls << call.to_json() }
			fields['tool_calls'] = '[' + calls.join(',') + ']'
		}
		if opaque := message.reasoning_opaque { fields['reasoning_opaque'] = quoted(&opaque) }
		if text := message.reasoning_text { fields['reasoning_text'] = quoted(&text) }
	} else if message.role == .tool {
		fields['tool_call_id'] = quoted(&message.tool_call_id)
	}
	return object_json(&fields)
}

pub fn (request &Request) to_json() string {
	mut messages := []string{}
	for message in request.messages { messages << message.to_json() }
	mut fields := {
		'n':           request.n.str()
		'stream':      request.stream.str()
		'temperature': json2.encode(request.temperature)
		'model':       quoted(&request.model)
		'messages':    '[' + messages.join(',') + ']'
	}
	if tokens := request.max_tokens { fields['max_tokens'] = tokens.str() }
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in request.tools {
			tools << '{"type":"function","function":{"name":' + quoted(&tool.function.name) + ',"description":' + quoted(&tool.function.description) + ',"parameters":' + tool.function.parameters.text + '}}'
		}
		fields['tools'] = '[' + tools.join(',') + ']'
	}
	if choice := request.tool_choice { fields['tool_choice'] = json2.encode(choice.str()) }
	if budget := request.thinking_budget { fields['thinking_budget'] = budget.str() }
	return object_json(&fields)
}

fn decode_delta(value &chatcompletion.JsonValue) !ResponseDelta {
	fields := value.object()!
	mut role := ?Role(none)
	value_role := optional_text(&fields, 'role')!
	if value_role.present {
		role = match value_role.text {
			'user' { Role.user }
			'assistant' { Role.assistant }
			'system' { Role.system }
			else { return error('unknown response role') }
		}
	}
	mut calls := []ToolCallChunk{}
	for raw in array_field(&fields, 'tool_calls', true)! {
		fs := raw.object()!
		mut function := []FunctionChunk{}
		if f := field(&fs, 'function') {
			if !f.is_null() {
				ff := f.object()!
				function << FunctionChunk{ name: (optional_string_value(&ff, 'name')!).value, arguments: (optional_string_value(&ff, 'arguments')!).value, thought_signature: (optional_string_value(&ff, 'thought_signature')!).value }
			}
		}
		calls << ToolCallChunk{ index: (optional_unsigned(&fs, 'index')!).value, id: (optional_string_value(&fs, 'id')!).value, function: function }
	}
	return ResponseDelta{ content: (optional_string_value(&fields, 'content')!).value, role: role, tool_calls: calls, reasoning_opaque: (optional_string_value(&fields, 'reasoning_opaque')!).value, reasoning_text: (optional_string_value(&fields, 'reasoning_text')!).value }
}

pub fn deserialize_response(text &string) !ResponseEvent {
	value := chatcompletion.parse_json(text)!
	fields := value.object()!
	mut choices := []ResponseChoice{}
	for choice in array_field(&fields, 'choices', false)! {
		fs := choice.object()!
		mut delta := []ResponseDelta{}
		mut message := []ResponseDelta{}
		if raw := field(&fs, 'delta') {
			if !raw.is_null() { delta << decode_delta(&raw)! }
		}
		if raw := field(&fs, 'message') {
			if !raw.is_null() { message << decode_delta(&raw)! }
		}
		choices << ResponseChoice{ index: (optional_unsigned(&fs, 'index')!).value, finish_reason: (optional_string_value(&fs, 'finish_reason')!).value, delta: delta, message: message }
	}
	mut usage := ?Usage(none)
	if raw := field(&fields, 'usage') {
		if !raw.is_null() {
			fs := raw.object()!
			usage = Usage{ completion_tokens: unsigned(&fs, 'completion_tokens', false)!, prompt_tokens: unsigned(&fs, 'prompt_tokens', false)!, total_tokens: unsigned(&fs, 'total_tokens', false)! }
		}
	}
	return ResponseEvent{ choices: choices, id: text_field(&fields, 'id')!, usage: usage }
}
