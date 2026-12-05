// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/open_ai/src/open_ai.rs, including production after tests.
module openaiclient

import sync.arc

pub const open_ai_api_url = 'https://api.openai.com/v1'

pub enum Role {
	user
	assistant
	system
	developer
	tool
}

pub fn role_from_string(value string) !Role {
	return match value {
		'user' { Role.user }
		'assistant' { Role.assistant }
		'system' { Role.system }
		'developer' { Role.developer }
		'tool' { Role.tool }
		else { return error("invalid role '${value}'") }
	}
}

pub fn (role Role) to_string() string { return role.str() }

pub enum ReasoningEffort {
	none
	minimal
	low
	medium
	high
	xhigh
	max
}

pub enum ServiceTier {
	auto
	default_
	flex
	scale
	priority
	ultrafast
}

pub fn (tier ServiceTier) wire_name() string {
	return if tier == .default_ { 'default' } else { tier.str() }
}

pub fn service_tier_from_string(value &string) !ServiceTier {
	return match *value {
		'auto' { ServiceTier.auto }
		'default' { ServiceTier.default_ }
		'flex' { ServiceTier.flex }
		'scale' { ServiceTier.scale }
		'priority', 'fast' { ServiceTier.priority }
		'ultrafast' { ServiceTier.ultrafast }
		else { return error('invalid service tier `${*value}`') }
	}
}

// Raw JSON is validated on construction. Its original number tokens are retained.
pub struct JsonValue implements IClone {
	raw string = 'null'
}

pub fn (value &JsonValue) to_json() string { return value.raw.clone() }

pub fn (value &JsonValue) encode_json() !string { return value.raw.clone() }

pub fn (value &JsonValue) == (other &JsonValue) bool {
	return json_equal(&value.raw, &other.raw)
}

pub struct SharedJson implements IClone {
	owner arc.Arc[JsonValue]
}

pub fn shared_json(value JsonValue) SharedJson { return SharedJson{ owner: arc.new(value) } }

pub fn (value &SharedJson) clone() SharedJson { return SharedJson{ owner: value.owner.clone() } }

pub fn (value &SharedJson) to_json() string { return value.owner.get().to_json() }

pub fn (value &SharedJson) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &'a SharedJson) borrow['a]() &'a JsonValue { return value.owner.get() }

pub fn (value &SharedJson) == (other &SharedJson) bool {
	return json_equal(&value.owner.get().raw, &other.owner.get().raw)
}

pub enum PartKind {
	text
	image
}

pub struct ImageUrl implements IClone {
pub:
	url    string
	detail ?string
}

pub struct MessagePart implements IClone {
pub:
	kind      PartKind
	text      string
	image_url ImageUrl
}

pub struct MessageContent implements IClone {
pub mut:
	multipart bool = true
	text      string
	parts     []MessagePart
}

pub fn empty_content() MessageContent { return MessageContent{} }

pub fn (mut content MessageContent) push_part(part MessagePart) {
	if !content.multipart {
		content.parts = [MessagePart{ text: content.text.clone() }, part]
		content.text = ''
		content.multipart = true
	} else if content.parts.len == 0 && part.kind == .text {
		content.text = part.text
		content.multipart = false
	} else {
		content.parts << part
	}
}

pub fn content_from_parts(parts []MessagePart) MessageContent {
	if parts.len == 1 && parts[0].kind == .text {
		return MessageContent{ multipart: false, text: parts[0].text.clone() }
	}
	return MessageContent{ parts: parts }
}

pub fn (content &'a MessageContent) borrowed_parts['a]() &'a []MessagePart { return &content.parts }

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

pub enum MessageRole {
	assistant
	user
	system
	tool
}

pub struct RequestMessage implements IClone {
pub:
	role              MessageRole
	content           ?MessageContent
	tool_calls        []ToolCall
	reasoning_content ?string
	reasoning_details ?SharedJson
	tool_call_id      string
}

pub struct FunctionDefinition implements IClone {
pub:
	name        string
	description ?string
	parameters  ?JsonValue
}

pub struct ToolDefinition implements IClone {
pub:
	function FunctionDefinition
}

pub enum ToolChoiceKind {
	auto
	required
	none
	other
}

pub struct ToolChoice implements IClone {
pub:
	kind  ToolChoiceKind
	other ToolDefinition
}

pub struct StreamOptions implements Copy {
pub:
	include_usage bool = true
}

pub fn default_stream_options() StreamOptions { return StreamOptions{} }

pub struct Request implements IClone {
pub:
	model                 string
	messages              []RequestMessage
	stream                bool
	stream_options        ?StreamOptions
	max_completion_tokens ?u64
	max_tokens            ?u64
	stop                  []string
	temperature           ?f32
	tool_choice           ?ToolChoice
	parallel_tool_calls   ?bool
	tools                 []ToolDefinition
	prompt_cache_key      ?string
	reasoning_effort      ?ReasoningEffort
	service_tier          ?ServiceTier
}

pub struct PromptTokensDetails implements Copy {
pub:
	cached_tokens      ?u64
	cache_write_tokens ?u64
}

pub struct Usage implements Copy {
pub:
	prompt_tokens         ?u64
	completion_tokens     ?u64
	total_tokens          ?u64
	prompt_tokens_details ?PromptTokensDetails
}

pub struct Choice implements IClone {
pub:
	index         u32
	message       RequestMessage
	finish_reason ?string
}

pub struct Response implements IClone {
pub:
	id      string
	object  string
	created u64
	model   string
	choices []Choice
	usage   Usage
}

pub enum OpenAiEmbeddingModel {
	text_embedding_3_small
	text_embedding_3_large
}

pub fn (model OpenAiEmbeddingModel) wire_name() string {
	return match model {
		.text_embedding_3_small { 'text-embedding-3-small' }
		.text_embedding_3_large { 'text-embedding-3-large' }
	}
}

pub struct OpenAiEmbedding implements IClone {
pub:
	embedding []f32
}

pub struct OpenAiEmbeddingResponse implements IClone {
pub:
	data []OpenAiEmbedding
}
