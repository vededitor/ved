module openaisubscribed

fn fixture_build(request HttpRequest) !HttpRequest {
	assert request.method in ['GET', 'POST']
	return request
}

fn fixture_begin(resource &ServiceResource, request OperationRequest) !Operation {
	input := &request
	kind := match input.kind {
		.read_credentials { 'read' }
		.write_credentials {
			assert input.key == credentials_key && input.username == 'Bearer'
			'write'
		}
		.delete_credentials {
			assert input.key == credentials_key
			'delete'
		}
		.http {
			if input.http.method == 'GET' {
				assert input.http.uri.starts_with('${codex_base_url}/models?client_version=')
				assert input.http.headers[0].name == 'Accept' && input.http.headers[1].value.starts_with('Bearer ')
				'models'
			} else {
				assert input.http.uri == openai_token_url && input.http.headers[0].value == 'application/x-www-form-urlencoded'
				if input.http.body.contains('grant_type=refresh_token') {
					'refresh'
				} else {
					'exchange'
				}
			}
		}
		.callback { 'callback' }
	}
	return new_operation(Resource{ fixture: '${kind}:${resource.fixture}', poll: fixture_poll })
}

fn fixture_poll(resource &Resource, index int) OperationValue {
	if resource.fixture.contains('pending') && index == 0 {
		return OperationValue{ status: .pending }
	}
	if resource.fixture.starts_with('models:') {
		if resource.fixture.contains('hang') { return OperationValue{ status: .pending } }
		if resource.fixture.contains('badmodels') {
			return OperationValue{ status: .ready, http: HttpResponse{ status: 401, body: 'denied' } }
		}
		return OperationValue{ status: .ready, http: HttpResponse{ status: 200, body: 'models'.to_owned() } }
	}
	if resource.fixture.starts_with('refresh:') || resource.fixture.starts_with('exchange:') {
		for status in [400, 401, 403, 429, 500] {
			if resource.fixture.contains('status${status}') {
				return OperationValue{ status: .ready, http: HttpResponse{ status: status, body: 'rejected'.to_owned() } }
			}
		}
		if resource.fixture.contains('read-error') {
			return OperationValue{ status: .ready, http: HttpResponse{ status: 200, read_error: 'failed body'.to_owned() } }
		}
		return OperationValue{ status: .ready, http: HttpResponse{ status: 200, body: 'token'.to_owned() } }
	}
	if resource.fixture.starts_with('read:') {
		return OperationValue{ status: .ready, present: resource.fixture.contains('stored'), bytes: 'stored'.bytes() }
	}
	if resource.fixture.starts_with('write:') && resource.fixture.contains('persist-fail') {
		return OperationValue{ status: .ready, failure: 'keychain is locked'.to_owned() }
	}
	if resource.fixture.starts_with('delete:') && resource.fixture.contains('delete-fail') {
		return OperationValue{ status: .ready, failure: 'keychain is locked'.to_owned() }
	}
	if resource.fixture == 'callback:cancelled' {
		return OperationValue{ status: .ready, cancelled: true }
	}
	if resource.fixture.starts_with('callback:') {
		return OperationValue{
			status:   .ready
			callback: OAuthCallback{
				code:  'code +/&'.to_owned()
				state: if resource.fixture.ends_with('wrong') {
					'wrong'.to_owned()
				} else {
					'000102030405060708090a0b0c0d0e0f'.to_owned()
				}
			}
		}
	}
	return OperationValue{ status: .ready }
}

fn fixture_client(mode string) Client {
	return new_client(ServiceResource{ fixture: mode }, fixture_build, fixture_begin)
}

fn fixture_provider(mode string) CredentialsProvider {
	return new_credentials_provider(ServiceResource{ fixture: mode }, fixture_begin)
}

