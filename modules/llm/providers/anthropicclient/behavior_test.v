// vtest vflags: -ownership
module anthropicclient

fn test_model_cutoffs_and_plain_version_parsing() {
	for id in ['claude-opus-4-8', 'claude-opus-5', 'claude-opus-5-5', 'claude-fable-5-2',
		'claude-mythos-5-2'] {
		assert supports_fast_mode(&id)
	}
	for id in ['claude-opus-6', 'claude-sonnet-5-5', 'claude-opus-4-8-20260101'] {
		assert !supports_fast_mode(&id)
	}
	for id in ['claude-opus-4-7', 'claude-sonnet-5', 'claude-fable-5', 'claude-mythos-5',
		'claude-haiku-5-5'] {
		assert requires_adaptive_thinking(&id)
	}
	for id in ['claude-opus-4-6', 'claude-haiku-5-4', 'claude-other-99', 'claude-opus-5-20260202',
		'claude-opus-256', 'claude-opus-5-alias'] {
		assert !requires_adaptive_thinking(&id)
	}
	sonnet := 'claude-sonnet-5'
	opus := 'claude-opus-4-8'
	preview := 'claude-mythos-preview'
	assert !supports_mid_conversation_system_messages(&sonnet)
	assert supports_mid_conversation_system_messages(&opus)
	assert supports_mid_conversation_system_messages(&preview) && rejects_custom_temperature(&preview)
	sonnet55 := 'claude-sonnet-5-5'
	assert defaults_to_between_tools_on_opt_out(&sonnet55)
	assert !supports_forced_tool_use(&sonnet55)
	assert supports_per_message_effort(&sonnet55) && binds_thinking_blocks_to_prefix(&sonnet55)
	plus := 'claude-opus-+5-+5'
	parsed := parse_claude_model_version(&plus) or { panic('Rust integer parser accepts a leading plus') }
	assert parsed.major == 5 && parsed.minor == 5 && parsed.family == 'opus'
}

fn test_model_catalog_capabilities_mode_and_beta_headers() {
	entry := ListModelEntry{
		id:               'claude-opus-5-5'
		display_name:     'Opus'
		max_input_tokens: 200000
		max_tokens:       64000
		capabilities:     ModelCapabilities{
			thinking:           ThinkingCapability{ supported: true, types: ThinkingTypes{ adaptive: SupportedCapability{ supported: true } } }
			image_input:        SupportedCapability{ supported: true }
			context_management: ContextManagementCapability{ supported: true, compact_20260112: SupportedCapability{ supported: true } }
			effort:             EffortCapability{ supported: false, low: SupportedCapability{ supported: true }, xhigh: SupportedCapability{ supported: true }, max: SupportedCapability{ supported: true } }
		}
	}
	model := model_from_listed(entry)
	assert model.mode.kind == .adaptive_thinking && model.supports_images && model.supports_compaction
	assert model.supported_effort_levels == [.low, .xhigh, .max]
	assert model.extra_beta_headers == [fast_mode_beta_header, compaction_beta_header,
		thinking_binding_controls_beta_header, per_message_effort_beta_header]
	assert *model.request_id(false) == 'claude-opus-5-5'
	manual := model_from_listed(ListModelEntry{ id: 'custom', capabilities: ModelCapabilities{ thinking: ThinkingCapability{ supported: true } } })
	assert manual.mode.kind == .thinking && manual.mode.budget_tokens == ?u32(4096)
	assert manual.beta_headers() == none
	custom := Model{
		id:                 'native'.to_owned()
		tool_override:      ['tools'.to_owned()]
		extra_beta_headers: [
			'  first ',
			'\u2003',
			' second\n',
		]
	}
	assert *custom.request_id(false) == 'native' && *custom.request_id(true) == 'tools'
	assert custom.beta_headers() or { '' } == 'first,second'
	for raw in [ApiListModelEntry{ id: 'both' }, ApiListModelEntry{ id: 'input', max_tokens: 2 },
		ApiListModelEntry{ id: 'output', max_input_tokens: 3 }] {
		assert raw.clone().into_listed() == none
	}
	valid := ApiListModelEntry{ id: 'zero', max_input_tokens: 0, max_tokens: 0 }
	assert (valid.into_listed() or { panic('zero is valid') }).max_tokens == 0
}

