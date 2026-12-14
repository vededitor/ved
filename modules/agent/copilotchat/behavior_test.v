// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import sync.arc

__global (
	test_jobs          []AuthJob
	test_requests      []HttpRequest
	test_bodies        map[u64]string
	test_lines         map[u64][]string
	test_offsets       map[u64]int
	test_releases      map[u64]int
	test_env           map[string]string
	test_token         string
	test_token_present bool
	test_poll_error    string
	test_write_error   string
	test_http_status   int
	test_http_body     string
	test_http_lines    []string
	test_graphql_error bool
	test_notifications int
	test_writes        int
	test_deletes       int
	test_logs          []string
	test_next_id       u64
)

__global (
	test_change_during_discovery bool
	test_change_targets          []arc.Weak[copilotchat.ChatCell]
)

fn reset_fixture() {
	for test_change_targets.len > 0 {
		weak := test_change_targets.pop()
		drop_owned(weak)
	}
	test_change_during_discovery = false
	for test_jobs.len > 0 {
		job := test_jobs.pop()
		drop_owned(job)
	}
	for test_requests.len > 0 {
		request := test_requests.pop()
		drop_owned(request)
	}
	test_bodies = map[u64]string{}
	test_lines = map[u64][]string{}
	test_offsets = map[u64]int{}
	test_releases = map[u64]int{}
	test_env = map[string]string{}
	test_token = ''
	test_token_present = false
	test_poll_error = ''
	test_write_error = ''
	test_http_status = 200
	test_http_body = ''
	test_http_lines = []string{}
	test_graphql_error = false
	test_notifications = 0
	test_writes = 0
	test_deletes = 0
	test_logs = []string{}
	test_next_id = 100
}

fn released(id u64) { test_releases[id] = (test_releases[id] or { 0 }) + 1 }

fn resource(id u64) Resource { return Resource{ id: id, release: released } }

fn env_read(key &string) ?string {
	if value := test_env[*key] { return value.clone() }
	return none
}

fn notify(_ u64) { test_notifications++ }

fn log_message(_ LogLevel, text &string) { test_logs << text.clone() }

fn queue_job(job AuthJob) !Resource {
	test_jobs << job
	test_next_id++
	return resource(test_next_id)
}

fn read_credential(_ &Resource, _ &string) !Credential {
	return Credential{ present: test_token_present, username: 'Bearer', token: test_token.bytes() }
}

fn write_credential(_ &Resource, url &string, username &string, bytes &[]u8) ! {
	assert url.ends_with('/copilot-agent')
	assert *username == 'Bearer'
	if test_write_error != '' { return error(test_write_error.clone()) }
	test_token = bytes.bytestr()
	test_token_present = true
	test_writes++
}

fn delete_credential(_ &Resource, _ &string) ! {
	test_token_present = false
	test_deletes++
}

fn device_code(_ &Resource, _ &Configuration) !DeviceFlow {
	return DeviceFlow{ user_code: 'ABCD', verification_uri: 'https://github.com/login/device', device_code: 'opaque', interval: 5 }
}

fn poll_token(_ &Resource, _ &Configuration, flow &DeviceFlow) !string {
	assert flow.device_code == 'opaque'
	if test_poll_error != '' { return error(test_poll_error.clone()) }
	return 'new-token'
}

fn send_request(_ &Resource, request HttpRequest) !HttpResponse {
	is_graphql := request.url.ends_with('/graphql')
	is_models := request.url.ends_with('/models')
	if is_graphql && test_change_during_discovery {
		test_change_during_discovery = false
		owner := test_change_targets[0].upgrade() or { panic('test owner released') }
		set_configuration(&owner, Configuration{ enterprise_uri: 'changed.test' }) or { panic(err) }
		drop_owned(owner)
	}
	test_requests << request
	if is_graphql && test_graphql_error { return error('discovery unavailable') }
	test_next_id++
	id := test_next_id
	test_bodies[id] = if is_graphql {
		'{"data":{"viewer":{"copilotEndpoints":{"api":"https://discovered.test"}}}}'
	} else if is_models {
		'{"data":[]}'
	} else {
		test_http_body.clone()
	}
	test_lines[id] = test_http_lines.clone()
	return HttpResponse{ status: test_http_status, body: resource(id) }
}

fn read_body(body &Resource) ![]u8 { return test_bodies[body.id].bytes() }

