// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import modules.llm.providers.googlecompletion as core
import modules.llm.providers.openaiclient as wire
import sync.arc

pub const provider_id = 'lmstudio'
pub const provider_name = 'LM Studio'
pub const api_key_env_var_name = 'LMSTUDIO_API_KEY'
pub const lmstudio_api_url = 'http://localhost:1234/api/v0'
pub const lmstudio_download_url = 'https://lmstudio.ai/download'
pub const lmstudio_catalog_url = 'https://lmstudio.ai/models'
pub const lmstudio_site = 'https://lmstudio.ai/'

pub struct AvailableModel implements IClone {
pub:
	name                string
	display_name        ?string
	max_tokens          u64
	supports_tool_calls bool
	supports_images     bool
}

pub struct LmStudioSettings implements IClone {
pub:
	api_url          string
	available_models []AvailableModel
	custom_headers   map[string]string
}

pub struct Model implements IClone {
pub:
	name                string
	display_name        ?string
	max_tokens          u64 = 2048
	supports_tool_calls bool
	supports_images     bool
}

pub enum ModelType {
	llm
	embeddings
	vlm
}

pub struct ModelEntry implements IClone {
pub:
	id                    string
	model_type            ModelType
	loaded_context_length ?u64
	max_context_length    ?u64
	capabilities          []string
}

pub struct LanguageModel implements IClone {
pub:
	id                string
	name              string
	provider_id       string = provider_id
	provider_name     string = provider_name
	telemetry_id      string
	max_token_count   u64
	max_input_tokens  u64
	max_output_tokens ?u64
	supports_tools    bool
	tool_choice_auto  bool
	tool_choice_any   bool
	tool_choice_none  bool
	supports_images   bool
	// Imported LanguageModel::new uses conservative defaults for these fields.
	supports_streaming_tools                  bool
	supports_split_token_display              bool
	supports_thinking                         bool
	supports_disabling_thinking               bool = true
	supports_fast_mode                        bool
	supports_ultrafast_mode                   bool
	supports_system_prompt_updates            bool
	supports_server_side_compaction           bool
	supports_explicit_compaction              bool
	supports_explicit_compaction_output_limit bool
	minimum_explicit_compaction_input_tokens  ?u64
	preserve_request_prefix                   bool
	is_latest                                 bool
	requires_data_retention                   bool
	upstream_provider_id                      ?string
	upstream_provider_name                    ?string
	refusal_fallback_model_id                 ?string
}

pub struct ToolCall implements IClone {
pub:
	id        string
	name      string
	arguments string
}

pub enum MessageRole {
	assistant
	user
	system
	tool
}

pub struct ChatMessage implements IClone {
pub mut:
	role         MessageRole
	has_content  bool = true
	content      wire.MessageContent
	tool_calls   []ToolCall
	tool_call_id string
}

pub struct FunctionDefinition implements IClone {
pub:
	name        string
	description ?string
	parameters  ?core.JsonValue
}

pub enum ToolChoice {
	auto
	required
	none
}

pub struct ChatCompletionRequest implements Owned, IClone {
pub:
	model          string
	messages       []ChatMessage
	stream         bool
	stream_options ?wire.StreamOptions
	max_tokens     ?i32
	stop           ?[]string
	temperature    ?f32
	tools          []FunctionDefinition
	tool_choice    ?ToolChoice
}

pub struct KeySnapshot implements IClone {
pub:
	url      string
	key      ?string
	from_env bool
}

// ApiKeyState is an imported mutable state machine, not a key snapshot. Its
// native owner retains background loads after their result task is discarded.
pub struct ApiKeyState implements IClone {
	owner arc.Arc[KeyBackendBox]
}

pub struct KeyBackendBox {
	api KeyBackend
}

pub fn api_key_state(backend KeyBackend) ApiKeyState {
	return ApiKeyState{ owner: arc.new(KeyBackendBox{ api: backend }) }
}

pub fn (state &ApiKeyState) clone() ApiKeyState { return ApiKeyState{ owner: state.owner.clone() } }

pub fn (state &ApiKeyState) snapshot() KeySnapshot { return state.owner.get().api.snapshot() }

pub fn (state &ApiKeyState) key(url &string) ?string { return state.owner.get().api.key(url) }

pub enum TaskStatus {
	pending
	success
	failure
}

pub enum CompletionErrorKind {
	model_unavailable
	other
}

pub struct CompletionError implements IClone {
pub:
	kind     CompletionErrorKind
	provider string
	model    string
	cause    string
}

pub fn (problem &CompletionError) msg() string {
	if problem.kind == .model_unavailable {
		return 'Language model ${problem.model} is no longer available'
	}
	return problem.cause.clone()
}

pub fn (_ &CompletionError) code() int { return 0 }

pub struct TaskError implements IClone {
pub:
	message string
	// Preserves anyhow's complete causal chain and typed I/O classification.
	causes             []string
	connection_refused bool
}

pub fn (problem &TaskError) msg() string { return problem.message.clone() }

pub fn (problem &TaskError) code() int { return 0 }

pub fn (problem &TaskError) chain_message() string {
	if problem.causes.len == 0 { return problem.message.clone() }
	return problem.message + ': ' + problem.causes.join(': ')
}

pub struct TaskOutcome implements IClone {
pub:
	status      TaskStatus
	error_value TaskError
}

pub enum AuthenticationStatus {
	pending
	success
	connection_refused
	failure
}

pub struct AuthenticationOutcome implements IClone {
pub:
	status      AuthenticationStatus
	error_value TaskError
}

pub struct ServiceBox {
	api Services
}

pub struct State implements Owned {
	services arc.Arc[ServiceBox]
mut:
	api_key_state           []ApiKeyState
	settings_value          LmStudioSettings
	disable_ai              bool
	available_models        []Model
	fetch_model_task        []ScheduledTask
	last_fetch_models_error ?string
	subscription            []Subscription
}

pub struct LmStudioLanguageModelProvider implements Owned {
	services arc.Arc[ServiceBox]
	state    SharedCell[State]
	registry arc.Arc[LimiterRegistry]
}

pub fn clone_optional(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}