fn fixture_datetime(raw &string) !Timestamp {
	if *raw == '2026-01-01T00:00:00Z' { return Timestamp{ unix_seconds: 1767225600 } }
	return error('fixture invalid timestamp')
}

fn test_header_limits_and_integer_retry_after() {
	headers := Headers{
		entries: [Header{ name: 'Retry-After', value: '+12' },
			Header{ name: 'anthropic-ratelimit-requests-limit', value: '100' },
			Header{ name: 'anthropic-ratelimit-requests-remaining', value: '5' },
			Header{ name: 'anthropic-ratelimit-requests-reset', value: '2026-01-01T00:00:00Z' },
			Header{ name: 'anthropic-ratelimit-tokens-limit', value: 'bad' }]
	}
	requests_resource := 'requests'
	direct_limit := rate_limit_from_headers(&requests_resource, &headers, fixture_datetime) or { panic(err) }
	assert direct_limit.limit == 100
	limits := rate_limit_info_from_headers(&headers, fixture_datetime)
	assert limits.retry_after == ?u64(12)
	requests := limits.requests or { panic('missing complete rate limit') }
	assert requests.limit == 100 && requests.remaining == 5 && requests.reset.unix_seconds == 1767225600
	assert limits.tokens == none && limits.input_tokens == none
	for value in ['-1', ' 12', '12 ', '2.5', 'Thu, 01 Jan 2026 00:00:00 GMT', '18446744073709551616',
		'\u0080'] {
		invalid := Headers{ entries: [Header{ name: 'retry-after', value: value.clone() }] }
		assert parse_retry_after(&invalid) == none
	}
	key := 'retry-after'
	assert *get_header(&key, &headers)! == '+12'
}

fn test_consuming_count_and_compaction_request_conversions() {
	request := Request{ model: 'model'.to_owned(), max_tokens: 1000, messages: [Message{ role: .assistant, content: [RequestContent{ kind: .compaction, content: shared_text('summary'.to_owned()), encrypted_content: shared_text('opaque'.to_owned()) }] }], tools: [Tool{ name: 'tool'.to_owned() }], system: StringOrContents{ text: 'instructions'.to_owned() }, speed: .fast, temperature: f32(0.5), metadata: Metadata{ user_id: 'user' } }
	count := request.clone().into_count_tokens_request()
	assert count.model == 'model' && count.messages.len == 1 && count.tools.len == 1
	assert *(count.messages[0].content[0].encrypted_content.get() or { panic('missing shared metadata') }) == 'opaque'
	compact := request.into_compact_request()
	compact_ref := &compact
	choice := owned_option(compact_ref.tool_choice) or { panic('missing disabled tool choice') }
	assert choice.kind == .none && compact.tools.len == 1 && compact.messages.len == 2
	assert compact.messages[1].role == .user && compact.messages[1].content[0].text == 'Compact the conversation so far.'
	management := owned_option(compact_ref.context_management) or { panic('missing compaction edit') }
	assert management.edits[0].pause_after_compaction == ?bool(true)
	assert (management.edits[0].trigger or { panic('missing trigger') }).value == 50000
	assert compact.max_tokens == 1000 && compact.speed == ?Speed(.fast)
	empty := Request{}.into_compact_request()
	assert empty.messages.len == 0 && empty.tool_choice == none
	assert speed_from_core(.ultrafast) == .standard && speed_from_core(.fast) == .fast
}