fn fixture_models(body &string) ![]CatalogModel {
	if *body != 'models' { return error('bad models JSON') }
	return [
		CatalogModel{ slug: 'hidden', display_name: 'Hidden', visibility: .hide, priority: -10 },
		CatalogModel{ slug: 'second'.to_owned(), display_name: 'Second'.to_owned(), visibility: .list, priority: 1 },
		CatalogModel{ slug: 'first'.to_owned(), display_name: 'First'.to_owned(), visibility: .list, priority: -1, context_window: 100, default_reasoning_level: 'high', service_tiers: [ModelServiceTier{ id: 'priority' }] },
		CatalogModel{ slug: 'third'.to_owned(), display_name: 'Third'.to_owned(), visibility: .list, priority: 1 },
		CatalogModel{ slug: 'none', visibility: .none },
	]
}

fn fixture_token(body &string) !TokenResponse {
	if *body != 'token' { return error('bad token JSON') }
	return TokenResponse{ access_token: 'new-access'.to_owned(), refresh_token: 'new-refresh'.to_owned(), expires_in: 3600, email: 'token@example.test'.to_owned() }
}

fn fixture_credentials(bytes &[]u8) !CodexCredentials {
	if bytes.bytestr() != 'stored' { return error('bad credentials JSON') }
	return CodexCredentials{ access_token: 'stored-access'.to_owned(), refresh_token: 'stored-refresh'.to_owned(), expires_at_ms: 5000000, email_values: ['stored@example.test'.to_owned()] }
}

fn fixture_serialize(credentials &CodexCredentials) ![]u8 {
	return credentials.access_token.bytes()
}

fn fixture_json(bytes &[]u8) !JsonDocument {
	text := bytes.bytestr()
	if text == 'top' {
		return JsonDocument{
			nodes: [
				JsonNode{
					kind:    .object
					members: [
						JsonMember{ name: 'chatgpt_account_id', node: 1 },
						JsonMember{ name: 'https://api.openai.com/auth', node: 2 },
						JsonMember{ name: 'email', node: 4 },
					]
				},
				JsonNode{ kind: .string_value, text: 'top-account'.to_owned() },
				JsonNode{ kind: .object, members: [JsonMember{ name: 'chatgpt_account_id', node: 3 }] },
				JsonNode{ kind: .string_value, text: 'nested-account'.to_owned() },
				JsonNode{ kind: .string_value, text: 'jwt@example.test'.to_owned() },
			]
		}
	}
	if text == 'nested' {
		return JsonDocument{
			nodes: [
				JsonNode{
					kind:    .object
					members: [
						JsonMember{ name: 'chatgpt_account_id', node: 1 },
						JsonMember{ name: 'https://api.openai.com/auth', node: 2 },
					]
				},
				JsonNode{ kind: .number, text: '42' },
				JsonNode{ kind: .object, members: [JsonMember{ name: 'chatgpt_account_id', node: 3 }] },
				JsonNode{ kind: .string_value, text: 'nested-account'.to_owned() },
			]
		}
	}
	if text == 'organization' {
		return JsonDocument{
			nodes: [
				JsonNode{ kind: .object, members: [JsonMember{ name: 'organizations', node: 1 }] },
				JsonNode{
					kind:     .array
					children: [
						2,
						4,
					]
				},
				JsonNode{ kind: .object, members: [JsonMember{ name: 'id', node: 3 }] },
				JsonNode{ kind: .string_value, text: 'first-org'.to_owned() },
				JsonNode{ kind: .object, members: [JsonMember{ name: 'id', node: 5 }] },
				JsonNode{ kind: .string_value, text: 'second-org'.to_owned() },
			]
		}
	}
	return error('bad JSON')
}

fn fixture_clock() i64 { return 0 }

fn fixture_wait_clock() i64 { return 5001 }

fn fixture_timeout_clock() i64 { return 65002 }

fn fixture_before_epoch() i64 { return -1 }

fn fixture_random(count int) ![]u8 { return []u8{len: count, init: u8(index)} }

