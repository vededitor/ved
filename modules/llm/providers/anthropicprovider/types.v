// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

import sync.arc

pub const provider_id = 'anthropic'
pub const provider_name = 'Anthropic'
pub const api_key_env_var_name = 'ANTHROPIC_API_KEY'
pub const reserved_header_names = ['X-Api-Key', 'Anthropic-Version', 'Anthropic-Beta']
// Constants from the pinned sibling crates/anthropic/src/anthropic.rs.
pub const default_api_url = 'https://api.anthropic.com'
pub const fast_mode_beta_header = 'fast-mode-2026-02-01'
pub const thinking_binding_controls_beta_header = 'thinking-binding-controls-2026-08-01'
pub const fable_model_id_prefix = 'claude-fable-5'
pub const fable_fallback_model_id = 'claude-opus-4-8'
pub const min_compaction_trigger_tokens = u64(50000)

pub enum ModeKind {
	default
	thinking
	adaptive
}

pub struct ModelMode implements Copy {
pub:
	kind          ModeKind
	budget_tokens ?u32
}

pub enum Effort {
	low
	medium
	high
	xhigh
	max
}

pub struct ThinkingTypes implements IClone {
pub:
	native []u8
}

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct CustomHeaders implements IClone {
pub:
	values []Header
}

pub struct AvailableModel implements IClone {
pub:
	name                string
	display_name        ?string
	max_tokens          u64
	max_output_tokens   ?u64
	default_temperature ?f32
	mode                ?ModelMode
	supports_fast_mode  ?bool
	extra_beta_headers  []string
	tool_override       ?string
}

pub struct AnthropicSettings implements IClone {
pub:
	api_url string
	/// Extend Zed's list of Anthropic models.
	available_models []AvailableModel
	/// User-configured headers added to every Anthropic request.
	custom_headers CustomHeaders
}

pub struct Model implements IClone {
pub:
	id                         string
	display_name               string
	max_input_tokens           u64
	max_output_tokens          u64
	default_temperature        f32
	mode                       ModelMode
	thinking_types             ?ThinkingTypes
	supports_thinking          bool
	supports_adaptive_thinking bool
	supports_images            bool
	supports_speed             bool
	supports_compaction        bool
	supported_effort_levels    []Effort
	tool_override              ?string
	extra_beta_headers         []string
}

pub struct ModelMap {
pub:
	values map[string]Model
}

pub struct ModelList {
pub mut:
	values []Model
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
	none bool
	any  bool
}

pub struct LanguageModel implements IClone {
pub mut:
	id                                        string
	name                                      string
	provider_id                               string
	provider_name                             string
	telemetry_id                              string
	max_input_tokens                          u64
	supports_tools                            bool
	supports_images                           bool
	supports_streaming_tools                  bool
	tool_choice_support                       ToolChoiceSupport
	supports_thinking                         bool
	supports_fast_mode                        bool
	supports_ultrafast_mode                   bool
	refusal_fallback_model_id                 ?string
	supports_server_side_compaction           bool
	supports_explicit_compaction              bool
	supports_explicit_compaction_output_limit bool
	minimum_explicit_compaction_input_tokens  ?u64
	supported_effort_levels                   []EffortLevel
	max_output_tokens                         ?u64
	// The native constructor preserves its other language_model defaults here.
	native_defaults []u8
}

pub struct ApiKeyConfiguration {
pub:
	has_key      bool
	from_env     bool
	env_var_name string
	settings_url string
}

pub struct FastModeConfirmation {
pub:
	title   string
	message string
}

pub enum Icon {
	ai_anthropic
}

pub interface NativeOwner {
mut:
	drop()
}

pub struct Resource implements Drop {
pub:
	id u64
mut:
	owners []NativeOwner
}

pub fn resource(id u64, owner NativeOwner) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, owners: [owner] })
}

@[markused]
fn (mut value Resource) drop() {
	for value.owners.len > 0 { drop_owned(value.owners.pop()) }
	unsafe { value.owners.free() }
}

// Opaque native request bodies retain their owning payload rather than copying
// a borrowed reference into a spawned operation.
pub struct NativePayload implements Drop {
mut:
	owners []NativeOwner
}

pub fn payload(owner NativeOwner) NativePayload { return NativePayload{ owners: [owner] } }

