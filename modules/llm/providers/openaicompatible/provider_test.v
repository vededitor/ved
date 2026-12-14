// vtest vflags: -ownership
module openaicompatible

import modules.llm.providers.openaicompletion as completion
import sync.arc

#include "@VMODROOT/modules/llm/providers/openaicompatible/lifetime_probe.h"
fn C.zed_openai_compatible_alloc() u64
fn C.zed_openai_compatible_release(u64)
fn C.zed_openai_compatible_live() u64
fn native_release(id u64) { C.zed_openai_compatible_release(id) }
fn native_owner() arc.Arc[Resource] { return resource(C.zed_openai_compatible_alloc(), native_release) }

struct Fixture implements Drop {
mut:
	snapshot arc.Arc[StateSnapshot]
	limiters map[string]arc.Arc[Resource]
	permit_weaks []arc.Weak[Resource]
	permits_pending int
	operation_pending int
	calls []string
	requests []WireRequest
	urls []string
	keys []string
	provider_names []string
	headers [][]Header
	mapped_owners []string
	operation_error bool
	empty_result bool
}
fn fixture(models []AvailableModel, api_key ?string) Fixture {
	return Fixture{ snapshot: arc.new(StateSnapshot{ settings: Settings{ api_url_value: 'https://initial', available_models: models, custom_headers: [Header{ name: 'X-Test', value: 'one' }] }, api_key: api_key, authenticated: api_key != none }) }
}
fn (mut host Fixture) new_api_state(id arc.Arc[string], credentials arc.Arc[Resource]) StateHandle {
	host.calls << 'state:${*id.get()}'
	return StateHandle{ native: native_owner(), provider_id: id, credentials: credentials }
}
fn (mut host Fixture) state_snapshot(_ &StateHandle) arc.Arc[StateSnapshot] { return host.snapshot.clone() }
fn (mut host Fixture) authenticate(_ &StateHandle) ApiTask { host.calls << 'authenticate'; return ApiTask{ owner: native_owner() } }
fn (mut host Fixture) set_api_key(_ &StateHandle, key ?string) ApiTask { host.calls << 'set:${key or { "<none>" }}'; return ApiTask{ owner: native_owner() } }
fn (mut host Fixture) configuration_view(state StateHandle, label &string, placeholder &string) arc.Arc[Resource] {
	host.calls << 'view:${*label}:${*placeholder}:${*state.provider_id.get()}'
	drop_owned(state)
	return native_owner()
}
fn (mut host Fixture) new_limiter_registry() arc.Arc[Resource] { host.calls << 'registry'; return native_owner() }
fn (mut host Fixture) limiter_for_model(_ &Resource, model_id &string) arc.Arc[Resource] {
	host.calls << 'limiter:${*model_id}'
	if existing := host.limiters[*model_id] { return existing.clone() }
	created := native_owner()
	host.limiters[*model_id] = created.clone()
	return created
}
fn (mut host Fixture) acquire_stream_permit(_ &Resource) !PermitPoll {
	host.calls << 'permit'
	if host.permits_pending > 0 { host.permits_pending--; return PermitPoll{} }
	permit := native_owner()
	host.permit_weaks << permit.downgrade()
	return PermitPoll{ state: .ready, owners: [permit] }
}
fn (mut host Fixture) start_chat(_ &Resource, provider &string, url &string, key &string, request completion.ChatRequest, headers &[]Header) !arc.Arc[Resource] {
	host.calls << 'chat'
	host.provider_names << provider.clone(); host.urls << url.clone(); host.keys << key.clone(); host.headers << headers.clone()
	host.requests << WireRequest(request)
	return native_owner()
}
fn (mut host Fixture) start_response(_ &Resource, provider &string, url &string, key &string, request completion.ResponseRequest, headers &[]Header) !arc.Arc[Resource] {
	host.calls << 'responses'
	host.provider_names << provider.clone(); host.urls << url.clone(); host.keys << key.clone(); host.headers << headers.clone()
	host.requests << WireRequest(request)
	return native_owner()
}
fn (mut host Fixture) poll_operation(_ &Resource) !OperationPoll {
	host.calls << 'poll'
	if host.empty_result { return OperationPoll{ state: .ready } }
	if host.operation_error { return error('HTTP failed') }
	if host.operation_pending > 0 { host.operation_pending--; return OperationPoll{} }
	return OperationPoll{ state: .ready, streams: [native_owner()] }
}
fn (mut host Fixture) map_chat_stream(source arc.Arc[Resource]) arc.Arc[Resource] { host.calls << 'map_chat'; return source }
fn (mut host Fixture) map_response_stream(source arc.Arc[Resource], compaction_owner arc.Arc[string]) arc.Arc[Resource] {
	host.calls << 'map_responses'; host.mapped_owners << compaction_owner.get().clone(); drop_owned(compaction_owner); return source
}
fn (mut host Fixture) background_executor() arc.Arc[Resource] { host.calls << 'executor'; return native_owner() }
fn (mut host Fixture) stream_in_background(source arc.Arc[Resource], executor arc.Arc[Resource]) arc.Arc[Resource] {
	host.calls << 'background'; drop_owned(executor); return source
}
fn permit_alive(weak &arc.Weak[Resource]) bool { if mut owner := weak.upgrade() { owner.drop(); return true }; return false }
fn sample_model(chat bool, effort ?completion.ReasoningEffort) AvailableModel {
	return AvailableModel{ name: 'model', display_name: 'Display', max_tokens: 8000, max_output_tokens: 400,
		reasoning_effort: effort, capabilities: ModelCapabilities{ chat_completions: chat, images: true, parallel_tool_calls: true, prompt_cache_key: true } }
}
fn sample_request() completion.LanguageModelRequest {
	return completion.LanguageModelRequest{ messages: [completion.LanguageModelRequestMessage{ role: .user, content: [completion.Content{ kind: .text, text: 'hello' }] }], max_output_tokens: 1000, thinking_allowed: true, thinking_effort: 'high', speed: .fast, prompt_cache_key: 'cache', tools: [completion.RequestTool{ name: 'echo', input_schema: completion.JsonValue{ json_text: '{"type":"object"}' } }] }
}

