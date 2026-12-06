// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/mistral/src/mistral.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module mistralclient

import json2

pub const mistral_api_url = 'https://api.mistral.ai/v1'
pub enum Role { user assistant system tool }
pub fn role_from_string(value string) !Role {
	return match value { 'user' { Role.user } 'assistant' { Role.assistant } 'system' { Role.system } 'tool' { Role.tool } else { return error("invalid role '${value}'") } }
}
pub fn role_to_string(role Role) string { return role.str() }
pub enum ModelKind { codestral_latest mistral_large_latest mistral_medium_latest mistral_small_latest ministral3b_latest ministral8b_latest ministral14b_latest zai_glm_latest custom }
pub struct Model implements Owned, IClone {
pub:
	kind ModelKind
	name string
	/// The name displayed in the UI, such as in the agent panel model dropdown menu.
	custom_display_name ?string
	max_tokens u64
	custom_max_output_tokens ?u64
	max_completion_tokens ?u64
	custom_supports_tools ?bool
	custom_supports_images ?bool
	custom_supports_thinking ?bool
}
pub fn default_fast() Model { return Model{kind: .mistral_small_latest} }
pub fn from_id(id &string) !Model {
	kind := match *id {
		'codestral-latest' { ModelKind.codestral_latest }
		'mistral-large-latest' { ModelKind.mistral_large_latest }
		'mistral-medium-latest' { ModelKind.mistral_medium_latest }
		'mistral-small-latest' { ModelKind.mistral_small_latest }
		'ministral-3b-latest' { ModelKind.ministral3b_latest }
		'ministral-8b-latest' { ModelKind.ministral8b_latest }
		'ministral-14b-latest' { ModelKind.ministral14b_latest }
		'zai-glm-latest' { ModelKind.zai_glm_latest }
		else { return error("invalid model id '${*id}'") }
	}
	return Model{kind: kind}
}
pub fn (model &Model) id() string {
	return match model.kind {
		.codestral_latest { 'codestral-latest' }
		.mistral_large_latest { 'mistral-large-latest' }
		.mistral_medium_latest { 'mistral-medium-latest' }
		.mistral_small_latest { 'mistral-small-latest' }
		.ministral3b_latest { 'ministral-3b-latest' }
		.ministral8b_latest { 'ministral-8b-latest' }
		.ministral14b_latest { 'ministral-14b-latest' }
		.zai_glm_latest { 'zai-glm-latest' }
		.custom { model.name.clone() }
	}
}
pub fn (model &Model) display_name() string { if model.kind == .custom { if name := model.custom_display_name { return name.clone() } }; return model.id() }
pub fn (model &Model) max_token_count() u64 { return match model.kind { .codestral_latest { 128000 } .zai_glm_latest { 1048576 } .custom { model.max_tokens } else { 256000 } } }
pub fn (model &Model) max_output_tokens() ?u64 { return if model.kind == .custom { model.custom_max_output_tokens } else { none } }
pub fn (model &Model) supports_tools() bool { return if model.kind == .custom { model.custom_supports_tools or { false } } else { true } }
pub fn (model &Model) supports_images() bool { return match model.kind { .codestral_latest, .zai_glm_latest { false } .custom { model.custom_supports_images or { false } } else { true } } }
pub fn (model &Model) supports_thinking() bool { return match model.kind { .mistral_medium_latest, .mistral_small_latest, .zai_glm_latest { true } .custom { model.custom_supports_thinking or { false } } else { false } } }
/// Whether thinking can be turned off. Z.ai GLM models always think and
/// reject `reasoning_effort: "none"`.
pub fn (model &Model) supports_disabling_thinking() bool { return model.kind != .zai_glm_latest }
pub fn all_models() []Model { return [Model{}, Model{kind: .mistral_large_latest}, Model{kind: .mistral_medium_latest}, Model{kind: .mistral_small_latest}, Model{kind: .ministral3b_latest}, Model{kind: .ministral8b_latest}, Model{kind: .ministral14b_latest}, Model{kind: .zai_glm_latest}, Model{kind: .custom}] }

