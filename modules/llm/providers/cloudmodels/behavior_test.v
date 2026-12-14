// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module cloudmodels

struct CloudFixture {
mut:
	requests              []HttpRequest
	conversions           []ConversionOptions
	inputs                []LanguageModelRequest
	bodies                []CompletionBody
	lines                 []NativeLine
	cloud_error           CloudApiError
	models                ListModelsResponse
	status                int  = 200
	status_headers        bool = true
	read_fails            bool
	encode_provider_fails bool
	encode_body_fails     bool
	token_calls           int
	refresh_calls         int
	acquires              int
	releases              int
	closed_bodies         int
	closed_mappers        int
	host_releases         int
	notifications         int
	background            bool
	stream_limit          bool
	registry_count        int
	registry_closes       int
	acquired_registries   []u64
}

__global cloud_fixture CloudFixture

fn fixture_auth(_ u64) AuthContext { return AuthContext{ id: 42, payload: 'session' } }

fn fixture_cached(id u64, context &AuthContext) !string {
	assert context.id == 42
	cloud_fixture.token_calls++
	if id == 11 { return ClientApiError{ kind: .unauthorized, detail: 'unauthorized' } }
	return 'old-token'.to_owned()
}

fn fixture_refresh(_ u64, context &AuthContext) !string {
	assert context.id == 42
	cloud_fixture.refresh_calls++
	return 'new-token'.to_owned()
}

fn fixture_consent(id u64) bool { return id != 12 }

fn fixture_url(_ u64, path &string) !Url {
	return Url{ serialized: 'https://llm.example${*path}', host: some_text('llm.example') }
}

fn fixture_validate(id u64, _ &HttpRequest) ! { if id == 13 { return error('bad header') } }

fn fixture_send(id u64, request &HttpRequest) !NativeResponse {
	cloud_fixture.requests << request.clone()
	if id == 14 { return error('connection reset') }
	mut headers := []Header{}
	if cloud_fixture.status_headers {
		headers << Header{ name: status_response_header, value: 'false' }
	}
	if id == 2 && cloud_fixture.requests.len == 1 {
		headers << Header{ name: 'X-Zed-Expired-Token', value: 'false' }
	}
	status := if id == 1 { 401 } else { cloud_fixture.status }
	return NativeResponse{ status: status, headers: headers, body_id: u64(cloud_fixture.requests.len) }
}

fn fixture_body(_ u64, _ u64) !string {
	if cloud_fixture.read_fails { return error('read failed') }
	return 'response-body'.to_owned()
}

fn fixture_line(_ u64, _ u64) !NativeLine {
	if cloud_fixture.read_fails { return error('stream read failed') }
	if cloud_fixture.lines.len == 0 { return NativeLine{ kind: .done } }
	return cloud_fixture.lines.pop_left()
}

fn fixture_wait(_ u64, _ u64) ! {}

fn fixture_close(_ u64, _ u64) { cloud_fixture.closed_bodies++ }

fn fixture_cloud_error(_ u64, text &string) !CloudApiError {
	if *text == 'not-json' { return error('invalid JSON') }
	return cloud_fixture.cloud_error.clone()
}

fn fixture_models(_ u64, _ &string) !ListModelsResponse { return cloud_fixture.models.clone() }

fn fixture_count(_ u64, _ &string) !u64 { return 123 }

fn fixture_event(_ u64, line &string, with_status bool, codec ResponseCodec) !CloudEvent {
	if *line == 'malformed' || (codec == .open_ai_compacted_response && *line == '{}') {
		return error('invalid event JSON')
	}
	if !with_status { return CloudEvent{ payload_json: line.clone() } }
	return match *line {
		'end' { CloudEvent{ kind: .status, status: RequestStatus{ kind: .stream_ended } } }
		'keep' { CloudEvent{ kind: .status, status: RequestStatus{ kind: .keep_alive } } }
		'unknown' { CloudEvent{ kind: .status, status: RequestStatus{ kind: .unknown } } }
		'queued' {
			CloudEvent{ kind: .status, status: RequestStatus{ kind: .queued, position: 3 } }
		}
		'started' { CloudEvent{ kind: .status, status: RequestStatus{ kind: .started } } }
		'failed' {
			CloudEvent{ kind: .status, status: RequestStatus{ kind: .failed, code: 'upstream_http_429', message: 'slow down', retry_after: Seconds{ present: true, value: 2.5 } } }
		}
		else { CloudEvent{ payload_json: line.clone() } }
	}
}