fn fixture_callback(config CallbackConfig) !CallbackListener {
	assert config.host == 'localhost' && config.preferred_port == 1455 && config.fallback_port == ?u16(1457) && config.path == '/auth/callback'
	return CallbackListener{ redirect_uri: 'http://localhost:1455/auth/callback'.to_owned(), operation: new_operation(Resource{ fixture: 'callback:ok', poll: fixture_poll }) }
}

fn fixture_bad_callback(_ CallbackConfig) !CallbackListener {
	return CallbackListener{ redirect_uri: 'http://localhost:1457/auth/callback'.to_owned(), operation: new_operation(Resource{ fixture: 'callback:wrong', poll: fixture_poll }) }
}

fn fixture_open_url(url &string) ! {
	assert url.starts_with('${openai_authorize_url}?client_id=${client_id}&redirect_uri=http%3A%2F%2Flocalhost%3A145')
	assert url.contains('scope=openid+profile+email+offline_access') && !url.contains('api.connectors')
	assert url.contains('code_challenge_method=S256') && url.contains('state=000102030405060708090a0b0c0d0e0f')
	assert url.contains('code_challenge=') && url.ends_with('&originator=zed')
}

fn fixture_log(_ &string) {}

fn fixture_convert(request LanguageModelRequest, options ConversionOptions) !ResponseRequest {
	assert options.parallel_tool_calls && options.prompt_cache_key && options.max_output_tokens == none && options.provider_id == provider_id
	input := &request
	return ResponseRequest{
		model:              options.model_id.clone()
		input:              [ResponseInputItem{ payload_json: input.payload_json.clone() }]
		context_management: 'original'.to_owned()
		prompt_cache_key:   'routing'.to_owned()
		remaining_json:     if speed := input.speed {
			speed.str()
		} else {
			'none'.to_owned()
		}
	}
}

fn fixture_open_stream(client &Client, _ &RateLimiter, name &string, url &string, key &string, request ResponseRequest, headers &[]Header) !StreamOpening {
	assert *name == provider_name && *url == codex_base_url && key.len > 0
	assert headers.len >= 4 && headers[headers.len - 2].name == 'session-id' && headers.last().name == 'thread-id'
	if request.input.last().compaction_trigger {
		assert request.context_management == none
	}
	return stream_opening(StreamResource{ fixture: client.resource.get().fixture.clone(), ready: fixture_ready, poll: fixture_stream_poll })
}

fn fixture_ready(_ &StreamResource, index int) OpeningPoll {
	return OpeningPoll{ pending: index == 0 }
}

fn fixture_stream_poll(resource &StreamResource, index int) StreamPoll {
	if resource.fixture == 'no-context' { return StreamPoll{ done: true } }
	if resource.fixture == 'stream-error' {
		return StreamPoll{ failure: 'stream failed'.to_owned() }
	}
	if index == 0 {
		return StreamPoll{ event: CompletionEvent{ kind: .usage_update, usage: TokenUsage{ input_tokens: 1, output_tokens: 2 } } }
	}
	if index == 1 || (index == 2 && resource.fixture == 'multiple') {
		return StreamPoll{ event: CompletionEvent{ kind: .compaction_finished, context: CompactedContext{ payload_json: 'replacement'.to_owned() } } }
	}
	if index == 2 {
		return StreamPoll{ event: CompletionEvent{ kind: .usage_update, usage: TokenUsage{ input_tokens: 10, output_tokens: 20 } } }
	}
	return StreamPoll{ done: true }
}

fn fixture_host() Host {
	return Host{ codec: Codec{ parse_models: fixture_models, parse_token: fixture_token, parse_credentials: fixture_credentials, serialize_credentials: fixture_serialize, parse_json: fixture_json }, callback_server: fixture_callback, open_url: fixture_open_url, random_bytes: fixture_random, clock_ms: fixture_clock, monotonic_ms: fixture_mono_clock, log: fixture_log, convert_request: fixture_convert, open_stream: fixture_open_stream }
}

