// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/open_router/src/open_router.rs.
module openrouterclient

import json2
import modules.llm.providers.openaiclient

pub const open_router_api_url = 'https://openrouter.ai/api/v1'
pub const open_router_app_title = 'Zed'
pub type ReasoningEffort = openaiclient.ReasoningEffort
pub type ToolDefinition = openaiclient.ToolDefinition
pub type FunctionDefinition = openaiclient.FunctionDefinition
pub type ToolCall = openaiclient.ToolCall
pub type FunctionContent = openaiclient.FunctionContent
pub type ResponseStreamEvent = openaiclient.ResponseStreamEvent
pub type Usage = openaiclient.Usage
pub type PromptTokensDetails = openaiclient.PromptTokensDetails
pub type ChoiceDelta = openaiclient.ChoiceDelta
pub type ResponseMessageDelta = openaiclient.ResponseMessageDelta
pub type ToolCallChunk = openaiclient.ToolCallChunk
pub type FunctionChunk = openaiclient.FunctionChunk

pub enum Role { user assistant system tool }
pub fn role_from_string(value string) !Role {
	return match value { 'user' { Role.user } 'assistant' { Role.assistant } 'system' { Role.system } 'tool' { Role.tool } else { return error("invalid role '${value}'") } }
}
pub fn (role Role) to_string() string { return role.str() }
pub enum ModelMode { default_ adaptive thinking }
pub enum DataCollection { allow deny }
// Provider routing is a settings-owned JSON contract. A validated JSON value
// preserves fields unknown to this port; it is never silently discarded.
pub type Provider = openaiclient.JsonValue
pub struct Model implements IClone {
pub:
	name string
	display_name_value ?string
	max_tokens u64 = 2000000
	supports_tools ?bool
	supports_images ?bool
	mode ModelMode
	supported_efforts []ReasoningEffort
	default_effort ?ReasoningEffort
	supports_max_tokens bool
	mandatory_reasoning bool
	provider ?Provider
}
pub struct ModelOptions {
pub:
	display_name ?string
	max_tokens ?u64
	supports_tools ?bool
	supports_images ?bool
	mode ?ModelMode
	supported_efforts ?[]ReasoningEffort
	default_effort ?ReasoningEffort
	supports_max_tokens bool
	provider ?Provider
}
pub fn default_model() Model {
	return new_model('openrouter/auto', ModelOptions{ display_name: 'Auto Router', max_tokens: 2000000, supports_tools: true, supports_images: false })
}
pub fn new_model(name string, options ModelOptions) Model {
	return Model{ name: name, display_name_value: options.display_name, max_tokens: options.max_tokens or { u64(2000000) }, supports_tools: options.supports_tools, supports_images: options.supports_images, mode: options.mode or { ModelMode.default_ }, supported_efforts: options.supported_efforts or { []ReasoningEffort{} }, default_effort: options.default_effort, supports_max_tokens: options.supports_max_tokens, provider: options.provider }
}
pub fn (model &'a Model) id['a]() &'a string { return &model.name }
pub fn (model &Model) display_name() string { return if name := model.display_name_value { name.clone() } else { model.name.clone() } }
pub fn (model &Model) max_token_count() u64 { return model.max_tokens }
pub fn (model &Model) max_output_tokens() ?u64 { return none }
pub fn (model &Model) supports_tool_calls() bool { return model.supports_tools or { false } }
pub fn (model &Model) supports_parallel_tool_calls() bool { return true }

