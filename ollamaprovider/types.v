// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaprovider

import sync.arc

pub const provider_id = 'ollama'
pub const provider_name = 'Ollama'
pub const api_key_env_var_name = 'OLLAMA_API_KEY'
pub const ollama_api_url = 'http://localhost:11434'
pub const ollama_download_url = 'https://ollama.com/download'
pub const ollama_library_url = 'https://ollama.com/library'
pub const ollama_site = 'https://ollama.com/'

pub struct Header implements IClone {
pub:
	name string
	value string
}

pub struct ThinkingValue implements IClone {
pub:
	is_level bool
	enabled bool
	level string
}

pub struct Thinking implements IClone {
pub:
	values []ThinkingValue
	default_value ThinkingValue
}

pub struct Model implements IClone {
pub mut:
	name string
	display_name string
	max_tokens u64
	keep_alive string
	supports_tools ?bool
	supports_vision ?bool
	supports_thinking ?bool
	thinking ?Thinking
	disabled string
}

pub struct AvailableModel implements IClone {
pub:
	name string
	display_name string
	max_tokens u64
	keep_alive string
	supports_tools ?bool
	supports_images ?bool
	supports_thinking ?bool
}

pub struct OllamaSettings implements IClone {
pub mut:
	api_url string
	auto_discover bool
	available_models []AvailableModel
	context_window ?u64
	custom_headers []Header
}

pub struct EffortLevel implements IClone {
pub:
	name string
	value string
	is_default bool
}

pub struct LanguageModel implements IClone {
pub:
	id string
	name string
	provider_id string
	provider_name string
	telemetry_id string
	max_token_count u64
	supports_tools bool
	supports_images bool
	supports_thinking bool
	supports_disabling_thinking bool
	supported_effort_levels []EffortLevel
	disabled_reason string
}

pub enum Role { user assistant system tool }
pub enum ContentKind { text image thinking tool_use tool_result }

// Typed boundary for serde_json::Value: the adapter supplies its canonical JSON,
// preserving arbitrary schemas/arguments instead of narrowing their structure.
pub struct JsonValue implements IClone {
pub:
	json string
}

pub struct Content implements IClone {
pub:
	kind ContentKind
	text string
	image_source string
	tool_id string
	tool_name string
	custom_input bool
	input JsonValue
	result_images []string
}

pub struct RequestMessage implements IClone {
pub:
	role Role
	content []Content
}

pub struct RequestTool implements IClone {
pub:
	name string
	description string
	custom bool
	input_schema JsonValue
}

pub struct LanguageModelRequest implements Owned {
pub:
	messages []RequestMessage
	tools []RequestTool
	max_output_tokens ?u64
	stop []string
	temperature ?f64
	thinking_allowed bool
	thinking_effort ?string
}

pub struct ToolCall implements IClone {
pub:
	id string
	name string
	arguments JsonValue
}

pub struct ChatMessage implements IClone {
pub:
	role Role
	content string
	tool_name string
	images []string
	tool_calls []ToolCall
	thinking ?string
}

pub struct OllamaTool implements IClone {
pub:
	name string
	description string
	parameters JsonValue
}

pub struct ChatOptions implements IClone {
pub:
	num_ctx u64
	num_predict ?i64
	stop ?[]string
	temperature f64 = 1.0
}

pub struct ChatRequest implements Owned {
pub:
	model string
	messages []ChatMessage
	keep_alive string
	stream bool = true
	options ChatOptions
	think ?ThinkingValue
	tools []OllamaTool
}

pub struct ChatResponseDelta implements IClone {
pub:
	message ChatMessage
	done bool
	prompt_eval_count ?u64
	eval_count ?u64
}

pub enum EventKind { text thinking tool_use usage_update stop failure }
pub enum StopReason { end_turn tool_use }
pub struct CompletionEvent implements IClone {
pub:
	kind EventKind
	text string
	tool ToolCall
	raw_input string
	is_input_complete bool
	input_tokens u64
	output_tokens u64
	cache_creation_input_tokens u64
	cache_read_input_tokens u64
	stop_reason StopReason
}

@[noinit]
pub struct Resource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

pub enum OperationKind { load_key store_key list_models show_model stream_chat }
pub struct OperationInput implements Owned {
pub:
	kind OperationKind
	api_url string
	api_key ?string
	model_name string
	headers []Header
	request ?ChatRequest
}
pub enum PollState { pending ready failed }
pub struct OperationResult implements Owned {
pub:
	state PollState
	error_message string
	key ?string
	key_from_environment bool
	model_names []string
	model Model
	delta ?ChatResponseDelta
	stream_finished bool
}

// Required adapters for the missing HTTP, credential, GPUI task and settings
// modules. Operations are started once, polled until ready, and cancelled by
// releasing their owning Resource. register_wake must arrange another poll.
pub interface Host {
mut:
	start_operation(http &Resource, credentials &Resource, input OperationInput) arc.Arc[Resource]
	poll_operation(operation &Resource) OperationResult
	register_wake(operation &Resource)
	schedule(task Task) arc.Arc[Resource]
	detach(task Task)
	notify(state_id u64)
	settings() OllamaSettings
	write_settings(value OllamaSettings)
	new_state_id() u64
	observe_settings(state WeakState, previous OllamaSettings)
	observe_configuration_state(state WeakState) arc.Arc[Resource]
	acquire_stream_permit(model_id &string) arc.Arc[Resource]
	open_url(url &string)
}
