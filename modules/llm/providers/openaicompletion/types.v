// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/open_ai/src/completion.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Sibling wire/core types are below.
module openaicompletion

pub const response_message_phase_commentary = 'commentary'
pub const response_message_phase_final_answer = 'final_answer'
pub const compaction_state_format = 'openai.responses.input-items.v1'

pub enum Role {
	user
	assistant
	system
	developer
	tool
}

pub enum Speed {
	standard
	fast
	ultrafast
}

pub enum ServiceTier {
	auto
	default_
	flex
	scale
	priority
	ultrafast
}

pub enum ReasoningEffort {
	none
	minimal
	low
	medium
	high
	xhigh
	max
}

pub enum ToolChoice {
	auto
	any
	none
}

pub enum ChatCompletionMaxTokensParameter {
	max_completion_tokens
	max_tokens
}

pub enum ContentKind {
	text
	thinking
	redacted_thinking
	compaction
	summary_compaction
	reasoning_effort
	image
	tool_use
	tool_result
}

pub enum InputKind {
	json
	text
}

pub enum PartKind {
	text
	image
	output_text
	refusal
}

pub enum ToolKind {
	function
	custom
}

pub enum CustomFormatKind {
	text
	grammar
}

pub enum GrammarSyntax {
	lark
	regex
}

pub enum ResponseInputKind {
	message
	function_call
	function_call_output
	custom_tool_call
	custom_tool_call_output
	reasoning
	compaction
	compaction_trigger
}

pub enum OutputItemKind {
	message
	function_call
	custom_tool_call
	reasoning
	compaction
	unknown
}

pub enum SummaryPartKind {
	summary_text
	unknown
}

pub enum ReasoningContentKind {
	reasoning_text
	other
}

pub enum StopKind {
	end_turn
	tool_use
	max_tokens
	refusal
}

pub enum EventKind {
	text
	thinking
	tool_use
	tool_use_json_parse_error
	start_message
	reasoning_details
	usage_update
	compaction_started
	compaction_finished
	stop
}

pub enum ErrorCategory {
	other
	prompt_too_large
	invalid_encrypted_content
	invalid_request
	authentication
	payment_required
	permission
	content_policy
	endpoint_not_found
	conflict
	rate_limit
	timeout
	internal_server
	overloaded
}

// Owning JSON snapshots are distinct from immutable Arc-backed reasoning data.
// json_text is normalized and validated by parse_json before entering a host API.
pub struct JsonValue implements IClone {
pub:
	json_text string = 'null'
}

pub struct ProviderCompactionState implements IClone {
pub:
	provider_id string
	format      string = compaction_state_format
	payload     string
}

pub struct ToolUse implements IClone {
pub:
	id                string
	name              SharedText
	is_input_complete bool
	input_kind        InputKind
	input             JsonValue
	text_input        string
	raw_input         string
	thought_signature ?string
}

pub struct ContentPart implements IClone {
pub:
	kind         PartKind
	text         string
	image_source string
	image_url    string
	annotations  []JsonValue
}

pub struct ToolResult implements IClone {
pub:
	tool_use_id string
	content     []ContentPart
}

// Tagged sibling MessageContent. The relevant payload must be supplied for a
// tool-use/tool-result/compaction kind; conversion rejects a malformed host value.
pub struct Content implements IClone {
pub:
	kind         ContentKind
	text         string
	signature    ?string
	image_source string
	tool_use     ?ToolUse
	tool_result  ?ToolResult
	compaction   ?ProviderCompactionState
}

pub struct LanguageModelRequestMessage implements IClone {
pub:
	role              Role
	content           []Content
	cache             bool
	reasoning_details []SharedJson
}

pub struct CustomToolFormat implements IClone {
pub:
	kind       CustomFormatKind
	syntax     GrammarSyntax
	definition string
}

pub struct RequestTool implements IClone {
pub:
	name                string
	description         string
	kind                ToolKind
	input_schema        JsonValue
	format              ?CustomToolFormat
	use_input_streaming bool
}

pub struct LanguageModelRequest implements Owned, IClone {
pub:
	thread_id         ?string
	prompt_cache_key  ?string
	prompt_id         ?string
	intent            ?string
	messages          []LanguageModelRequestMessage
	tools             []RequestTool
	tool_choice       ?ToolChoice
	stop              []string
	temperature       ?f32
	thinking_allowed  bool
	thinking_effort   ?string
	speed             ?Speed
	compact_at_tokens ?u64
	max_output_tokens ?u64
}

pub struct ChatToolCall implements IClone {
pub:
	id                string
	name              string
	arguments         string
	thought_signature ?string
}

pub struct ChatMessage implements IClone {
pub mut:
	role Role
	// None is the wire null for a tool-only assistant message.
	content ?[]ContentPart
	// A one-text initial message is Plain; appending a part makes Multipart.
	plain_content     bool
	tool_calls        []ChatToolCall
	reasoning_content ?string
	reasoning_details []SharedJson
	tool_call_id      string
}

pub struct WireTool implements IClone {
pub:
	kind        ToolKind
	name        string
	description ?string
	parameters  ?JsonValue
	strict      ?bool
	format      ?CustomToolFormat
}

pub struct ChatRequest implements Owned, IClone {
pub:
	model                 string
	messages              []ChatMessage
	stream                bool
	stream_options        bool
	stop                  []string
	temperature           ?f32
	max_completion_tokens ?u64
	max_tokens            ?u64
	parallel_tool_calls   ?bool
	prompt_cache_key      ?string
	tools                 []WireTool
	tool_choice           ?ToolChoice
	reasoning_effort      ?ReasoningEffort
	service_tier          ?ServiceTier
}

