// SPDX-License-Identifier: GPL-3.0-or-later
module llamacpp

import sync.arc
import time

pub const api_url_default = 'http://localhost:8080'
pub const download_url = 'https://llama.app'
pub const models_url = 'https://huggingface.co/models?library=gguf&sort=trending'
pub const provider_id = 'llama.cpp'
pub const provider_name = 'llama.cpp'
pub const api_key_env_var_name = 'LLAMACPP_API_KEY'
pub const model_event_reconnect_interval_ms = u64(5000)
pub const assumed_unloaded_context = u64(131072)

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub struct AvailableModel implements IClone {
pub:
	name              string
	display_name      ?string
	max_tokens        u64
	supports_tools    ?bool
	supports_images   ?bool
	supports_thinking ?bool
}

pub struct Settings implements IClone {
pub mut:
	api_url          string
	auto_discover    bool
	available_models []AvailableModel
	context_window   ?u64
	custom_headers   []Header
}

pub struct Model implements IClone {
pub mut:
	name              string
	display_name      ?string
	max_tokens        u64
	supports_tools    bool
	supports_images   bool
	supports_thinking bool
}

pub struct LiveCapabilities implements IClone {
pub:
	max_tokens        u64
	supports_tools    bool
	supports_thinking bool
}

pub fn live_capabilities_of(model &Model) LiveCapabilities {
	return LiveCapabilities{ max_tokens: model.max_tokens, supports_tools: model.supports_tools, supports_thinking: model.supports_thinking }
}

pub struct ModelMeta implements IClone {
pub:
	n_ctx       ?u64
	n_ctx_train ?u64
}

// The protocol adapter supplies the sibling ModelEntry predicate results and
// Props accessors. This source's fallback/refinement decisions remain local.
pub struct ModelEntry implements IClone {
pub:
	id          string
	router      bool
	loaded      bool
	loading     bool
	images_hint bool
	meta        ?ModelMeta
}

pub struct Props implements IClone {
pub:
	context_length ?u64
	tools          bool
	images         bool
	thinking       bool
}

pub struct ModelEvent implements IClone {
pub:
	model               string
	load_failure        ?int
	load_progress       ?string
	changes_model_state bool
}

pub struct LanguageModel implements IClone {
pub:
	id                      string
	name                    string
	provider_id             string = provider_id
	provider_name           string = provider_name
	telemetry_id            string
	max_token_count         u64
	preserve_request_prefix bool
	supports_tools          bool
	tool_choice_auto        bool
	tool_choice_any         bool
	tool_choice_none        bool
	supports_images         bool
	supports_thinking       bool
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
	compaction
	reasoning_effort
	image
	tool_use
	tool_result
}

pub enum PartKind {
	text
	image
}

pub enum ToolInputKind {
	function
	custom
}

pub struct Image implements IClone {
pub:
	base64_url string
}

pub struct ToolResultPart implements IClone {
pub:
	kind  PartKind
	text  string
	image Image
}

pub struct RequestContent implements IClone {
pub:
	kind                      ContentKind
	text                      string
	image                     Image
	tool_id                   string
	tool_name                 string
	input_is_json             bool   = true
	input_compact_json        string = '{}'
	input_serialization_error bool
	tool_result               []ToolResultPart
}

pub struct RequestMessage implements IClone {
pub:
	role    Role
	content []RequestContent
}

pub struct RequestTool implements IClone {
pub:
	name              string
	description       string
	input_kind        ToolInputKind
	input_schema_json string = '{}'
}

pub enum ToolChoice {
	auto
	any
	none
}

pub enum WireToolChoice {
	auto
	required
	none
}

pub struct LanguageModelRequest implements Owned, IClone {
pub:
	messages          []RequestMessage
	tools             []RequestTool
	tool_choice       ?ToolChoice
	max_output_tokens ?u64
	stop              []string
	temperature       ?f32
}

pub struct MessagePart implements IClone {
pub:
	kind         PartKind
	text         string
	image_url    string
	image_detail ?string
}

pub struct ToolCall implements IClone {
pub:
	id        string
	name      string
	arguments string
}

pub enum ChatRole {
	user
	assistant
	system
	tool
}