fn fixture_convert(_ u64, request &LanguageModelRequest, options &ConversionOptions) !ProviderRequest {
	cloud_fixture.inputs << request.clone()
	cloud_fixture.conversions << options.clone()
	return ProviderRequest{ model: options.model.clone(), payload_json: request.payload_json.clone(), speed: request.speed.clone() }
}

fn fixture_compact_request(_ u64, _ Provider, request &ProviderRequest) !ProviderRequest {
	return request.clone()
}

fn fixture_provider_encode(_ u64, request &ProviderRequest) !string {
	if cloud_fixture.encode_provider_fails { return error('provider JSON failed') }
	return request.payload_json.clone()
}

fn fixture_encode(_ u64, body &CompletionBody) !string {
	if cloud_fixture.encode_body_fails { return error('body JSON failed') }
	cloud_fixture.bodies << body.clone()
	return body.provider_request_json.clone()
}

fn fixture_mapper(_ u64, _ Provider, _ &string, _ &string) !u64 { return 91 }

fn fixture_map(_ u64, mapper u64, text &string) []CompletionItem {
	assert mapper == 91
	return [CompletionItem{ event: CompletionEvent{ payload_json: text.clone() } },
		CompletionItem{ event: CompletionEvent{ payload_json: 'tail:${*text}' } }]
}

fn fixture_close_mapper(_ u64, mapper u64) {
	assert mapper == 91
	cloud_fixture.closed_mappers++
}

fn fixture_limit(_ u64, registry u64, _ &string, stream bool) !u64 {
	cloud_fixture.acquires++
	cloud_fixture.acquired_registries << registry
	cloud_fixture.stream_limit = stream
	return 7
}

fn fixture_release_limit(_ u64, _ u64, permit u64) {
	assert permit == 7
	cloud_fixture.releases++
}

fn fixture_executor(_ u64, _ u64, background bool) ! { cloud_fixture.background = background }

fn fixture_collect(_ u64, stream &CompletionStream, _ &string) !CompactionResult {
	poll := stream.next()
	assert poll.kind == .item
	if poll.item.failed { return poll.item.error.clone() }
	return CompactionResult{ context_json: poll.item.event.payload_json.clone(), usage_json: 'usage' }
}

fn fixture_compaction(_ u64, text &string, upstream &string) !CompactionResult {
	assert *upstream == 'openai'
	return CompactionResult{ context_json: text.clone(), usage_json: 'usage' }
}

fn fixture_capability(_ u64, text &string) bool { return !text.starts_with(fable_model_prefix) }

fn fixture_category(_ u64, status int, _ &string) ProviderCategory {
	return ProviderCategory{
		kind: if status == 429 {
			.rate_limit
		} else if status == 503 {
			.overloaded
		} else {
			.other
		}
	}
}

fn fixture_cloud_failure(_ u64, provider &string, code &string, message &string, retry Seconds) CompletionError {
	return CompletionError{
		kind:        .provider_response
		provider:    provider.clone()
		error_code:  some_text(code.clone())
		detail:      message.clone()
		retry_after: retry
		category:    .rate_limit
	}
}

fn fixture_notify(_ u64) { cloud_fixture.notifications++ }

fn fixture_release(_ u64) { cloud_fixture.host_releases++ }

fn fixture_host(id u64) Host {
	return new_host(id, NativeApi{
		new_limiters:               fixture_new_limiters
		release_limiters:           fixture_release_limiters
		auth_context:               fixture_auth
		cached_token:               fixture_cached
		refresh_token:              fixture_refresh
		has_data_retention_consent: fixture_consent
		build_url:                  fixture_url
		validate_request:           fixture_validate
		send:                       fixture_send
		read_body:                  fixture_body
		poll_line:                  fixture_line
		wait_ready:                 fixture_wait
		close_body:                 fixture_close
		decode_cloud_error:         fixture_cloud_error
		decode_models:              fixture_models
		decode_count:               fixture_count
		decode_event:               fixture_event
		convert_request:            fixture_convert
		into_compact_request:       fixture_compact_request
		encode_body:                fixture_encode
		encode_provider_request:    fixture_provider_encode
		new_mapper:                 fixture_mapper
		map_event:                  fixture_map
		close_mapper:               fixture_close_mapper
		acquire_limit:              fixture_limit
		release_limit:              fixture_release_limit
		select_executor:            fixture_executor
		collect_compaction:         fixture_collect
		decode_compaction:          fixture_compaction
		anthropic_system_messages:  fixture_capability
		anthropic_forced_tools:     fixture_capability
		classify_status:            fixture_category
		cloud_failure:              fixture_cloud_failure
		notify:                     fixture_notify
		release:                    fixture_release
	})
}

