// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

import modules.llm.providers.googlecompletion as content
import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

pub const provider_id = 'openrouter'
pub const provider_name = 'OpenRouter'
pub const api_key_env_var_name = 'OPENROUTER_API_KEY'
pub const open_router_api_url = 'https://openrouter.ai/api/v1'
pub const reserved_header_names = ['HTTP-Referer', 'X-Title']!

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

pub struct Model implements IClone {
pub:
	name                string
	display_name        ?string
	max_tokens          u64 = 2000000
	supports_tools      ?bool
	supports_images     ?bool
	mode                ModelMode
	supported_efforts   []core.ReasoningEffort
	default_effort      ?core.ReasoningEffort
	supports_max_tokens bool
	mandatory_reasoning bool
	provider            ?wire.JsonValue
}

pub fn default_router_model() Model {
	return Model{ name: 'openrouter/auto', display_name: 'Auto Router', supports_tools: true, supports_images: false }
}

// Imported open_router::Model capability helpers are intentionally explicit.
pub fn (model &Model) max_output_tokens() ?u64 { return none }

pub fn (model &Model) supports_parallel_tool_calls() bool { return true }

pub struct AvailableModel implements IClone {
pub:
	name             string
	display_name     ?string
	max_tokens       u64
	supports_tools   ?bool
	supports_images  ?bool
	mode             ?ModelMode
	reasoning_effort ?core.ReasoningEffort
	provider         ?wire.JsonValue
}

pub struct OpenRouterSettings implements IClone {
pub:
	api_url          string
	available_models []AvailableModel
	custom_headers   map[string]string
}

pub struct EffortLevel implements IClone {
pub:
	name                        string
	value                       string
	is_default                  bool
	supports_disabling_thinking ?bool
}

pub struct LanguageModel implements IClone {
pub:
	id                          string
	name                        string
	provider_id                 string = provider_id
	provider_name               string = provider_name
	telemetry_id                string
	max_token_count             u64
	max_input_tokens            u64
	max_output_tokens           ?u64
	supports_tools              bool
	supports_streaming_tools    bool = true
	supports_thinking           bool
	supports_disabling_thinking bool
	supported_effort_levels     []EffortLevel
	tool_choice_auto            bool = true
	tool_choice_any             bool = true
	tool_choice_none            bool = true
	supports_images             bool
}

pub struct Message implements IClone {
pub:
	role              content.Role
	content           []content.MessageContent
	reasoning_details ReasoningDetails
	cache             bool
}

pub struct LanguageModelRequest implements Owned, IClone {
pub:
	messages          []Message
	tools             []content.RequestTool
	tool_choice       ?content.ToolChoice
	stop              []string
	max_output_tokens ?u64
	temperature       ?f32
	thinking_allowed  bool
	thinking_effort   ?string
	thread_id         ?string
}

pub fn (request &LanguageModelRequest) effective_max_output_tokens(model_max ?u64) ?u64 {
	if requested := request.max_output_tokens {
		if maximum := model_max { return if requested < maximum { requested } else { maximum } }
		return requested
	}
	return model_max
}

pub fn (request &LanguageModelRequest) contains_custom_tool_input() bool {
	for tool in &request.tools { if tool.kind == .custom { return true } }
	for message in &request.messages {
		for part in &message.content {
			if part.kind == .tool_use && part.tool_use.input_kind == .custom { return true }
		}
	}
	return false
}

pub enum CacheTtl {
	five_minutes
	one_hour
}

pub enum CacheControlType {
	ephemeral
}

pub struct CacheControl implements Copy {
pub:
	cache_type CacheControlType
	ttl        ?CacheTtl
}

pub enum PartKind {
	text
	image
}

pub struct MessagePart implements IClone {
pub mut:
	kind          PartKind
	text          string
	image_url     string
	cache_control ?CacheControl
}

pub struct MessageContent implements IClone {
pub mut:
	multipart bool
	text      string
	parts     []MessagePart
}

pub fn content_from_parts(parts []MessagePart) MessageContent {
	if parts.len == 1 && parts[0].kind == .text && parts[0].cache_control == none {
		return MessageContent{ text: parts[0].text.clone() }
	}
	return MessageContent{ multipart: true, parts: parts }
}

pub fn (mut value MessageContent) push_part(part MessagePart) {
	if !value.multipart {
		value.multipart = true
		if value.text.len > 0 {
			value.parts << MessagePart{ text: value.text.clone() }
			value.text = ''
		}
	}
	value.parts << part
}

