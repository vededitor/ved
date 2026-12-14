// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/anthropic/src/completion.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Typed representations of sibling protocol types; every variant field remains
// available at the boundary, and owning records move under -ownership.
module anthropiccompletion

import sync.arc

pub const compaction_state_format = 'anthropic.messages.encrypted-content.v1'

pub enum AnthropicPromptCacheMode {
	disabled
	legacy
	automatic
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
	compaction_summary
	compaction_provider_state
	reasoning_effort
}

pub enum PartKind {
	text
	image
}

pub enum Effort {
	low
	medium
	high
	xhigh
	max
}

pub enum ModelModeKind {
	standard
	thinking
	adaptive_thinking
}

pub enum ThinkingKind {
	disabled
	between_tools
	enabled
	adaptive
}

pub enum ToolChoice {
	auto
	any
	none
}

pub enum Speed {
	standard
	fast
	ultrafast
}

pub enum StopKind {
	end_turn
	max_tokens
	tool_use
	refusal
}

pub struct CacheControl {
pub:
	ttl_one_hour bool
}

pub struct ModelMode {
pub:
	kind          ModelModeKind
	budget_tokens ?u64
}

pub struct Thinking {
pub:
	kind                          ThinkingKind
	budget_tokens                 ?u64
	summarized_display            bool
	drop_block_on_prefix_mismatch bool
}

pub struct ThinkingTypes {
pub:
	adaptive_supported      bool
	enabled_supported       bool
	disabled_supported      ?bool
	between_tools_supported ?bool
}

pub struct ProviderCompactionState implements IClone {
pub:
	provider_id string
	format      string
	payload     arc.Arc[string]
}

pub struct CompactedContext implements IClone {
pub:
	provider_state_only bool
	content             string
	provider_state      OptionalProviderState
}

pub struct ContentPart implements IClone {
pub:
	kind  PartKind
	text  string
	image string
}

pub struct MessageContent implements IClone {
pub:
	kind         ContentKind
	text         string
	signature    ?string
	id           string
	name         string
	json_input   string = '{}'
	custom_input bool
	parts        []ContentPart
	is_error     bool
	context      CompactedContext
	vendor       string
	effort       string
}

pub struct RequestContent implements IClone {
pub mut:
	kind              ContentKind
	text              string
	signature         string
	id                string
	name              string
	json_input        string = '{}'
	parts             []ContentPart
	plain_result      ?string
	is_error          bool
	image_type        string
	media_type        string
	encrypted_content EncryptedContent
	cache_control     ?CacheControl
}

pub struct ContentConversion implements IClone {
pub:
	present bool
	content RequestContent
}

pub struct RequestMessage implements IClone {
pub:
	role    Role
	content []MessageContent
	cache   bool
}

pub struct Message implements IClone {
pub mut:
	role          Role
	content       []RequestContent
	output_effort ?Effort
}

pub struct RequestTool implements IClone {
pub:
	name                string
	description         string
	input_schema        string = '{}'
	use_input_streaming bool
	custom              bool
}

pub struct Tool implements IClone {
pub mut:
	name                  string
	description           string
	input_schema          string
	eager_input_streaming bool
	cache_control         ?CacheControl
}

pub struct LanguageModelRequest implements IClone {
pub:
	messages          []RequestMessage
	tools             []RequestTool
	max_output_tokens ?u64
	thinking_allowed  bool = true
	thinking_effort   ?string
	temperature       ?f32
	tool_choice       ?ToolChoice
	speed             ?Speed
	compact_at_tokens ?u64
}

pub struct Request implements IClone {
pub:
	model                string
	messages             []Message
	max_tokens           u64
	system               ?string
	system_cache_control ?CacheControl
	cache_control        ?CacheControl
	thinking             ?Thinking
	tools                []Tool
	tool_choice          ?ToolChoice
	output_effort        ?Effort
	speed                ?Speed
	temperature          ?f32
	compact_at_tokens    ?u64
	// Unset source request fields remain explicit for serialization adapters.
	metadata               ?string
	stop_sequences         []string
	top_k                  ?u32
	top_p                  ?f32
	pause_after_compaction ?bool
}

pub struct ModelCapabilities {
pub:
	requires_adaptive_thinking  bool
	supports_system_updates     bool
	supports_per_message_effort bool
	binds_thinking_blocks       bool
	rejects_custom_temperature  bool
	thinking_opt_out            ?ThinkingKind
}

// Source helpers from anthropic.rs and language_model_core::util are external
// adapters. Missing callbacks fail explicitly; fixtures can provide exact data.
pub struct Host {
pub:
	model_capabilities   fn (&string) !ModelCapabilities              = missing_capabilities
	fix_streamed_json    fn (&string) !string                         = missing_json
	parse_json           fn (&string) !string                         = missing_json
	parse_tool_arguments fn (&string) !string                         = missing_json
	map_error            fn (&ProviderError, &string) CompletionError = missing_error_mapper
	log                  fn (&string) = discard_log
}

fn missing_capabilities(_ &string) !ModelCapabilities {
	return error('anthropiccompletion: model capability helpers are not connected')
}

fn missing_json(_ &string) !string {
	return error('anthropiccompletion: language-model JSON parser/repair helper is not connected')
}

