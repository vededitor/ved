// SPDX-License-Identifier: GPL-3.0-or-later
module xaisubscribed

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

pub const provider_id = 'x_ai_subscribed'
pub const provider_name = 'SuperGrok'
pub const xai_api_url = 'https://api.x.ai/v1'
pub const authorize_url = 'https://auth.x.ai/oauth2/authorize'
pub const token_url = 'https://auth.x.ai/oauth2/token'
pub const client_id = 'b1a00492-073a-47ea-816f-4c329264a828'
pub const oauth_scope = 'openid profile email offline_access grok-cli:access api:access'
/// Keychain slot. Must not collide with the xAI API-key provider (`https://api.x.ai/v1`).
pub const credentials_key = 'https://auth.x.ai/zed-supergrok'
pub const token_refresh_buffer_ms = u64(120000)
pub const inference_forbidden_message = 'Login succeeded, but this Grok account cannot use the API (HTTP 403). Some plans do not include this access. You can also use the separate xAI provider with an API key from console.x.ai.'

// Explicit presence allows a borrowed email to remain tied to its state guard.
pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub struct Credentials implements IClone {
pub:
	access_token  string
	refresh_token string
	expires_at_ms u64
	email         Text
}

pub fn (credentials &Credentials) is_expired(mut host Host) bool {
	return now_ms(mut host) + token_refresh_buffer_ms >= credentials.expires_at_ms
}

pub struct Failure implements IClone {
pub:
	message    string
	alternate  string
	debug_text string
}

pub fn (failure &Failure) msg() string { return failure.message.clone() }

pub fn (failure &Failure) code() int { return 0 }

pub fn failure(message string) Failure { return Failure{ message: message } }

fn (failure &Failure) details() string {
	return if failure.alternate.len > 0 {
		failure.alternate.clone()
	} else {
		failure.message.clone()
	}
}

fn (failure &Failure) debug() string {
	return if failure.debug_text.len > 0 { failure.debug_text.clone() } else { failure.details() }
}

fn contextual(message string, cause &Failure) Failure {
	return Failure{ message: message.clone(), alternate: '${message}: ${cause.details()}', debug_text: '${message}: ${cause.debug()}' }
}

pub enum RefreshErrorKind {
	fatal
	transient
}

pub struct RefreshError {
pub:
	kind  RefreshErrorKind
	cause Failure
}

pub fn (failure &RefreshError) msg() string { return failure.cause.msg() }

pub fn (failure &RefreshError) code() int { return int(failure.kind) }

pub enum PollState {
	pending
	ready
	failed
}

pub struct Poll[T] {
pub:
	state       PollState
	error_value Failure
pub mut:
	values []T
}

pub fn ready[T](value T) Poll[T] { return Poll[T]{ state: .ready, values: [value] } }

pub fn failed[T](error_value Failure) Poll[T] {
	return Poll[T]{ state: .failed, error_value: error_value }
}

pub struct Unit implements Copy {}

pub enum LogLevel {
	warning
	error
}