fn test_reasoning_selection_none_opt_out_and_supported_levels() {
	enabled := sample_model(true, .medium)
	levels := supported_thinking_effort_levels(&enabled)
	assert levels.len == 6 && levels[2].is_default && levels[4].name == 'Extra High'
	assert levels[0].supports_disabling_thinking == none
	request := sample_request()
	assert chat_completion_reasoning_effort(&request, &enabled) or { completion.ReasoningEffort.none } == .high
	for invalid in ['none', 'HIGH', 'unknown', ''] {
		invalid_request := completion.LanguageModelRequest{ thinking_allowed: true, thinking_effort: invalid.clone() }
		assert chat_completion_reasoning_effort(&invalid_request, &enabled) or { completion.ReasoningEffort.none } == .medium
	}
	disabled := completion.LanguageModelRequest{ thinking_allowed: false, thinking_effort: 'high' }
	assert chat_completion_reasoning_effort(&disabled, &enabled) == ?completion.ReasoningEffort(.none)
	absent := sample_model(true, none)
	assert chat_completion_reasoning_effort(&disabled, &absent) == none
	assert supported_thinking_effort_levels(&absent).len == 0
	opted_out := sample_model(false, .none)
	assert default_thinking_reasoning_effort(&opted_out) == none && supports_none_reasoning_effort(&opted_out)
	assert chat_completion_reasoning_effort(&request, &opted_out) == ?completion.ReasoningEffort(.none)
	adjusted := disable_response_thinking_for_none_effort(sample_request(), &opted_out)
	assert !adjusted.thinking_allowed && adjusted.thinking_effort == none
	legacy := AvailableModel{ capabilities: ModelCapabilities{ max_tokens_parameter: true } }
	assert chat_completion_max_tokens_parameter(&legacy) == .max_tokens
	assert chat_completion_max_tokens_parameter(&absent) == .max_completion_tokens
}

