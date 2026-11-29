// SPDX-License-Identifier: GPL-3.0-or-later
// Modified from Zed crates/language_models/src/provider/bedrock.rs
// at 1ee5d079e0c70319134f3579db345be210b808bb. Native dependencies are typed adapters.
module bedrock

import sync.arc

pub const provider_id = 'amazon-bedrock'
pub const provider_name = 'Amazon Bedrock'
pub const amazon_aws_url = 'https://amazonaws.com'
pub const reserved_header_names = ['host', 'x-amz-date', 'x-amz-security-token', 'x-amz-content-sha256',
	'amz-sdk-invocation-id', 'amz-sdk-request']
pub const mantle_supported_regions = ['us-east-2', 'us-east-1', 'us-west-2', 'ap-southeast-3',
	'ap-south-1', 'ap-southeast-2', 'ap-northeast-1', 'eu-central-1', 'eu-west-1', 'eu-west-2',
	'eu-south-1', 'eu-north-1', 'sa-east-1', 'us-gov-west-1']
pub const credentials_expiry_margin = i64(300)
pub const credentials_load_timeout = i64(5)
pub const list_models_timeout = i64(30)
pub const catalog_refresh_interval = i64(3600)
pub const fable_fallback_model_id = 'anthropic.claude-opus-4-8'

pub enum AuthMethod {
	automatic
	named_profile
	single_sign_on
	api_key
	iam_credentials
}

pub enum MantleProtocol {
	chat_completions
	responses
}

pub enum ModelKind {
	converse
	mantle
}

pub enum ModelRoute {
	automatic
	pinned
}

pub enum ThinkingKind {
	budget
	adaptive
	reasoning
}

pub enum RequestThinkingKind {
	enabled
	adaptive
	reasoning
	disabled
	between_tools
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
	tool_use
	tool_result
	image
	compaction
	reasoning_effort
	cache_point
}

pub enum ToolChoice {
	auto
	any
	none
}

pub enum EventKind {
	text
	thinking
	redacted_thinking
	tool_use
	usage_update
	stop
	reasoning_details
	start_message
	error
}

pub enum StopReason {
	end_turn
	tool_use
	refusal
}

pub enum ErrorCategory {
	other
	invalid_request
	rate_limit
	overloaded
	permission
	internal_server
}

pub struct Credentials implements IClone {
pub mut:
	access_key_id     string
	secret_access_key string
	session_token     ?string
	bearer_token      ?string
	expiry            ?i64
}

pub struct Auth implements IClone {
pub mut:
	kind              AuthMethod
	profile_name      string
	access_key_id     string
	secret_access_key string
	session_token     ?string
	api_key           string
}

pub struct RequestAuth implements IClone {
pub mut:
	is_api_key  bool
	api_key     string
	credentials Credentials
}

pub struct ThinkingSettings implements IClone {
pub mut:
	is_enabled_value bool
	enabled          bool
	adaptive         ?bool
	has_xhigh        ?bool
	budget_tokens    ?u64
}

pub struct ConverseThinking implements IClone {
pub mut:
	kind           ThinkingKind
	budget_tokens  u64 = 4096
	efforts        []string
	default_effort string = 'high'
	always_on      bool
	supports_none  bool
}

pub struct AvailableModel implements IClone {
pub mut:
	name                string
	display_name        ?string
	max_tokens          u64
	max_output_tokens   ?u64
	default_temperature ?f64
	supports_tools      ?bool
	supports_images     ?bool
	cache_configuration bool
	thinking            ?ThinkingSettings
}

pub struct MantleAvailableModel implements IClone {
pub mut:
	name              string
	display_name      ?string
	max_tokens        ?u64
	max_output_tokens ?u64
	protocol          MantleProtocol
	supports_tools    ?bool
	supports_images   ?bool
	supports_thinking ?bool
}

pub struct Settings implements IClone {
pub mut:
	available_models        []AvailableModel
	mantle_available_models []MantleAvailableModel
	custom_headers          map[string]string
	region                  ?string
	endpoint                ?string
	profile_name            ?string
	role_arn                ?string
	authentication_method   ?AuthMethod
	allow_global            ?bool
	guardrail_identifier    ?string
	guardrail_version       ?string
}

pub struct ConverseModel implements IClone {
pub mut:
	id                     string
	request_id             string
	base_model_id          string
	foundation_model_known bool
	route                  ModelRoute
	display_name           string
	max_tokens             u64
	max_output_tokens      ?u64
	default_temperature    ?f64
	supports_temperature   bool
	supports_tool_use      bool
	supports_images        bool
	supports_caching       bool
	thinking               ?ConverseThinking
	thinking_disabled      bool
	// Native catalog projections retain selection metadata, including legacy status.
	active  bool = true
	global  bool
	regions []string
}

pub struct MantleModel implements IClone {
pub mut:
	name                      string
	known_foundation_model_id ?string
	display_name              ?string
	max_tokens                ?u64
	max_output_tokens         ?u64
	protocol                  MantleProtocol
	supports_tools            bool
	supports_images           bool
	supports_thinking         bool
}

pub struct ModelConfig implements IClone {
pub mut:
	kind     ModelKind
	converse ConverseModel
	mantle   MantleModel
}