pub struct ChatMessage implements IClone {
pub mut:
	role            ChatRole
	content         []MessagePart
	content_present bool = true
	plain_content   bool
	reasoning       []string
	tool_calls      []ToolCall
	tool_call_id    string
}

pub struct ToolDefinition implements IClone {
pub:
	name            string
	description     ?string
	parameters_json ?string
}

pub struct ChatCompletionRequest implements Owned, IClone {
pub:
	model         string
	messages      []ChatMessage
	stream        bool
	max_tokens    ?i32
	stop          ?[]string
	temperature   ?f32
	tools         []ToolDefinition
	tool_choice   ?WireToolChoice
	include_usage bool
}

pub enum FailureKind {
	other
	credentials_not_found
	connection_refused
	unavailable
}

pub struct Failure implements IClone, IError {
pub:
	kind                        FailureKind
	message                     string
	connection_refused_in_chain bool
}

pub fn (failure &Failure) msg() string { return failure.message.clone() }

pub fn (failure &Failure) code() int { return int(failure.kind) }

pub enum OperationKind {
	models
	props
	events
	key_load
	key_store
	key_url_change
}

pub struct ApiKeyState implements IClone {
pub:
	url      string
	key      ?string
	from_env bool
	native   []arc.Arc[ServiceResource]
}

pub struct NativeRequest implements Owned, IClone {
pub:
	kind      OperationKind
	api_url   string
	api_key   ?string
	headers   []Header
	model     ?string
	key_value ?string
	env_var   string = api_key_env_var_name
}

pub enum PollStatus {
	pending
	ready
	done
}

pub struct NativePoll implements IClone {
pub:
	status    PollStatus
	failure   ?Failure
	entries   []ModelEntry
	props     ?Props
	event     ModelEvent
	key_state ?ApiKeyState
}

pub struct NativeResource implements Drop {
pub:
	handle  uint
	fixture string
	poll    fn (&NativeResource, int) NativePoll = missing_poll
	release fn (&NativeResource)                 = no_native_release
}

fn no_native_release(_ &NativeResource) {}

@[markused]
pub fn (mut resource NativeResource) drop() {
	resource.release(&resource)
	unsafe { resource.fixture.free() }
}

pub struct Operation implements Owned {
pub:
	owner arc.Arc[NativeResource]
pub mut:
	index int
}

pub fn native_operation(resource NativeResource) Operation {
	return Operation{ owner: arc.new(resource) }
}

pub fn (mut operation Operation) poll() NativePoll {
	value := operation.owner.get().poll(operation.owner.get(), operation.index)
	operation.index++
	return value
}

pub struct ServiceResource implements Drop {
pub:
	handle  uint
	fixture string
	release fn (&ServiceResource) = no_service_release
}

fn no_service_release(_ &ServiceResource) {}

@[markused]
pub fn (mut resource ServiceResource) drop() {
	resource.release(&resource)
	unsafe { resource.fixture.free() }
}

pub struct HttpClient implements IClone {
pub:
	owner arc.Arc[ServiceResource]
}

pub struct CredentialsProvider implements IClone {
pub:
	owner arc.Arc[ServiceResource]
}

pub fn http_client(resource ServiceResource) HttpClient {
	return HttpClient{ owner: arc.new(resource) }
}

pub fn credentials_provider(resource ServiceResource) CredentialsProvider {
	return CredentialsProvider{ owner: arc.new(resource) }
}

pub struct RateLimiter implements IClone {
pub:
	owner arc.Arc[ServiceResource]
}

pub fn rate_limiter(resource ServiceResource) RateLimiter {
	return RateLimiter{ owner: arc.new(resource) }
}

pub struct KeyOperation implements Owned {
pub:
	state     ApiKeyState
	operation Operation
}

pub struct CompletionEvent implements IClone {
pub:
	payload_json string
}

pub struct CompletionPoll implements IClone {
pub:
	status  PollStatus
	failure ?Failure
	event   CompletionEvent
}

pub struct CompletionResource implements Drop {
pub:
	handle  uint
	fixture string
	poll    fn (&CompletionResource, int) CompletionPoll = missing_completion_poll
	release fn (&CompletionResource)                     = no_completion_release
}