fn fixture_model(provider Provider) CloudModel {
	return CloudModel{
		provider:                        provider
		id:                              'model'
		display_name:                    'Model'
		max_token_count:                 100000
		max_output_tokens:               4096
		supports_thinking:               true
		supports_parallel_tool_calls:    true
		supports_server_side_compaction: true
		supported_effort_levels:         [EffortLevel{ name: 'None', value: 'none' },
			EffortLevel{ name: 'High', value: 'high' }]
	}
}

fn fixture_provider(kind Provider) CloudModelProvider {
	mut provider := new_provider(fixture_host(0), some_text('1.2.3'))
	provider.update_models(ListModelsResponse{ models: [fixture_model(kind)] })
	return provider
}

fn fixture_description() LanguageModel { return LanguageModel{ id: 'model', name: 'Model' } }

fn queue_lines(lines []string) {
	for line in lines { cloud_fixture.lines << NativeLine{ kind: .item, line: line.clone() } }
}

fn test_authentication_retries_once_and_header_presence_is_enough() {
	cloud_fixture = CloudFixture{}
	{
		host := fixture_host(1)
		response := authenticated_llm_request(&host, host.auth_context(), RequestTemplate{ method: 'POST', url: 'https://example', body: 'body' }) or { panic(err) }
		assert response.status == 401
		assert cloud_fixture.requests.len == 2
		assert cloud_fixture.refresh_calls == 1 && cloud_fixture.token_calls == 1
		assert cloud_fixture.requests[0].headers[0].value == 'Bearer old-token'
		assert cloud_fixture.requests[1].headers[0].value == 'Bearer new-token'
	}
	assert cloud_fixture.closed_bodies == 2 && cloud_fixture.host_releases == 1
	cloud_fixture = CloudFixture{}
	{
		host := fixture_host(2)
		response := authenticated_llm_request(&host, host.auth_context(), RequestTemplate{}) or { panic(err) }
		assert response.status == 200 && cloud_fixture.requests.len == 2
	}
	assert cloud_fixture.closed_bodies == 2
}

fn test_token_error_classification_is_distinct_from_transport() {
	cloud_fixture = CloudFixture{}
	host := fixture_host(0)
	unauthorized := LlmRequestError{ kind: .token, token_error: ClientApiError{ kind: .unauthorized } }.into_completion_error('host', &host)
	assert unauthorized.kind == .provider_response && unauthorized.category == .authentication && unauthorized.status.value == 401
	not_signed := LlmRequestError{ kind: .token, token_error: ClientApiError{ kind: .not_signed_in } }.into_completion_error('host', &host)
	assert !not_signed.status.present && not_signed.detail == 'Not signed in to Zed.'
	payment := LlmRequestError{ kind: .token, token_error: ClientApiError{ kind: .server_error, status: 402 } }.into_completion_error('host', &host)
	assert payment.category == .payment_required
	transport := LlmRequestError{ kind: .send, detail: 'reset' }.into_completion_error('host', &host)
	assert transport.kind == .http_send && transport.host == 'host'
}

fn test_cloud_error_status_precedence_retry_and_fallback() {
	cloud_fixture = CloudFixture{
		cloud_error: CloudApiError{
			code:            'upstream_http_429'
			message:         'busy'
			upstream_status: some_number(503)
			retry_after:     Seconds{ present: true, value: 1.5 }
		}
	}
	host := fixture_host(0)
	first := ApiError{ status: 500, body: 'json' }.into_completion_error(&host)
	assert first.status.value == 503 && first.category == .overloaded && first.retry_after.value == 1.5
	cloud_fixture.cloud_error = CloudApiError{ code: 'upstream_http_429', message: 'busy', upstream_status: some_number(99) }
	second := ApiError{ status: 500, body: 'json' }.into_completion_error(&host)
	assert second.status.value == 429 && second.category == .rate_limit
	cloud_fixture.cloud_error = CloudApiError{ code: 'upstream_http_error', message: 'busy' }
	third := ApiError{ status: 503, body: 'json' }.into_completion_error(&host)
	assert third.status.value == 503
	fallback := ApiError{ status: 429, body: 'not-json' }.into_completion_error(&host)
	assert !fallback.error_code.present && fallback.detail == 'not-json'
	assert !deserialize_optional_status_code(some_number(1000)).present
}