fn read_line(body &Resource) !ReadLine {
	index := test_offsets[body.id] or { 0 }
	lines := test_lines[body.id].clone()
	if index >= lines.len { return ReadLine{ end: true } }
	test_offsets[body.id] = index + 1
	line := lines[index].clone()
	if line == 'READ_ERROR' { return error('read failed') }
	return ReadLine{ text: line }
}

fn decode_anthropic(text &string) !ExternalEvent {
	return ExternalEvent{ value: chatcompletion.parse_json(text)! }
}

fn fixture_host() Host {
	return Host{ env: env_read, notify: notify, log: log_message, enqueue_auth: queue_job, read_credentials: read_credential, write_credentials: write_credential, delete_credentials: delete_credential, request_device_code: device_code, poll_access_token: poll_token, send: send_request, read_body: read_body, read_line: read_line, decode_anthropic: decode_anthropic }
}

fn next_job() {
	assert test_jobs.len > 0
	job := test_jobs.pop()
	run_auth_job(job)
}

fn chat_owner() arc.Arc[copilotchat.ChatCell] {
	h := fixture_host()
	return new(arc.new(resource(1)), arc.new(resource(2)), Configuration{}, 99, &h) or { panic(err) }
}

fn test_configuration_headers_model_limits_and_selection() {
	reset_fixture()
	configuration := Configuration{ enterprise_uri: 'https://ghe.example/path///' }
	assert configuration.oauth_domain() == 'ghe.example'
	assert configuration.graphql_url() == 'https://api.ghe.example/graphql'
	assert configuration.credentials_url() == 'https://ghe.example/copilot-agent'
	h := fixture_host()
	token := 'secret'
	headers := copilot_request_headers(&token, false, .agent, &h)
	assert headers['X-Initiator'] == 'agent'
	assert headers['OpenAI-Intent'] == 'conversation-agent'
	assert headers['X-GitHub-Api-Version'] == '2026-08-01'
	model := Model{ model_id: 'priced', capabilities: ModelCapabilities{ model_type: 'chat', limits: ModelLimits{ max_context_window_tokens: 1_000_000, max_prompt_tokens: 900_000, max_output_tokens: 32_000 } }, billing: ModelBilling{ token_prices: [ModelTokenPrices{ standard: ModelContextTier{ max_prompt_tokens: 200_000, input_cents_per_1m: 500, output_cents_per_1m: 2500 }, long_context: [ModelContextTier{ input_cents_per_1m: 1000, output_cents_per_1m: 2500 }] }] } }
	assert (model.max_prompt_tokens() or { 0 }) == u64(200_000)
	assert model.max_token_count() == 232_000
	cost := model.token_cost() or { panic('missing price') }
	assert cost.input_dollars_per_1m == 5
	all := [
		Model{ model_id: 'secondary', model_picker_enabled: true, capabilities: ModelCapabilities{ model_type: 'chat' } },
		Model{ model_id: 'default', model_picker_enabled: true, is_chat_default: true, capabilities: ModelCapabilities{ model_type: 'chat' } },
		Model{ model_id: 'blocked', model_picker_enabled: true, capabilities: ModelCapabilities{ model_type: 'chat' }, policy: [ModelPolicy{ state: 'disabled' }] },
	]
	selected := chat_models(all)
	assert selected.len == 2
	assert selected[0].model_id == 'default'
	assert selected[1].model_id == 'secondary'
	free := chat_models([
		Model{ model_id: 'hidden', capabilities: ModelCapabilities{ model_type: 'chat' } },
		Model{ model_id: 'free', is_chat_default: true, capabilities: ModelCapabilities{ model_type: 'chat' } },
	])
	assert free.len == 1 && free[0].model_id == 'free'
}

