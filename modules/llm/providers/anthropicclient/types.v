// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicclient

import sync.arc

pub const anthropic_api_url = 'https://api.anthropic.com'
pub const fast_mode_beta_header = 'fast-mode-2026-02-01'
pub const fable_model_id_prefix = 'claude-fable-5'
pub const fable_fallback_model_id = 'claude-opus-4-8'
pub const thinking_binding_controls_beta_header = 'thinking-binding-controls-2026-08-01'
pub const compaction_beta_header = 'compact-2026-01-12'
pub const per_message_effort_beta_header = 'mid-conversation-output-config-2026-07-01'
pub const min_compaction_trigger_tokens = u64(50000)

pub enum ModelModeKind {
	standard
	thinking
	adaptive_thinking
}

pub struct AnthropicModelMode implements IClone {
pub:
	kind          ModelModeKind
	budget_tokens ?u32
}

pub struct SupportedCapability implements IClone {
pub:
	supported bool
}

pub struct ContextManagementCapability implements IClone {
pub:
	supported        bool
	compact_20260112 ?SupportedCapability
}

pub struct ThinkingCapability implements IClone {
pub:
	supported bool
	types     ?ThinkingTypes
}

pub struct ThinkingTypes implements IClone {
pub:
	adaptive      SupportedCapability
	enabled       SupportedCapability
	disabled      ?SupportedCapability
	between_tools ?SupportedCapability
}

pub struct EffortCapability implements IClone {
pub:
	supported bool
	low       ?SupportedCapability
	medium    ?SupportedCapability
	high      ?SupportedCapability
	max       ?SupportedCapability
	xhigh     ?SupportedCapability
}

pub struct ModelCapabilities implements IClone {
pub:
	context_management ?ContextManagementCapability
	thinking           ?ThinkingCapability
	image_input        ?SupportedCapability
	effort             ?EffortCapability
}

pub struct Model implements IClone, Drop {
pub:
	id                         string
	display_name               string
	max_input_tokens           u64
	max_output_tokens          u64
	default_temperature        f32
	mode                       AnthropicModelMode
	thinking_types             ?ThinkingTypes
	supports_thinking          bool
	supports_adaptive_thinking bool
	supports_images            bool
	supports_speed             bool
	supports_compaction        bool
	supported_effort_levels    []Effort
	// Zero or one owned string preserves Option without a borrowed smartcast.
pub mut:
	tool_override      []string
	extra_beta_headers []string
}

pub fn (mut model Model) drop() {
	unsafe { model.id.free() }
	unsafe { model.display_name.free() }
	unsafe { model.supported_effort_levels.free() }
	model.tool_override = []string{}
	model.extra_beta_headers = []string{}
}

pub struct ListModelEntry implements IClone {
pub:
	id               string
	display_name     string
	max_input_tokens u64
	max_tokens       u64
	capabilities     ?ModelCapabilities
}

pub struct ApiListModelEntry implements IClone {
pub:
	id               string
	display_name     string
	max_input_tokens ?u64
	max_tokens       ?u64
	capabilities     ?ModelCapabilities
}

pub struct ListModelsResponse implements IClone {
pub:
	data []ApiListModelEntry
}

pub enum CacheControlType {
	ephemeral
}

pub enum CacheTtl {
	five_minutes
	one_hour
}

pub struct CacheControl implements IClone {
pub:
	cache_type CacheControlType
	ttl        ?CacheTtl
}

pub enum Role {
	user
	assistant
	system
}

pub enum ContentKind {
	text
	thinking
	redacted_thinking
	image
	tool_use
	tool_result
	compaction
}

pub struct ImageSource implements IClone {
pub:
	source_type string
	media_type  string
	data        string
}

pub enum ToolResultKind {
	plain
	multipart
}

pub enum ToolResultPartKind {
	text
	image
}

pub struct ToolResultPart implements IClone {
pub:
	kind   ToolResultPartKind
	text   string
	source ImageSource
}

