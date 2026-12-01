// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed language_models_cloud.rs at 1ee5d079.
module cloudmodels

import sync.arc

pub const provider_id = 'zed.dev'
pub const provider_display_name = 'Zed'
pub const expired_token_header = 'x-zed-expired-token'
pub const outdated_token_header = 'x-zed-outdated-token'
pub const status_request_header = 'x-zed-client-supports-status-messages'
pub const stream_end_request_header = 'x-zed-client-supports-stream-ended-request-completion-status'
pub const status_response_header = 'x-zed-server-supports-status-messages'
pub const fable_model_prefix = 'claude-fable-5'
pub const fable_fallback_model_id = 'claude-opus-4-8'

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub struct Number implements Copy {
pub:
	present bool
	value   u64
}

pub fn some_number(value u64) Number { return Number{ present: true, value: value } }

pub struct OptionalBool implements Copy {
pub:
	present bool
	value   bool
}

pub struct Seconds implements Copy {
pub:
	present bool
	value   f64
}

pub enum Provider {
	anthropic
	open_ai
	google
	x_ai
}

pub enum ThinkingMode {
	default_mode
	thinking
	adaptive_thinking
}

pub enum ModelModeKind {
	default_mode
	thinking
}

pub struct TokenBudget implements Copy {
pub:
	present bool
	value   u32
}

// BEGIN translated source comments L193-L193
// The optional reasoning-token budget must be lower than the model's max_output_tokens.
// END translated source comments
pub struct ModelMode implements Copy {
pub:
	kind          ModelModeKind
	budget_tokens TokenBudget
}

pub struct AnthropicModelMode implements Copy {
pub:
	kind          ThinkingMode
	budget_tokens TokenBudget
}

pub struct EffortLevel implements IClone {
pub:
	name                        string
	value                       string
	is_default                  OptionalBool
	supports_disabling_thinking OptionalBool
}

pub struct CloudModel implements IClone {
pub:
	provider                        Provider
	id                              string
	display_name                    string
	is_latest                       bool
	max_token_count                 u64
	max_token_count_in_max_mode     Number
	max_output_tokens               u64
	supports_tools                  bool
	supports_images                 bool
	supports_thinking               bool
	supports_disabling_thinking     bool
	supports_fast_mode              bool
	supports_server_side_compaction bool
	supported_effort_levels         []EffortLevel
	supports_streaming_tools        bool
	supports_parallel_tool_calls    bool
	is_disabled                     bool
	disabled_reason                 Text
}

pub struct LanguageModelEffortLevel implements IClone {
pub:
	name                        string
	value                       string
	is_default                  bool
	supports_disabling_thinking OptionalBool
}

pub enum CompactionStrategy {
	rebuild_prompt
	preserve_request_prefix
}

pub struct ToolChoiceSupport implements Copy {
pub:
	auto bool = true
	none bool = true
	any  bool
}

pub struct LanguageModel implements IClone {
pub:
	id                                        string
	name                                      string
	provider_id                               string = provider_id
	provider_name                             string = provider_display_name
	upstream_provider_id                      string
	upstream_provider_name                    string
	telemetry_id                              string
	max_token_count                           u64
	is_latest                                 bool
	disabled_reason                           Text
	requires_data_retention                   bool
	refusal_fallback_model_id                 Text
	supports_tools                            bool
	supports_images                           bool
	supports_thinking                         bool
	supports_disabling_thinking               bool
	supports_fast_mode                        bool
	supports_ultrafast_mode                   bool
	supports_system_prompt_updates            bool
	supports_server_side_compaction           bool
	supports_explicit_compaction              bool
	supports_explicit_compaction_output_limit bool
	minimum_explicit_compaction_input_tokens  Number
	supported_effort_levels                   []LanguageModelEffortLevel
	supports_streaming_tools                  bool
	tool_choice_support                       ToolChoiceSupport
	prompt_compaction_strategy                CompactionStrategy
	supports_split_token_display              bool
	max_output_tokens                         Number
}