// The bedrock crate owns catalog parsing/discovery. These records are its typed
// resolved output; ordered selection and settings overlays execute in this port.
pub struct Catalog implements IClone {
pub mut:
	models []ConverseModel
}

pub struct EffortLevel implements IClone {
pub mut:
	name       string
	value      string
	is_default bool
}

pub struct LanguageModel implements IClone {
pub mut:
	id                           string
	name                         string
	provider_id                  string = provider_id
	provider_name                string = provider_name
	telemetry_id                 string
	max_tokens                   u64
	max_output_tokens            ?u64
	supports_tools               bool
	supports_images              bool
	supports_thinking            bool
	supports_disabling_thinking  bool = true
	supports_streaming_tools     bool = true
	supports_split_token_display bool
	tool_auto                    bool
	tool_any                     bool
	tool_none                    bool
	refusal_fallback_model_id    ?string
	supported_effort_levels      []EffortLevel
}

pub struct Content implements IClone {
pub mut:
	kind        ContentKind
	text        string
	signature   ?string
	data        []u8
	id          string
	name        string
	input_json  string = '{}'
	custom_tool bool
	is_error    bool
	parts       []Content
	// Lossless payload for external image/compaction/reasoning types.
	metadata_json string
}

pub struct ReasoningDetails {
pub:
	json string
}

pub struct RequestMessage implements IClone {
pub mut:
	role              Role
	content           []Content
	cache             bool
	reasoning_model   ?string
	reasoning_details ?arc.Arc[ReasoningDetails]
}

pub struct RequestTool implements IClone {
pub mut:
	name                string
	description         string
	input_schema        string = '{}'
	custom_tool         bool
	use_input_streaming bool
	metadata_json       string
	cache_point         bool
}

pub struct LanguageModelRequest implements IClone {
pub mut:
	thread_id         ?string
	prompt_cache_key  ?string
	prompt_id         ?string
	intent            ?string
	stop              []string
	speed             ?string
	compact_at_tokens ?u64
	messages          []RequestMessage
	tools             []RequestTool
	tool_choice       ?ToolChoice
	max_output_tokens ?u64
	temperature       ?f64
	thinking_allowed  bool
	thinking_effort   ?string
}

pub struct RequestThinking implements IClone {
pub mut:
	kind                  RequestThinkingKind
	budget_tokens         ?u64
	effort                ?string
	binding_controls_beta ?string
}

pub struct BedrockMessage implements IClone {
pub mut:
	role    Role
	content []Content
}

pub struct ToolConfig implements IClone {
pub mut:
	tools  []RequestTool
	choice ToolChoice
}

pub struct BedrockRequest implements IClone {
pub mut:
	model                string
	messages             []BedrockMessage
	max_tokens           ?u64
	system               []Content
	tools                ?ToolConfig
	thinking             ?RequestThinking
	temperature          ?f64
	top_p                ?f64
	guardrail_identifier ?string
	guardrail_version    ?string
}

pub struct TokenUsage implements IClone {
pub mut:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub struct CompletionEvent implements IClone {
pub mut:
	kind              EventKind
	text              string
	signature         ?string
	id                string
	name              string
	input_json        string
	raw_input         string
	is_input_complete bool
	usage             TokenUsage
	stop              StopReason
	reasoning_model   ?string
	phase             ?string
	category          ErrorCategory
	status_code       ?int
	error_code        ?string
	details_json      string
}

pub enum ConverseEventKind {
	text
	tool_delta
	thinking_text
	signature
	redacted
	tool_start
	block_stop
	metadata
	message_stop
	other
	failure
}

pub struct ConverseEvent implements IClone {
pub mut:
	kind        ConverseEventKind
	index       int
	text        string
	data        []u8
	id          string
	name        string
	usage       ?TokenUsage
	stop_reason string
}

pub struct HttpRequest implements IClone {
pub mut:
	method  string = 'POST'
	url     string
	headers map[string]string
	body    []u8
}

pub struct HttpResponse implements IClone {
pub mut:
	status  int
	headers map[string]string
	body    string
}

pub struct SdkConfig implements IClone {
pub mut:
	region                             string
	profile_name                       ?string
	auth                               RequestAuth
	endpoint                           ?string
	timeout_disabled                   bool
	stalled_stream_protection_disabled bool
	auth_scheme_preference             []string
}

pub struct OpenAiRequest implements IClone {
pub mut:
	model              string
	max_output_tokens  ?u64
	protocol           MantleProtocol
	body               string
	context_management ?string
	reasoning_effort   ?string
}

pub enum ResponseEventKind {
	output_item_added
	output_text_delta
	output_text_done
	content_part_added
	content_part_done
	refusal_delta
	refusal_done
	output_item_done
	other
	failure
}

pub enum ResponseItemKind {
	message
	reasoning
	tool_call
	other
}

pub struct ResponseEvent implements IClone {
pub mut:
	kind            ResponseEventKind
	item_kind       ResponseItemKind
	item_id         ?string
	phase           ?string
	output_index    int
	content_index   ?int
	sequence_number i64
	text            string
	// Exact external OpenAI event payload retained across forwarding boundaries.
	payload string
}