pub struct ToolResultContent implements IClone {
pub:
	kind  ToolResultKind
	text  string
	parts []ToolResultPart
}

// Optional Arc strings have zero or one real retained owner. Custom cloning
// retains the allocation once, including when nested inside content/events.
pub struct SharedText implements IClone {
pub:
	values []arc.Arc[string]
}

pub fn shared_text(value string) SharedText { return SharedText{ values: [arc.new(value)] } }

pub fn (value &SharedText) clone() SharedText {
	if value.values.len == 0 { return SharedText{} }
	return SharedText{ values: [value.values[0].clone()] }
}

pub fn (value &SharedText) is_present() bool { return value.values.len > 0 }

pub fn (value &'a SharedText) get['a]() ?&'a string {
	if value.values.len == 0 { return none }
	return value.values[0].get()
}

pub struct RequestContent implements IClone {
pub:
	kind              ContentKind
	text              string
	thinking          string
	signature         string
	data              string
	source            ImageSource
	id                string
	name              string
	input_json        string = '{}'
	tool_use_id       string
	is_error          bool
	tool_result       ToolResultContent
	content           SharedText
	encrypted_content SharedText
	cache_control     ?CacheControl
}

pub struct ResponseContent implements IClone {
pub:
	kind              ContentKind
	text              string
	thinking          string
	data              string
	id                string
	name              string
	input_json        string = '{}'
	content           SharedText
	encrypted_content SharedText
}

pub struct Message implements IClone {
pub:
	role          Role
	content       []RequestContent
	output_config ?OutputConfig
}

pub struct Tool implements IClone {
pub:
	name                  string
	description           string
	input_schema          string = '{}'
	eager_input_streaming bool
	cache_control         ?CacheControl
}

pub enum ToolChoiceKind {
	auto
	any
	tool
	none
}

pub struct ToolChoice implements IClone {
pub:
	kind ToolChoiceKind
	name string
}

pub enum ThinkingKind {
	enabled
	adaptive
	disabled
	between_tools
}

pub enum AdaptiveThinkingDisplay {
	omitted
	summarized
}

pub enum PrefixMismatchBehavior {
	drop_block
}

pub struct ThinkingBlockBinding implements IClone {
pub:
	prefix_mismatch_behavior PrefixMismatchBehavior
}

pub struct Thinking implements IClone {
pub:
	kind          ThinkingKind
	budget_tokens ?u32
	display       ?AdaptiveThinkingDisplay
	block_binding ?ThinkingBlockBinding
}

pub enum Effort {
	low
	medium
	high
	xhigh
	max
}

pub struct OutputConfig implements IClone {
pub:
	effort ?Effort
}

pub enum SystemKind {
	text
	content
}

pub struct StringOrContents implements IClone {
pub:
	kind    SystemKind
	text    string
	content []RequestContent
}

pub struct CompactionTrigger implements IClone {
pub:
	value u64
}

pub struct ContextManagementEdit implements IClone {
pub:
	trigger                ?CompactionTrigger
	pause_after_compaction ?bool
}

pub struct ContextManagement implements IClone {
pub:
	edits []ContextManagementEdit
}

pub struct Metadata implements IClone {
pub:
	user_id ?string
}

pub enum Speed {
	standard
	fast
}

pub enum CoreSpeed {
	standard
	fast
	ultrafast
}

pub struct Request implements Owned, IClone {
pub mut:
	model              string
	max_tokens         u64
	messages           []Message
	tools              []Tool
	thinking           ?Thinking
	tool_choice        ?ToolChoice
	system             ?StringOrContents
	cache_control      ?CacheControl
	context_management ?ContextManagement
	metadata           ?Metadata
	output_config      ?OutputConfig
	stop_sequences     []string
	speed              ?Speed
	temperature        ?f32
	top_k              ?u32
	top_p              ?f32
}

