// vtest vflags: -ownership -enable-globals -nocache -no-parallel
// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import sync.arc
import json2

fn fixture_model() ConverseModel {
	return ConverseModel{ id: 'anthropic.claude-test', request_id: 'us.anthropic.claude-test', base_model_id: 'anthropic.claude-test', foundation_model_known: true, display_name: 'Claude', max_tokens: 200000, max_output_tokens: 8192, supports_tool_use: true, supports_images: true, supports_caching: true, supports_temperature: true, default_temperature: 0.7 }
}

fn fixture_state(settings Settings) State {
	return new_state(settings, arc.new(NativeServices{}), 'cache/models.json', map[string]string{})
}

fn test_credentials_and_environment_precedence() {
	credentials := Credentials{ access_key_id: 'access', secret_access_key: 'secret', bearer_token: 'api', session_token: '' }
	auth := credentials.into_auth() or { panic('expected auth') }
	assert auth.kind == .api_key && auth.api_key == 'api'
	iam := Credentials{ access_key_id: 'access', secret_access_key: 'secret', bearer_token: '', session_token: '' }.into_auth() or { panic('expected IAM') }
	assert iam.kind == .iam_credentials && iam.session_token == none
	assert Credentials{ access_key_id: 'access' }.into_auth() == none
	env := {
		'AWS_BEARER_TOKEN_BEDROCK': ''
		'AWS_BEARER_TOKEN':         'generic'
	}
	assert environment_bearer_token(&env) == ?string('')
	mut state := fixture_state(Settings{})
	state.environment = {
		'ZED_BEDROCK_BEARER_TOKEN': ''
		'ZED_ACCESS_KEY_ID':        'access'
		'ZED_SECRET_ACCESS_KEY':    'secret'
	}
	assert state.environment_static_auth() == none
}

fn test_credential_operations_serialize_and_generation_wins() {
	mut state := fixture_state(Settings{})
	state.take_effects()
	first := state.set_static_credentials(Credentials{ bearer_token: 'old' }, 0)
	second := state.set_static_credentials(Credentials{ bearer_token: 'new' }, 0)
	initial := state.take_effects()
	assert initial.len == 1 && initial[0].ticket.id == first.id
	assert !state.complete_credential_operation(second.id, none, none, 0)
	assert state.complete_credential_operation(first.id, none, none, 0)
	assert !state.is_authenticated()
	next := state.take_effects()
	assert next.len == 1 && next[0].ticket.id == second.id
	assert state.complete_credential_operation(second.id, none, none, 0)
	assert (state.auth or { panic('no auth') }).api_key == 'new'
	reset := state.reset_auth(1)
	assert !state.is_authenticated()
	assert state.complete_credential_operation(reset.id, none, 'denied', 1)
	assert state.credential_delete_error != none
}

fn test_auth_environment_cache_expiry_and_stale_completion() {
	mut state := fixture_state(Settings{ authentication_method: .automatic })
	state.authenticate(0)
	state.take_effects()
	no_env := map[string]string{}
	first := state.resolve_cached_request_auth(&no_env, 0)
	assert !first.ready
	assert state.complete_request_auth(first.ticket.id, RequestAuth{ credentials: Credentials{ access_key_id: 'a', secret_access_key: 's', expiry: 1000 } }, none, 0)
	cached := state.resolve_cached_request_auth(&no_env, 100)
	assert cached.ready && cached.auth != none
	near_expiry := state.resolve_cached_request_auth(&no_env, 700)
	assert !near_expiry.ready
	state.change_auth(Auth{ kind: .named_profile, profile_name: 'next' }, false, 701)
	assert state.complete_request_auth(near_expiry.ticket.id, RequestAuth{ credentials: Credentials{ expiry: 5000 } }, none, 701)
	assert state.expiring_credentials == none
	env := {
		'AWS_BEARER_TOKEN': ''
	}
	resolved := state.resolve_cached_request_auth(&env, 702)
	assert resolved.ready
	assert (resolved.auth or { panic('no token') }).is_api_key
	pending := state.resolve_cached_request_auth(&no_env, 703)
	state.tick(708)
	assert (state.request_auth_result(pending.ticket.id) or { panic('no timeout') }).error != none
}