pub enum ReasoningEffort { none high }
pub struct StreamOptions implements Owned { pub: stream_tool_calls ?bool }
pub enum ResponseFormatKind { text json_object }
pub struct ResponseFormat implements Owned { pub: kind ResponseFormatKind }
pub struct FunctionDefinition implements Owned { pub: name string @[required] description ?string parameters ?json2.Any }
pub struct ToolDefinition implements Owned { pub: function FunctionDefinition }
pub enum ToolChoiceKind { auto required none any function }
pub struct ToolChoice implements Owned { pub: kind ToolChoiceKind function ?ToolDefinition }
pub enum ContentKind { plain multipart }
pub struct MessageContent implements Owned, IClone { pub mut: kind ContentKind text string parts []MessagePart }
pub enum PartKind { text image_url thinking }
pub struct MessagePart implements Owned, IClone { pub: kind PartKind text string image_url string thinking []ThinkingPart }
pub struct ThinkingPart implements Owned, IClone { pub: text string }
pub fn empty() MessageContent { return MessageContent{} }
pub fn (mut content MessageContent) push_part(part MessagePart) {
	if content.kind == .plain {
		if part.kind == .text { content.text += part.text; return }
		mut parts := []MessagePart{}
		if content.text.len > 0 { parts << MessagePart{text: content.text.clone()} }
		parts << part
		content.kind = .multipart
		content.parts = parts
		content.text = ''
	} else { content.parts << part }
}
pub struct FunctionContent implements Owned { pub: name string @[required] arguments string @[required] }
pub struct ToolCallContent implements Owned { pub: function FunctionContent }
pub struct ToolCall implements Owned { pub: id string content ToolCallContent }
pub struct RequestMessage implements Owned { pub: role Role content ?MessageContent tool_calls []ToolCall tool_content string tool_call_id string }
pub struct Request implements Owned {
pub:
	model string
	messages []RequestMessage
	stream bool
	stream_options ?StreamOptions
	max_tokens ?u64
	temperature ?f32
	response_format ?ResponseFormat
	tool_choice ?ToolChoice
	parallel_tool_calls ?bool
	tools []ToolDefinition
	reasoning_effort ?ReasoningEffort
}
pub struct Usage implements Owned { pub: prompt_tokens u64 @[required] completion_tokens u64 @[required] total_tokens u64 @[required] }
pub struct FunctionChunk implements Owned, IClone { pub: name ?string @[json_null] arguments ?string @[json_null] }
pub struct ToolCallChunk implements Owned, IClone { pub: index uint @[required] id ?string @[json_null] function ?FunctionChunk @[json_null] }
pub struct MessageContentDelta implements Owned, IClone { pub: kind ContentKind text string parts []MessagePart }
pub struct StreamDelta implements Owned, IClone { pub: role ?Role content ?MessageContentDelta tool_calls ?[]ToolCallChunk }
pub struct StreamChoice implements Owned { pub: index u32 delta StreamDelta finish_reason ?string }
pub struct StreamResponse implements Owned { pub: id string object string created u64 model string choices []StreamChoice usage ?Usage }