fn test_match_window_exceeded() {
	for message, expected in {
		'prompt is too long: 220000 tokens > 200000': u64(220000)
		'prompt is too long: 1234953 tokens':         u64(1234953)
	} {
		value := ApiError{ error_type: 'invalid_request_error', message: message.clone() }
		assert value.match_window_exceeded() == ?u64(expected)
	}
	for message in ['not a prompt length error', 'prompt is too long: invalid tokens'] {
		value := ApiError{ error_type: 'invalid_request_error', message: message.clone() }
		assert value.match_window_exceeded() == none
	}
	wrong_code := ApiError{ error_type: 'rate_limit_error', message: 'prompt is too long: 12345 tokens' }
	assert wrong_code.match_window_exceeded() == none
}

fn test_completion_error_categories_and_context() {
	credit := completion_error_from_anthropic_api(ApiError{ error_type: 'invalid_request_error', message: 'Your credit balance is too low to access the Anthropic API. Please add credits.' }, 'Provider')
	assert credit.category == .payment_required
	large := completion_error_from_anthropic_api_with_status(ApiError{ error_type: 'request_too_large', message: 'prompt is too long: 300 tokens' }, 'Provider', 413)
	assert large.category == .prompt_too_large && large.tokens == ?u64(300) && large.status == ?int(413)
	for code, category in {
		'authentication_error': ProviderErrorCategory.authentication
		'billing_error':        .payment_required
		'permission_error':     .permission
		'not_found_error':      .endpoint_not_found
		'conflict_error':       .conflict
		'rate_limit_error':     .rate_limit
		'timeout_error':        .timeout
		'api_error':            .internal_server
		'overloaded_error':     .overloaded
		'future_error':         .other
	} {
		classified := completion_error_from_anthropic_api(ApiError{ error_type: code.clone(), message: 'details'.to_owned() }, 'Provider')
		assert classified.category == category && classified.api_code == ?string(code.clone())
	}
	overloaded := completion_error_from_anthropic(AnthropicError{ kind: .server_overloaded, status: 529, retry_after: 30 }, 'Other')
	assert overloaded.message == "Other's API servers are overloaded right now" && overloaded.retry_after == ?u64(30)
	transport := completion_error_from_anthropic(AnthropicError{ kind: .http_send, host: 'api.test', message: 'offline' }, 'Other')
	assert transport.kind == .http_send && transport.host == 'api.test' && transport.message == 'offline'
}

fn fixture_build(request HttpRequest) !HttpRequest {
	input := &request
	if input.uri.contains('bad-uri') { return error('invalid URI') }
	return HttpRequest{ method: input.method.clone(), uri: input.uri.clone(), host: 'api.test', headers: input.headers.clone(), body: input.body.clone() }
}

fn fixture_encode(request &Request, streaming bool) !string {
	if request.model == 'bad-json' { return error('serialize failed') }
	return if streaming { 'stream-body'.to_owned() } else { 'completion-body'.to_owned() }
}

fn fixture_encode_count(_ &CountTokensRequest) !string { return 'count-body'.to_owned() }

fn fixture_decode_response(raw &string) !Response {
	if *raw != 'response' { return error('invalid response') }
	return Response{ id: 'message'.to_owned(), content: [ResponseContent{ kind: .text, text: 'ok'.to_owned() }] }
}

fn fixture_decode_models(_ &string) !ListModelsResponse {
	return ListModelsResponse{
		data: [ApiListModelEntry{ id: 'missing' },
			ApiListModelEntry{ id: 'claude-opus-5', display_name: 'Opus', max_input_tokens: 200000, max_tokens: 64000 }]
	}
}

fn fixture_decode_count(raw &string) !u64 {
	if *raw != 'count' { return error('invalid count') }
	return 123
}

fn fixture_decode_event(raw &string) !Event {
	if *raw == '{"type":"ping"}' { return Event{ kind: .ping } }
	if *raw == '{"type":"message_stop"}' { return Event{ kind: .message_stop } }
	if *raw == 'api-error' {
		return Event{ kind: .error, error: ApiError{ error_type: 'permission_error', message: 'no access'.to_owned() } }
	}
	return error('invalid event JSON')
}