fn test_listing_keeps_success_and_catalog_refresh_fallback() {
	mut state := fixture_state(Settings{})
	state.change_auth(Auth{ kind: .api_key, api_key: 'key' }, false, 0)
	mut list_id := u64(0)
	mut cache_id := u64(0)
	for operation in state.take_effects() {
		if operation.kind == .list_models { list_id = operation.ticket.id }
		if operation.kind == .load_catalog_cache { cache_id = operation.ticket.id }
	}
	assert list_id > 0 && cache_id > 0
	catalog := Catalog{ models: [fixture_model()] }
	assert state.complete_model_listing(list_id, catalog.clone(), none)
	state.restart_fetch_models_task(1)
	mut replacement := u64(0)
	for operation in state.take_effects() {
		if operation.kind == .list_models { replacement = operation.ticket.id }
	}
	assert state.complete_model_listing(replacement, none, 'network down')
	assert state.model_catalog != none && !state.uses_public_catalog()
	assert (state.listing_message() or { panic('no message') }).warning
	assert state.complete_catalog_cache(cache_id, catalog.clone(), false, 2)
	state.take_effects()
	assert state.complete_capability_fetch(cache_id, none, '', 'offline', 3)
	assert state.capability_catalog.models.len == 1
	state.take_effects()
	state.tick(3603)
	refresh := state.take_effects()
	assert refresh.len == 1 && refresh[0].kind == .fetch_catalog
	state.change_auth(none, false, 3604)
	assert !state.complete_capability_fetch(cache_id, catalog, '{}', none, 3605)
	mut automatic := fixture_state(Settings{ authentication_method: .automatic })
	automatic.authenticate(0)
	mut auth_id := u64(0)
	for operation in automatic.take_effects() {
		assert operation.kind != .list_models
		if operation.kind == .resolve_credentials { auth_id = operation.ticket.id }
	}
	assert auth_id != 0
	assert automatic.complete_request_auth(auth_id, RequestAuth{ credentials: Credentials{ access_key_id: 'listed-key', secret_access_key: 'secret', expiry: 1000 } }, none, 1)
	listed := automatic.take_effects()
	assert listed.len == 1 && listed[0].kind == .list_models
	client := listed[0].client_config or { panic('missing authenticated control-plane config') }
	assert client.auth.credentials.access_key_id == 'listed-key'
	assert client.endpoint == none && client.timeout_disabled
}

fn test_model_overlays_preferred_models_and_mantle_replacement() {
	known := fixture_model()
	settings := Settings{ available_models: [AvailableModel{ name: known.id.clone(), max_tokens: 123 }], mantle_available_models: [MantleAvailableModel{ name: known.id.clone(), max_tokens: 456 }] }
	provider := new_provider_with_cache(settings, NativeServices{}, map[string]string{}, 'cache')
	provider.state.update[bool](fn [known] (mut state State) bool {
		state.capability_catalog = Catalog{ models: [known.clone()] }
		return true
	})
	models := provider.bedrock_models()
	assert models.len == 1 && models[0].kind == .mantle
	assert models[0].mantle.known_foundation_model_id == ?string('anthropic.claude-test')
	unknown := converse_model_from_settings(&AvailableModel{ name: 'custom', max_tokens: 99 }, none, &Catalog{})
	assert !unknown.supports_tool_use && !unknown.supports_images && unknown.max_output_tokens == ?u64(4096)
	assert unknown.route == .pinned
	assert converse_telemetry_id(&unknown) == 'bedrock/custom'
}

fn test_converse_conversion_merges_messages_and_preserves_tool_requirements() {
	model := fixture_model()
	request := LanguageModelRequest{
		messages: [
			RequestMessage{
				role:    .system
				content: [Content{ kind: .text, text: 's1' },
					Content{ kind: .thinking, text: 'thought' },
					Content{ kind: .tool_result, parts: [Content{ kind: .text, text: 'result' }] }]
			},
			RequestMessage{ role: .user, content: [Content{ kind: .text, text: ' 	' }] },
			RequestMessage{ role: .system, content: [Content{ kind: .text, text: 's2' }] },
			RequestMessage{ role: .user, content: [Content{ kind: .text, text: 'a' }] },
			RequestMessage{ role: .user, content: [Content{ kind: .text, text: 'b' }] },
			RequestMessage{ role: .assistant, content: [Content{ kind: .tool_use, id: 't', name: 'lookup', input_json: 'null' }] },
		]
	}
	converted := into_bedrock(request, &model, 'guard', '1') or { panic(err) }
	assert converted.messages.len == 2
	assert converted.messages[0].content.len == 2
	assert converted.messages[1].content[0].input_json == '{}'
	assert converted.system[0].text == 's1thoughtresult\n\ns2'
	assert converted.system[1].kind == .cache_point
	tools := converted.tools or { panic('no placeholder tool') }
	assert tools.tools[0].name == '_placeholder' && tools.tools[1].cache_point
}