fn test_catalog_arcs_defaults_recommendations_and_clear() {
	cloud_fixture = CloudFixture{}
	mut provider := new_provider(fixture_host(0), Text{})
	provider.update_models(ListModelsResponse{
		models:             [fixture_model(.open_ai)]
		default_model:      some_text('model')
		default_fast_model: some_text('missing')
		recommended_models: ['missing', 'model', 'model']
	})
	assert provider.model_list.len == 1 && provider.recommendations.len == 2
	{
		default_model := provider.default_model() or { panic('missing default') }
		assert default_model.strong_count() == 5
	}
	assert provider.default_fast_model() == none
	description := fixture_description()
	retained := provider.config(&description) or { panic(err) }
	provider.clear_models()
	assert retained.get().id == 'model' && retained.strong_count() == 1
	assert provider.model_list.len == 0
}

fn test_model_description_and_retention_guard() {
	cloud_fixture = CloudFixture{}
	host := fixture_host(0)
	config := CloudModel{
		provider:                        .anthropic
		id:                              'claude-fable-5-2'
		display_name:                    'Fable'
		supports_server_side_compaction: true
		is_disabled:                     false
		disabled_reason:                 some_text('ignored')
		supports_tools:                  true
		max_output_tokens:               42
		supported_effort_levels:         [EffortLevel{ name: 'High', value: 'high', supports_disabling_thinking: OptionalBool{ present: true, value: false } }]
	}
	descriptor := language_model(&config, &host)
	assert descriptor.requires_data_retention && descriptor.refusal_fallback_model_id.value == fable_fallback_model_id
	assert !descriptor.disabled_reason.present && descriptor.minimum_explicit_compaction_input_tokens.value == 50000
	assert !descriptor.tool_choice_support.any && descriptor.prompt_compaction_strategy == .rebuild_prompt
	assert descriptor.supported_effort_levels[0].supports_disabling_thinking.present
	provider := new_provider(fixture_host(12), Text{})
	provider.check_data_retention_consent(&config) or {
		assert err is CompletionError
		return
	}
	assert false
}

fn test_request_modes_speed_and_reasoning() {
	cloud_fixture = CloudFixture{}
	host := fixture_host(0)
	anthropic := fixture_model(.anthropic)
	first := anthropic_request(&host, &anthropic, LanguageModelRequest{
		thinking_allowed: true
		thinking_effort:  some_text('xhigh')
		speed:            some_text('fast')
	}) or { panic(err) }
	assert cloud_fixture.conversions[0].mode.kind == .adaptive_thinking && !first.speed.present
	assert cloud_fixture.conversions[0].allows_per_message_effort
	assert !cloud_fixture.conversions[0].thinking_types_json.present
	_ = anthropic_request(&host, &anthropic, LanguageModelRequest{ thinking_allowed: true }) or { panic(err) }
	assert cloud_fixture.conversions[1].mode.budget_tokens.value == 4096
	openai := fixture_model(.open_ai)
	second := open_ai_request(&host, &openai, LanguageModelRequest{ thinking_allowed: true, thinking_effort: some_text('max') }) or { panic(err) }
	assert second.reasoning.present && second.reasoning.effort == 'max' && second.reasoning.summary_auto
	assert cloud_fixture.conversions[2].supports_none_reasoning_effort
	assert cloud_fixture.conversions[2].supports_prompt_cache_key
	assert !cloud_fixture.conversions[2].model_max_output_tokens.present
	assert !cloud_fixture.conversions[2].default_reasoning_effort.present
	third := open_ai_request(&host, &openai, LanguageModelRequest{ thinking_allowed: true, thinking_effort: some_text('none') }) or { panic(err) }
	assert !third.reasoning.present
}

fn test_stream_status_queue_mapping_eof_and_cleanup() {
	cloud_fixture = CloudFixture{}
	queue_lines(['queued', 'keep', 'started', 'answer', 'unknown', 'end'])
	{
		provider := fixture_provider(.open_ai)
		model := fixture_description()
		mut stream := provider.stream_completion(&model, LanguageModelRequest{ max_output_tokens: some_number(9000), payload_json: '{}' }) or { panic(err) }
		assert stream.runs_in_background() && cloud_fixture.inputs[0].max_output_tokens.value == 4096
		assert cloud_fixture.releases == 0
		assert stream.next().item.event.kind == .queued
		assert stream.next().item.event.kind == .started
		assert stream.next().item.event.payload_json == 'answer'
		assert stream.next().item.event.payload_json == 'tail:answer'
		assert stream.next().kind == .done
		assert stream.next().kind == .done
		assert has_header(&cloud_fixture.requests[0].headers, &stream_end_request_header)
	}
	assert cloud_fixture.closed_bodies == 1 && cloud_fixture.closed_mappers == 1 && cloud_fixture.releases == 1
}