fn fixture_send(resource &TransportResource, request HttpRequest) !HttpResponse {
	input := &request
	key := 'x-api-key'
	assert *get_header(&key, &input.headers)! == 'secret'
	if resource.state == 'offline' { return error('network offline') }
	if resource.state == 'overloaded' {
		return HttpResponse{ status: 529, headers: Headers{ entries: [Header{ name: 'retry-after', value: '10' }] }, body: ResponseBody{ read_failure: 'must not read' } }
	}
	if resource.state == 'limited' {
		return HttpResponse{ status: 401, headers: Headers{ entries: [Header{ name: 'retry-after', value: '9' }] }, body: ResponseBody{ read_failure: 'must not read' } }
	}
	if resource.state == 'api-error' {
		return HttpResponse{ status: 403, body: ResponseBody{ text: 'api-error'.to_owned() } }
	}
	if resource.state == 'http-error' {
		return HttpResponse{ status: 500, body: ResponseBody{ text: 'unstructured'.to_owned() } }
	}
	if resource.state == 'read-error' {
		return HttpResponse{ status: 400, body: ResponseBody{ read_failure: 'broken body' } }
	}
	if input.method == 'GET' {
		assert input.uri.ends_with('/v1/models?limit=1000')
		return HttpResponse{ status: 200, body: ResponseBody{ text: 'models' } }
	}
	if input.uri.ends_with('/count_tokens') {
		assert input.body == 'count-body'
		return HttpResponse{ status: 200, body: ResponseBody{ text: 'count' } }
	}
	if input.body == 'stream-body' {
		return HttpResponse{
			status: 200
			body:   ResponseBody{
				kind:  .lines
				lines: [
					BodyLine{ text: 'event: ping' },
					BodyLine{ text: 'data: [DONE]' },
					BodyLine{ text: 'data:{"type":"ping"}' },
					BodyLine{ failure: 'read failed' },
					BodyLine{ text: 'data: not-json' },
					BodyLine{ text: 'data: {"type":"message_stop"}' },
				]
			}
		}
	}
	assert input.body == 'completion-body'
	return HttpResponse{ status: 200, body: ResponseBody{ text: 'response' } }
}

fn fixture_client(state string) HttpClient {
	return http_client(TransportResource{ state: state }, HttpApi{ build: fixture_build, send: fixture_send }, Codec{ serialize_request: fixture_encode, serialize_count: fixture_encode_count, parse_response: fixture_decode_response, parse_models: fixture_decode_models, parse_event: fixture_decode_event, parse_count: fixture_decode_count, parse_datetime: fixture_datetime })
}

fn test_http_routes_errors_and_source_error_priority() {
	client := fixture_client('ok'.to_owned())
	url := 'https://api.test'
	key := '\u2003 secret \n'
	extra := Headers{ entries: [Header{ name: 'custom', value: 'value' }] }
	models := list_models(&client, &url, &key, &extra)!
	assert models.len == 1 && models[0].id == 'claude-opus-5'
	response := non_streaming_completion(&client, &url, &key, Request{}, 'beta', &extra)!
	assert response.id == 'message' && response.content[0].text == 'ok'
	assert count_input_tokens(&client, &url, &key, CountTokensRequest{}, none, &extra)! == 123
	for state, kind in {
		'overloaded': AnthropicErrorKind.server_overloaded
		'limited':    .rate_limit
		'api-error':  .api_error
		'http-error': .http_response_error
		'read-error': .read_response
		'offline':    .http_send
	} {
		bad := fixture_client(state.clone())
		if _ := non_streaming_completion(&bad, &url, &key, Request{}, none, &extra) {
			assert false
		} else {
			assert err is AnthropicError
			if err is AnthropicError {
				assert err.kind == kind
			}
		}
	}
	if _ := non_streaming_completion(&client, &url, &key, Request{ model: 'bad-json' }, none, &extra) {
		assert false
	} else {
		assert err is AnthropicError
		if err is AnthropicError {
			assert err.kind == .serialize_request
		}
	}
}

