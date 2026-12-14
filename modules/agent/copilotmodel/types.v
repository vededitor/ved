// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/copilot_chat/src/model.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module copilotmodel

import sync.arc

pub const provider_id = 'copilot_chat'
pub const provider_name = 'GitHub Copilot Chat'

pub enum CompletionIntent {
	user_prompt
	subagent
	tool_results
	thread_summarization
	thread_context_summarization
	create_file
	edit_file
	inline_assist
	terminal_inline_assist
	generate_git_commit_message
}

pub enum ChatLocation {
	agent
	panel
	editor
	terminal
	other
}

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

pub enum StopReason {
	end_turn
	tool_use
	max_tokens
	refusal
}

pub enum ErrorCategory {
	other
	authentication
	rate_limit
	context_length
	server
}

pub enum CostKind {
	token
	request
}

pub struct TokenCost implements Copy {
pub:
	input_dollars_per_1m  f64
	output_dollars_per_1m f64
}

pub struct CostInfo implements Copy {
pub:
	kind                     CostKind
	input_token_cost_per_1m  f64
	output_token_cost_per_1m f64
	cost_per_request         f64
}

pub struct Model implements IClone {
pub:
	id                         string
	display_name               string
	supports_tools             bool
	supports_vision            bool
	can_think                  bool
	supports_messages          bool
	supports_response          bool
	supports_thinking          bool
	supports_adaptive_thinking bool
	uses_streaming             bool = true
	reasoning_effort_levels    []string
	token_cost                 ?TokenCost
	multiplier                 ?f64
	max_token_count            u64
	max_prompt_tokens          ?u64
	max_output_tokens          ?u64
	min_thinking_budget        ?u32
	max_thinking_budget        ?u32
}

pub struct EffortLevel implements IClone {
pub:
	name                        string
	value                       string
	is_default                  bool
	supports_disabling_thinking ?bool
}

pub struct ToolChoiceSupport implements Copy {
pub:
	auto bool
	any  bool
	none bool
}

pub struct LanguageModel implements Owned {
pub:
	id                             string
	name                           string
	provider_id                    string
	provider_name                  string
	telemetry_id                   string
	max_token_count                u64
	supports_tools                 bool
	supports_streaming_tools       bool
	supports_images                bool
	supports_thinking              bool
	supports_system_prompt_updates bool
	supported_effort_levels        []EffortLevel
	tool_choice_support            ToolChoiceSupport
	cost_info                      ?CostInfo
	max_input_tokens               u64
	max_output_tokens              ?u64
}

pub struct JsonValue implements IClone {
pub:
	raw string
}

pub struct ToolUse implements IClone {
pub:
	id                string
	name              string
	input             JsonValue
	custom            bool
	raw_input         string
	thought_signature ?string
	is_input_complete bool
}

pub enum PartKind {
	text
	image
}

pub struct Part implements IClone {
pub:
	kind      PartKind
	text      string
	image_url string
}

pub struct ToolResult implements IClone {
pub:
	tool_name   string
	tool_use_id string
	content     []Part
}

pub enum ContentKind {
	text
	thinking
	tool_use
	tool_result
	image
	redacted_thinking
	compaction
	reasoning_effort
}

pub struct Content implements IClone {
pub:
	kind        ContentKind
	text        string
	tool_use    ToolUse
	tool_result ToolResult
	image_url   string
}

pub struct Message implements IClone {
pub:
	role              Role
	reasoning_details ?JsonValue
pub mut:
	content []Content
}

pub struct RequestTool implements IClone {
pub:
	name         string
	description  string
	input_schema JsonValue
	custom       bool
}

pub struct Request implements Owned {
pub:
	intent            ?CompletionIntent
	messages          []Message
	tools             []RequestTool
	tool_choice       ?ToolChoice
	max_output_tokens ?u64
	temperature       ?f64
	thinking_allowed  bool
	thinking_effort   ?string
}

pub struct FunctionTool implements IClone {
pub:
	name        string
	description string
	parameters  JsonValue
	strict      ?bool
}