fn test_stream_preserves_pending_parse_failure_and_missing_end() {
	cloud_fixture = CloudFixture{
		lines: [NativeLine{ kind: .pending }, NativeLine{ kind: .item, line: 'malformed' }]
	}
	provider := fixture_provider(.google)
	model := fixture_description()
	mut stream := provider.stream_completion(&model, LanguageModelRequest{ thinking_effort: some_text('MAX') }) or { panic(err) }
	assert !stream.runs_in_background() && !cloud_fixture.inputs[0].thinking_effort.present
	assert stream.poll().kind == .pending
	first := stream.poll()
	assert first.item.failed && first.item.error.kind == .deserialize_response
	second := stream.poll()
	assert second.item.error.kind == .stream_ended_unexpectedly
	assert stream.poll().kind == .done
}

fn test_count_tokens_omits_status_and_context_and_unknown_provider_is_none() {
	cloud_fixture = CloudFixture{}
	provider := fixture_provider(.anthropic)
	model := fixture_description()
	count := provider.count_input_tokens(&model, LanguageModelRequest{ thread_id: some_text('thread'), prompt_id: some_text('prompt') }) or { panic(err) }
	assert count.value == 123
	assert cloud_fixture.requests[0].url.ends_with('/count_tokens')
	assert !has_header(&cloud_fixture.requests[0].headers, &status_request_header)
	assert !cloud_fixture.bodies[0].thread_id.present && !cloud_fixture.bodies[0].prompt_id.present
	other := fixture_provider(.google)
	assert !(other.count_input_tokens(&model, LanguageModelRequest{}) or { panic(err) }).present
	assert cloud_fixture.requests.len == 1 && cloud_fixture.releases == 1
}

fn test_openai_compaction_uses_endpoint_and_original_provider_identity() {
	cloud_fixture = CloudFixture{}
	queue_lines(['queued', 'compact-context', 'end'])
	provider := fixture_provider(.open_ai)
	model := fixture_description()
	result := provider.compact(&model, LanguageModelRequest{ thread_id: some_text('thread') }) or { panic(err) }
	assert result.context_json == 'compact-context'
	assert cloud_fixture.requests[0].url.ends_with('/completions/compact')
	assert cloud_fixture.bodies[0].thread_id.value == 'thread'
	assert cloud_fixture.conversions[0].supports_prompt_cache_key
	assert !cloud_fixture.stream_limit && cloud_fixture.releases == 1
	assert cloud_fixture.closed_bodies == 1
}

fn test_anthropic_compaction_is_streamed_and_collector_may_stop_early() {
	cloud_fixture = CloudFixture{}
	queue_lines(['summary', 'end'])
	provider := fixture_provider(.anthropic)
	model := fixture_description()
	result := provider.compact(&model, LanguageModelRequest{}) or { panic(err) }
	assert result.context_json == 'summary'
	assert cloud_fixture.requests[0].url.ends_with('/completions')
	assert !cloud_fixture.stream_limit && cloud_fixture.releases == 1
}

fn test_serialization_failure_releases_permit_and_preserves_provider() {
	cloud_fixture = CloudFixture{ encode_provider_fails: true }
	provider := fixture_provider(.open_ai)
	model := fixture_description()
	_ = provider.stream_completion(&model, LanguageModelRequest{}) or {
		assert err is CompletionError
		if err is CompletionError {
			assert err.kind == .serialize_request && err.provider == 'OpenAI'
		}
		assert cloud_fixture.releases == 1 && cloud_fixture.requests.len == 0
		return
	}
	assert false
}

fn test_owned_catalog_and_snapshot_outlive_provider() {
	cloud_fixture = CloudFixture{}
	mut provider := fixture_provider(.open_ai)
	models := provider.models()
	snapshot := models[0].get()
	provider.clear_models()
	assert models[0].strong_count() == 1
	assert snapshot.id == 'model' && snapshot.supported_effort_levels.len == 2
}