fn fixture_state(mode string) State {
	mut state := new_state(fixture_client(mode.clone()), fixture_provider(mode))
	state.credentials = [CodexCredentials{ access_token: 'old-access'.to_owned(), refresh_token: 'old-refresh'.to_owned(), expires_at_ms: 5000000, email_values: ['old@example.test'.to_owned()] }]
	state.auth_generation = 1
	return state
}

fn test_builtin_discovered_models_and_request_policy() {
	models := all_models()
	assert models.len == 6 && *models[0].id() == 'gpt-5.6-sol' && models[0].max_token_count() == 372000
	assert models[0].default_reasoning_effort() == ?ReasoningEffort(.low) && models[0].efforts.len == 5
	assert models[5].max_token_count() == 272000 && !models[5].supports_priority() && models[5].max_output_tokens() == none
	model := model_from_catalog(CatalogModel{ slug: 'custom'.to_owned(), display_name: 'Custom'.to_owned(), default_reasoning_level: 'none', supported_reasoning_levels: [ReasoningEffortPreset{ effort: 'bad' }], context_window: 0, max_context_window: 1000, input_modalities: []string{}, service_tiers: [ModelServiceTier{ id: 'ultrafast' }] })
	assert model.max_token_count() == 0 && !model.supports_images() && model.efforts == [ReasoningEffort.none] && model.supports_ultrafast()
	descriptor := language_model(&model)
	assert descriptor.supported_effort_levels.len == 0 && descriptor.supports_ultrafast_mode && descriptor.telemetry_id == 'openai-subscribed/custom'
	host := fixture_host()
	for speed in [Speed.fast, .ultrafast] {
		request := codex_responses_request(&models[5], LanguageModelRequest{ speed: speed, payload_json: 'payload'.to_owned() }, &host)!
		assert request.remaining_json == 'none'
	}
	request := codex_responses_request(&model, LanguageModelRequest{ speed: .ultrafast }, &host)!
	assert request.remaining_json == 'ultrafast'
	xhigh := 'xhigh'
	assert parse_reasoning_effort(&xhigh) == ?ReasoningEffort(.xhigh)
}

fn test_headers_catalog_sorting_and_form_encoding() {
	creds := CodexCredentials{ access_token: 'token'.to_owned(), account_id: 'account'.to_owned() }
	key := 'session'
	headers := codex_extra_headers(&creds, &key)
	assert headers.len == 5 && headers[2].name == 'chatgpt-account-id' && headers[3].value == headers[4].value
	bad := CodexCredentials{ account_id: 'bad\nvalue' }
	assert codex_extra_headers(&bad, none).len == 2
	assert form_pairs([Header{ name: 'a b', value: 'é+~!*' }]) == 'a+b=%C3%A9%2B%7E%21*'
	client := fixture_client('ok')
	version := 'v 1/2'
	mut job := list_models(&client, &creds, &version)!
	host := fixture_host()
	result := job.poll(&host.codec)
	assert !result.failed && result.models.len == 3 && *result.models[0].id() == 'first' && *result.models[1].id() == 'second' && *result.models[2].id() == 'third'
	assert result.models[0].default_reasoning_effort() == ?ReasoningEffort(.high) && result.models[0].supports_priority()
}

fn test_jwt_claim_precedence_strict_base64_and_clock() {
	host := fixture_host()
	for payload, expected in {
		'top':          'top-account'
		'nested':       'nested-account'
		'organization': 'first-org'
	} {
		jwt := 'header.${encode_url_unpadded(payload.bytes())}.signature'
		claims := extract_jwt_claims(&jwt, &host.codec)
		assert claims.account_id == ?string(expected)
	}
	for jwt in ['missing', 'a.====.x', 'a.A.x', 'a.Zg=.x', 'a.Zh.x', 'a.bm9uZS1qc29u.x'] {
		assert extract_jwt_claims(&jwt, &host.codec).account_id == none
	}
	assert now_ms(&Host{ clock_ms: fixture_before_epoch, log: fixture_log }) == 0
	credentials := credentials_from_tokens(&TokenResponse{ access_token: 'token'.to_owned(), refresh_token: 'refresh'.to_owned(), expires_in: 1, id_token: 'x.dG9w.x'.to_owned(), email: 'fallback'.to_owned() }, &host)
	assert credentials.account_id == ?string('top-account') && credentials.email_values == ['jwt@example.test'] && credentials.expires_at_ms == 1000
	assert credentials.is_expired(0)
}