fn test_json_wire_and_invalid_model_skipping() {
	reset_fixture()
	h := fixture_host()
	raw := '[{"id":"one","name":"One","vendor":"OpenAI","is_chat_default":true,"is_chat_fallback":false,"model_picker_enabled":true,"billing":{"is_premium":false},"capabilities":{"family":"gpt","limits":{"max_context_window_tokens":9007199254740993,"max_output_tokens":10,"max_prompt_tokens":0},"supports":{"streaming":true},"type":"chat"}},{"id":"bad"}]'
	value := chatcompletion.parse_json(&raw) or { panic(err) }
	models := deserialize_models_skip_errors(&value, &h) or { panic(err) }
	assert models.len == 1
	assert models[0].max_token_count() == u64(9007199254740993)
	assert test_logs.len == 1
	content := content_from_parts([ChatMessagePart{ kind: .text, text: 'hello' }])
	assert !content.multipart && content.plain == 'hello'
	empty := empty_content()
	assert empty.to_json() == '[]'
	request := Request{ n: 1, stream: true, temperature: 0.25, model: 'one', messages: [ChatMessage{ role: .assistant, content: empty_content(), reasoning_text: 'thought', tool_calls: [ToolCall{ id: 'call', function: FunctionContent{ name: 'run', arguments: '{}' } }] }], tool_choice: .required }
	encoded := request.to_json()
	parsed := chatcompletion.parse_json(&encoded) or { panic(err) }
	fs := parsed.object() or { panic(err) }
	assert fs['tool_choice'].text == '"required"'
	assert 'tools' !in fs
	roundtrip := deserialize_request(&encoded) or { panic(err) }
	assert roundtrip.messages[0].tool_calls[0].function.name == 'run'
	assert roundtrip.to_json() == encoded
	model_encoded := models[0].to_json()
	model_raw := chatcompletion.parse_json(&model_encoded) or { panic(err) }
	model_roundtrip := deserialize_model(&model_raw) or { panic(err) }
	assert model_roundtrip.to_json() == model_encoded
	event := '{"id":"a","choices":[{"index":2,"delta":{"role":"assistant","content":"hi","tool_calls":[{"index":0,"id":"tool","function":{"name":"run","arguments":"{}"}}]}}],"usage":{"completion_tokens":9007199254740993,"prompt_tokens":1,"total_tokens":9007199254740994}}'
	decoded := deserialize_response(&event) or { panic(err) }
	assert (decoded.choices[0].delta[0].content or { '' }) == 'hi'
	assert (decoded.choices[0].delta[0].tool_calls[0].function[0].name or { '' }) == 'run'
	usage := decoded.usage or { panic('usage missing') }
	assert usage.completion_tokens == u64(9007199254740993)
	bad := '{"id":"a","choices":[{"index":1.0}]}'
	if _ := deserialize_response(&bad) {
		assert false
	}
}

fn test_auth_initial_loading_sign_in_out_and_exact_owners() {
	reset_fixture()
	owner := chat_owner()
	weak := owner.downgrade()
	assert owner.get().status().kind == .starting
	next_job()
	assert owner.get().status().kind == .signed_out
	sign_in(&owner) or { panic(err) }
	assert test_jobs.len == 1
	next_job()
	assert owner.get().status().kind == .authorized
	assert owner.get().is_authenticated()
	assert test_writes == 1
	{
		view := owner.get().models()
		assert view.is_present()
		assert view.values().len == 0
		drop_owned(view)
	}
	details := get_auth_details(&owner) or { panic(err) }
	assert *details.endpoint() == 'https://discovered.test'
	details_weak := details.data.downgrade()
	drop_owned(details)
	assert details_weak.upgrade() == none
	drop_owned(details_weak)
	captured := owner.get().snapshot()
	snapshot_weak := captured.data.downgrade()
	drop_owned(captured)
	assert snapshot_weak.upgrade() == none
	drop_owned(snapshot_weak)
	sign_in(&owner) or { panic(err) }
	assert test_jobs.len == 0
	task := sign_out(&owner) or { panic(err) }
	assert !owner.get().is_authenticated()
	next_job()
	assert task.result().done
	assert test_deletes == 1
	drop_owned(task)
	drop_owned(owner)
	assert weak.upgrade() == none
	assert test_releases[1] == 1
	assert test_releases[2] == 1
	for id := u64(101); id <= test_next_id; id++ {
		assert test_releases[id] == 1
	}
	drop_owned(weak)
}