pub struct ListModelsResponse implements IClone {
pub:
	models             []CloudModel
	default_model      Text
	default_fast_model Text
	recommended_models []string
}

// Arc leases share immutable configurations exactly as Rust Arc<Model> does.
pub struct ModelLease implements Owned, IClone, Drop {
	core arc.Arc[CloudModel]
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Owned, Drop {
	id  u64
	api NativeApi
}

pub struct LimiterSet implements Owned, IClone, Drop {
	core arc.Arc[LimiterCore]
}

struct LimiterCore implements Owned, Drop {
	id   u64
	host Host
}

pub struct CloudModelProvider implements Owned, Drop {
mut:
	host                Host
	app_version         Text
	model_list          []ModelLease
	default_models      []ModelLease
	default_fast_models []ModelLease
	recommendations     []ModelLease
	limiters            LimiterSet
}

pub struct AuthContext implements IClone {
pub:
	id      u64
	payload string
}

pub enum ClientApiErrorKind {
	unauthorized
	not_signed_in
	server_error
	connection_failed
	invalid_response
	request_build_failed
}

pub struct ClientApiError implements IClone {
pub:
	kind   ClientApiErrorKind
	status int
	body   string
	detail string
}

// BEGIN translated source comments L79-L79
// The token variant records that the token provider could not supply an LLM token.
// END translated source comments
pub enum RequestErrorKind {
	token
	build_request
	send
}

// BEGIN translated source comments L75-L76
// Why an authenticated request to the Zed LLM service failed before a response arrived.
// END translated source comments
pub struct LlmRequestError implements IClone {
pub:
	kind        RequestErrorKind
	token_error ClientApiError
	detail      string
}

pub enum ErrorCategory {
	authentication
	payment_required
	rate_limit
	internal_server
	invalid_request
	endpoint_not_found
	permission
	content_policy
	conflict
	timeout
	overloaded
	prompt_too_large
	invalid_encrypted_content
	other
}

pub struct ProviderCategory implements Copy {
pub:
	kind   ErrorCategory = .other
	tokens Number
}

pub enum CompletionErrorKind {
	provider_response
	http_send
	other
	serialize_request
	api_read_response
	deserialize_response
	data_retention_consent_required
	unavailable
	stream_ended_unexpectedly
}

pub struct CompletionError implements IClone {
pub:
	kind            CompletionErrorKind
	provider        string = provider_display_name
	status          Number
	error_code      Text
	detail          string
	host            string
	retry_after     Seconds
	category        ErrorCategory = .other
	category_tokens Number
}

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct HttpRequest implements IClone {
pub:
	method  string
	url     string
	headers []Header
	body    string
}

pub struct Url implements IClone {
pub:
	serialized string
	host       Text
}

// Native send transfers the response body ID. ResponseBody owns and closes it.
pub struct NativeResponse implements IClone {
pub:
	status  int
	headers []Header
	body_id u64
}

pub struct ResponseBody implements Owned, Drop {
mut:
	host   Host
	id     u64
	closed bool
}

pub struct HttpResponse implements Owned {
pub:
	status  int
	headers []Header
mut:
	body ResponseBody
}

pub struct PerformLlmCompletionResponse implements Owned {
pub:
	includes_status_messages bool
	response                 HttpResponse
}

pub enum StatusMessages {
	request
	omit
}

pub struct ApiError implements IClone {
pub:
	status  int
	body    string
	headers []Header
}

// BEGIN translated source comments L418-L427
// An error response from Zed's cloud API.
//
// Example upstream HTTP error JSON:
// ```json
// {
//   "code": "upstream_http_error",
//   "message": "Received an error from the Anthropic API: upstream connect error or disconnect/reset before headers, reset reason: connection timeout",
//   "upstream_status": 503
// }
// ```
// END translated source comments
pub struct CloudApiError implements IClone {
pub:
	code            string
	message         string
	upstream_status Number
	retry_after     Seconds
}

// The sibling language_model::LanguageModelRequest is an owned opaque payload
// plus the exact fields read or changed in this source. Converters must consume
// payload_json together with these fields, rather than ignoring the overrides.
pub struct LanguageModelRequest implements IClone {
pub mut:
	thread_id         Text
	prompt_id         Text
	thinking_allowed  bool
	thinking_effort   Text
	max_output_tokens Number
	speed             Text
	payload_json      string
}

pub enum RequestProtocol {
	anthropic
	open_ai_responses
	open_ai_chat
	google
}

pub struct ConversionOptions implements IClone {
pub:
	protocol                        RequestProtocol
	model                           string
	provider_id                     string
	temperature                     f64
	max_output_tokens               u64
	mode                            AnthropicModelMode
	parallel_tool_calls             bool
	allows_per_message_effort       bool
	supports_prompt_cache_key       bool
	model_max_output_tokens         Number
	default_reasoning_effort        Text
	supports_none_reasoning_effort  bool
	automatic_prompt_cache          bool
	max_completion_tokens_parameter bool
	thinking_types_json             Text
	interleaved_reasoning           bool
}

pub struct ReasoningConfig implements IClone {
pub:
	present      bool
	effort       string
	summary_auto bool
}

pub struct ProviderRequest implements IClone {
pub mut:
	model        string
	payload_json string
	speed        Text
	reasoning    ReasoningConfig
}

pub struct CompletionBody implements IClone {
pub:
	thread_id             Text
	prompt_id             Text
	provider              Provider
	model                 string
	provider_request      ProviderRequest
	provider_request_json string
}

pub enum RequestStatusKind {
	queued
	started
	keep_alive
	failed
	stream_ended
	unknown
}

pub struct RequestStatus implements IClone {
pub:
	kind        RequestStatusKind
	position    u64
	code        string
	message     string
	request_id  string
	retry_after Seconds
}

pub enum CloudEventKind {
	event
	status
}

pub struct CloudEvent implements IClone {
pub:
	kind         CloudEventKind
	payload_json string
	status       RequestStatus
}

pub enum StreamErrorKind {
	read
	deserialize
}

// BEGIN translated source comments L1345-L1349
// A failure while reading the streamed completion response body.
//
// Keep a typed read/deserialize error so consumers can attach the provider
// and construct a structured CompletionError without a runtime downcast.
// END translated source comments
pub struct ResponseStreamError implements IClone {
pub:
	kind   StreamErrorKind
	detail string
}

pub enum PollKind {
	pending
	item
	done
}

pub struct NativeLine implements IClone {
pub:
	kind PollKind
	line string
}

pub struct RawPoll implements IClone {
pub:
	kind   PollKind
	failed bool
	error  ResponseStreamError
	event  CloudEvent
}

pub enum ResponseCodec {
	anthropic_event
	open_ai_response_event
	google_event
	chat_completion_event
	open_ai_compacted_response
}

pub struct ResponseLines implements Owned {
mut:
	response                 HttpResponse
	includes_status_messages bool
	done                     bool
	codec                    ResponseCodec
}

pub enum CompletionEventKind {
	opaque
	queued
	started
}

pub struct CompletionEvent implements IClone {
pub:
	kind         CompletionEventKind
	position     u64
	payload_json string
}

pub struct CompletionItem implements IClone {
pub:
	failed bool
	error  CompletionError
	event  CompletionEvent
}

pub struct CompletionPoll implements IClone {
pub:
	kind PollKind
	item CompletionItem
}

pub struct CompletionStream implements Owned, Drop {
	core arc.Arc[StreamCore]
}

struct StreamState {
mut:
	lines            ResponseLines
	saw_stream_ended bool
	done             bool
	pending          []CompletionItem
}

struct StreamCore implements Owned, Drop {
	host       Host
	mapper_id  u64
	permit_id  u64
	provider   string
	background bool
	data       shared StreamState
	limiters   LimiterSet
}

pub struct CompactionResult implements IClone {
pub:
	context_json string
	usage_json   string
}