pub struct ToolCall implements IClone {
pub:
	id                string
	name              string
	arguments         string
	thought_signature ?string
}

pub enum ChatContentKind {
	empty
	plain
	multipart
}

pub struct ChatContent implements IClone {
pub:
	kind  ChatContentKind
	plain string
pub mut:
	parts []Part
}

pub struct ChatMessage implements IClone {
pub:
	role             string
	content          ChatContent
	tool_call_id     string
	tool_calls       []ToolCall
	reasoning_opaque ?string
	reasoning_text   ?string
}

pub struct ChatRequest implements Owned {
pub:
	n               int = 1
	stream          bool
	temperature     f64
	model           string
	messages        []ChatMessage
	max_tokens      ?u64
	tools           []FunctionTool
	tool_choice     ?ToolChoice
	thinking_budget ?u32
}

pub struct ReasoningSummary implements IClone {
pub:
	text string
}

pub struct ReasoningItem implements IClone {
pub:
	id                ?string
	summary           []ReasoningSummary
	encrypted_content ?string
}

pub enum ResponseInputKind {
	message
	function_call_output
	function_call
	reasoning
}

pub enum ResponsePartKind {
	input_text
	output_text
	input_image
}

pub struct ResponsePart implements IClone {
pub:
	kind      ResponsePartKind
	text      string
	image_url ?string
}

pub struct FunctionOutput implements IClone {
pub:
	plain ?string
	parts []ResponsePart
}

pub struct ResponseInput implements IClone {
pub:
	kind              ResponseInputKind
	role              string
	content           ?[]ResponsePart
	status            ?string
	call_id           string
	output            FunctionOutput
	name              string
	arguments         string
	thought_signature ?string
	reasoning         ReasoningItem
}

pub enum ReasoningEffort {
	none
	minimal
	low
	medium
	high
	xhigh
}

pub struct ReasoningConfig implements Copy {
pub:
	effort           ReasoningEffort
	summary_detailed bool = true
}

pub struct ResponsesRequest implements Owned {
pub:
	model                               string
	input                               []ResponseInput
	stream                              bool
	temperature                         ?f64
	max_output_tokens                   ?u64
	tools                               []FunctionTool
	tool_choice                         ?ToolChoice
	reasoning                           ?ReasoningConfig
	include_reasoning_encrypted_content bool = true
	store                               bool
}

pub struct Metadata implements IClone {
pub:
	reasoning_items []ReasoningItem
}

pub struct ReasoningDetails implements IClone {
pub:
	opaque ?string
	text   ?string
}

