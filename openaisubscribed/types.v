// SPDX-License-Identifier: GPL-3.0-or-later
module openaisubscribed

import sync.arc

pub const provider_id = 'openai-subscribed'
pub const provider_name = 'ChatGPT Subscription'
pub const codex_base_url = 'https://chatgpt.com/backend-api/codex'
pub const openai_token_url = 'https://auth.openai.com/oauth/token'
pub const openai_authorize_url = 'https://auth.openai.com/oauth/authorize'
pub const client_id = 'app_EMoamEEZ73f0CkXaXp7hrann'
pub const credentials_key = codex_base_url
pub const token_refresh_buffer_ms = u64(300000)
pub const model_catalog_client_version = '0.999.0'
pub const model_catalog_wait_timeout_ms = u64(5000)
pub const model_catalog_request_timeout_ms = u64(60000)
pub const codex_callback_host = 'localhost'
pub const codex_callback_port = u16(1455)
pub const codex_callback_fallback_port = u16(1457)
pub const codex_callback_path = '/auth/callback'

pub struct CodexCredentials implements IClone, Drop {
pub:
	access_token  string
	refresh_token string
	expires_at_ms u64
pub mut:
	account_id   ?string
	email_values []string
}

pub fn (mut credentials CodexCredentials) drop() {
	unsafe { credentials.access_token.free() }
	unsafe { credentials.refresh_token.free() }
	credentials.account_id = none
	credentials.email_values = []string{}
}