fn test_oauth_pkce_callback_state_and_refresh_statuses() {
	host := fixture_host()
	mut oauth := do_oauth_flow(fixture_client('ok'), &host)!
	result := oauth.poll(&host)
	assert !result.failed && result.credentials.len == 1 && result.credentials[0].refresh_token == 'new-refresh'
	bad_host := Host{ ...host, callback_server: fixture_bad_callback }
	mut mismatch := do_oauth_flow(fixture_client('ok'), &bad_host)!
	assert mismatch.poll(&bad_host).error == 'OAuth state mismatch'
	for status in [400, 401, 403, 429, 500] {
		client := fixture_client('status${status}')
		token := 'refresh'
		mut job := refresh_token(&client, &token)!
		value := job.poll(&host.codec)
		assert value.failed && value.fatal == (status in [400, 401, 403])
		assert value.error.starts_with('Token refresh failed (HTTP ${status} ')
	}
}

fn test_state_load_generation_and_shared_refresh_success() {
	host := fixture_host()
	mut loaded := new_state(fixture_client('ok'), fixture_provider('stored'))
	task := loaded.load_task() or { panic('missing load') }
	for _ in 0 .. 5 { loaded.poll(&host) }
	assert loaded.is_authenticated() && *(loaded.email() or { panic('email missing') }) == 'stored@example.test'
	assert loaded.load_task() == none && !(loaded.task_result(&task) or { panic('load incomplete') }).failed
	assert loaded.available_models().len == 3
	mut state := fixture_state('ok')
	state.credentials = [CodexCredentials{ access_token: 'expired'.to_owned(), refresh_token: 'refresh'.to_owned(), expires_at_ms: 0 }]
	first := get_fresh_credentials(mut state, &host)
	second := get_fresh_credentials(mut state, &host)
	assert first.tasks.len == 1 && first.tasks[0].same_task(&second.tasks[0])
	for _ in 0 .. 4 { state.poll(&host) }
	outcome := state.task_result(&first.tasks[0]) or { panic('refresh incomplete') }
	assert !outcome.failed && outcome.credentials[0].access_token == 'new-access' && state.credentials[0].access_token == 'new-access'
	assert state.refresh_tasks.len == 0
}

fn test_refresh_sign_out_fatal_transient_and_persistence_failures() {
	host := fixture_host()
	mut state := fixture_state('pending')
	state.credentials = [CodexCredentials{ refresh_token: 'refresh'.to_owned(), expires_at_ms: 0 }]
	fresh := get_fresh_credentials(mut state, &host)
	state.poll(&host)
	deleted := state.sign_out(&host)
	assert !state.is_authenticated() && state.default_fast_model() != none
	for _ in 0 .. 4 { state.poll(&host) }
	result := state.task_result(&fresh.tasks[0]) or { panic('refresh incomplete') }
	assert result.failed && result.error == 'Sign-out occurred during token refresh'
	assert state.task_result(&deleted) != none
	for mode in ['status401', 'status500', 'persist-fail'] {
		mut failing := fixture_state(mode.clone())
		failing.credentials = [CodexCredentials{ refresh_token: 'refresh'.to_owned(), expires_at_ms: 0 }]
		waiting := get_fresh_credentials(mut failing, &host)
		for _ in 0 .. 5 { failing.poll(&host) }
		outcome := failing.task_result(&waiting.tasks[0]) or { panic('refresh incomplete') }
		assert outcome.failed && failing.refresh_tasks.len == 0
		if mode == 'status401' {
			assert !failing.is_authenticated() && failing.last_auth_error() != none && failing.available_models().len == 6
		} else {
			assert failing.is_authenticated()
		}
	}
}