fn test_abandoned_stream_releases_resources_automatically() {
	cloud_fixture = CloudFixture{}
	queue_lines(['answer', 'end'])
	{
		provider := fixture_provider(.x_ai)
		model := fixture_description()
		stream := provider.stream_completion(&model, LanguageModelRequest{}) or { panic(err) }
		assert !cloud_fixture.conversions[0].supports_prompt_cache_key
		assert cloud_fixture.conversions[0].max_completion_tokens_parameter
		assert !cloud_fixture.conversions[0].interleaved_reasoning
		assert !cloud_fixture.conversions[0].model_max_output_tokens.present
		assert stream.next().item.event.payload_json == 'answer'
	}
	assert cloud_fixture.closed_bodies == 1 && cloud_fixture.closed_mappers == 1 && cloud_fixture.releases == 1
}

fn test_outer_serialization_failure_uses_zed_provider() {
	cloud_fixture = CloudFixture{ encode_body_fails: true }
	provider := fixture_provider(.anthropic)
	model := fixture_description()
	_ = provider.stream_completion(&model, LanguageModelRequest{}) or {
		assert err is CompletionError
		if err is CompletionError {
			assert err.kind == .serialize_request && err.provider == 'Zed'
		}
		assert cloud_fixture.releases == 1 && cloud_fixture.requests.len == 0
		return
	}
	assert false
}

fn test_compaction_schema_failure_is_typed_and_closes_body() {
	cloud_fixture = CloudFixture{}
	queue_lines(['{}'])
	provider := fixture_provider(.open_ai)
	model := fixture_description()
	_ = provider.compact(&model, LanguageModelRequest{}) or {
		assert err is CompletionError
		if err is CompletionError {
			assert err.kind == .deserialize_response && err.provider == 'OpenAI'
		}
		assert cloud_fixture.closed_bodies == 1 && cloud_fixture.releases == 1
		return
	}
	assert false
}

fn test_compaction_failed_and_premature_end_status_close_body() {
	for status in ['failed', 'end'] {
		cloud_fixture = CloudFixture{}
		queue_lines([status.clone()])
		provider := fixture_provider(.open_ai)
		model := fixture_description()
		_ = provider.compact(&model, LanguageModelRequest{}) or {
			assert err is CompletionError
			if err is CompletionError {
				assert err.kind == if status == 'failed' {
					CompletionErrorKind.provider_response
				} else {
					CompletionErrorKind.stream_ended_unexpectedly
				}
			}
			assert cloud_fixture.closed_bodies == 1 && cloud_fixture.releases == 1
			continue
		}
		assert false
	}
}

fn fixture_new_limiters(_ u64) u64 {
	cloud_fixture.registry_count++
	return u64(cloud_fixture.registry_count)
}

fn fixture_release_limiters(_ u64, _ u64) { cloud_fixture.registry_closes++ }

fn test_providers_sharing_host_keep_separate_limiter_registries() {
	cloud_fixture = CloudFixture{}
	{
		host := fixture_host(0)
		mut first := new_provider(host.clone(), Text{})
		mut second := new_provider(host.clone(), Text{})
		first.update_models(ListModelsResponse{ models: [fixture_model(.open_ai)] })
		second.update_models(ListModelsResponse{ models: [fixture_model(.open_ai)] })
		model := fixture_description()
		_ = first.count_input_tokens(&model, LanguageModelRequest{}) or { panic(err) }
		_ = second.count_input_tokens(&model, LanguageModelRequest{}) or { panic(err) }
		_ = first.count_input_tokens(&model, LanguageModelRequest{}) or { panic(err) }
		assert cloud_fixture.acquired_registries.len == 3
		assert cloud_fixture.acquired_registries[0] != cloud_fixture.acquired_registries[1]
		assert cloud_fixture.acquired_registries[0] == cloud_fixture.acquired_registries[2]
	}
	assert cloud_fixture.registry_closes == 2
}

fn fixture_orphan_stream() !CompletionStream {
	provider := fixture_provider(.open_ai)
	model := fixture_description()
	return provider.stream_completion(&model, LanguageModelRequest{})
}

fn test_stream_retains_limiter_registry_after_provider_drop() {
	cloud_fixture = CloudFixture{}
	queue_lines(['answer', 'end'])
	{
		stream := fixture_orphan_stream() or { panic(err) }
		assert cloud_fixture.registry_closes == 0
		assert stream.next().item.event.payload_json == 'answer'
	}
	assert cloud_fixture.releases == 1
	assert cloud_fixture.registry_closes == 1
	assert cloud_fixture.closed_bodies == 1
}