pub struct Usage implements Copy {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub struct CompletionError implements IClone {
pub:
	provider string
	code     ?string
	message  string
	category ErrorCategory
}

pub enum CompletionEventKind {
	text
	thinking
	usage
	stop
	tool_use
	tool_use_json_parse_error
	reasoning_details
	start_message
}

pub struct CompletionEvent implements IClone {
pub:
	kind             CompletionEventKind
	text             string
	signature        ?string
	usage            Usage
	stop_reason      StopReason
	tool_use         ToolUse
	details          JsonValue
	message_id       string
	tool_id          string
	tool_name        string
	raw_input        string
	json_parse_error string
}

pub struct CompletionResult implements IClone {
pub:
	event CompletionEvent
	error ?CompletionError
}

pub struct DeltaFunction implements IClone {
pub:
	name              ?string
	arguments         ?string
	thought_signature ?string
}

pub struct DeltaToolCall implements IClone {
pub:
	index    ?int
	id       ?string
	function ?DeltaFunction
}

pub struct ChatDelta implements IClone {
pub:
	content          ?string
	reasoning_opaque ?string
	reasoning_text   ?string
	tool_calls       []DeltaToolCall
}

pub struct ChatChoice implements IClone {
pub:
	delta         ?ChatDelta
	message       ?ChatDelta
	finish_reason ?string
}

pub struct ChatResponseEvent implements IClone {
pub:
	choices []ChatChoice
	usage   ?Usage
}

pub struct ProviderError implements IClone {
pub:
	code    string
	message string
}

pub enum OutputItemKind {
	message
	function_call
	reasoning
}

pub struct OutputItem implements IClone {
pub:
	kind              OutputItemKind
	id                string
	call_id           string
	name              string
	arguments         string
	thought_signature ?string
	summary           ?[]ReasoningSummary
	encrypted_content ?string
}

pub enum IncompleteReason {
	max_output_tokens
	content_filter
	other
}

pub enum ResponseEventKind {
	output_item_added
	output_text_delta
	output_item_done
	completed
	incomplete
	failed
	generic_error
	created
	unknown
}

pub struct ResponsesEvent implements IClone {
pub:
	kind              ResponseEventKind
	item              OutputItem
	delta             string
	usage             ?Usage
	incomplete_reason ?IncompleteReason
	error             ?ProviderError
}

pub enum NativeEventKind {
	chat
	responses
	mapped
}

pub struct NativeEvent implements IClone {
pub:
	kind      NativeEventKind
	chat      ChatResponseEvent
	responses ResponsesEvent
	mapped    CompletionResult
}

pub struct NativeRead implements Owned {
pub:
	pending bool
	done    bool
	event   NativeEvent
	error   ?CompletionError
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

fn ignore_release(_ u64) {}

fn (mut value NativeResource) drop() { if value.id != 0 { value.release(value.id) } }

pub struct NativeStream implements Owned {
pub mut:
	resource NativeResource
pub:
	next fn (mut NativeResource) NativeRead = missing_next
}

fn missing_next(mut _ NativeResource) NativeRead {
	panic('copilotmodel: connect upstream asynchronous stream')
}

pub enum AnthropicThinkingKind {
	disabled
	enabled
	adaptive
}

pub struct AnthropicMode implements Copy {
pub:
	thinking      bool
	budget_tokens ?u32
}

pub struct AnthropicTool implements IClone {
pub mut:
	eager_input_streaming bool
pub:
	payload JsonValue
}

pub struct AnthropicRequest implements Owned {
pub mut:
	temperature        ?f64
	tools              []AnthropicTool
	thinking           AnthropicThinkingKind
	summarized_display bool
	block_binding      ?bool
	output_effort      ?string
pub:
	payload JsonValue
}

// All native/model/library operations below are dependencies imported by Rust;
// local branching, conversion and event-mapper bodies remain in this module.
pub struct Host implements Copy {
pub:
	supports_mid_conversation_system fn (&string) bool                 = missing_mid_system
	effective_max_output_tokens      fn (&Request, ?u64) ?u64          = missing_effective
	string_contents                  fn (&Message) string              = missing_string_contents
	fix_streamed_json                fn (&string) string               = missing_fix_json
	parse_json                       fn (&string) !JsonValue           = missing_parse_json
	parse_tool_arguments             fn (&string) !JsonValue           = missing_parse_json
	encode_json                      fn (&JsonValue) !string           = missing_encode_json
	reasoning_details                fn (&JsonValue) ReasoningDetails  = missing_details
	encode_reasoning_details         fn (&ReasoningDetails) !JsonValue = missing_encode_details
	decode_metadata                  fn (&JsonValue) !Metadata         = missing_decode_metadata
	encode_metadata                  fn (&Metadata) !JsonValue         = missing_encode_metadata
	http_error_category              fn (int, &string) ErrorCategory   = missing_http_category
	debug_panic                      fn (&string)                      = default_debug_panic
	log_error                        fn (&string)                      = default_log_error
	parse_anthropic_effort           fn (&string) ?string              = missing_effort
	into_anthropic                   fn (Request, string, f64, u64, AnthropicMode, bool, &string) !AnthropicRequest = missing_anthropic
	serialize_anthropic_stream       fn (AnthropicRequest, bool) !string  = missing_serialize_anthropic
	acquire_limiter                  fn (&NativeResource) !NativeResource = missing_limiter
	stream_messages                  fn (arc.Arc[NativeResource], string, ChatLocation, bool, ?string, arc.Arc[NativeResource]) !NativeStream  = missing_messages
	stream_responses                 fn (arc.Arc[NativeResource], ResponsesRequest, ChatLocation, bool, arc.Arc[NativeResource]) !NativeStream = missing_responses
	stream_chat                      fn (arc.Arc[NativeResource], ChatRequest, ChatLocation, bool, arc.Arc[NativeResource]) !NativeStream      = missing_chat
	map_anthropic_stream             fn (NativeStream, &string, &string, arc.Arc[NativeResource]) !NativeStream = missing_map_anthropic
	stream_in_background             fn (CompletionStream, arc.Arc[NativeResource]) !CompletionStream           = missing_background
}

fn missing_mid_system(_ &string) bool {
	panic('copilotmodel: connect anthropic.supports_mid_conversation_system_messages')
}

fn missing_effective(_ &Request, _ ?u64) ?u64 {
	panic('copilotmodel: connect request.effective_max_output_tokens')
}

fn missing_string_contents(_ &Message) string {
	panic('copilotmodel: connect message.string_contents')
}

fn missing_fix_json(_ &string) string { panic('copilotmodel: connect fix_streamed_json') }

fn missing_parse_json(_ &string) !JsonValue {
	return error('copilotmodel: connect JSON/tool argument parser')
}

fn missing_encode_json(_ &JsonValue) !string {
	return error('copilotmodel: connect serde JSON encoding')
}

fn missing_details(_ &JsonValue) ReasoningDetails {
	panic('copilotmodel: connect JSON reasoning-detail field reader')
}

fn missing_encode_details(_ &ReasoningDetails) !JsonValue {
	return error('copilotmodel: connect reasoning-detail JSON encoding')
}

fn missing_decode_metadata(_ &JsonValue) !Metadata {
	return error('copilotmodel: connect reasoning metadata JSON decoding')
}

fn missing_encode_metadata(_ &Metadata) !JsonValue {
	return error('copilotmodel: connect reasoning metadata JSON encoding')
}

fn missing_http_category(_ int, _ &string) ErrorCategory {
	panic('copilotmodel: connect ProviderErrorCategory.from_http_status')
}

fn default_debug_panic(message &string) {
	$if debug {
		panic(*message)
	}
}

fn default_log_error(message &string) { eprintln(*message) }

fn missing_effort(_ &string) ?string { panic('copilotmodel: connect Anthropic Effort parsing') }

fn missing_anthropic(_ Request, _ string, _ f64, _ u64, _ AnthropicMode, _ bool, _ &string) !AnthropicRequest {
	return error('copilotmodel: connect into_anthropic with Legacy prompt cache, no top-p and no metadata')
}

fn missing_serialize_anthropic(_ AnthropicRequest, _ bool) !string {
	return error('copilotmodel: connect Anthropic StreamingRequest serialization')
}

fn missing_limiter(_ &NativeResource) !NativeResource {
	return error('copilotmodel: connect RateLimiter.stream permit')
}

fn missing_messages(_ arc.Arc[NativeResource], _ string, _ ChatLocation, _ bool, _ ?string, _ arc.Arc[NativeResource]) !NativeStream {
	return error('copilotmodel: connect CopilotChat.stream_messages')
}

fn missing_responses(_ arc.Arc[NativeResource], _ ResponsesRequest, _ ChatLocation, _ bool, _ arc.Arc[NativeResource]) !NativeStream {
	return error('copilotmodel: connect CopilotChat.stream_response')
}

fn missing_chat(_ arc.Arc[NativeResource], _ ChatRequest, _ ChatLocation, _ bool, _ arc.Arc[NativeResource]) !NativeStream {
	return error('copilotmodel: connect CopilotChat.stream_completion')
}

fn missing_map_anthropic(_ NativeStream, _ &string, _ &string, _ arc.Arc[NativeResource]) !NativeStream {
	return error('copilotmodel: connect AnthropicEventMapper and background executor')
}

fn missing_background(_ CompletionStream, _ arc.Arc[NativeResource]) !CompletionStream {
	return error('copilotmodel: connect background stream executor')
}