fn test_sign_in_cancellation_persistence_and_detached_catalog_bounds() {
	host := fixture_host()
	mut cancelled := new_state(fixture_client('ok'), fixture_provider('ok'))
	cancelled.sign_in(&host)
	cancelled.sign_in(&host)
	assert cancelled.is_sign_in_cancellable()
	cancelled.cancel_sign_in(&host)
	cancelled.poll(&host)
	assert !cancelled.is_signing_in() && !cancelled.is_authenticated()
	mut state := new_state(fixture_client('hang'), fixture_provider('ok'))
	state.sign_in(&host)
	state.poll(&host)
	assert state.is_signing_in() && !state.is_sign_in_cancellable()
	state.cancel_sign_in(&host)
	assert state.is_signing_in()
	state.poll(&host)
	assert state.is_authenticated()
	waiting_host := Host{ ...host, clock_ms: fixture_wait_clock, monotonic_ms: fixture_mono_wait }
	state.poll(&waiting_host)
	assert !state.is_signing_in() && state.available_models().len == 6
	timeout_host := Host{ ...host, clock_ms: fixture_timeout_clock, monotonic_ms: fixture_mono_timeout }
	for _ in 0 .. 3 { state.poll(&timeout_host) }
	assert state.model_catalog_error() != none
	mut failed := new_state(fixture_client('ok'), fixture_provider('persist-fail'))
	failed.sign_in(&host)
	for _ in 0 .. 4 { failed.poll(&host) }
	assert !failed.is_authenticated() && !failed.is_signing_in() && failed.last_auth_error() != none
}

fn test_catalog_stale_results_and_immediate_sign_out_delete_errors() {
	host := fixture_host()
	mut state := fixture_state('badmodels')
	catalog := state.refresh_model_catalog(&host)
	state.reset_model_catalog()
	for _ in 0 .. 3 { state.poll(&host) }
	assert (state.task_result(&catalog) or { panic('catalog incomplete') }).failed
	assert state.model_catalog_error() == none && state.available_models().len == 6
	mut failing := new_state(fixture_client('ok'), fixture_provider('delete-fail'))
	deleted := failing.sign_out(&host)
	failing.poll(&host)
	assert (failing.task_result(&deleted) or { panic('delete incomplete') }).error.starts_with('Failed to delete ChatGPT subscription credentials from keychain: ')
}

fn test_completion_stream_and_compaction_collection() {
	host := fixture_host()
	models := all_models()
	limiter := rate_limiter(ServiceResource{ fixture: 'limiter'.to_owned() })
	for mode in ['ok', 'no-context', 'multiple', 'stream-error'] {
		mut state := fixture_state(mode.clone())
		mut job := compact(&models[0], &state, &limiter, LanguageModelRequest{ payload_json: 'conversation'.to_owned() }, &host)!
		assert job.poll(mut state, &host).pending
		result := job.poll(mut state, &host)
		if mode == 'ok' {
			assert !result.failed && result.compaction[0].context.payload_json == 'replacement' && result.compaction[0].usage.input_tokens == 10
		} else {
			assert result.failed
			if mode == 'multiple' {
				assert result.error.contains('multiple replacement contexts')
			}
		}
	}
	mut state := fixture_state('ok')
	mut job := stream_completion(&models[0], &state, &limiter, LanguageModelRequest{}, &host)!
	assert job.poll(mut state, &host).pending
	mut result := job.poll(mut state, &host)
	mut stream := result.streams.pop()
	assert stream.poll().event.kind == .usage_update
}