fn test_converse_reasoning_budget_sampling_and_signed_history() {
	mut model := fixture_model()
	model.thinking = ConverseThinking{ kind: .budget, budget_tokens: 4096 }
	details := arc.new(ReasoningDetails{ json: '{"bedrock_model":"anthropic.claude-test"}' })
	request := LanguageModelRequest{ max_output_tokens: 4096, thinking_allowed: true, temperature: 0.4, messages: [RequestMessage{ role: .assistant, reasoning_details: details.clone(), content: [Content{ kind: .thinking, text: 'opaque', signature: 'sig' }] }] }
	converted := into_bedrock(request, &model, none, none) or { panic(err) }
	assert (converted.thinking or { panic('no thinking') }).budget_tokens == ?u64(2048)
	assert converted.temperature == none
	assert details.strong_count() == 1
	assert converted.messages.len == 1
	low := into_bedrock(LanguageModelRequest{ max_output_tokens: 1000, thinking_allowed: true }, &model, none, none) or { panic(err) }
	assert low.thinking == none
	other := into_bedrock(LanguageModelRequest{ messages: [RequestMessage{ role: .assistant, cache: true, reasoning_model: 'another-model', content: [Content{ kind: .thinking, text: 'secret', signature: 'sig' }] }] }, &model, none, none) or { panic(err) }
	assert other.messages.len == 0
}

fn test_openai_tool_result_image_order_and_capability_errors() {
	mut model := fixture_model()
	model.base_model_id = 'openai.gpt-oss'
	request := LanguageModelRequest{
		messages: [RequestMessage{
			role:    .user
			content: [
				Content{ kind: .tool_result, id: 'a', parts: [Content{ kind: .image, text: 'aA==' }] },
				Content{ kind: .tool_result, id: 'b', parts: [Content{ kind: .image, text: 'aQ==' }] },
			]
		}]
	}
	converted := into_bedrock(request, &model, none, none) or { panic(err) }
	blocks := converted.messages[0].content.clone()
	assert blocks[0].kind == .tool_result && blocks[1].kind == .tool_result
	assert blocks[2].kind == .image && blocks[3].kind == .image
	assert blocks[0].parts[0].text == 'See the attached image output.'
	model.supports_images = false
	if _ := into_bedrock(LanguageModelRequest{ messages: [RequestMessage{ content: [Content{ kind: .image, text: 'aA==' }] }] }, &model, none, none) {
		assert false
	}
}

fn test_converse_stream_reasoning_tool_and_stop_order() {
	mut model := fixture_model()
	model.base_model_id = 'openai.gpt-oss'
	mut mapper := new_converse_event_mapper(model, StreamAdapters{})
	assert mapper.map_event(ConverseEvent{ kind: .redacted, index: 1, data: [u8(1)] }).len == 0
	assert mapper.map_event(ConverseEvent{ kind: .redacted, index: 1, data: [u8(2)] }).len == 0
	redacted := mapper.map_event(ConverseEvent{ kind: .block_stop, index: 1 })
	assert redacted.len == 2 && redacted[0].kind == .reasoning_details && redacted[1].text == 'AQI='
	mapper.map_event(ConverseEvent{ kind: .tool_start, index: 2, id: 't', name: 'tool' })
	mapper.map_event(ConverseEvent{ kind: .tool_delta, index: 2, text: '{"a":1}' })
	tool := mapper.map_event(ConverseEvent{ kind: .block_stop, index: 2 })
	assert tool.len == 1 && tool[0].is_input_complete
	stop := mapper.map_event(ConverseEvent{ kind: .message_stop, stop_reason: 'end_turn' })
	assert stop[0].stop == .tool_use
	refusal := mapper.map_event(ConverseEvent{ kind: .message_stop, stop_reason: 'refusal' })
	assert refusal[0].stop == .refusal
}

struct FixtureResponseMapper {}

fn (mut mapper FixtureResponseMapper) map_event(event ResponseEvent) []CompletionEvent {
	return match event.kind {
		.output_item_added {
			if event.item_kind == .message {
				[CompletionEvent{ kind: .start_message, id: event.item_id or { '' } },
					CompletionEvent{ kind: .reasoning_details, phase: event.phase }]
			} else {
				[CompletionEvent{ kind: .tool_use, id: event.item_id or { '' } }]
			}
		}
		.output_text_delta { [CompletionEvent{ kind: .text, text: event.text.clone() }] }
		.output_item_done { [CompletionEvent{ kind: .reasoning_details, phase: event.phase }] }
		else { []CompletionEvent{} }
	}
}

fn response_item(kind ResponseEventKind, id string, text string, phase ?string) ResponseEvent {
	return ResponseEvent{ kind: kind, item_kind: .message, item_id: id, text: text, phase: phase }
}

fn text_events(events &[]CompletionEvent) string {
	mut text := ''
	for event in events { if event.kind == .text { text += event.text } }
	return text
}