pub fn (credentials &CodexCredentials) is_expired(now u64) bool {
	return now + token_refresh_buffer_ms >= credentials.expires_at_ms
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

pub enum Speed {
	standard
	fast
	ultrafast
}

pub enum ModelKind {
	gpt56_sol
	gpt56_terra
	gpt56_luna
	gpt55
	gpt54
	gpt54_mini
	discovered
}

pub struct ChatGptModel implements IClone, Drop {
pub:
	kind           ModelKind
	identifier     string
	name           string
	max_tokens     u64
	images         bool
	default_effort ?ReasoningEffort
	efforts        []ReasoningEffort
	priority       bool
	ultrafast      bool
}

pub fn (mut model ChatGptModel) drop() {
	unsafe { model.identifier.free() }
	unsafe { model.name.free() }
	unsafe { model.efforts.free() }
}

pub enum ModelVisibility {
	list
	hide
	none
}

pub struct ReasoningEffortPreset implements IClone {
pub:
	effort string
}

pub struct ModelServiceTier implements IClone {
pub:
	id string
}

pub struct CatalogModel implements IClone {
pub:
	slug                       string
	display_name               string
	default_reasoning_level    ?string
	supported_reasoning_levels []ReasoningEffortPreset
	visibility                 ModelVisibility
	priority                   i32
	additional_speed_tiers     []string
	service_tiers              []ModelServiceTier
	context_window             ?u64
	max_context_window         ?u64
	input_modalities           ?[]string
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
	id                              string
	name                            string
	provider_id                     string
	provider_name                   string
	telemetry_id                    string
	max_token_count                 u64
	max_output_tokens               ?u64
	supports_tools                  bool
	supports_images                 bool
	tool_choice_all                 bool
	preserve_request_prefix         bool
	supports_streaming_tools        bool
	supports_thinking               bool
	supports_fast_mode              bool
	supports_ultrafast_mode         bool
	supports_server_side_compaction bool
	supports_explicit_compaction    bool
	supported_effort_levels         []EffortLevel
}

// The sibling LanguageModelRequest is carried intact as validated JSON text.
// Speed is the only field this source modifies before the sibling conversion.
pub struct LanguageModelRequest implements Owned, IClone {
pub mut:
	speed        ?Speed
	payload_json string = '{}'
}

pub struct ResponseInputItem implements IClone {
pub:
	compaction_trigger bool
	payload_json       string
}

pub struct ResponseRequest implements Owned, IClone {
pub mut:
	model              string
	input              []ResponseInputItem
	context_management ?string
	prompt_cache_key   ?string
	remaining_json     string = '{}'
}

pub struct ConversionOptions implements IClone {
pub:
	model_id                       string
	parallel_tool_calls            bool
	prompt_cache_key               bool
	max_output_tokens              ?u64
	default_reasoning_effort       ?ReasoningEffort
	supports_none_reasoning_effort bool
	provider_id                    string
}

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct HttpRequest implements Owned, IClone {
pub:
	method  string
	uri     string
	headers []Header
	body    string
}

pub struct HttpResponse implements IClone {
pub:
	status     int
	body       string
	read_error ?string
}

pub struct TokenResponse implements IClone {
pub:
	access_token  string
	refresh_token string
	id_token      ?string
	expires_in    u64
	email         ?string
}

pub enum RefreshErrorKind {
	fatal
	transient
}

pub struct RefreshError implements IError, IClone {
pub:
	kind    RefreshErrorKind
	message string
}

pub fn (value &RefreshError) msg() string { return value.message.clone() }

pub fn (value &RefreshError) code() int { return int(value.kind) }

pub fn (value &RefreshError) str() string { return value.message.clone() }

pub struct JwtClaims implements IClone {
pub:
	account_id ?string
	email      ?string
}

// A generic, ordered JSON tree is an external serde representation, not a
// pre-extracted claims object. Claim lookup and precedence stay in this module.
pub enum JsonKind {
	null_value
	string_value
	number
	boolean
	object
	array
}

pub struct JsonMember implements IClone {
pub:
	name string
	node int
}

pub struct JsonNode implements IClone {
pub:
	kind     JsonKind
	text     string
	members  []JsonMember
	children []int
}

pub struct JsonDocument implements IClone {
pub:
	nodes []JsonNode
	root  int
}

pub struct CallbackConfig implements IClone {
pub:
	host           string
	preferred_port u16
	fallback_port  ?u16
	path           string
}

pub struct OAuthCallback implements IClone {
pub:
	code  string
	state string
}

pub enum PollStatus {
	pending
	ready
}

pub enum OperationKind {
	http
	read_credentials
	write_credentials
	delete_credentials
	callback
}

pub struct OperationRequest implements Owned, IClone {
pub:
	kind     OperationKind
	http     HttpRequest
	key      string
	username string
	bytes    []u8
}

pub struct OperationValue implements IClone {
pub:
	status    PollStatus
	failure   ?string
	http      HttpResponse
	present   bool
	bytes     []u8
	callback  OAuthCallback
	cancelled bool
}

// The resource represents an actual external in-flight operation. Cloning its
// Arc retains the underlying I/O; the final release cancels/releases it.
pub struct Resource implements Drop {
pub:
	handle  uint
	fixture string
	poll    fn (&Resource, int) OperationValue = unavailable_poll
	release fn (&Resource)                     = no_resource_release
}

pub fn (mut resource Resource) drop() {
	resource.release(&resource)
	unsafe { resource.fixture.free() }
}

fn no_resource_release(_ &Resource) {}

fn unavailable_poll(_ &Resource, _ int) OperationValue {
	return OperationValue{ status: .ready, failure: 'openaisubscribed: native operation poll is unavailable' }
}

pub struct Operation implements Owned {
pub:
	resource arc.Arc[Resource]
pub mut:
	poll_index int
}

pub fn new_operation(resource Resource) Operation {
	return Operation{ resource: arc.new(resource) }
}

pub fn (mut operation Operation) poll() OperationValue {
	value := operation.resource.get().poll(operation.resource.get(), operation.poll_index)
	operation.poll_index++
	return value
}

pub struct ServiceResource implements Drop {
pub:
	handle  uint
	fixture string
	release fn (&ServiceResource) = no_service_release
}

fn no_service_release(_ &ServiceResource) {}

pub fn (mut resource ServiceResource) drop() {
	resource.release(&resource)
	unsafe { resource.fixture.free() }
}

pub struct Client implements IClone {
pub:
	resource arc.Arc[ServiceResource]
	build    fn (HttpRequest) !HttpRequest                      = unavailable_build
	begin    fn (&ServiceResource, OperationRequest) !Operation = unavailable_begin
}

pub fn new_client(resource ServiceResource, build fn (HttpRequest) !HttpRequest, begin fn (&ServiceResource, OperationRequest) !Operation) Client {
	return Client{ resource: arc.new(resource), build: build, begin: begin }
}

pub struct CredentialsProvider implements IClone {
pub:
	resource arc.Arc[ServiceResource]
	begin    fn (&ServiceResource, OperationRequest) !Operation = unavailable_begin
}

pub fn new_credentials_provider(resource ServiceResource, begin fn (&ServiceResource, OperationRequest) !Operation) CredentialsProvider {
	return CredentialsProvider{ resource: arc.new(resource), begin: begin }
}

pub struct CallbackListener implements Owned {
pub:
	redirect_uri string
	operation    Operation
}

pub struct Codec {
pub:
	parse_models          fn (&string) ![]CatalogModel = unavailable_models
	parse_token           fn (&string) !TokenResponse  = unavailable_token
	parse_credentials     fn (&[]u8) !CodexCredentials = unavailable_credentials
	serialize_credentials fn (&CodexCredentials) ![]u8 = unavailable_credentials_serialization
	parse_json            fn (&[]u8) !JsonDocument     = unavailable_json
}

pub struct Host {
pub:
	codec           Codec
	callback_server fn (CallbackConfig) !CallbackListener = unavailable_callback
	open_url        fn (&string) !                        = unavailable_browser
	random_bytes    fn (int) ![]u8                        = secure_random
	clock_ms        fn () i64    = system_clock_ms
	monotonic_ms    fn () u64    = monotonic_clock_ms
	log             fn (&string) = stderr_log
	notify          fn ()        = no_notify
	convert_request fn (LanguageModelRequest, ConversionOptions) !ResponseRequest = unavailable_conversion
	open_stream     fn (&Client, &RateLimiter, &string, &string, &string, ResponseRequest, &[]Header) !StreamOpening = unavailable_stream
}

fn no_notify() {}

fn stderr_log(value &string) { eprintln(*value) }

fn unavailable_build(_ HttpRequest) !HttpRequest {
	return error('openaisubscribed: HTTP builder is unavailable')
}

fn unavailable_begin(_ &ServiceResource, _ OperationRequest) !Operation {
	return error('openaisubscribed: native I/O adapter is unavailable')
}

fn unavailable_models(_ &string) ![]CatalogModel {
	return error('openaisubscribed: models JSON parser is unavailable')
}

fn unavailable_token(_ &string) !TokenResponse {
	return error('openaisubscribed: token JSON parser is unavailable')
}

fn unavailable_credentials(_ &[]u8) !CodexCredentials {
	return error('openaisubscribed: credentials JSON parser is unavailable')
}

fn unavailable_credentials_serialization(_ &CodexCredentials) ![]u8 {
	return error('openaisubscribed: credentials JSON serializer is unavailable')
}

fn unavailable_json(_ &[]u8) !JsonDocument {
	return error('openaisubscribed: JSON parser is unavailable')
}

fn unavailable_callback(_ CallbackConfig) !CallbackListener {
	return error('openaisubscribed: OAuth callback server is unavailable')
}

fn unavailable_browser(_ &string) ! {
	return error('openaisubscribed: browser opener is unavailable')
}

fn unavailable_conversion(_ LanguageModelRequest, _ ConversionOptions) !ResponseRequest {
	return error('openaisubscribed: OpenAI Responses request converter is unavailable')
}

fn unavailable_stream(_ &Client, _ &RateLimiter, _ &string, _ &string, _ &string, _ ResponseRequest, _ &[]Header) !StreamOpening {
	return error('openaisubscribed: rate-limited OpenAI Responses stream adapter is unavailable')
}

fn copy_option[T](value ?T) ?T {
	if item := value {
		$if T is $struct {
			return item.clone()
		} $else $if T is string {
			return item.clone()
		} $else $if T is $array {
			return item.clone()
		} $else {
			return item
		}
	}
	return none
}