fn test_missing_dependencies_fail_explicitly() {
	host := Host{ clock_ms: fixture_clock, monotonic_ms: fixture_mono_clock, log: fixture_log }
	models := all_models()
	if _ := codex_responses_request(&models[0], LanguageModelRequest{}, &host) {
		assert false
	} else {
		assert err.msg().contains('converter is unavailable')
	}
	client := new_client(ServiceResource{}, unavailable_build, unavailable_begin)
	credentials := CodexCredentials{}
	version := 'version'
	if _ := list_models(&client, &credentials, &version) {
		assert false
	} else {
		assert err.msg().contains('builder is unavailable')
	}
}

fn completed_task_outlives_state() SharedTask {
	host := fixture_host()
	mut state := new_state(fixture_client('ok'), fixture_provider('ok'))
	task := state.load_task() or { panic('missing load') }
	state.poll(&host)
	assert task.result() != none
	return task
}

fn test_shared_future_result_outlives_entity() {
	task := completed_task_outlives_state()
	assert !(task.result() or { panic('lost shared result') }).failed
	retained := task.clone()
	assert retained.same_task(&task) && retained.result() != none
}

fn fixture_mono_clock() u64 { return 0 }

fn fixture_mono_wait() u64 { return 5001 }

fn fixture_mono_timeout() u64 { return 65002 }

#include "@VMODROOT/modules/llm/providers/openaisubscribed/lifetime_counters.h"

fn C.zed_v_openaisubscribed_count_reset()
fn C.zed_v_openaisubscribed_count_release(int)
fn C.zed_v_openaisubscribed_count_get(int) int

fn release_scope_service(resource &ServiceResource) {
	assert resource.fixture == 'service'
	unsafe { C.zed_v_openaisubscribed_count_release(0) }
}

fn release_scope_operation(resource &Resource) {
	assert resource.fixture == 'operation' || resource.fixture == 'pending'
	unsafe { C.zed_v_openaisubscribed_count_release(1) }
}

fn release_scope_build(request HttpRequest) !HttpRequest { return request }

fn release_scope_begin(_ &ServiceResource, _ OperationRequest) !Operation {
	return new_operation(Resource{ fixture: 'operation'.to_owned(), release: release_scope_operation, poll: release_scope_poll })
}

fn release_scope_pending(_ &ServiceResource, _ OperationRequest) !Operation {
	return new_operation(Resource{ fixture: 'pending'.to_owned(), release: release_scope_operation, poll: release_scope_poll })
}

fn release_scope_poll(resource &Resource, _ int) OperationValue {
	return OperationValue{ status: if resource.fixture == 'pending' { .pending } else { .ready } }
}

fn release_scope_retained_task(pending bool) SharedTask {
	client := new_client(ServiceResource{ fixture: 'service'.to_owned(), release: release_scope_service }, release_scope_build, release_scope_begin)
	provider := new_credentials_provider(ServiceResource{ fixture: 'service'.to_owned(), release: release_scope_service }, if pending {
		release_scope_pending
	} else {
		release_scope_begin
	})
	mut state := new_state(client, provider)
	task := state.load_task() or { panic('initial load task') }
	state.poll(&Host{})
	return task
}

fn release_scope_task(pending bool) {
	task := release_scope_retained_task(pending)
	result := task.result() or { panic('completed or entity-dropped result') }
	assert result.failed == pending
	assert unsafe { C.zed_v_openaisubscribed_count_get(0) } == 0
	assert unsafe { C.zed_v_openaisubscribed_count_get(1) } == 1
}

fn test_exact_service_and_operation_release_after_retained_task() {
	unsafe { C.zed_v_openaisubscribed_count_reset() }
	release_scope_task(false)
	assert unsafe { C.zed_v_openaisubscribed_count_get(0) } == 2
	assert unsafe { C.zed_v_openaisubscribed_count_get(1) } == 1
	unsafe { C.zed_v_openaisubscribed_count_reset() }
	release_scope_task(true)
	assert unsafe { C.zed_v_openaisubscribed_count_get(0) } == 2
	assert unsafe { C.zed_v_openaisubscribed_count_get(1) } == 1
}