@[markused]
fn (mut value NativePayload) drop() {
	for value.owners.len > 0 { drop_owned(value.owners.pop()) }
	unsafe { value.owners.free() }
}

pub struct RequestTool {
pub:
	name   string
	native NativePayload
}

pub struct LanguageModelRequest {
pub:
	tools  []RequestTool
	native NativePayload
}

pub struct AnthropicRequest {
pub mut:
	speed  ?string
	native NativePayload
}

pub struct RequestConversion {
pub:
	request_id                  string
	temperature                 f32
	max_output_tokens           u64
	mode                        ModelMode
	thinking_types              ?ThinkingTypes
	supports_per_message_effort bool
	automatic_prompt_cache      bool
	provider_id                 string
}

pub struct StreamEvent {
pub:
	native NativePayload
}

pub enum StreamState {
	pending
	item
	ended
	failed
}

pub struct StreamPoll {
pub:
	state   StreamState
	failure Failure
pub mut:
	events []StreamEvent
}

pub interface EventStream {
mut:
	poll_next() StreamPoll
	drop()
}

pub struct StreamOwner implements Drop {
mut:
	streams []EventStream
}

pub fn event_stream(stream EventStream) StreamOwner { return StreamOwner{ streams: [stream] } }

pub fn (mut stream StreamOwner) poll_next() StreamPoll { return stream.streams[0].poll_next() }

@[markused]
pub fn (mut stream StreamOwner) drop() {
	for stream.streams.len > 0 { drop_owned(stream.streams.pop()) }
	unsafe { stream.streams.free() }
}

pub struct StreamOpened {
pub mut:
	streams []StreamOwner
}

pub struct Permit {
pub:
	native NativePayload
}

pub struct PermitGranted {
pub mut:
	permits []Permit
}

pub struct CompletionStream implements Drop {
mut:
	streams []StreamOwner
	permits []Permit
}

pub fn (mut stream CompletionStream) poll_next() StreamPoll { return stream.streams[0].poll_next() }

@[markused]
pub fn (mut stream CompletionStream) drop() {
	for stream.streams.len > 0 { drop_owned(stream.streams.pop()) }
	for stream.permits.len > 0 { drop_owned(stream.permits.pop()) }
	unsafe {
		stream.streams.free()
		stream.permits.free()
	}
}

pub struct CompletionOpened {
pub mut:
	streams []CompletionStream
}

pub struct CompactionResult {
pub:
	context NativePayload
	usage   NativePayload
}

pub struct TokenCount implements Copy {
pub:
	value ?u64
}

pub struct CountedTokens implements Copy {
pub:
	value u64
}

pub struct Unit implements Copy {}

pub enum ErrorKind {
	other
	no_api_key
	unavailable
	authenticate
	native
	state_unavailable
}

pub struct Failure implements IClone {
pub:
	kind     ErrorKind
	message  string
	provider string
	// Native errors may distinguish Display from alternate Display (`{:#}`).
	alternate_message ?string
}

pub fn (failure &Failure) msg() string { return failure.message.clone() }

pub fn (failure &Failure) code() int { return int(failure.kind) }

pub enum PollState {
	pending
	ready
	failed
}

pub struct Poll[T] {
pub:
	state   PollState
	failure Failure
pub mut:
	values []T
}

pub fn pending[T]() Poll[T] { return Poll[T]{} }

pub fn ready[T](value T) Poll[T] { return Poll[T]{ state: .ready, values: [value] } }

pub fn failed[T](failure Failure) Poll[T] { return Poll[T]{ state: .failed, failure: failure } }

pub fn (mut result Poll[T]) take[T]() T {
	assert result.state == .ready && result.values.len == 1
	return result.values.pop()
}

// Native implementations are concrete owning structs with Drop. The interface
// type is generic; native implementation structs must use a concrete facade for
// current V's imported generic-destructor limitation.
pub interface Future[T] {
mut:
	poll() Poll[T]
	drop()
}

pub struct Job[T] {
mut:
	futures []Future[T]
}

pub fn job[T](future Future[T]) Job[T] { return Job[T]{ futures: [future] } }

pub fn (mut value Job[T]) poll[T]() Poll[T] { return value.futures[0].poll() }
