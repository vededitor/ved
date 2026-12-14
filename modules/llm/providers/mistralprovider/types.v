// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/language_models/src/provider/mistral.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module mistralprovider

import modules.llm.providers.googlecompletion as core

pub const provider_id = 'mistral'
pub const provider_name = 'Mistral'
pub const api_key_env_var_name = 'MISTRAL_API_KEY'
pub const mistral_api_url = 'https://api.mistral.ai/v1'
pub const reserved_header_names = ['x-affinity']

pub struct Model implements IClone {
pub:
	name                        string
	display_name                string
	max_tokens                  u64
	max_output_tokens           ?u64
	max_completion_tokens       ?u64
	supports_tools              bool
	supports_images             bool
	supports_thinking           bool
	supports_disabling_thinking bool = true
	custom                      bool
}

pub struct AvailableModel implements IClone {
pub:
	name                  string
	display_name          ?string
	max_tokens            u64
	max_output_tokens     ?u64
	max_completion_tokens ?u64
	supports_tools        ?bool
	supports_images       ?bool
	supports_thinking     ?bool
}

pub struct MistralSettings implements IClone {
pub:
	api_url          string
	available_models []AvailableModel
	custom_headers   map[string]string
}

pub struct LanguageModel implements IClone {
pub:
	id                          string
	name                        string
	provider_id                 string
	provider_name               string
	telemetry_id                string
	max_token_count             u64
	max_output_tokens           ?u64
	supports_tools              bool
	supports_streaming_tools    bool
	tool_choice_auto            bool
	tool_choice_any             bool
	tool_choice_none            bool
	preserve_request_prefix     bool
	supports_images             bool
	supports_thinking           bool
	supports_disabling_thinking bool
}

pub enum PartKind {
	text
	image_url
	thinking
}

pub struct MessagePart implements IClone {
pub:
	kind      PartKind
	text      string
	image_url string
	thinking  []string
}

pub struct MessageContent implements IClone {
pub mut:
	multipart bool
	text      string
	parts     []MessagePart
}

pub fn (mut content MessageContent) push_part(part MessagePart) {
	if content.multipart {
		content.parts << part
		return
	}
	if part.kind == .text {
		content.text += part.text
		return
	}
	if content.text.len > 0 { content.parts << MessagePart{ text: content.text.clone() } }
	content.multipart = true
	content.parts << part
}

pub struct ToolCall implements IClone {
pub:
	id        string
	name      string
	arguments string
}

pub enum RequestRole {
	user
	assistant
	system
	tool
}

pub struct RequestMessage implements IClone {
pub mut:
	role         RequestRole
	has_content  bool = true
	content      MessageContent
	tool_calls   []ToolCall
	tool_call_id string
}

pub struct FunctionDefinition implements IClone {
pub:
	name        string
	description string
	parameters  core.JsonValue
}

pub enum ReasoningEffort {
	none
	high
}

pub struct Request implements Owned, IClone {
pub:
	model               string
	messages            []RequestMessage
	stream              bool = true
	stream_tool_calls   bool = true
	max_tokens          ?u64
	temperature         ?f32
	tool_choice         ?core.ToolChoice
	parallel_tool_calls ?bool
	tools               []FunctionDefinition
	reasoning_effort    ?ReasoningEffort
}

pub struct ConvertedRequest implements Owned {
pub:
	request  Request
	affinity ?string
}

pub struct FunctionChunk implements IClone {
pub:
	name      ?string
	arguments ?string
}

pub struct ToolCallChunk implements IClone {
pub:
	index    int
	id       ?string
	function ?FunctionChunk
}

pub struct ContentDelta implements IClone {
pub:
	multipart bool
	text      string
	parts     []MessagePart
}

pub struct StreamDelta implements IClone {
pub:
	content    ?ContentDelta
	tool_calls []ToolCallChunk
}

pub struct StreamChoice implements IClone {
pub:
	delta         StreamDelta
	finish_reason ?string
}

pub struct Usage {
pub:
	prompt_tokens     u64
	completion_tokens u64
}

pub struct StreamResponse implements Owned, IClone {
pub:
	choices []StreamChoice
	usage   ?Usage
}

pub struct RawToolCall implements IClone {
pub mut:
	id        string
	name      string
	arguments string
}

pub enum StreamItemKind {
	response
	error
	end
}

pub struct StreamItem {
pub:
	kind     StreamItemKind
	response StreamResponse
	error    string
}

pub interface ResponseStream {
mut:
	next() StreamItem
}

pub interface EventStream {
mut:
	next() ?core.CompletionEvent
}

// Typed boundary for the missing language_model utility's exact repair grammar.
pub interface ToolArgumentParser {
	fix_streamed_json(text &string) string
	parse_tool_arguments(text &string) !core.JsonValue
}