fn test_configuration_cancellation_fallback_and_errors() {
	reset_fixture()
	test_env[copilot_oauth_env_var] = 'from-env'
	test_env[github_copilot_oauth_env_var] = 'ignored'
	test_graphql_error = true
	owner := chat_owner()
	next_job()
	assert owner.get().is_authenticated()
	assert owner.get().status().kind == .authorized
	details := get_auth_details(&owner) or { panic(err) }
	assert *details.token() == 'from-env'
	assert *details.endpoint() == default_api_endpoint
	drop_owned(details)
	set_configuration(&owner, Configuration{ enterprise_uri: 'https://enterprise.test' }) or { panic(err) }
	assert !owner.get().is_authenticated()
	next_job()
	assert owner.get().status().kind == .signed_out
	sign_in(&owner) or { panic(err) }
	next_job()
	assert owner.get().status().kind == .error
	assert owner.get().is_authenticated() // model discovery fails after token storage
	logout := sign_out(&owner) or { panic(err) }
	next_job()
	drop_owned(logout)
	test_graphql_error = false
	test_poll_error = 'denied'
	sign_in(&owner) or { panic(err) }
	next_job()
	assert owner.get().status().kind == .error
	test_poll_error = ''
	sign_in(&owner) or { panic(err) }
	cancelled := sign_out(&owner) or { panic(err) }
	next_job() // delete credentials
	next_job() // cancelled sign-in cannot write credentials or authorize
	assert owner.get().status().kind == .signed_out
	assert test_writes == 1
	drop_owned(cancelled)
	drop_owned(owner)
	assert test_releases[1] == 1 && test_releases[2] == 1
}

fn test_completion_stream_filtering_vision_errors_and_lifetime() {
	reset_fixture()
	test_http_lines = ['event: ping', 'data:{"id":"ignored","choices":[{}]}',
		'data: {"id":"usage","choices":[]}', 'data: [DONE]', 'data: invalid',
		'data: {"id":"ok","choices":[{"delta":{"content":"answer"}}]}', 'READ_ERROR']
	h := fixture_host()
	mut stream := stream_chat_completion(arc.new(resource(1)), 'token', 'https://api/chat', Request{ n: 1, stream: true, messages: [ChatMessage{ role: .user, content: ChatMessageContent{ multipart: true, parts: [ChatMessagePart{ kind: .image, image_url: ImageUrl{ url: 'data:image/png;base64,a' } }] } }] }, true, .panel, &h) or { panic(err) }
	assert test_requests[0].headers['Copilot-Vision-Request'] == 'true'
	if _ := stream.next() {
		assert false
	}
	next := stream.next() or { panic(err) }
	assert next.events[0].id == 'ok'
	if _ := stream.next() {
		assert false
	}
	end := stream.next() or { panic(err) }
	assert end.end
	body_id := stream.response.body.id
	drop_owned(stream)
	assert test_releases[body_id] == 1
	assert test_releases[1] == 1
	test_http_body = '{"id":"single","choices":[]}'
	mut once := stream_chat_completion(arc.new(resource(2)), '', 'https://api/chat', Request{}, false, .other, &h) or { panic(err) }
	first := once.next() or { panic(err) }
	assert first.events[0].id == 'single'
	end_once := once.next() or { panic(err) }
	assert end_once.end
	drop_owned(once)
	test_http_status = 401
	test_http_body = 'denied'
	if _ := stream_chat_completion(arc.new(resource(3)), '', 'https://api/chat', Request{}, false, .other, &h) {
		assert false
	} else {
		assert err.msg().contains('401 denied')
	}
	assert test_releases[3] == 1
}

fn test_messages_prefixes_and_error_categories() {
	reset_fixture()
	test_http_lines = ['event: ignored', 'data:', 'data: [DONE]', 'data:{"type":"ping"}', 'data:bad',
		'READ_ERROR']
	h := fixture_host()
	mut stream := stream_messages(arc.new(resource(1)), 'token', 'https://api/messages', '{}', false, .editor, 'beta', &h) or { panic(err) }
	assert test_requests[0].headers['anthropic-beta'] == 'beta'
	first := stream.next()
	assert first.events.len == 1
	second := stream.next()
	assert second.errors[0].kind == .deserialize_response
	third := stream.next()
	assert third.errors[0].kind == .read_response
	assert stream.next().end
	assert test_logs.len == 1
	id := stream.response.body.id
	drop_owned(stream)
	assert test_releases[id] == 1
}

fn test_cancelled_discovery_cannot_cache_stale_endpoint() {
	reset_fixture()
	test_env[copilot_oauth_env_var] = 'env'
	owner := chat_owner()
	test_change_targets << owner.downgrade()
	test_change_during_discovery = true
	next_job()
	assert owner.get().status().kind == .starting
	captured := owner.get().snapshot()
	assert !captured.data.get().endpoint.present
	drop_owned(captured)
	next_job()
	assert owner.get().status().kind == .signed_out
	drop_owned(owner)
	assert test_releases[1] == 1 && test_releases[2] == 1
}
