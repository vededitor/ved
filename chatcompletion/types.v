// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/language_model_core/src/chat_completion.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (rank 184 in top 200.txt).
module chatcompletion

// Wire types and event mapping for streaming responses of OpenAI-compatible
// Chat Completions APIs. Optional fields preserve the source's leniency for
// providers which omit fields or explicitly send null.

// A validated JSON value owns its serialized bytes. Accessors borrow the value
// and return independent owners, matching serde_json::Value's deep clones.
pub struct JsonValue implements IClone {
pub:
	text string = 'null'
}

// Exactly one of event/error is populated by deserialize_response. The generic
// error retains provider-specific fields through the caller's decoder.
pub struct ResponseStreamResult[E] {
pub:
	event ?ResponseStreamEvent
	error ?E
}

pub struct ResponseStreamError implements IClone {
pub:
	code       ?string
	error_type ?string
	message    string
}

pub struct ResponseStreamEvent implements IClone {
pub:
	choices []ChoiceDelta
	usage   ?Usage
}

pub struct ChoiceDelta implements IClone {
pub:
	index         u32
	delta         ?ResponseMessageDelta
	finish_reason ?string
}

pub struct ResponseMessageDelta implements IClone {
pub:
	content           ?ResponseContent
	refusal           ?string
	reasoning         ?string
	reasoning_content ?string
	tool_calls        ?[]ToolCallChunk
	reasoning_details ?JsonValue
}

// Text and array representations may alternate between successive chunks.
pub struct ResponseContent implements IClone {
pub:
	is_parts bool
	text     string
	parts    []ResponseContentPart
}

pub enum ContentPartKind {
	text
	thinking
}

pub struct ResponseContentPart implements IClone {
pub:
	kind     ContentPartKind
	text     string
	thinking []ResponseThinkingPart
}

pub struct ResponseThinkingPart implements IClone {
pub:
	text string
}

pub struct ToolCallChunk implements IClone {
pub:
	// None for omitted/null indices and negative sentinel indices such as -1.
	index ?u64
	id    ?string
	// Providers may stream function before the optional type discriminator.
	function ?FunctionChunk
}

pub struct FunctionChunk implements IClone {
pub:
	name              ?string
	arguments         ?string
	thought_signature ?string
}

pub struct Usage implements Copy {
pub:
	prompt_tokens         ?u64
	completion_tokens     ?u64
	total_tokens          ?u64
	prompt_tokens_details ?PromptTokensDetails
}

pub struct PromptTokensDetails implements Copy {
pub:
	cached_tokens      ?u64
	cache_write_tokens ?u64
}

// Sibling language_model_core event types, represented without a native GUI or
// provider dependency. Events own every string/JSON payload they retain.
pub struct TokenUsage implements Copy {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub enum EventKind {
	usage_update
	reasoning_details
	thinking
	text
	tool_use
	tool_use_json_parse_error
	stop
}

pub enum StopKind {
	end_turn
	tool_use
	max_tokens
	refusal
}

pub struct CompletionEvent implements IClone {
pub:
	kind               EventKind
	text               string
	signature          ?string
	usage              TokenUsage
	reasoning_details  JsonValue
	id                 string
	tool_name          string
	is_input_complete  bool
	input              JsonValue
	raw_input          string
	thought_signature  ?string
	json_parse_error   string
	stop_reason        StopKind
	refusal_reason     string
	refusal_categories []string
	refusal_stage      ?string
}

pub struct CompletionError implements IClone {
pub:
	message string
}

pub type CompletionResult = CompletionError | CompletionEvent

pub struct StreamError implements IClone {
pub:
	message string
}

pub type StreamItem = ResponseStreamEvent | StreamError

// The host supplies its Send/async stream at this boundary. next() returns none
// only at EOF; a pending native read belongs to the host's executor.
pub interface ResponseStream {
mut:
	next() ?StreamItem
}

pub struct MappedStream implements Owned {
mut:
	mapper  ChatCompletionEventMapper
	source  ResponseStream
	pending []CompletionResult
}

pub struct ReasoningDetailsAccumulator implements Owned {
mut:
	accumulated ?JsonValue
}

struct RawToolCall implements IClone {
mut:
	index             ?u64
	id                string
	name              string
	arguments         string
	thought_signature ?string
}

struct ToolCallAccumulator implements Owned {
mut:
	calls          []RawToolCall
	calls_by_index map[u64]int
}

pub struct ChatCompletionEventMapper implements Owned {
mut:
	tool_calls                    ToolCallAccumulator
	refused                       bool
	tool_call_accumulation_failed bool
	reasoning_details             ReasoningDetailsAccumulator
pub:
	adapters CompletionAdapters
}

// Complete JSON and final tool argument parsing work locally. The source's
// partial_json_fixer dependency is an explicit adapter for incomplete prefixes.
pub struct CompletionAdapters {
pub:
	fix_streamed_json    fn (&string) !string    = missing_partial_json_fixer
	parse_tool_arguments fn (&string) !JsonValue = parse_tool_arguments
	log_unexpected_stop  fn (&string)            = log_unexpected_stop
}

fn missing_partial_json_fixer(text &string) !string {
	_ := parse_json(text) or {
		return error('Missing language_model_core::fix_streamed_json / partial_json_fixer adapter')
	}
	return text.clone()
}

pub fn parse_tool_arguments(text &string) !JsonValue {
	if text.len == 0 { return JsonValue{ text: '{}' } }
	return parse_json(text)
}

fn log_unexpected_stop(reason &string) {
	eprintln('Unexpected chat completion stop_reason: ${*reason}')
}

// Result<Option<T>> is lowered to a result containing an optional payload.
pub struct OptionalIndex {
pub:
	value ?u64
}

struct OptionalString {
	value ?string
}