fn missing_error_mapper(value &ProviderError, provider &string) CompletionError {
	return CompletionError{ kind: .adapter_unavailable, provider: provider.clone(), message: 'anthropiccompletion: provider error mapper is not connected: ${value.message}' }
}

fn discard_log(message &string) { eprintln(*message) }

pub struct UsageIteration implements IClone {
pub:
	input_tokens                ?u64
	output_tokens               ?u64
	cache_creation_input_tokens ?u64
	cache_read_input_tokens     ?u64
}

pub struct Usage implements IClone {
pub mut:
	input_tokens                ?u64
	output_tokens               ?u64
	cache_creation_input_tokens ?u64
	cache_read_input_tokens     ?u64
	iterations                  ?[]UsageIteration
}

pub struct TokenUsage {
pub mut:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub struct StopReason implements IClone {
pub:
	kind           StopKind
	refusal_reason string
	categories     []string
	stage          ?string
}

pub enum CompletionKind {
	queued
	started
	text
	thinking
	redacted_thinking
	tool_use
	tool_use_json_parse_error
	start_message
	reasoning_details
	input_transformations
	compaction_started
	compaction_summary_delta
	compaction_finished
	compaction_failed
	usage_update
	stop
	failure
}

pub enum ErrorKind {
	other
	stream_ended_unexpectedly
	adapter_unavailable
	provider
}

pub struct CompletionError implements IClone {
pub:
	kind     ErrorKind
	provider string
	message  string
}

pub struct CompletionEvent implements IClone {
pub:
	kind                  CompletionKind
	text                  string
	signature             ?string
	id                    string
	name                  string
	input                 string
	raw_input             string
	is_input_complete     bool
	json_parse_error      string
	context               CompactedContext
	usage                 TokenUsage
	stop_reason           StopReason
	input_transformations []string
	error                 CompletionError
}

pub enum WireKind {
	content_block_start
	content_block_delta
	content_block_stop
	message_start
	message_delta
	message_stop
	error
	transport_error
	other
}

pub enum DeltaKind {
	text
	thinking
	signature
	compaction
	input_json
}

pub struct ProviderError implements IClone {
pub:
	is_api  bool
	code    string
	message string
	status  ?int
}

pub struct WireEvent implements IClone {
pub:
	kind                  WireKind
	index                 int
	block_kind            ContentKind
	delta_kind            DeltaKind
	text                  string
	id                    string
	name                  string
	content               ?string
	encrypted_content     ?string
	usage                 Usage
	stop_reason           ?string
	stop_category         ?string
	input_transformations []string
	error                 ProviderError
}

pub struct RawToolUse implements IClone {
pub mut:
	id         string
	name       string
	input_json string
}

pub struct RawCompaction implements IClone {
pub mut:
	summary           string
	encrypted_content EncryptedContent
}

pub struct AnthropicEventMapper implements Owned {
pub mut:
	tool_uses_by_index   map[int]RawToolUse
	compactions_by_index map[int]RawCompaction
	usage                Usage
	stop_reason          StopReason
pub:
	provider_name          string
	compaction_state_owner string
	host                   Host
}

pub fn new(provider_name string, compaction_state_owner string, host Host) AnthropicEventMapper {
	return AnthropicEventMapper{ provider_name: provider_name, compaction_state_owner: compaction_state_owner, host: host }
}

pub struct StreamPoll implements IClone {
pub:
	done  bool
	event WireEvent
}

pub struct NativeStream implements Owned {
pub:
	state string
	poll  fn (&string, int) !StreamPoll = missing_stream_poll
}

pub struct EventStream implements Owned {
mut:
	index int
pub:
	events []WireEvent
	native ?arc.Arc[NativeStream]
}

pub fn event_stream(events []WireEvent) EventStream { return EventStream{ events: events } }

pub fn native_stream(state string, poll fn (&string, int) !StreamPoll) EventStream {
	return EventStream{ native: arc.new(NativeStream{ state: state, poll: poll }) }
}

pub struct MappedStream implements Owned {
mut:
	mapper  AnthropicEventMapper
	source  EventStream
	pending []CompletionEvent
	index   int
}

pub struct CompactionResult implements IClone {
pub:
	context CompactedContext
	usage   TokenUsage
}

fn missing_stream_poll(_ &string, _ int) !StreamPoll {
	return error('anthropiccompletion: native stream poll is not connected')
}

// Passing a borrowed optional owning projection through this value boundary
// creates an independent owner before unpacking it; no parent field is moved.
fn owned_option[T](value ?T) ?T { return value }

// Explicit option wrappers keep shared owners directly visible to V's move
// checker. Absent wrappers contain no Arc allocation and never clone it.
pub struct OptionalProviderState implements IClone {
pub:
	present bool
	states  []ProviderCompactionState
}

pub fn (optional &OptionalProviderState) clone() OptionalProviderState {
	if !optional.present { return OptionalProviderState{} }
	return OptionalProviderState{ present: true, states: [optional.states[0].clone()] }
}

pub fn optional_provider_state(state ProviderCompactionState) OptionalProviderState {
	return OptionalProviderState{ present: true, states: [state] }
}
