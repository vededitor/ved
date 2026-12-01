// SPDX-License-Identifier: GPL-3.0-or-later
module cloudmodels

import sync.arc

// Missing sibling/native functions have explicit typed contracts. Calls that
// return ! wait for the corresponding Rust await, or return the original error.
// The adapter must not invent successful requests or release a body prematurely.
// BEGIN translated source comments L55-L55
// Typed adapter contract for acquiring and refreshing LLM authentication tokens.
// END translated source comments
pub struct NativeApi {
pub:
	auth_context               fn (u64) AuthContext                   = empty_auth_context
	cached_token               fn (u64, &AuthContext) !string         = missing_token
	refresh_token              fn (u64, &AuthContext) !string         = missing_token
	has_data_retention_consent fn (u64) bool                          = no_consent
	build_url                  fn (u64, &string) !Url                 = missing_url
	validate_request           fn (u64, &HttpRequest) !               = missing_validate
	send                       fn (u64, &HttpRequest) !NativeResponse = missing_send
	read_body                  fn (u64, u64) !string                  = missing_body
	poll_line                  fn (u64, u64) !NativeLine              = missing_line
	wait_ready                 fn (u64, u64) !                        = missing_wait
	close_body                 fn (u64, u64)                                                        = ignore_resource
	decode_cloud_error         fn (u64, &string) !CloudApiError                                     = missing_cloud_error
	decode_models              fn (u64, &string) !ListModelsResponse                                = missing_models
	decode_count               fn (u64, &string) !u64                                               = missing_count
	decode_event               fn (u64, &string, bool, ResponseCodec) !CloudEvent                   = missing_event
	convert_request            fn (u64, &LanguageModelRequest, &ConversionOptions) !ProviderRequest = missing_convert
	into_compact_request       fn (u64, Provider, &ProviderRequest) !ProviderRequest                = missing_compact_request
	encode_provider_request    fn (u64, &ProviderRequest) !string        = missing_provider_encode
	encode_body                fn (u64, &CompletionBody) !string         = missing_encode
	new_mapper                 fn (u64, Provider, &string, &string) !u64 = missing_mapper
	map_event                  fn (u64, u64, &string) []CompletionItem   = missing_map
	close_mapper               fn (u64, u64)                     = ignore_resource
	acquire_limit              fn (u64, u64, &string, bool) !u64 = missing_limit
	release_limit              fn (u64, u64, u64)                = ignore_permit
	// The native executor schedules polling on a background executor for the
	// Anthropic/OpenAI/xAI paths; Google remains on the consumer's executor.
	select_executor           fn (u64, u64, bool) ! = missing_executor
	collect_compaction        fn (u64, &CompletionStream, &string) !CompactionResult = missing_collect
	decode_compaction         fn (u64, &string, &string) !CompactionResult           = missing_compaction
	anthropic_system_messages fn (u64, &string) bool                                       = no_capability
	anthropic_forced_tools    fn (u64, &string) bool                                       = no_capability
	classify_status           fn (u64, int, &string) ProviderCategory                      = default_status_category
	cloud_failure             fn (u64, &string, &string, &string, Seconds) CompletionError = default_cloud_failure
	notify                    fn (u64)          = ignore_release
	log                       fn (u64, &string) = ignore_log
	release                   fn (u64)          = ignore_release
	new_limiters              fn (u64) u64      = missing_limiters
	release_limiters          fn (u64, u64)     = ignore_resource
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('cloudmodels requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() { core.api.release(core.id) }

pub fn host_count(host &Host) u64 { return host.core.strong_count() }

// These four methods implement the CloudLlmTokenProvider trait's exact boundary.
pub fn (host &Host) auth_context() AuthContext {
	core := host.core.get()
	return core.api.auth_context(core.id)
}

pub fn (host &Host) cached_token(context &AuthContext) !string {
	core := host.core.get()
	return core.api.cached_token(core.id, context)
}

pub fn (host &Host) refresh_token(context &AuthContext) !string {
	core := host.core.get()
	return core.api.refresh_token(core.id, context)
}

// BEGIN translated source comments L69-L71
// Whether the user consented to upstream providers retaining inference logs
// for models whose LanguageModel.requires_data_retention flag is set.
// END translated source comments
pub fn (host &Host) has_data_retention_consent() bool {
	core := host.core.get()
	return core.api.has_data_retention_consent(core.id)
}

@[markused]
pub fn (mut body ResponseBody) drop() {
	if !body.closed {
		body.closed = true
		core := body.host.core.get()
		core.api.close_body(core.id, body.id)
	}
	body.host.drop()
}

fn send(host &Host, request &HttpRequest) !HttpResponse {
	core := host.core.get()
	response := core.api.send(core.id, request)!
	return HttpResponse{
		status:  response.status
		headers: response.headers.clone()
		body:    ResponseBody{ host: host.clone(), id: response.body_id }
	}
}

fn read_body(response &HttpResponse) !string {
	core := response.body.host.core.get()
	return core.api.read_body(core.id, response.body.id)
}

fn empty_auth_context(_ u64) AuthContext { return AuthContext{} }

fn no_consent(_ u64) bool { return false }

fn no_capability(_ u64, _ &string) bool { return false }

fn missing_token(_ u64, _ &AuthContext) !string {
	return ClientApiError{ kind: .invalid_response, detail: 'missing CloudLlmTokenProvider adapter' }
}

fn missing_url(_ u64, _ &string) !Url {
	return error('missing HttpClientWithUrl::build_zed_llm_url adapter')
}

fn missing_validate(_ u64, _ &HttpRequest) ! {
	return error('missing http::Request builder adapter')
}

fn missing_send(_ u64, _ &HttpRequest) !NativeResponse {
	return error('missing HttpClient::send adapter')
}

fn missing_body(_ u64, _ u64) !string { return error('missing AsyncRead body adapter') }

fn missing_line(_ u64, _ u64) !NativeLine {
	return error('missing AsyncBufRead::read_line adapter')
}

fn missing_wait(_ u64, _ u64) ! { return error('missing executor wakeup adapter') }

fn missing_cloud_error(_ u64, _ &string) !CloudApiError {
	return error('missing serde_json CloudApiError decoder')
}

fn missing_models(_ u64, _ &string) !ListModelsResponse {
	return error('missing serde_json ListModelsResponse decoder')
}

fn missing_count(_ u64, _ &string) !u64 { return error('missing serde_json CountResponse decoder') }

fn missing_event(_ u64, _ &string, _ bool, _ ResponseCodec) !CloudEvent {
	return error('missing serde_json CompletionEvent decoder')
}

fn missing_convert(_ u64, _ &LanguageModelRequest, _ &ConversionOptions) !ProviderRequest {
	return error('missing sibling provider request converter')
}

fn missing_compact_request(_ u64, _ Provider, _ &ProviderRequest) !ProviderRequest {
	return error('missing sibling into_compact_request converter')
}

fn missing_encode(_ u64, _ &CompletionBody) !string {
	return error('missing serde_json CompletionBody serializer')
}

fn missing_mapper(_ u64, _ Provider, _ &string, _ &string) !u64 {
	return error('missing sibling completion event mapper constructor')
}

fn missing_map(_ u64, _ u64, _ &string) []CompletionItem {
	return [CompletionItem{ failed: true, error: CompletionError{ kind: .other, detail: 'missing sibling completion event mapper' } }]
}

fn missing_limit(_ u64, _ u64, _ &string, _ bool) !u64 {
	return error('missing ModelRateLimiters adapter')
}

fn missing_executor(_ u64, _ u64, _ bool) ! { return error('missing stream executor adapter') }

fn missing_collect(_ u64, _ &CompletionStream, _ &string) !CompactionResult {
	return error('missing Anthropic collect_compaction_result adapter')
}

fn missing_compaction(_ u64, _ &string, _ &string) !CompactionResult {
	return error('missing OpenAI compacted context and token usage converters')
}

fn ignore_resource(_ u64, _ u64) {}

fn ignore_release(_ u64) {}

fn ignore_log(_ u64, _ &string) {}

// These defaults are dependency placeholders, identifiable as unknown. Native
// integration supplies language_model's provider error classifier and mapping.
fn default_status_category(_ u64, _ int, _ &string) ProviderCategory { return ProviderCategory{} }

fn default_cloud_failure(_ u64, provider &string, code &string, message &string, retry Seconds) CompletionError {
	return CompletionError{
		kind:        .provider_response
		provider:    provider.clone()
		error_code:  some_text(code.clone())
		detail:      message.clone()
		retry_after: retry
	}
}

fn missing_provider_encode(_ u64, _ &ProviderRequest) !string {
	return error('missing serde_json provider request serializer')
}

fn missing_limiters(_ u64) u64 { return 0 }

fn ignore_permit(_ u64, _ u64, _ u64) {}

pub fn new_limiter_set(host Host) LimiterSet {
	core := host.core.get()
	id := core.api.new_limiters(core.id)
	return LimiterSet{ core: arc.new(LimiterCore{ id: id, host: host }) }
}

pub fn (set &LimiterSet) clone() LimiterSet { return LimiterSet{ core: set.core.clone() } }

@[markused]
pub fn (mut set LimiterSet) drop() { set.core.drop() }

@[markused]
fn (mut set LimiterCore) drop() {
	core := set.host.core.get()
	if set.id != 0 { core.api.release_limiters(core.id, set.id) }
	set.host.drop()
}

fn (set &LimiterSet) registry_id() !u64 {
	id := set.core.get().id
	if id == 0 { return other_error('missing ModelRateLimiters registry adapter') }
	return id
}