pub struct ReasoningSummaryPart implements IClone {
pub:
	kind SummaryPartKind
	text string
}

pub struct ReasoningContentPart implements IClone {
pub:
	kind ReasoningContentKind
	text string
}

pub struct ResponseReasoningInputItem implements IClone {
pub:
	id                ?string
	summary           []ReasoningSummaryPart
	content           []ReasoningContentPart
	encrypted_content ?string
	status            ?string
}

pub struct ResponseReasoningItem implements IClone {
pub:
	id                ?string
	summary           []ReasoningSummaryPart
	content           []ReasoningContentPart
	encrypted_content ?string
	status            ?string
}

pub struct ResponseInputItem implements IClone {
pub:
	kind              ResponseInputKind
	role              Role
	parts             []ContentPart
	phase             ?string
	call_id           string
	name              string
	arguments         string
	id                ?string
	input             string
	output_text       ?string
	output_parts      []ContentPart
	reasoning         ResponseReasoningInputItem
	encrypted_content string
}

pub struct ResponseInput implements IClone {
pub:
	leading_items  []ResponseInputItem
	provider_items []JsonValue
	items          []ResponseInputItem
}

pub struct ReasoningConfig {
pub:
	effort       ReasoningEffort
	summary_auto bool
}

pub struct ResponseRequest implements Owned, IClone {
pub:
	model                               string
	instructions                        ?string
	input                               ResponseInput
	store                               ?bool
	include_reasoning_encrypted_content bool
	stream                              bool
	temperature                         ?f32
	top_p                               ?f32
	max_output_tokens                   ?u64
	parallel_tool_calls                 ?bool
	tool_choice                         ?ToolChoice
	tools                               []WireTool
	prompt_cache_key                    ?string
	reasoning                           ?ReasoningConfig
	service_tier                        ?ServiceTier
	compact_at_tokens                   ?u64
}

pub struct ResponseOutputMessage implements IClone {
pub:
	id      ?string
	content []JsonValue
	role    ?string
	status  ?string
	phase   ?string
}

pub struct ResponseFunctionToolCall implements IClone {
pub:
	id        ?string
	call_id   ?string
	name      ?string
	arguments string
	status    ?string
}

pub struct ResponseCustomToolCall implements IClone {
pub:
	id      ?string
	call_id ?string
	name    ?string
	input   string
	status  ?string
}

pub struct ResponseCompactionItem implements IClone {
pub:
	id                ?string
	encrypted_content string
}

pub struct ResponseOutputItem implements IClone {
pub:
	kind             OutputItemKind
	message          ResponseOutputMessage
	function_call    ResponseFunctionToolCall
	custom_tool_call ResponseCustomToolCall
	reasoning        ResponseReasoningItem
	compaction       ResponseCompactionItem
}

pub struct ResponseError implements IClone {
pub:
	code       ?string
	error_type ?string
	message    string
	param      ?JsonValue
}

pub struct ResponseUsage {
pub:
	input_tokens     ?u64
	cached_tokens    u64
	output_tokens    ?u64
	reasoning_tokens u64
	total_tokens     ?u64
}

pub struct ResponseSummary implements IClone {
pub:
	id                ?string
	status            ?string
	incomplete_reason ?string
	error_value       ?ResponseError
	usage             ?ResponseUsage
	output            []ResponseOutputItem
	service_tier      ?ServiceTier
}

pub enum ResponseStreamEventKind {
	output_item_added
	output_item_done
	reasoning_summary_text_delta
	reasoning_delta
	reasoning_text_delta
	output_text_delta
	refusal_delta
	refusal_done
	function_call_arguments_delta
	function_call_arguments_done
	custom_tool_call_input_delta
	custom_tool_call_input_done
	completed
	incomplete
	failed
	error
	generic_error
	reasoning_summary_part_added
	output_text_done
	content_part_added
	content_part_done
	reasoning_summary_text_done
	reasoning_text_done
	reasoning_summary_part_done
	reasoning_done
	created
	in_progress
	unknown
}

pub struct ResponseStreamEvent implements IClone {
pub:
	kind          ResponseStreamEventKind
	item          ResponseOutputItem
	item_id       string
	summary_index u64
	delta         string
	arguments     string
	input         string
	response      ResponseSummary
	error_value   ResponseError
}

pub struct TokenUsage {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub struct StopReason implements IClone {
pub:
	kind       StopKind
	reason     string
	categories []string
	stage      ?string
}

pub struct CompletionEvent implements IClone {
pub:
	kind             EventKind
	text             string
	signature        ?string
	tool_use         ?ToolUse
	id               string
	tool_name        ?SharedText
	raw_input        ?SharedText
	json_parse_error string
	details          JsonValue
	usage            TokenUsage
	compaction       ?ProviderCompactionState
	stop_reason      StopReason
}

pub struct CompletionError implements IClone {
pub:
	provider_rejection  bool
	provider            string
	status              ?int
	code                ?string
	message             string
	retry_after_seconds ?f64
	category            ErrorCategory
	prompt_tokens       ?u64
}

// Rust Result is kept separate from success events: a failed stream never
// becomes a successful text or stop event.
pub struct CompletionResult implements IClone {
pub:
	event       ?CompletionEvent
	error_value ?CompletionError
}

pub struct ResponseMessageMetadata implements IClone {
pub:
	phase           ?string
	reasoning_items []ResponseReasoningInputItem
}