fn exercise_catalog() {
	mut host := fixture([sample_model(true, .medium), AvailableModel{ name: 'second', display_name: '', max_tokens: 12, capabilities: ModelCapabilities{ tools: false } }], 'key')
	id := arc.new('custom'.to_owned())
	provider := new_provider(id.clone(), native_owner(), native_owner(), mut host)
	assert *provider.id().get() == 'custom' && *provider.name().get() == 'custom'
	assert provider.icon() == 'AiOpenAiCompat'
	assert provider.default_fast_model() == none
	catalog := provider.available_models(mut host)
	assert (*catalog.models())[0].name == 'model'
	models := provider.provided_models(mut host)
	assert models.len == 2 && models[1].name == ''
	assert models[0].supports_tools && models[0].supports_images && models[0].supports_thinking
	assert models[0].supports_streaming_tools && models[0].supports_split_token_display
	assert !models[0].supports_fast_mode && !models[0].supports_disabling_thinking
	assert !models[1].tool_choice_auto && !models[1].tool_choice_any && models[1].tool_choice_none
	assert models[0].telemetry_id == 'openai/model' && models[0].max_output_tokens or { 0 } == 400
	assert (provider.default_model(mut host) or { panic('default') }).id == 'model'
	assert provider.is_authenticated(mut host)
	auth := provider.authenticate(mut host)
	drop_owned(auth)
	stored := provider.set_api_key(none, mut host)
	drop_owned(stored)
	mut page := provider.settings_view() or { panic('page') }
	assert page.provider_label == 'OpenAI' && page.key_placeholder.len == 51
	mut view := page.open(mut host)
	view.drop()
	mut state := provider.observable_entity() or { panic('state') }
	assert *state.provider_id.get() == 'custom'
	host.snapshot = arc.new(StateSnapshot{})
	assert (*catalog.models())[0].name == 'model'
	assert provider.default_model(mut host) == none
	if _ := provider.config(&models[0], mut host) { assert false } else { assert err is CompletionError; assert err.code() == int(CompletionErrorKind.model_unavailable) }
	assert host.calls.contains('authenticate') && host.calls.contains('set:<none>')
	state.drop()
	page.drop()
 assert provider.state.native.strong_count() == 1
 assert provider.state.credentials.strong_count() == 1
 assert provider.http_client.strong_count() == 1
 assert provider.request_limiters.strong_count() == 1
}
fn test_catalog_order_capabilities_configuration_and_shared_state_cleanup() {
	exercise_catalog()
	assert C.zed_openai_compatible_live() == 0
}
fn exercise_chat() {
	mut host := fixture([sample_model(true, .medium)], 'first-key')
	host.permits_pending = 1
	host.operation_pending = 1
	provider := new_provider(arc.new('endpoint'.to_owned()), native_owner(), native_owner(), mut host)
	model := provider.default_model(mut host) or { panic('model') }
	mut future := provider.stream_completion(&model, sample_request(), mut host)
	host.snapshot = arc.new(StateSnapshot{ settings: Settings{ api_url_value: 'https://new' }, api_key: 'new-key' })
	assert !(future.poll(mut host) or { panic(err) }).ready
	assert host.requests.len == 0
	assert !(future.poll(mut host) or { panic(err) }).ready
	assert host.requests.len == 1 && host.urls == ['https://initial'] && host.keys == ['first-key']
	assert host.provider_names == ['endpoint'] && host.headers[0][0].value == 'one'
	{
	wire := &host.requests[0]
	if wire is completion.ChatRequest {
		assert wire.service_tier == none && wire.reasoning_effort == ?completion.ReasoningEffort(.high)
		assert wire.max_completion_tokens or { 0 } == 400 && wire.max_tokens == none
		assert wire.parallel_tool_calls or { false }
		assert wire.prompt_cache_key or { '' } == 'cache'
		assert wire.messages.len == 1
		assert wire.messages[0].role == .user
  assert (wire.messages[0].content or { panic('content') })[0].text == 'hello'
  assert wire.tools[0].name == 'echo'
  assert (wire.tools[0].parameters or { panic('parameters') }).json_text == '{"type":"object"}' 
	} else { assert false }
	}
	mut ready := future.poll(mut host) or { panic(err) }
	assert ready.ready && ready.streams.len == 1
	assert host.calls.contains('map_chat') && host.calls.contains('background')
	weak := host.permit_weaks[0].clone()
	assert permit_alive(&weak)
	stream := ready.take_stream()
	assert stream.native().id != 0
	drop_owned(stream)
	assert !permit_alive(&weak)
 assert provider.state.native.strong_count() == 1
 assert provider.state.credentials.strong_count() == 1
 assert provider.http_client.strong_count() == 1
 assert provider.request_limiters.strong_count() == 1
}
fn test_chat_pipeline_clears_speed_captures_settings_and_retains_permit_for_stream() {
	exercise_chat()
	assert C.zed_openai_compatible_live() == 0
}
fn exercise_responses() {
	mut host := fixture([sample_model(false, .none)], 'key')
	provider := new_provider(arc.new('owner-id'.to_owned()), native_owner(), native_owner(), mut host)
	model := provider.default_model(mut host) or { panic('model') }
	assert !model.supports_thinking
	mut future := provider.stream_completion(&model, sample_request(), mut host)
	mut ready := future.poll(mut host) or { panic(err) }
	assert ready.ready
	wire := &host.requests[0]
	if wire is completion.ResponseRequest {
		assert wire.service_tier == none
		assert (wire.reasoning or { panic('reasoning') }).effort == .none
		assert !(wire.reasoning or { panic('reasoning') }).summary_auto
		assert wire.max_output_tokens or { 0 } == 400
	} else { assert false }
	assert host.mapped_owners == ['owner-id']
	assert host.calls.contains('map_responses')
	stream := ready.take_stream()
	drop_owned(stream)
}
fn test_responses_opt_out_and_compaction_owner_routing() {
	exercise_responses()
	assert C.zed_openai_compatible_live() == 0
}
fn exercise_failures() {
	mut host := fixture([sample_model(true, .low)], none)
	provider := new_provider(arc.new('provider'.to_owned()), native_owner(), native_owner(), mut host)
	model := provider.default_model(mut host) or { panic('model') }
	mut missing := provider.stream_completion(&model, sample_request(), mut host)
	if _ := missing.poll(mut host) { assert false } else { assert err is CompletionError; assert err.code() == int(CompletionErrorKind.no_api_key) }
	assert host.requests.len == 0
	assert !permit_alive(&host.permit_weaks[0])
	bad := completion.LanguageModelRequest{ tools: [completion.RequestTool{ kind: .custom, name: 'custom' }] }
	mut invalid := provider.stream_completion(&model, bad, mut host)
	if _ := invalid.poll(mut host) { assert false } else { assert err.msg().contains('custom tools') }
	assert host.requests.len == 0
	host.snapshot = arc.new(StateSnapshot{ settings: Settings{ api_url_value: 'url', available_models: [sample_model(true, .low)] }, api_key: 'key' })
	host.operation_error = true
	mut failed := provider.stream_completion(&model, sample_request(), mut host)
	if _ := failed.poll(mut host) { assert false } else { assert err.msg() == 'HTTP failed' }
	assert !permit_alive(&host.permit_weaks[1])
}
fn test_missing_key_conversion_and_http_errors_release_native_permits() {
	exercise_failures()
	assert C.zed_openai_compatible_live() == 0
}
fn exercise_cancellation() {
	mut host := fixture([sample_model(true, none)], 'key')
	host.operation_pending = 10
	provider := new_provider(arc.new('cancel'.to_owned()), native_owner(), native_owner(), mut host)
	model := provider.default_model(mut host) or { panic('model') }
	mut future := provider.stream_completion(&model, sample_request(), mut host)
	assert !(future.poll(mut host) or { panic(err) }).ready
	weak := host.permit_weaks[0].clone()
	assert permit_alive(&weak)
	drop_owned(future)
	assert !permit_alive(&weak)
}
fn test_dropping_pending_completion_releases_operation_and_stream_permit() {
	exercise_cancellation()
	assert C.zed_openai_compatible_live() == 0
}

