// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/google_ai/src/completion.rs, revision 1ee5d079e0c70319134f3579db345be210b808bb.
module googlecompletion

import sync.arc

// These typed sibling contracts carry the language_model_core and google_ai
// data used by this file. Requests and wire values own their arrays and strings.
pub struct SharedText implements IClone {
	owner arc.Arc[string]
}

pub fn shared_text(value string) SharedText {
	$if !ownership ? {
		$compile_error('googlecompletion requires V -ownership')
	}
	return SharedText{ owner: arc.new(value) }
}

pub fn (value &SharedText) clone() SharedText { return SharedText{ owner: value.owner.clone() } }

pub fn (value &SharedText) text() string { return value.owner.get().clone() }

pub fn (value &SharedText) strong_count() u64 { return value.owner.strong_count() }

pub enum Role {
	user
	assistant
	system
}

pub enum ContentKind {
	text
	thinking
	redacted_thinking
	compaction
	reasoning_effort
	image
	tool_use
	tool_result
}

pub enum ToolChoice {
	auto
	any
	none
}

pub enum ToolInputKind {
	json
	custom
}

pub struct JsonValue implements IClone {
pub:
	raw string = 'null'
}

pub struct ToolUse implements IClone {
pub:
	id                string
	name              SharedText = shared_text('')
	input_kind        ToolInputKind
	input             JsonValue
	is_input_complete bool
	raw_input         string
	thought_signature ?string
}

pub struct ResultPart implements IClone {
pub:
	is_image     bool
	text         string
	image_source string
}

pub struct ToolResult implements IClone {
pub:
	tool_name   string
	tool_use_id string
	content     []ResultPart
}

pub struct MessageContent implements IClone {
pub:
	kind         ContentKind
	text         string
	signature    ?string
	image_source string
	tool_use     ToolUse
	tool_result  ToolResult
}

pub struct Message implements IClone {
pub:
	role    Role
	content []MessageContent
}

pub struct RequestTool implements IClone {
pub:
	name         string
	description  string
	kind         ToolInputKind
	input_schema JsonValue
}

pub struct LanguageModelRequest implements Owned, IClone {
pub:
	messages          []Message
	tools             []RequestTool
	tool_choice       ?ToolChoice
	stop              []string
	max_output_tokens ?u64
	temperature       ?f32
	thinking_allowed  bool
	thinking_effort   ?string
	thread_id         ?string
}

pub fn (request &LanguageModelRequest) effective_max_output_tokens(model_max ?u64) ?u64 {
	if requested := request.max_output_tokens {
		if maximum := model_max { return if requested < maximum { requested } else { maximum } }
		return requested
	}
	return model_max
}

pub fn (request &LanguageModelRequest) contains_custom_tool_input() bool {
	for tool in request.tools { if tool.kind == .custom { return true } }
	for message in request.messages {
		for content in message.content {
			if content.kind == .tool_use && content.tool_use.input_kind == .custom { return true }
		}
	}
	return false
}

pub enum ThinkingLevel {
	minimal
	low
	medium
	high
	xhigh
}

pub struct GoogleModelMode {
pub:
	thinking      bool
	budget_tokens ?u32
}

// Values must come from google_ai's model-capability helpers. Keeping this
// contract explicit avoids guessing capabilities for future model identifiers.
pub struct ModelSupport {
pub:
	uses_sibling_function_response_media bool
	lowest_thinking_level                ?ThinkingLevel
	supports_disabling_thinking          bool
}

pub struct ThinkingConfig {
pub mut:
	thinking_budget  ?u32
	thinking_level   ?ThinkingLevel
	include_thoughts ?bool
}

pub enum PartKind {
	text
	inline_data
	function_call
	function_response
}

pub struct InlineData implements IClone {
pub:
	mime_type string = 'image/png'
	data      string
}

pub struct Part implements IClone {
pub:
	kind              PartKind
	text              string
	thought           bool
	thought_signature ?string
	inline_data       InlineData
	name              string
	id                ?string
	args              JsonValue
	response          JsonValue
	response_parts    []InlineData
}

pub struct Content implements IClone {
pub:
	parts []Part
	role  string
}

pub struct FunctionDeclaration implements IClone {
pub:
	name                   string
	description            string
	parameters_json_schema JsonValue
}

pub struct GenerationConfig implements IClone {
pub:
	candidate_count   int = 1
	stop_sequences    []string
	max_output_tokens ?u64
	temperature       ?f64
	thinking_config   ?ThinkingConfig
}

pub struct GenerateContentRequest implements Owned, IClone {
pub:
	model_id               string
	has_system_instruction bool
	system_instruction     []Part
	contents               []Content
	generation_config      GenerationConfig
	tools                  []FunctionDeclaration
	tool_choice            ?ToolChoice
}

pub struct UsageMetadata {
pub mut:
	prompt_token_count          ?u64
	cached_content_token_count  ?u64
	candidates_token_count      ?u64
	tool_use_prompt_token_count ?u64
	thoughts_token_count        ?u64
	total_token_count           ?u64
}

pub struct TokenUsage {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_read_input_tokens     u64
	cache_creation_input_tokens u64
}

pub struct SafetyRating implements IClone {
pub:
	category string
	blocked  ?bool
}

pub struct PromptFeedback implements IClone {
pub:
	block_reason   ?string
	safety_ratings []SafetyRating
}

pub struct Candidate implements IClone {
pub:
	content        Content
	finish_reason  ?string
	safety_ratings []SafetyRating
}

pub struct GenerateContentResponse implements Owned, IClone {
pub:
	usage_metadata  ?UsageMetadata
	prompt_feedback ?PromptFeedback
	candidates      []Candidate
}

pub enum EventKind {
	text
	thinking
	tool_use
	usage_update
	stop
	error
	tool_use_json_parse_error
}

pub enum StopReason {
	end_turn
	max_tokens
	refusal
	tool_use
}

pub enum RefusalStage {
	input
	output
}

pub struct RefusalDetails implements IClone {
pub:
	reason     string
	categories []string
	stage      RefusalStage
}

pub struct CompletionEvent implements IClone {
pub:
	kind        EventKind
	text        string
	signature   ?string
	tool_use    ToolUse
	usage       TokenUsage
	stop_reason StopReason
	refusal     RefusalDetails
	error       string
}

pub enum StreamItemKind {
	response
	error
	end
}

pub struct ResponseStreamItem {
pub:
	kind     StreamItemKind
	response GenerateContentResponse
	error    string
}

// An executor adapter supplies one next response at a time. Its implementation
// owns the asynchronous stream/cancellation handle; the mapper keeps it alive.
pub interface ResponseStream {
mut:
	next() ResponseStreamItem
}

pub interface IdGenerator {
mut:
	next_id() string
}
