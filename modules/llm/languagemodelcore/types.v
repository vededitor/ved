// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelcore

import modules.llm.providers.openaiclient as wire
import sync.arc

pub type JsonValue = wire.JsonValue

// SharedString / Arc<str> retain one allocation. Clone increments the owner,
// and borrowing the text cannot outlive this owning handle.
pub struct SharedString implements Owned, IClone {
	owner arc.Arc[string] @[required]
}

pub fn shared_string(value string) SharedString { return SharedString{ owner: arc.new(value) } }

pub fn shared_from_arc(value arc.Arc[string]) SharedString { return SharedString{ owner: value } }

pub fn (value &SharedString) clone() SharedString {
	return SharedString{ owner: value.owner.clone() }
}

pub fn (value &'a SharedString) borrow['a]() &'a string { return value.owner.get() }

pub fn (value &SharedString) str() string { return value.owner.get().clone() }

pub fn (value &SharedString) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &SharedString) downgrade() arc.Weak[string] { return value.owner.downgrade() }

pub struct LanguageModelId implements IClone {
pub:
	value SharedString @[required]
}

pub struct LanguageModelName implements IClone {
pub:
	value SharedString @[required]
}

pub struct LanguageModelProviderId implements IClone {
pub:
	value SharedString @[required]
}

pub struct LanguageModelProviderName implements IClone {
pub:
	value SharedString @[required]
}

pub struct LanguageModelToolUseId implements IClone {
pub:
	value SharedString @[required]
}

pub fn new_provider_id(value string) LanguageModelProviderId {
	return provider_id_from_string(value)
}

pub fn new_provider_name(value string) LanguageModelProviderName {
	return provider_name_from_string(value)
}

pub fn model_id_from_string(value string) LanguageModelId {
	return LanguageModelId{ value: shared_string(value) }
}

pub fn model_name_from_string(value string) LanguageModelName {
	return LanguageModelName{ value: shared_string(value) }
}

pub fn provider_id_from_string(value string) LanguageModelProviderId {
	return LanguageModelProviderId{ value: shared_string(value) }
}

pub fn provider_name_from_string(value string) LanguageModelProviderName {
	return LanguageModelProviderName{ value: shared_string(value) }
}

pub fn provider_id_from_arc(value arc.Arc[string]) LanguageModelProviderId {
	return LanguageModelProviderId{ value: shared_from_arc(value) }
}

pub fn provider_name_from_arc(value arc.Arc[string]) LanguageModelProviderName {
	return LanguageModelProviderName{ value: shared_from_arc(value) }
}

pub fn tool_use_id_from_string(value string) LanguageModelToolUseId {
	return LanguageModelToolUseId{ value: shared_string(value) }
}

pub fn tool_use_id_from_arc(value arc.Arc[string]) LanguageModelToolUseId {
	return LanguageModelToolUseId{ value: shared_from_arc(value) }
}

pub fn (value &LanguageModelProviderId) str() string { return value.value.str() }

pub fn (value &LanguageModelProviderName) str() string { return value.value.str() }

pub fn (value &LanguageModelToolUseId) str() string { return value.value.str() }