fn (mut host Fixture) drop() {
 host.snapshot.drop()
 host.limiters.clear()
 for host.permit_weaks.len > 0 { mut weak := host.permit_weaks.pop(); weak.drop() }
 for host.requests.len > 0 { drop_owned(host.requests.pop()) }
 for host.calls.len > 0 { drop_owned(host.calls.pop()) }
 for host.urls.len > 0 { drop_owned(host.urls.pop()) }
 for host.keys.len > 0 { drop_owned(host.keys.pop()) }
 for host.provider_names.len > 0 { drop_owned(host.provider_names.pop()) }
 for host.headers.len > 0 { drop_owned(host.headers.pop()) }
 for host.mapped_owners.len > 0 { drop_owned(host.mapped_owners.pop()) }
 unsafe { host.limiters.free(); host.permit_weaks.free(); host.requests.free(); host.calls.free(); host.urls.free(); host.keys.free(); host.provider_names.free(); host.headers.free(); host.mapped_owners.free() }
}

fn exercise_failed_response() {
	mut host := fixture([sample_model(false, .low)], 'key')
	host.operation_error = true
	provider := new_provider(arc.new('failed'.to_owned()), native_owner(), native_owner(), mut host)
	model := provider.default_model(mut host) or { panic('model') }
	refs := provider.provider_id.strong_count()
	mut future := provider.stream_completion(&model, sample_request(), mut host)
	executor := future.executors[0].downgrade()
	if _ := future.poll(mut host) { assert false } else { assert err.msg() == 'HTTP failed' }
	assert !permit_alive(&host.permit_weaks[0])
	assert !permit_alive(&executor)
	assert provider.provider_id.strong_count() == refs
	if _ := future.poll(mut host) { assert false } else { assert err.msg().contains('already finished') }
}

fn test_failed_response_releases_executor_and_compaction_owner_before_drop() {
	exercise_failed_response()
	assert C.zed_openai_compatible_live() == 0
}

fn exercise_empty_result() {
	mut host := fixture([sample_model(true, none)], 'key')
	host.empty_result = true
	provider := new_provider(arc.new('empty'.to_owned()), native_owner(), native_owner(), mut host)
	model := provider.default_model(mut host) or { panic('model') }
	mut future := provider.stream_completion(&model, sample_request(), mut host)
	if _ := future.tasks[0].poll(mut host) { assert false } else {
		assert err.msg() == 'HTTP adapter did not return one response stream'
	}
	assert !permit_alive(&host.permit_weaks[0])
	assert future.tasks[0].operations.len == 0
	if _ := future.tasks[0].poll(mut host) { assert false } else { assert err.msg().contains('already finished') }
}

fn test_invalid_ready_result_ends_stream_and_releases_operation() {
	exercise_empty_result()
	assert C.zed_openai_compatible_live() == 0
}