@[noinit]
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut resource Resource) drop() { resource.release(resource.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

fn release_resources(mut values []arc.Arc[Resource]) {
	for values.len > 0 {
		mut owner := values.pop()
		owner.drop()
	}
}

pub struct StoredCredentials implements IClone {
pub:
	present bool
	bytes   []u8
}

pub struct HttpRequest {
pub:
	method  string = 'POST'
	url     string
	headers map[string]string
	body    string
}

pub struct HttpResponse {
pub:
	status         u16
	status_display string
	body           string
}

pub struct CallbackConfig {
pub:
	host           string
	preferred_port u16
	has_fallback   bool
	path           string
}

pub struct CallbackBinding {
pub:
	redirect_uri string
	receiver     arc.Arc[Resource] @[required]
}

pub struct Callback {
pub:
	code  string
	state string
}

pub enum CallbackState {
	pending
	ready
	failed
	cancelled
}

pub struct CallbackPoll {
pub:
	state       CallbackState
	error_value Failure
pub mut:
	values []Callback
}

pub struct ClockReading {
pub:
	valid        bool
	milliseconds u64
	error_value  Failure
}

pub struct TokenResponse {
pub:
	access_token  string
	refresh_token Text
	id_token      Text
	expires_in    u64
	email         Text
}

pub struct PkceAuthorizeRequest {
pub:
	authorize_url string
	verifier      string
	state         string
	redirect_uri  string
}

pub struct LanguageModelRequest {
pub:
	thinking_allowed bool
	thinking_effort  Text
	native           wire.JsonValue
}

pub enum MaxTokensParameter {
	max_completion_tokens
}

pub struct RequestConversion {
pub:
	model                     string
	parallel_tools            bool
	supports_prompt_cache_key bool
	max_output_tokens         ?u64
	parameter                 MaxTokensParameter
	reasoning_effort          ?wire.ReasoningEffort
	interleaved_reasoning     bool
}

pub struct ModelCapabilities implements Copy {
pub:
	max_token_count     u64
	max_output_tokens   ?u64
	images              bool
	tools               bool
	parallel_tool_calls bool
	reasoning_effort    bool
}

pub enum XaiModel {
	grok47
	grok46
	grok45
}

pub struct ToolChoiceSupport implements Copy {
pub:
	auto bool
	none bool
	any  bool
}

pub struct LanguageModel {
pub mut:
	id                           string
	name                         string
	provider_id                  string
	provider_name                string
	telemetry_id                 string
	max_input_tokens             u64
	supports_tools               bool
	supports_images              bool
	supports_streaming_tools     bool
	tool_choice_support          ToolChoiceSupport
	supports_thinking            bool
	supported_effort_levels      []core.LanguageModelEffortLevel
	max_output_tokens            ?u64
	supports_split_token_display bool
	native_defaults              wire.JsonValue
}

pub interface ModelServices {
	capabilities(model XaiModel) ModelCapabilities
	new_language_model(id string, name string, provider_id string, provider_name string, telemetry string, max_input u64) LanguageModel
}

pub struct StreamOpened {
pub mut:
	streams []arc.Arc[Resource]
}

pub struct PermitGranted {
pub mut:
	permits []arc.Arc[Resource]
}

pub enum EventState {
	pending
	item
	ended
	failed
}

pub struct EventPoll {
pub:
	state       EventState
	event       core.LanguageModelCompletionEvent
	error_value core.LanguageModelCompletionError
}

// Native methods perform imported I/O/executor primitives only. The local
// AuthWork/OAuthFlow/CompletionWork poll methods own all source-local decisions.
pub interface Host {
	capabilities(model XaiModel) ModelCapabilities
	new_language_model(id string, name string, provider_id string, provider_name string, telemetry string, max_input u64) LanguageModel
mut:
	now() ClockReading
	random_bytes(count int) []u8
	new_state_id() u64
	notify(state_id u64)
	log(level LogLevel, message string)
	spawn_auth(work AuthWork) arc.Arc[Resource]
	spawn_completion(work CompletionWork) arc.Arc[Resource]
	read_credentials(provider &arc.Arc[Resource], key &string) arc.Arc[Resource]
	poll_read_credentials(operation &arc.Arc[Resource]) Poll[StoredCredentials]
	write_credentials(provider &arc.Arc[Resource], key &string, username &string, bytes []u8) arc.Arc[Resource]
	delete_credentials(provider &arc.Arc[Resource], key &string) arc.Arc[Resource]
	poll_unit(operation &arc.Arc[Resource]) Poll[Unit]
	start_callback_server(config CallbackConfig) !CallbackBinding
	poll_callback(receiver &arc.Arc[Resource]) CallbackPoll
	open_url(url &string)
	start_http(client &arc.Arc[Resource], request HttpRequest) !arc.Arc[Resource]
	poll_http(operation &arc.Arc[Resource]) Poll[HttpResponse]
	convert_openai(request LanguageModelRequest, conversion RequestConversion) !wire.Request
	acquire_limiter(limiter &arc.Arc[Resource]) arc.Arc[Resource]
	poll_permit(operation &arc.Arc[Resource]) Poll[PermitGranted]
	start_openai_stream(client &arc.Arc[Resource], provider_name &string, api_url &string, access_token &string, request wire.Request, extra_headers map[string]string) arc.Arc[Resource]
	poll_openai_stream(operation &arc.Arc[Resource]) StreamStartPoll
	background_executor() arc.Arc[Resource]
	map_chat_events(stream CompletionStream) arc.Arc[Resource]
	stream_in_background(stream arc.Arc[Resource], executor arc.Arc[Resource]) arc.Arc[Resource]
	poll_stream(stream &arc.Arc[Resource]) EventPoll
}

pub struct StreamStartPoll {
pub:
	state       PollState
	error_value core.LanguageModelCompletionError
pub mut:
	streams []arc.Arc[Resource]
}