pub struct ToolCall implements IClone {
pub:
	id                string
	name              string
	arguments         string
	thought_signature ?string
}

pub enum MessageRole {
	user
	assistant
	system
	tool
}

pub struct RequestMessage implements IClone {
pub mut:
	role              MessageRole
	has_content       bool = true
	content           MessageContent
	tool_calls        []ToolCall
	reasoning_details ReasoningDetails
	tool_call_id      string
}

pub struct Reasoning implements Copy {
pub:
	enabled    ?bool
	effort     ?core.ReasoningEffort
	max_tokens ?u32
	exclude    ?bool
}

pub struct FunctionDefinition implements IClone {
pub:
	name        string
	description ?string
	parameters  ?wire.JsonValue
}

pub enum ToolChoice {
	auto
	required
	none
}

pub struct Request implements Owned, IClone {
pub:
	model               string
	messages            []RequestMessage
	stream              bool
	session_id          ?string
	stop                []string
	temperature         f32
	max_tokens          ?u64
	parallel_tool_calls ?bool
	usage_include       bool
	reasoning           ?Reasoning
	tools               []FunctionDefinition
	tool_choice         ?ToolChoice
	provider            ?wire.JsonValue
}

pub enum TaskStatus {
	pending
	success
	failure
}

pub struct TaskOutcome implements IClone {
pub:
	status             TaskStatus
	problem            string
	authenticate_error ?core.AuthenticateError
	completion_error   ?core.LanguageModelCompletionError
}

pub struct KeySnapshot implements IClone {
pub:
	has_key  bool
	from_env bool
	env_name string = api_key_env_var_name
}

pub struct ModelsPoll implements Owned {
pub:
	outcome TaskOutcome
	models  []Model
}

pub struct State implements Owned {
	services arc.Arc[ServiceBox]
mut:
	settings_value          OpenRouterSettings
	key_state               []ApiKeyState
	available_models        []Model
	fetch_models_task       []ScheduledTask
	last_fetch_models_error ?string
	subscriptions           []Subscription
}

pub struct ServiceBox {
	api Services
}

pub struct KeyBackendBox {
	api KeyBackend
}

pub struct ApiKeyState implements Owned, IClone {
	owner arc.Arc[KeyBackendBox]
}

pub fn api_key_state(api KeyBackend) ApiKeyState {
	return ApiKeyState{ owner: arc.new(KeyBackendBox{ api: api }) }
}

pub fn (key &ApiKeyState) clone() ApiKeyState { return ApiKeyState{ owner: key.owner.clone() } }

pub fn (key &ApiKeyState) snapshot() KeySnapshot { return key.owner.get().api.snapshot() }

pub fn (key &ApiKeyState) key(url &string) ?string { return key.owner.get().api.key(url) }

pub struct OpenRouterLanguageModelProvider implements Owned {
	services arc.Arc[ServiceBox]
	state    SharedCell[State]
	registry arc.Arc[LimiterRegistry]
}

pub fn clone_optional(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

pub fn clone_json(value ?wire.JsonValue) ?wire.JsonValue {
	if json := value { return json.clone() }
	return none
}

pub struct ReasoningDetails implements Owned, IClone, Drop {
mut:
	owners []arc.Arc[wire.JsonValue]
}

pub fn reasoning_details(value wire.JsonValue) ReasoningDetails {
	return ReasoningDetails{ owners: [arc.new(value)] }
}

pub fn (value &ReasoningDetails) clone() ReasoningDetails {
	if value.owners.len == 0 { return ReasoningDetails{} }
	return ReasoningDetails{ owners: [value.owners[0].clone()] }
}

pub fn (value &ReasoningDetails) is_some() bool { return value.owners.len > 0 }

pub fn (value &ReasoningDetails) strong_count() u64 {
	return if value.owners.len > 0 { value.owners[0].strong_count() } else { u64(0) }
}

pub fn (value &ReasoningDetails) downgrade() ?arc.Weak[wire.JsonValue] {
	if value.owners.len == 0 { return none }
	return value.owners[0].downgrade()
}

pub fn (value &'a ReasoningDetails) borrow['a]() ?&'a wire.JsonValue {
	if value.owners.len == 0 { return none }
	return value.owners[0].get()
}

pub fn (mut value ReasoningDetails) drop() {
	for value.owners.len > 0 {
		mut owner := value.owners.pop()
		owner.drop()
	}
	unsafe { value.owners.free() }
}