fn test_mantle_cumulative_strict_extension_and_boundaries() {
	mut mapper := new_mantle_response_event_mapper(FixtureResponseMapper{})
	mapper.map_event(response_item(.output_item_added, 'a', '', none))
	first := mapper.map_event(response_item(.output_text_delta, 'a', 'abc', none))
	assert first[0].kind == .start_message && text_events(&first) == 'abc'
	mapper.map_event(response_item(.output_item_done, 'a', '', none))
	mapper.map_event(response_item(.output_item_added, 'b', '', none))
	assert mapper.map_event(response_item(.output_text_delta, 'b', 'ab', none)).len == 0
	second := mapper.map_event(response_item(.output_text_delta, 'b', 'cd', none))
	assert text_events(&second) == 'd' && second.len == 1
	assert mapper.map_event(response_item(.output_item_done, 'b', '', none)).len == 0
	mapper.map_event(ResponseEvent{ kind: .output_item_added, item_kind: .tool_call, item_id: 'tool' })
	mapper.map_event(response_item(.output_item_added, 'c', '', none))
	third := mapper.map_event(response_item(.output_text_delta, 'c', 'abcde', none))
	assert third[0].kind == .start_message && text_events(&third) == 'abcde'
}

fn test_mantle_equal_shrinking_and_phase_changes_remain_independent() {
	mut mapper := new_mantle_response_event_mapper(FixtureResponseMapper{})
	for id in ['a', 'b'] {
		mapper.map_event(response_item(.output_item_added, id.clone(), '', 'final'))
		mapper.map_event(response_item(.output_text_delta, id.clone(), 'same', 'final'))
		finished := mapper.map_event(response_item(.output_item_done, id.clone(), '', 'final'))
		if id == 'b' {
			assert text_events(&finished) == 'same' && finished[0].kind == .start_message
		}
	}
	mapper.map_event(response_item(.output_item_added, 'c', '', 'analysis'))
	events := mapper.map_event(response_item(.output_text_delta, 'c', 'same extension', 'analysis'))
	assert events[0].kind == .start_message && text_events(&events) == 'same extension'
}

fn fixture_sign(input &SigV4Input) !map[string]string {
	assert input.service == 'bedrock-mantle'
	assert input.timestamp == 123
	assert input.request.headers['host'] == 'bedrock-mantle.us-east-1.api.aws'
	return {
		'authorization': 'AWS4-HMAC-SHA256 fixture'
	}
}

fn test_sse_partial_lines_auth_signing_and_unsupported_fields() {
	mut decoder := SseDecoder{}
	first_chunk := 'data: {"a":'
	assert decoder.push(&first_chunk).len == 0
	second_chunk := '1}\r\nevent: ignored\ndata:[DONE]\ndata: {"b":2}\n'
	lines := decoder.push(&second_chunk)
	assert lines == ['{"a":1}', '{"b":2}']
	mut request := HttpRequest{ url: 'https://bedrock-mantle.us-east-1.api.aws/openai/v1/responses' }
	region := 'us-east-1'
	sign_mantle_request_sigv4_at(mut request, &[]u8{}, &Credentials{ access_key_id: 'a', secret_access_key: 's' }, &region, 123, &TransportAdapters{ sign_sigv4: fixture_sign }) or { panic(err) }
	assert request.headers['authorization'].starts_with('AWS4-HMAC-SHA256')
	mut response := OpenAiRequest{ context_management: 'managed', body: '{"model":"m","context_management":[{}],"stream":true}' }
	strip_unsupported_mantle_response_fields(mut response) or { panic(err) }
	assert response.context_management == none && !response.body.contains('context_management')
	assert json2.decode[json2.Any](response.body) or { panic(err) } is map[string]json2.Any
}

fn test_pending_completion_requires_auth_and_native_delivery() {
	provider := new_provider_with_cache(Settings{}, NativeServices{}, map[string]string{}, 'cache')
	model := fixture_model()
	mut pending := provider.stream_converse_completion(&model, LanguageModelRequest{}, CompletionAdapters{}, 0) or { panic(err) }
	assert pending.stage == .failed && pending.take_errors().len == 1
	ticket := provider.state.set_static_credentials(Credentials{ bearer_token: 'key' }, 1)
	assert provider.state.complete_credential_operation(ticket.id, none, none, 1)
	provider.state.take_effects()
	mut stream := provider.stream_converse_completion(&model, LanguageModelRequest{ tool_choice: .none }, CompletionAdapters{}, 2) or { panic(err) }
	assert stream.stage == .waiting_transport
	operations := provider.state.take_effects()
	assert operations.len == 1 && operations[0].kind == .converse_stream
	stream.accept_converse(ConverseEvent{ kind: .tool_start, index: 0, id: 't', name: 'tool' })
	output := stream.accept_converse(ConverseEvent{ kind: .block_stop, index: 0 })
	assert output[0].kind == .text && output[0].text.contains('Tool calls are disabled')
	stream.finish_stream()
	assert !stream.ticket().is_alive()
}