fn no_completion_release(_ &CompletionResource) {}

@[markused]
pub fn (mut resource CompletionResource) drop() {
	resource.release(&resource)
	unsafe { resource.fixture.free() }
}

pub struct CompletionStream implements Owned {
pub:
	owner   arc.Arc[CompletionResource]
	client  HttpClient
	limiter RateLimiter
pub mut:
	index int
}

pub fn completion_stream(resource CompletionResource, client HttpClient, limiter RateLimiter) CompletionStream {
	return CompletionStream{ owner: arc.new(resource), client: client, limiter: limiter }
}

pub fn (mut stream CompletionStream) poll() CompletionPoll {
	value := stream.owner.get().poll(stream.owner.get(), stream.index)
	stream.index++
	return value
}

pub enum SettingsPatchKind {
	api_url
	context_window
}

pub struct SettingsPatch implements IClone {
pub:
	kind           SettingsPatchKind
	create_missing bool
	api_url        ?string
	context_window ?u64
}

pub struct Host {
pub:
	initial_key_state fn (&string, &string) !ApiKeyState = missing_initial_key
	change_key_url    fn (&CredentialsProvider, ApiKeyState, &string) !ApiKeyState        = missing_change_key_url
	begin             fn (&HttpClient, NativeRequest) !Operation                          = missing_begin
	key_operation     fn (&CredentialsProvider, ApiKeyState, NativeRequest) !KeyOperation = missing_key
	limiter_for_model fn (&string) !RateLimiter = missing_limiter
	open_completion   fn (&HttpClient, &RateLimiter, NativeRequest, ChatCompletionRequest) !CompletionStream = missing_completion
	update_settings   fn (SettingsPatch) ! = missing_settings
	open_url          fn (&string) !       = missing_open_url
	monotonic_ms      fn () u64            = system_monotonic_ms
	log               fn (&string)         = stderr_log
	notify            fn ()                = no_notify
}

fn system_monotonic_ms() u64 { return time.sys_mono_now() / 1000000 }

fn stderr_log(value &string) { eprintln(*value) }

fn no_notify() {}

fn missing_poll(_ &NativeResource, _ int) NativePoll {
	return NativePoll{ status: .ready, failure: Failure{ kind: .unavailable, message: 'llamacpp: native operation poll is unavailable' } }
}

fn missing_begin(_ &HttpClient, _ NativeRequest) !Operation {
	return error('llamacpp: protocol I/O is unavailable')
}

fn missing_key(_ &CredentialsProvider, _ ApiKeyState, _ NativeRequest) !KeyOperation {
	return error('llamacpp: ApiKeyState credential adapter is unavailable')
}

fn missing_limiter(_ &string) !RateLimiter {
	return error('llamacpp: model rate limiter is unavailable')
}

fn missing_completion(_ &HttpClient, _ &RateLimiter, _ NativeRequest, _ ChatCompletionRequest) !CompletionStream {
	return error('llamacpp: rate-limited chat completion and mapper are unavailable')
}

fn missing_completion_poll(_ &CompletionResource, _ int) CompletionPoll {
	return CompletionPoll{ status: .ready, failure: Failure{ kind: .unavailable, message: 'llamacpp: completion poll is unavailable' } }
}

fn missing_settings(_ SettingsPatch) ! {
	return error('llamacpp: settings-file updater is unavailable')
}

fn missing_open_url(_ &string) ! { return error('llamacpp: browser opener is unavailable') }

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

fn missing_initial_key(_ &string, _ &string) !ApiKeyState {
	return error('llamacpp: ApiKeyState initializer is unavailable')
}

fn missing_change_key_url(_ &CredentialsProvider, _ ApiKeyState, _ &string) !ApiKeyState {
	return error('llamacpp: ApiKeyState URL change adapter is unavailable')
}

pub fn (key &ApiKeyState) clone() ApiKeyState {
	mut native := []arc.Arc[ServiceResource]{}
	for index in 0 .. key.native.len { native << key.native[index].clone() }
	return ApiKeyState{ url: key.url.clone(), key: copy_option(key.key), from_env: key.from_env, native: native }
}