pub struct CountTokensRequest implements Owned, IClone {
pub:
	model              string
	messages           []Message
	tools              []Tool
	tool_choice        ?ToolChoice
	system             ?StringOrContents
	thinking           ?Thinking
	context_management ?ContextManagement
}

pub struct StreamingRequest implements Owned {
pub:
	base   Request
	stream bool
}

pub enum UsageIterationType {
	compaction
	message
	unknown
}

pub struct UsageIteration implements IClone {
pub:
	iteration_type              UsageIterationType
	input_tokens                ?u64
	output_tokens               ?u64
	cache_creation_input_tokens ?u64
	cache_read_input_tokens     ?u64
}

pub struct Usage implements IClone {
pub:
	input_tokens                ?u64
	output_tokens               ?u64
	cache_creation_input_tokens ?u64
	cache_read_input_tokens     ?u64
	iterations                  ?[]UsageIteration
}

// The sibling InputTransformation schema is retained as validated JSON text.
pub struct InputTransformation implements IClone {
pub:
	json string
}

pub struct Response implements IClone {
pub:
	id                    string
	response_type         string
	role                  Role
	content               []ResponseContent
	model                 string
	stop_reason           ?string
	stop_sequence         ?string
	usage                 Usage
	input_transformations []InputTransformation
}

pub enum EventKind {
	message_start
	content_block_start
	content_block_delta
	content_block_stop
	message_delta
	message_stop
	ping
	error
}

pub enum DeltaKind {
	text_delta
	thinking_delta
	signature_delta
	input_json_delta
	compaction_delta
}

pub struct ContentDelta implements IClone {
pub:
	kind              DeltaKind
	text              string
	thinking          string
	signature         string
	partial_json      string
	content           SharedText
	encrypted_content SharedText
}

pub struct RefusalStopDetails implements IClone {
pub:
	category ?string
}

pub struct MessageDelta implements IClone {
pub:
	stop_reason   ?string
	stop_sequence ?string
	stop_details  ?RefusalStopDetails
}

pub struct Event implements IClone {
pub:
	kind          EventKind
	message       Response
	index         u64
	content_block ResponseContent
	delta         ContentDelta
	message_delta MessageDelta
	usage         Usage
	error         ApiError
}

pub enum AnthropicErrorKind {
	serialize_request
	build_request_body
	http_send
	deserialize_response
	read_response
	http_response_error
	rate_limit
	server_overloaded
	api_error
}

pub struct AnthropicError implements IClone, IError {
pub:
	kind        AnthropicErrorKind
	message     string
	host        string
	status      ?int
	retry_after ?u64
	api_error   ApiError
}

pub fn (value &AnthropicError) msg() string { return value.message.clone() }

pub fn (value &AnthropicError) code() int { return int(value.kind) }

pub struct ApiError implements IClone {
pub:
	error_type string
	message    string
}

pub enum ApiErrorCode {
	invalid_request_error
	authentication_error
	billing_error
	permission_error
	not_found_error
	conflict_error
	request_too_large
	rate_limit_error
	timeout_error
	api_error
	overloaded_error
}

pub enum ProviderErrorCategory {
	invalid_request
	authentication
	payment_required
	permission
	endpoint_not_found
	conflict
	prompt_too_large
	rate_limit
	timeout
	internal_server
	overloaded
	other
}

pub enum CompletionErrorKind {
	serialize_request
	build_request_body
	http_send
	deserialize_response
	api_read_response_error
	http_status
	provider_response
}

// Typed projection of language_model_core's constructors. HTTP status
// classification is deliberately retained as its own external boundary.
pub struct CompletionError implements IClone {
pub:
	kind        CompletionErrorKind
	provider    string
	host        string
	status      ?int
	message     string
	api_code    ?string
	retry_after ?u64
	category    ProviderErrorCategory
	tokens      ?u64
}

fn owned_option[T](value ?T) ?T {
	if item := value {
		$if T is $struct {
			return item.clone()
		} $else $if T is string {
			return item.clone()
		} $else {
			return item
		}
	}
	return none
}
