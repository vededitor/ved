// SPDX-License-Identifier: GPL-3.0-or-later
// crates/open_ai/src/responses.rs, pinned 1ee5d079e0c70319134f3579db345be210b808bb.
module openairesponses

pub const compaction_state_format = 'openai.responses.input-items.v1'

// Typed siblings of the imported OpenAI and language-model-core types.
pub enum Role {
	user
	assistant
	system
	developer
	tool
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

pub enum ReasoningSummaryMode {
	auto
	concise
	detailed
}

pub enum ResponseIncludable {
	reasoning_encrypted_content
}

pub enum CustomToolGrammarSyntax {
	lark
	regex
}

pub enum CustomToolFormatKind {
	text
	grammar
}

pub enum ToolDefinitionKind {
	function
	custom
}

pub enum InputItemKind {
	message
	function_call
	function_call_output
	custom_tool_call
	custom_tool_call_output
	reasoning
	compaction
	compaction_trigger
}

pub enum InputContentKind {
	text
	image
	output_text
	refusal
}

pub enum ReasoningSummaryPartKind {
	summary_text
	unknown
}

pub enum ReasoningContentPartKind {
	reasoning_text
	other
}

pub enum OutputItemKind {
	message
	function_call
	custom_tool_call
	reasoning
	compaction
	unknown
}

pub struct ContextManagement implements Copy {
pub:
	compact_threshold u64
}

pub struct ReasoningConfig implements Owned {
pub:
	effort  ReasoningEffort
	summary ?ReasoningSummaryMode
}

pub struct CustomToolFormat implements IClone {
pub:
	kind       CustomToolFormatKind
	syntax     CustomToolGrammarSyntax
	definition string
}

pub struct ToolDefinition implements Owned {
pub:
	kind        ToolDefinitionKind
	name        string
	description ?string
	parameters  ?JsonValue
	strict      ?bool
	format      ?CustomToolFormat
}

pub struct ResponseInputContent implements IClone {
pub:
	kind        InputContentKind
	text        string
	image_url   string
	annotations []JsonValue
	refusal     string
}

pub struct ResponseMessageItem implements Owned {
pub:
	role    Role
	content []ResponseInputContent
	phase   ?string
}

pub struct ResponseFunctionCallItem implements Owned {
pub:
	call_id   string
	name      string
	arguments string
}

pub struct ResponseFunctionCallOutputContent implements Owned {
pub:
	is_list bool
	list    []ResponseInputContent
	text    string
}

pub struct ResponseFunctionCallOutputItem implements Owned {
pub:
	call_id string
	output  ResponseFunctionCallOutputContent
}

pub struct ResponseCustomToolCallItem implements Owned {
pub:
	id      ?string
	call_id string
	name    string
	input   string
}

pub struct ResponseCustomToolCallOutputItem implements Owned {
pub:
	call_id string
	output  ResponseFunctionCallOutputContent
}

pub struct ResponseReasoningSummaryPart implements IClone {
pub:
	text string
}

pub struct ReasoningSummaryPart implements IClone {
pub:
	kind ReasoningSummaryPartKind
	text string
}

pub struct ReasoningContentPart implements IClone {
pub:
	kind ReasoningContentPartKind
	text string
}

pub struct ResponseReasoningInputItem implements IClone {
pub:
	id                ?string
	summary           []ResponseReasoningSummaryPart
	content           []ReasoningContentPart
	encrypted_content ?string
	status            ?string
}

pub struct ResponseCompactionItem implements IClone {
pub:
	id                ?SharedText
	encrypted_content SharedText
}

pub struct ResponseInputItem implements Owned {
pub:
	kind                    InputItemKind
	message                 ResponseMessageItem
	function_call           ResponseFunctionCallItem
	function_call_output    ResponseFunctionCallOutputItem
	custom_tool_call        ResponseCustomToolCallItem
	custom_tool_call_output ResponseCustomToolCallOutputItem
	reasoning               ResponseReasoningInputItem
	compaction              ResponseCompactionItem
}

pub struct ResponseInput implements Owned {
mut:
	// The zero-or-one owning slot moves the optional leading item without a clone.
	leading_item    []ResponseInputItem
	provider_items  []JsonValue
	generated_items []ResponseInputItem
}

pub struct Request implements Owned {
pub:
	model               string
	instructions        ?string
	input               ResponseInput
	include             []ResponseIncludable
	stream              bool
	temperature         ?f32
	top_p               ?f32
	max_output_tokens   ?u64
	parallel_tool_calls ?bool
	tool_choice         ?ToolChoice
	tools               []ToolDefinition
	prompt_cache_key    ?string
	reasoning           ?ReasoningConfig
	store               ?bool
	service_tier        ?ServiceTier
	context_management  ?[]ContextManagement
}

/// Structured input for counting, including images and tool definitions.
pub struct CountTokensRequest implements Owned {
pub:
	model               string
	instructions        ?string
	input               ResponseInput
	tools               []ToolDefinition
	tool_choice         ?ToolChoice
	parallel_tool_calls ?bool
	reasoning           ?ReasoningConfig
}

pub struct CompactRequest implements Owned {
pub:
	model            string
	instructions     ?string
	input            ResponseInput
	prompt_cache_key ?string
	service_tier     ?ServiceTier
}

pub struct ProviderCompactionState implements IClone {
pub:
	provider_id string
	format      string
	payload     string
}

pub struct CompactedContext implements Owned {
pub:
	provider_state ProviderCompactionState
}

pub struct ResponseInputTokensDetails implements Owned, IClone {
pub:
	cached_tokens u64
}

pub struct ResponseOutputTokensDetails implements Owned, IClone {
pub:
	reasoning_tokens u64
}

pub struct ResponseUsage implements Owned, IClone {
pub:
	input_tokens          ?u64
	input_tokens_details  ResponseInputTokensDetails
	output_tokens         ?u64
	output_tokens_details ResponseOutputTokensDetails
	total_tokens          ?u64
}

pub struct CompactedResponse implements Owned {
pub:
	id         string
	created_at u64
	object     string
	output     []JsonValue
	usage      ResponseUsage
}

pub struct ResponseError implements IClone {
pub:
	code       ?string
	error_type ?string
	message    string
	param      ?JsonValue
}

struct PartialResponseError implements Owned, IClone {
	code       ?string
	error_type ?string
	message    ?string
	param      ?JsonValue
}

/// Payload of the top-level `error` SSE event from the Responses API.
/// OpenAI's spec documents fields at the top level; actual responses may nest them.
pub struct GenericStreamErrorPayload implements Owned, IClone {
	top_level   PartialResponseError
	error_value ?PartialResponseError
}

pub struct ResponseIncompleteDetails implements IClone {
pub:
	reason ?string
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
	arguments string
	call_id   ?string
	name      ?string
	status    ?string
}

pub struct ResponseCustomToolCall implements IClone {
pub:
	id      ?string
	status  ?string
	call_id ?string
	name    ?string
	input   string
}

pub struct ResponseReasoningItem implements IClone {
pub:
	id                ?string
	summary           []ReasoningSummaryPart
	content           []ReasoningContentPart
	encrypted_content ?string
	status            ?string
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

pub struct ResponseSummary implements IClone {
pub:
	id                 ?string
	status             ?string
	incomplete_details ?ResponseIncompleteDetails
	error_value        ?ResponseError
	usage              ?ResponseUsage
	output             []ResponseOutputItem
	service_tier       ?ServiceTier
}

pub enum StreamEventKind {
	created
	in_progress
	output_item_added
	output_item_done
	content_part_added
	content_part_done
	output_text_delta
	output_text_done
	refusal_delta
	refusal_done
	reasoning_summary_part_added
	reasoning_summary_text_delta
	reasoning_summary_text_done
	reasoning_text_delta
	reasoning_text_done
	reasoning_summary_part_done
	reasoning_delta
	reasoning_done
	function_call_arguments_delta
	function_call_arguments_done
	custom_tool_call_input_delta
	custom_tool_call_input_done
	completed
	incomplete
	failed
	error
	generic_error
	unknown
}

pub struct StreamEvent implements Owned {
pub:
	kind            StreamEventKind
	response        ResponseSummary
	item            ResponseOutputItem
	item_id         ?string
	output_index    ?u64
	content_index   ?u64
	summary_index   u64
	sequence_number ?u64
	part            JsonValue
	delta           string
	text            ?string
	refusal         string
	arguments       string
	input           string
	error_value     ResponseError
	generic_error   GenericStreamErrorPayload
}
