// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/llama_cpp/src/llama_cpp.rs.
module llamacppclient

import math
import json2
import modules.llm.providers.openaiclient

pub const llama_cpp_api_url = 'http://localhost:8080'
pub const default_context_length = u64(4096)
pub type ToolDefinition = openaiclient.ToolDefinition
pub type FunctionDefinition = openaiclient.FunctionDefinition
pub type ToolCall = openaiclient.ToolCall
pub type FunctionContent = openaiclient.FunctionContent
pub type Usage = openaiclient.Usage
pub type ResponseStreamEvent = openaiclient.ResponseStreamEvent
pub type ResponseStreamError = openaiclient.ResponseStreamError
pub type ResponseMessageDelta = openaiclient.ResponseMessageDelta
pub type ChoiceDelta = openaiclient.ChoiceDelta
pub type ToolCallChunk = openaiclient.ToolCallChunk
pub type FunctionChunk = openaiclient.FunctionChunk
pub struct Model implements IClone {
pub:
	name string
	display_name_value ?string
	max_tokens u64 = default_context_length
	supports_tools bool
	supports_images bool
	supports_thinking bool
}
pub fn new_model(name string, display_name ?string, max_tokens ?u64, supports_tools bool, supports_images bool, supports_thinking bool) Model {
	return Model{ name: name, display_name_value: display_name, max_tokens: max_tokens or { default_context_length }, supports_tools: supports_tools, supports_images: supports_images, supports_thinking: supports_thinking }
}
pub fn (model &Model) display_name() string { return if name := model.display_name_value { name.clone() } else { model.name.clone() } }
pub enum ToolChoice { auto required none }
pub enum Role { assistant user system tool }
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
pub struct MessageContent {
pub mut:
	multipart bool = true
	text string
	parts []MessagePart
}
pub fn content_from_parts(parts []MessagePart) MessageContent {
	if parts.len == 1 && parts[0].kind == .text { return MessageContent{ multipart: false, text: parts[0].text.clone() } }
	return MessageContent{ parts: parts }
}
pub fn (mut content MessageContent) push_part(part MessagePart) {
	if !content.multipart {
		content.parts = [MessagePart{ text: content.text.clone() }, part]
		content.text = ''
		content.multipart = true
	} else if content.parts.len == 0 && part.kind == .text {
		content.multipart = false
		content.text = part.text.clone()
	} else { content.parts << part }
}
pub struct ChatMessage {
pub:
	role Role
	content ?MessageContent
	reasoning_content ?string
	tool_calls []ToolCall
	tool_call_id string
}
pub struct StreamOptions {
pub:
	include_usage bool
}
pub struct ChatCompletionRequest {
pub:
	model string
	messages []ChatMessage
	stream bool
	max_tokens ?i32
	stop ?[]string
	temperature ?f32
	tools []ToolDefinition
	tool_choice ?ToolChoice
	stream_options ?StreamOptions
}
pub fn (part &MessagePart) to_json() string {
	if part.kind == .text { return '{"type":"text","text":' + json2.encode(part.text) + '}' }
	mut fields := ['"url":' + json2.encode(part.image_url.url)]
	if detail := part.image_url.detail { fields << '"detail":' + json2.encode(detail) }
	return '{"type":"image_url","image_url":{' + fields.join(',') + '}}'
}
pub fn (content &MessageContent) to_json() string {
	if !content.multipart { return json2.encode(content.text) }
	mut parts := []string{}
	for part in content.parts { parts << part.to_json() }
	return '[' + parts.join(',') + ']'
}
pub fn (message &ChatMessage) to_json() !string {
	mut fields := ['"role":' + json2.encode(message.role.str())]
	if content := message.content { fields << '"content":' + content.to_json() } else if message.role == .assistant { fields << '"content":null' } else { return error('non-assistant messages require content') }
	if message.role == .assistant {
		if reasoning := message.reasoning_content { fields << '"reasoning_content":' + json2.encode(reasoning) }
		if message.tool_calls.len > 0 {
			mut calls := []string{}
			for call in message.tool_calls { calls << call.to_json() }
			fields << '"tool_calls":[' + calls.join(',') + ']'
		}
	}
	if message.role == .tool { fields << '"tool_call_id":' + json2.encode(message.tool_call_id) }
	return '{' + fields.join(',') + '}'
}
pub fn (request &ChatCompletionRequest) encode_json() !string {
	mut messages := []string{}
	for message in request.messages { messages << message.to_json()! }
	mut fields := ['"model":' + json2.encode(request.model), '"messages":[' + messages.join(',') + ']', '"stream":${request.stream}']
	if value := request.max_tokens { fields << '"max_tokens":${value}' }
	if value := request.stop { fields << '"stop":' + json2.encode(value) }
	if value := request.temperature { fields << '"temperature":${value}' }
	if value := request.tool_choice { fields << '"tool_choice":' + json2.encode(value.str()) }
	if value := request.stream_options { fields << '"stream_options":{"include_usage":${value.include_usage}}' }
	if request.tools.len > 0 {
		mut tools := []string{}
		for tool in request.tools { tools << tool.to_json() }
		fields << '"tools":[' + tools.join(',') + ']'
	}
	return '{' + fields.join(',') + '}'
}
pub struct ModelMeta implements IClone { pub: n_ctx ?u64 n_ctx_train ?u64 }
pub struct Architecture implements IClone { pub: input_modalities []string }
pub struct ModelStatus implements IClone { pub: value string }
pub struct ModelEntry implements IClone {
pub:
	id string
	meta ?ModelMeta
	architecture ?Architecture
	status ?ModelStatus
}
pub struct ListModelsResponse { pub: data []ModelEntry }
pub fn (entry &ModelEntry) is_router_entry() bool { return entry.status != none }
pub fn (entry &ModelEntry) is_loaded() bool { return if status := entry.status { status.value == 'loaded' } else { false } }
pub fn (entry &ModelEntry) is_loading() bool { return if status := entry.status { status.value == 'loading' } else { false } }
pub fn (entry &ModelEntry) supports_images_hint() bool { return if architecture := entry.architecture { 'image' in architecture.input_modalities } else { false } }
pub struct GenerationSettings implements IClone { pub: n_ctx ?u64 }
pub struct Modalities implements IClone { pub: vision bool }
pub struct ChatTemplateCaps implements IClone {
pub:
	supports_tool_calls bool
	supports_tools bool
	supports_preserve_reasoning bool
}
pub struct Props implements IClone {
pub:
	default_generation_settings ?GenerationSettings
	modalities ?Modalities
	chat_template_caps ?ChatTemplateCaps
}
pub fn (props &Props) context_length() ?u64 {
	if settings := props.default_generation_settings { if count := settings.n_ctx { if count > 0 { return count } } }
	return none
}
pub fn (props &Props) supports_images() bool { return if modalities := props.modalities { modalities.vision } else { false } }
pub fn (props &Props) supports_tools() bool { return if caps := props.chat_template_caps { caps.supports_tool_calls || caps.supports_tools } else { false } }
pub fn (props &Props) supports_thinking() bool { return if caps := props.chat_template_caps { caps.supports_preserve_reasoning } else { false } }
pub struct LoadProgress implements IClone {
pub:
	stages []string
	current string
	value f32
}
pub fn (progress &LoadProgress) stage_label() string {
	return match progress.current { 'text_model' { 'Loading weights' } 'spec_model' { 'Loading draft' } 'mmproj_model' { 'Loading projector' } else { 'Loading' } }
}
pub fn (progress &LoadProgress) progress_label() string {
	fraction := math.round(f64(progress.value * 100.0))
	percent := if math.is_nan(fraction) || fraction <= 0 { u32(0) } else if fraction >= f64(u32(0xffffffff)) { u32(0xffffffff) } else { u32(fraction) }
	return '${progress.stage_label()} ${percent}%'
}
pub struct ModelEventData implements IClone {
pub:
	status ?string
	exit_code ?i32
	progress ?LoadProgress
}
pub struct ModelEvent implements IClone {
pub:
	model string
	event string
	data ?ModelEventData
}
pub fn (event &ModelEvent) changes_model_state() bool {
	if event.event in ['models_reload', 'model_remove'] { return true }
	if data := event.data { if status := data.status { return status in ['loaded', 'unloaded'] } }
	return false
}
pub fn (event &ModelEvent) load_failure() ?i32 {
	if data := event.data { if status := data.status { if status == 'unloaded' { if code := data.exit_code { if code != 0 { return code } } } } }
	return none
}
pub fn (event &ModelEvent) load_progress() ?LoadProgress {
	if data := event.data {
		if status := data.status { if status != 'loading' { return none } } else { return none }
		if progress := data.progress { if progress.stages.len > 0 && progress.current.len > 0 { return progress.clone() } }
	}
	return none
}