fn test_stream_line_filtering_errors_and_terminal_sentinel() {
	client := fixture_client('ok'.to_owned())
	url := 'https://api.test'
	key := 'secret'
	headers := Headers{}
	mut stream := stream_completion(&client, &url, &key, Request{}, none, &headers)!
	first := stream.next() or { panic('missing ping') }
	assert !first.failed && first.event.kind == .ping
	read_error := stream.next() or { panic('missing read failure') }
	assert read_error.failed && read_error.error.kind == .read_response
	json_error := stream.next() or { panic('missing parse failure') }
	assert json_error.failed && json_error.error.kind == .deserialize_response
	last := stream.next() or { panic('missing final event') }
	assert !last.failed && last.event.kind == .message_stop
	assert stream.next() == none
}

fn fixture_native_poll(resource &BodyResource, index int) !LinePoll {
	assert resource.state == 'retained'.to_owned()
	if index == 0 { return LinePoll{ line: 'data:{"type":"ping"}'.to_owned() } }
	return LinePoll{ done: true }
}

fn retained_stream() EventStream {
	body := native_body(BodyResource{ state: 'retained'.to_owned(), poll: fixture_native_poll })
	return EventStream{ body: body, codec: Codec{ parse_event: fixture_decode_event } }
}

fn test_retained_native_stream_and_unavailable_dependencies() {
	mut stream := retained_stream()
	assert (stream.next() or { panic('missing retained event') }).event.kind == .ping
	assert stream.next() == none
	client := http_client(TransportResource{}, HttpApi{}, Codec{})
	url := 'https://api.test'
	key := 'secret'
	headers := Headers{}
	if _ := list_models(&client, &url, &key, &headers) {
		assert false
	} else {
		assert err.msg().contains('HTTP request builder is not connected')
	}
}

#include "@VMODROOT/modules/llm/providers/anthropicclient/lifetime_counters.h"

fn C.zed_v_anthropicclient_count_reset()
fn C.zed_v_anthropicclient_count_release(int)
fn C.zed_v_anthropicclient_count_get(int) int

fn release_scope_transport(resource &TransportResource) {
	assert resource.state == 'transport'
	unsafe { C.zed_v_anthropicclient_count_release(0) }
}

fn release_scope_body(resource &BodyResource) {
	assert resource.state == 'body'
	unsafe { C.zed_v_anthropicclient_count_release(1) }
}

fn release_scope_build(request HttpRequest) !HttpRequest { return request }

fn release_scope_send(_ &TransportResource, _ HttpRequest) !HttpResponse {
	return HttpResponse{ status: 200, body: native_body(BodyResource{ state: 'body'.to_owned(), release: release_scope_body, poll: release_scope_poll }) }
}

fn release_scope_poll(_ &BodyResource, index int) !LinePoll {
	return if index == 0 { LinePoll{ line: 'data: {}'.to_owned() } } else { LinePoll{ done: true } }
}

fn release_scope_encode(_ &Request, _ bool) !string { return '{}'.to_owned() }

fn release_scope_decode(_ &string) !Event { return Event{ kind: .ping } }

fn release_scope_retained_stream() !EventStream {
	client := http_client(TransportResource{ state: 'transport'.to_owned(), release: release_scope_transport }, HttpApi{ build: release_scope_build, send: release_scope_send }, Codec{ serialize_request: release_scope_encode, parse_event: release_scope_decode })
	url := 'http://example.test'
	key := 'fixture'
	headers := Headers{}
	return stream_completion(&client, &url, &key, Request{ model: 'model'.to_owned() }, none, &headers)!
}

fn release_scope_stream() ! {
	mut stream := release_scope_retained_stream()!
	assert unsafe { C.zed_v_anthropicclient_count_get(0) } == 1
	assert unsafe { C.zed_v_anthropicclient_count_get(1) } == 0
	assert (stream.next() or { panic('expected ping') }).event.kind == .ping
	assert stream.next() == none
}

fn test_exact_transport_and_body_release_after_retained_stream() {
	unsafe { C.zed_v_anthropicclient_count_reset() }
	release_scope_stream()!
	assert unsafe { C.zed_v_anthropicclient_count_get(0) } == 1
	assert unsafe { C.zed_v_anthropicclient_count_get(1) } == 1
}