pub enum CacheControlType { ephemeral }
pub enum CacheTtl { five_minutes one_hour }
pub struct CacheControl {
pub:
	cache_type CacheControlType
	ttl ?CacheTtl
}
pub enum PartKind { text image }
pub struct MessagePart implements IClone {
pub:
	kind PartKind
	text string
	cache_control ?CacheControl
	image_url string
}
pub struct MessageContent {
pub mut:
	multipart bool
	text string
	parts []MessagePart
}
pub fn empty_content() MessageContent { return MessageContent{} }
pub fn content_from_string(text string) MessageContent { return MessageContent{ text: text } }
pub fn content_from_str(text &string) MessageContent { return content_from_string(text.clone()) }
pub fn content_from_parts(parts []MessagePart) MessageContent {
	if parts.len == 1 && parts[0].kind == .text && parts[0].cache_control == none { return content_from_string(parts[0].text.clone()) }
	return MessageContent{ multipart: true, parts: parts }
}
pub fn (mut content MessageContent) push_part(part MessagePart) {
	if !content.multipart {
		if content.text.len > 0 { content.parts << MessagePart{ text: content.text.clone() } }
		content.text = ''
		content.multipart = true
	}
	content.parts << part
}
pub struct RequestMessage {
pub:
	role Role
	content ?MessageContent
	tool_calls []ToolCall
	reasoning_details ?openaiclient.SharedJson
	tool_call_id string
}
pub struct Reasoning {
pub:
	effort ?ReasoningEffort
	max_tokens ?u32
	exclude ?bool
	enabled ?bool
}
pub enum ToolChoiceKind { auto required none other }
pub struct ToolChoice {
pub:
	kind ToolChoiceKind
	other ToolDefinition
}
pub struct RequestUsage {
pub:
	include bool
}
pub struct Request {
pub:
	model string
	messages []RequestMessage
	stream bool
	session_id ?string
	max_tokens ?u64
	stop []string
	temperature f32
	tool_choice ?ToolChoice
	parallel_tool_calls ?bool
	tools []ToolDefinition
	reasoning ?Reasoning
	usage RequestUsage
	provider ?Provider
}
pub struct Choice {
pub:
	index u32
	message RequestMessage
	finish_reason ?string
}
pub struct Response {
pub:
	id string
	object string
	created u64
	model string
	choices []Choice
	usage Usage
}
pub fn (control &CacheControl) to_json() string {
	mut fields := ['"type":"ephemeral"']
	if ttl := control.ttl { fields << '"ttl":' + json2.encode(if ttl == .five_minutes { '5m' } else { '1h' }) }
	return '{' + fields.join(',') + '}'
}
pub fn (part &MessagePart) to_json() string {
	if part.kind == .image { return '{"type":"image_url","image_url":' + json2.encode(part.image_url) + '}' }
	mut fields := ['"type":"text"', '"text":' + json2.encode(part.text)]
	if control := part.cache_control { fields << '"cache_control":' + control.to_json() }
	return '{' + fields.join(',') + '}'
}
pub fn (content &MessageContent) to_json() string {
	if !content.multipart { return json2.encode(content.text) }
	mut parts := []string{}
	for part in content.parts { parts << part.to_json() }
	return '[' + parts.join(',') + ']'
}
pub fn (message &RequestMessage) to_json() !string {
	mut fields := ['"role":' + json2.encode(message.role.str())]
	if content := message.content { fields << '"content":' + content.to_json() } else if message.role == .assistant { fields << '"content":null' } else { return error('non-assistant messages require content') }
	if message.role == .assistant {
		if message.tool_calls.len > 0 {
			mut calls := []string{}
			for call in message.tool_calls { calls << call.to_json() }
			fields << '"tool_calls":[' + calls.join(',') + ']'
		}
		if details := message.reasoning_details { fields << '"reasoning_details":' + details.to_json() }
	}
	if message.role == .tool { fields << '"tool_call_id":' + json2.encode(message.tool_call_id) }
	return '{' + fields.join(',') + '}'
}
pub fn (choice &ToolChoice) to_json() string {
	return if choice.kind == .other { choice.other.to_json() } else { json2.encode(choice.kind.str()) }
}
pub fn (reasoning &Reasoning) to_json() string {
	mut fields := []string{}
	if effort := reasoning.effort { fields << '"effort":' + json2.encode(effort.str()) }
	if count := reasoning.max_tokens { fields << '"max_tokens":${count}' }
	if exclude := reasoning.exclude { fields << '"exclude":${exclude}' }
	if enabled := reasoning.enabled { fields << '"enabled":${enabled}' }
	return '{' + fields.join(',') + '}'
}
pub fn (request &Request) encode_json() !string {
	mut messages := []string{}
	for message in request.messages { messages << message.to_json()! }
	mut fields := ['"model":' + json2.encode(request.model), '"messages":[' + messages.join(',') + ']', '"stream":${request.stream}', '"temperature":${request.temperature}', '"usage":{"include":${request.usage.include}}']
	if value := request.session_id { fields << '"session_id":' + json2.encode(value) }
	if value := request.max_tokens { fields << '"max_tokens":${value}' }
	if request.stop.len > 0 { fields << '"stop":' + json2.encode(request.stop) }
	if value := request.tool_choice { fields << '"tool_choice":' + value.to_json() }
	if value := request.parallel_tool_calls { fields << '"parallel_tool_calls":${value}' }
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in request.tools { tools << tool.to_json() }
		fields << '"tools":[' + tools.join(',') + ']'
	}
	if reasoning := request.reasoning { fields << '"reasoning":' + reasoning.to_json() }
	if provider := request.provider { fields << '"provider":' + provider.to_json() } else { fields << '"provider":null' }
	return '{' + fields.join(',') + '}'
}