pub struct TokenUsage implements Copy {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub fn is_default[T](value &T) bool { return *value == T{} }

pub fn (usage &TokenUsage) total_tokens() u64 {
	return usage.input_tokens + usage.output_tokens + usage.cache_creation_input_tokens + usage.cache_read_input_tokens
}

pub fn (left TokenUsage) add(right TokenUsage) TokenUsage {
	return TokenUsage{left.input_tokens + right.input_tokens, left.output_tokens + right.output_tokens, left.cache_creation_input_tokens + right.cache_creation_input_tokens, left.cache_read_input_tokens + right.cache_read_input_tokens}
}

pub fn (left TokenUsage) sub(right TokenUsage) TokenUsage {
	return TokenUsage{left.input_tokens - right.input_tokens, left.output_tokens - right.output_tokens, left.cache_creation_input_tokens - right.cache_creation_input_tokens, left.cache_read_input_tokens - right.cache_read_input_tokens}
}

pub enum RefusalStage {
	input
	output
}

pub struct RefusalDetails implements IClone {
pub:
	reason     string
	categories []string
	stage      ?RefusalStage
}

pub struct InputTransformation implements IClone {
pub:
	kind   string
	path   string
	reason string
}

pub enum StopReasonKind {
	end_turn
	max_tokens
	tool_use
	refusal
}

pub struct StopReason implements IClone {
pub:
	kind    StopReasonKind
	details ?RefusalDetails
}

pub fn (reason &StopReason) is_refusal() bool { return reason.kind == .refusal }

pub enum CompactionKind {
	started
	summary_delta
	finished
	failed
}

// CompactedContext is defined in the sibling request module. Its owned JSON
// payload is retained intact for a future typed request-module adapter.
pub struct CompactedContext implements IClone {
pub:
	data JsonValue
}

pub struct CompactionUpdate implements IClone {
pub:
	kind    CompactionKind
	summary ?SharedString
	context ?CompactedContext
}

pub enum CompletionEventKind {
	queued
	started
	stop
	text
	thinking
	redacted_thinking
	tool_use
	tool_use_json_parse_error
	start_message
	reasoning_details
	usage_update
	compaction
	input_transformations
}

pub struct LanguageModelCompletionEvent implements IClone {
pub:
	kind              CompletionEventKind
	position          u64
	stop_reason       ?StopReason
	text              string
	signature         ?string
	data              string
	tool_use          ?LanguageModelToolUse
	id                ?LanguageModelToolUseId
	tool_name         ?SharedString
	raw_input         ?SharedString
	json_parse_error  string
	message_id        string
	reasoning_details ?JsonValue
	usage             TokenUsage
	compaction        ?CompactionUpdate
	transformations   []InputTransformation
}

// Imported futures stream boundary: the implementation owns its captured
// providers and request state and transfers each event to its consumer.
pub interface LanguageModelCompletionStream {
mut:
	next() !CompletionEventOption
}

pub struct LanguageModelToolUse implements IClone {
pub:
	id                LanguageModelToolUseId @[required]
	name              SharedString           @[required]
	raw_input         string
	input             LanguageModelToolUseInput
	is_input_complete bool
	thought_signature ?string
}

pub struct LanguageModelEffortLevel implements IClone {
pub:
	name                        SharedString @[required]
	value                       SharedString @[required]
	is_default                  bool
	supports_disabling_thinking ?bool
}

pub enum AuthenticateErrorKind {
	connection_refused
	credentials_not_found
	other
}

pub struct AuthenticateError implements IClone {
pub:
	kind   AuthenticateErrorKind
	detail string
}

pub fn (failure &AuthenticateError) msg() string {
	return match failure.kind {
		.connection_refused { 'connection refused' }
		.credentials_not_found { 'credentials not found' }
		.other { failure.detail.clone() }
	}
}

pub fn (failure &AuthenticateError) code() int { return int(failure.kind) }

pub enum ModelModeKind {
	default_mode
	thinking
	adaptive
}

pub struct ModelMode implements Copy {
pub:
	kind          ModelModeKind
	budget_tokens ?u32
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

pub const openai_compatible_selectable = [ReasoningEffort.minimal, .low, .medium, .high, .xhigh,
	.max]!

pub fn (effort ReasoningEffort) label() string {
	return match effort {
		.none { 'None' }
		.minimal { 'Minimal' }
		.low { 'Low' }
		.medium { 'Medium' }
		.high { 'High' }
		.xhigh { 'Extra High' }
		.max { 'Max' }
	}
}

pub fn (effort ReasoningEffort) value() string {
	return match effort {
		.none { 'none' }
		.minimal { 'minimal' }
		.low { 'low' }
		.medium { 'medium' }
		.high { 'high' }
		.xhigh { 'xhigh' }
		.max { 'max' }
	}
}

pub struct CompletionEventOption {
pub:
	event ?LanguageModelCompletionEvent
}

pub fn (value &JsonValue) clone() JsonValue {
	raw := value.to_json()
	return wire.json_value(&raw) or { panic(err) }
}