fn part_value(part &MessagePart) json2.Any {
	return match part.kind {
		.text { json2.Any({'type': json2.Any('text'), 'text': json2.Any(part.text.clone())}) }
		.image_url { json2.Any({'type': json2.Any('image_url'), 'image_url': json2.Any(part.image_url.clone())}) }
		.thinking {
			mut thoughts := []json2.Any{}
			for thought in part.thinking { thoughts << json2.Any({'type': json2.Any('text'), 'text': json2.Any(thought.text.clone())}) }
			json2.Any({'type': json2.Any('thinking'), 'thinking': json2.Any(thoughts)})
		}
	}
}
fn content_value(content &MessageContent) json2.Any {
	if content.kind == .plain { return content.text.clone() }
	mut parts := []json2.Any{}
	for part in content.parts { parts << part_value(&part) }
	return parts
}
fn definition_value(tool &ToolDefinition) json2.Any {
	mut function := map[string]json2.Any{}
	function['name'] = tool.function.name.clone()
	function['description'] = if value := tool.function.description { json2.Any(value.clone()) } else { json2.Any(json2.Null{}) }
	function['parameters'] = if value := tool.function.parameters { json2.decode[json2.Any](json2.encode(value)) or { json2.Any(json2.Null{}) } } else { json2.Any(json2.Null{}) }
	return json2.Any({'type': json2.Any('function'), 'function': json2.Any(function)})
}
pub fn encode_request(request &Request) !string {
	mut object := map[string]json2.Any{}
	object['model'] = request.model.clone()
	object['stream'] = request.stream
	mut messages := []json2.Any{}
	for message in request.messages {
		mut fields := map[string]json2.Any{}
		fields['role'] = message.role.str()
		if message.role == .tool { fields['content'] = message.tool_content.clone(); fields['tool_call_id'] = message.tool_call_id.clone() } else {
			if content := message.content { fields['content'] = content_value(&content) } else if message.role != .assistant { return error('user/system message requires content') }
			if message.role == .assistant && message.tool_calls.len > 0 {
				mut calls := []json2.Any{}
				for call in message.tool_calls { calls << json2.Any({'id': json2.Any(call.id.clone()), 'type': json2.Any('function'), 'function': json2.Any({'name': json2.Any(call.content.function.name.clone()), 'arguments': json2.Any(call.content.function.arguments.clone())})}) }
				fields['tool_calls'] = calls
			}
		}
		messages << json2.Any(fields)
	}
	object['messages'] = messages
	if options := request.stream_options { mut fields := map[string]json2.Any{}; if value := options.stream_tool_calls { fields['stream_tool_calls'] = value }; object['stream_options'] = fields }
	if value := request.max_tokens { object['max_tokens'] = value }
	if value := request.temperature { object['temperature'] = value }
	if value := request.response_format { object['response_format'] = value.kind.str() }
	if choice := request.tool_choice {
		if choice.kind == .function { tool := choice.function or { return error('function tool choice requires definition') }; object['tool_choice'] = definition_value(&tool) } else { object['tool_choice'] = choice.kind.str() }
	}
	if value := request.parallel_tool_calls { object['parallel_tool_calls'] = value }
	if request.tools.len > 0 { mut tools := []json2.Any{}; for tool in request.tools { tools << definition_value(&tool) }; object['tools'] = tools }
	if value := request.reasoning_effort { object['reasoning_effort'] = value.str() }
	return json2.encode(object)
}

struct WirePart { kind string @[json: 'type'; required] text ?string image_url ?string thinking ?[]WirePart }
fn decode_part(text &string) !MessagePart {
	part := json2.decode[WirePart](*text)!
	match part.kind {
		'text' { return MessagePart{text: part.text or { return error('text part requires text') }} }
		'image_url' { return MessagePart{kind: .image_url, image_url: part.image_url or { return error('image_url part requires image_url') }} }
		'thinking' {
			wire_thoughts := part.thinking or { return error('thinking part requires thinking') }
			mut thoughts := []ThinkingPart{}
			for thought in wire_thoughts { if thought.kind != 'text' { return error('invalid thinking part type') }; thoughts << ThinkingPart{text: thought.text or { return error('thinking text missing') }} }
			return MessagePart{kind: .thinking, thinking: thoughts}
		}
		else { return error('invalid message part type ${part.kind}') }
	}
}
fn decode_content(value &json2.Any) !MessageContent {
	if value is string { return MessageContent{text: value.clone()} }
	if value is []json2.Any {
		mut parts := []MessagePart{}
		for item in value { encoded := json2.encode(item); parts << decode_part(&encoded)! }
		return MessageContent{kind: .multipart, parts: parts}
	}
	return error('message content must be text or parts')
}
struct WireDelta { role ?string content ?json2.Any tool_calls ?[]ToolCallChunk }
struct WireChoice { index u32 @[required] delta WireDelta @[required] finish_reason ?string }
struct WireResponse { id string @[required] object string created u64 @[required] model string @[required] choices []WireChoice @[required] usage ?Usage }
pub fn decode_response(text &string) !StreamResponse {
	wire := json2.decode[WireResponse](*text)!
	mut choices := []StreamChoice{}
	for choice in wire.choices {
		role := if wire_role := choice.delta.role { ?Role(role_from_string(wire_role.clone())!) } else { ?Role(none) }
		mut content := ?MessageContentDelta(none)
		if value := choice.delta.content { decoded := decode_content(&value)!; content = MessageContentDelta{kind: decoded.kind, text: decoded.text.clone(), parts: decoded.parts.clone()} }
		choices << StreamChoice{index: choice.index, finish_reason: if reason := choice.finish_reason { reason.clone() } else { none }, delta: StreamDelta{role: role, content: content, tool_calls: if chunks := choice.delta.tool_calls { chunks.clone() } else { none }}}
	}
	return StreamResponse{id: wire.id.clone(), object: wire.object.clone(), created: wire.created, model: wire.model.clone(), choices: choices, usage: wire.usage}
}
