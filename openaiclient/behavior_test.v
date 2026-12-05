// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module openaiclient

import sync.arc

struct Probe {
mut:
	operations   []string
	requests     []HttpRequest
	body_drops   int
	future_drops int
}

struct TestBody implements Drop {
	probe arc.Arc[Probe]
	text  string
mut:
	lines         []string
	read_error    bool
	line_error_at int = -1
	index         int
	dropped       bool
}

fn (mut body TestBody) read_to_string() !string {
	mut probe := unsafe { body.probe.get() }
	probe.operations << 'read'
	if body.read_error { return error('read failure') }
	return body.text.clone()
}

fn (mut body TestBody) next_line() !Line {
	if body.index == body.line_error_at { return error('line failure') }
	if body.index >= body.lines.len { return Line{ eof: true } }
	text := body.lines[body.index].clone()
	body.index++
	return Line{ text: text }
}

fn (mut body TestBody) drop() {
	if body.dropped { return }
	body.dropped = true
	mut probe := unsafe { body.probe.get() }
	probe.body_drops++
	body.probe.drop()
	unsafe { body.text.free() }
	body.lines.clear()
	unsafe { body.lines.free() }
}

struct TestFuture implements Drop {
	probe arc.Arc[Probe]
	fail  bool
mut:
	responses []HttpResponse
	dropped   bool
}

fn (mut future TestFuture) wait() !HttpResponse {
	mut probe := unsafe { future.probe.get() }
	probe.operations << 'wait'
	if future.fail { return error('send failure') }
	return future.responses.pop()
}

fn (mut future TestFuture) drop() {
	if future.dropped { return }
	future.dropped = true
	mut probe := unsafe { future.probe.get() }
	probe.future_drops++
	future.probe.drop()
	for future.responses.len > 0 {
		response := future.responses.pop()
		drop_owned(response)
	}
	unsafe { future.responses.free() }
}

struct TestClient {
	probe arc.Arc[Probe]
mut:
	text          string = '{}'
	lines         []string
	status        u16 = 200
	build_fail    bool
	send_fail     bool
	read_fail     bool
	line_error_at int = -1
}

fn new_test_client() TestClient { return TestClient{ probe: arc.new(Probe{}) } }

fn (mut client TestClient) build_request(request HttpRequest) !HttpRequest {
	mut probe := unsafe { client.probe.get() }
	probe.operations << 'build'
	if client.build_fail { return error('bad URI') }
	return HttpRequest{ method: request.method, uri: request.uri, headers: request.headers, body: request.body, host: 'api.test'.clone() }
}

fn (mut client TestClient) start_send(request HttpRequest) ResponseFuture {
	mut probe := unsafe { client.probe.get() }
	probe.operations << 'send'
	probe.requests << request
	body := TestBody{ probe: client.probe.clone(), text: client.text.clone(), lines: client.lines.clone(), read_error: client.read_fail, line_error_at: client.line_error_at }
	return TestFuture{ probe: client.probe.clone(), fail: client.send_fail, responses: [http_response(client.status, client.status.str(), []Header{}, body)] }
}

struct BadBody {}

fn (_ &BadBody) encode_json() !string { return error('serialize failure') }

struct TestCore {
mut:
	calls []string
	logs  []string
}

fn (mut core TestCore) decode_stream_result(raw &string) !ResponseStreamResult {
	core.calls << 'decode:' + *raw
	if raw.contains('bad_wire') { return error('bad stream wire') }
	if raw.contains('provider_error') {
		return ResponseStreamResult{ kind: .error, error_value: ResponseStreamError{ error_type: 'quota', message: 'no credits' } }
	}
	return ResponseStreamResult{ event: ResponseStreamEvent{ usage: Usage{ prompt_tokens: 7, completion_tokens: 2 } } }
}

fn (mut core TestCore) decode_error_envelope(raw &string) !ResponseStreamError {
	core.calls << 'envelope'
	if *raw != 'envelope' { return error('not an error envelope') }
	return ResponseStreamError{ error_type: 'quota', message: 'no credits' }
}

fn (mut core TestCore) response_error_category(code ?string, error_type ?string, _ ?u16, message &string) ErrorClassification {
	core.calls << 'category'
	assert code == none && error_type or { '' } == 'quota' && *message == 'no credits'
	return ErrorClassification{ kind: .payment_required }
}

fn (mut core TestCore) from_provider_response(provider string, status ?u16, code ?string, message string, retry_after ?u64, category ErrorClassification) CompletionError {
	core.calls << 'provider'
	return CompletionError{ kind: .provider_rejection, provider: provider, status: status, code_value: code, message: message, retry_after_seconds: retry_after, category: category }
}

fn (mut core TestCore) from_http_status(provider string, status u16, body string, retry_after ?u64) CompletionError {
	core.calls << 'http'
	return CompletionError{ kind: .provider_rejection, provider: provider, status: status, message: body, retry_after_seconds: retry_after }
}

fn (mut core TestCore) log_error(message &string) { core.logs << message.clone() }

fn sample_request() Request {
	return Request{ model: 'gpt-4'.clone(), messages: [RequestMessage{ role: .user, content: MessageContent{ multipart: false, text: 'hello'.clone() } }] }
}

fn test_builtin_models_and_custom_defaults() {
	models := builtin_models()
	assert models.len == 23
	for model in models {
		id := model.id()
		decoded := model_from_id(&id) or { panic(err) }
		assert decoded.kind == model.kind
		assert decoded.max_output_tokens() != none && decoded.uses_responses_api()
		encoded := model.to_json()
		assert (model_from_json(&encoded) or { panic(err) }).kind == model.kind
	}
	assert default_model().id() == 'gpt-5.6-sol' && default_fast().id() == 'gpt-5.6-luna'
	assert Model{ kind: .four }.max_token_count() == 8192
	assert Model{ kind: .five }.max_token_count() == 272000
	assert Model{ kind: .five_point_four }.max_token_count() == 1050000
	assert Model{ kind: .five_point_six_sol }.reasoning_effort() or { ReasoningEffort.max } == .low
	raw := '{"custom":{"name":"private","max_tokens":99}}'
	custom := model_from_json(&raw) or { panic(err) }
	assert custom.custom.supports_chat_completions && custom.custom.supports_images
	assert custom.display_name() == 'private' && !custom.uses_responses_api()
	assert custom.max_output_tokens() == none && custom.supported_reasoning_efforts().len == 0
}

fn test_capabilities_and_serialization_alias() {
	assert !Model{ kind: .o3 }.supports_parallel_tool_calls()
	assert Model{ kind: .five_nano }.supports_parallel_tool_calls()
	assert !Model{ kind: .five_point_four_pro }.supports_priority()
	assert Model{ kind: .five_point_three_codex }.supports_compaction()
	assert !Model{ kind: .five_point_two }.supports_compaction()
	assert Model{ kind: .six_astra }.supports_ultrafast()
	assert Model{ kind: .custom, custom: CustomModel{ name: 'gpt-6.2-sol', supports_chat_completions: false } }.supports_ultrafast()
	assert !Model{ kind: .custom, custom: CustomModel{ name: 'gpt-6.2-sol' } }.supports_ultrafast()
	alias := 'fast'
	assert (service_tier_from_string(&alias) or { panic(err) }).wire_name() == 'priority'
	assert Model{ kind: .six_point_one_terra }.supported_reasoning_efforts() == [
		ReasoningEffort.none,
		.low,
		.medium,
		.high,
		.xhigh,
		.max,
	]
}

fn test_content_transitions_and_borrow() {
	mut content := empty_content()
	assert content.multipart && content.parts.len == 0
	content.push_part(MessagePart{ text: 'a' })
	assert !content.multipart && content.text == 'a'
	content.push_part(MessagePart{ text: 'b' })
	assert content.multipart && content.parts.len == 2 && content.parts[0].text == 'a'
	assert content.borrowed_parts().len == 2
	single := content_from_parts([MessagePart{ text: 'x' }])
	assert !single.multipart
	image := content_from_parts([MessagePart{ kind: .image, image_url: ImageUrl{ url: 'data:x' } }])
	assert image.multipart
}

fn test_request_roundtrip_and_exact_optional_fields() {
	raw := '{"model":"m","messages":[{"role":"assistant","content":null,"tool_calls":[{"id":"t","type":"function","function":{"name":"f","arguments":"{}","thought_signature":"sig"}}],"reasoning_details":{"x":18446744073709551615}}],"stream":true,"stream_options":{"include_usage":false},"max_completion_tokens":18446744073709551615,"tool_choice":{"type":"function","function":{"name":"f","parameters":{},"description":null}},"parallel_tool_calls":false,"service_tier":"fast"}'
	request := request_from_json(&raw) or { panic(err) }
	encoded := request.encode_json() or { panic(err) }
	assert encoded.contains('18446744073709551615')
	assert encoded.contains('"include_usage":false') && encoded.contains('"content":null')
	assert encoded.contains('"parallel_tool_calls":false') && encoded.contains('"service_tier":"priority"')
	assert !encoded.contains('"max_tokens":') && !encoded.contains('"stop":')
	copy := request_from_json(&encoded) or { panic(err) }
	assert copy.messages[0].tool_calls[0].function.thought_signature or { '' } == 'sig'
	duplicate := '{"model":"a","model":"b","messages":[],"stream":false}'
	request_from_json(&duplicate) or {
		assert err.msg().contains('duplicate field')
		return
	}
	assert false
}

fn test_request_builder_order_headers_and_early_failure() {
	mut client := new_test_client()
	provider := 'provider'
	url := 'https://api.test/v1/'
	key := '\u00a0 secret \u3000'
	request := sample_request()
	extra := [header('X-Test', 'one')]
	built := chat_completion_request(&provider, &url, &key, &extra, &request, mut client) or { panic(err) }
	assert built.uri == 'https://api.test/v1//chat/completions'
	assert built.headers[1].value.clone().bytestr() == 'Bearer secret'
	assert built.headers[2].name == 'X-Test' && client.probe.get().operations == ['build']
	bad := BadBody{}
	chat_completion_request(&provider, &url, &key, &extra, &bad, mut client) or {
		if err is RequestError {
			assert err.kind == .serialize_request
		} else {
			assert false
		}
		assert client.probe.get().operations == ['build']
		return
	}
	assert false
}

fn test_non_streaming_status_read_and_decode_error_order() {
	mut client := new_test_client()
	provider := 'p'
	url := 'https://api.test'
	key := 'k'
	request := sample_request()
	client.status = 201
	client.text = '{"value":9007199254740993}'
	value := non_streaming_chat_completion(mut client, &provider, &url, &key, &[]Header{}, &request) or { panic(err) }
	assert value.to_json().contains('9007199254740993')
	assert client.probe.get().operations == ['build', 'send', 'wait', 'read']
	client.status = 400
	client.read_fail = true
	non_streaming_chat_completion(mut client, &provider, &url, &key, &[]Header{}, &request) or {
		if err is RequestError {
			assert err.kind == .read_response
		} else {
			assert false
		}
		assert client.probe.get().body_drops == 2 && client.probe.get().future_drops == 2, '${client.probe.get().body_drops} bodies / ${client.probe.get().future_drops} futures'
		return
	}
	assert false
}

fn test_framed_stream_done_eof_and_raw_numbers() {
	mut client := new_test_client()
	client.lines = [': comment', 'event: message', 'data:  {"choices":[]} ', 'data: 1e400',
		'data: [DONE]', 'data: {"ignored":true}']
	p := 'p'
	url := 'https://api.test'
	key := 'k'
	request := sample_request()
	mut framed := stream_chat_completion(mut client, &p, &url, &key, &[]Header{}, &request) or { panic(err) }
	assert (framed.next() or { panic(err) }).data == '{"choices":[]}'
	assert (framed.next() or { panic(err) }).data == '1e400'
	assert (framed.next() or { panic(err) }).kind == .done
	assert (framed.next() or { panic(err) }).kind == .eof
	drop_owned(framed)
	assert client.probe.get().body_drops == 1
	client.lines = []string{}
	mut eof := stream_chat_completion(mut client, &p, &url, &key, &[]Header{}, &request) or { panic(err) }
	assert (eof.next() or { panic(err) }).kind == .eof
}

fn test_framed_errors_stop_stream() {
	mut client := new_test_client()
	client.lines = ['data: [DONE] ', 'data: {}']
	p := 'p'
	url := 'https://api.test'
	key := 'k'
	request := sample_request()
	mut broken := stream_chat_completion(mut client, &p, &url, &key, &[]Header{}, &request) or { panic(err) }
	broken.next() or {
		if err is RequestError {
			assert err.kind == .deserialize_response
		} else {
			assert false
		}
		assert (broken.next() or { panic(err) }).kind == .eof
		return
	}
	assert false
}

fn test_completion_mapping_continues_after_wire_error_and_hides_done() {
	mut client := new_test_client()
	client.lines = ['data:{"bad_wire":1}', 'data:{"provider_error":1}', 'data:{"choices":[]}',
		'data:[DONE]']
	p := 'p'
	url := 'https://api.test'
	key := 'k'
	mut mapped := stream_completion(mut client, &p, &url, &key, sample_request(), &[]Header{}) or { panic(err) }
	mut core := TestCore{}
	first := mapped.next(mut core)
	assert first.kind == .error && first.error_value.kind == .deserialize_response
	second := mapped.next(mut core)
	assert second.error_value.category.kind == .payment_required
	assert second.error_value.code_value or { '' } == 'quota'
	assert (mapped.next(mut core)).kind == .event
	assert (mapped.next(mut core)).kind == .eof
	assert core.logs.len == 1 && core.logs[0].contains('bad stream wire')
}

fn test_request_error_conversion_retry_after_and_fallback() {
	mut core := TestCore{}
	converted := request_error_to_completion(RequestError{ kind: .http_response, provider: 'compatible', status_code: 429, body: 'envelope', headers: [header('Retry-After', '+12')] }, mut core)
	assert converted.status or { u16(0) } == 429
	assert converted.retry_after_seconds or { u64(0) } == 12 && converted.code_value or { '' } == 'quota'
	assert core.calls == ['envelope', 'category', 'provider']
	mut fallback_core := TestCore{}
	fallback := request_error_to_completion(RequestError{ kind: .http_response, provider: 'compatible', status_code: 400, body: 'raw', headers: [header('retry-after', ' 12')] }, mut fallback_core)
	assert fallback.retry_after_seconds == none && fallback_core.calls == ['envelope', 'http']
	read := request_error_to_completion(RequestError{ kind: .read_response, provider: 'p', cause: 'io' }, mut fallback_core)
	assert read.kind == .api_read_response_error && read.cause == 'io'
}

fn test_embedding_prepares_before_run_and_releases_cancellation() {
	mut client := new_test_client()
	client.text = '{"data":[{"embedding":[0.5,-0.25]}]}'
	url := 'https://api.test'
	key := ' k '
	mut texts := ['original']
	task := embed(mut client, &url, &key, .text_embedding_3_small, &texts)
	assert client.probe.get().operations == ['build', 'send']
	texts[0] = 'changed'
	assert client.probe.get().requests[0].body.contains('original')
	result := task.run() or { panic(err) }
	assert result.data[0].embedding == [f32(0.5), -0.25]
	assert client.probe.get().future_drops == 1 && client.probe.get().body_drops == 1, '${client.probe.get().body_drops} bodies / ${client.probe.get().future_drops} futures'
	cancelled := embed(mut client, &url, &key, .text_embedding_3_large, &texts)
	drop_owned(cancelled)
	assert client.probe.get().future_drops == 2 && client.probe.get().body_drops == 2
}

fn test_non_streaming_typed_response_and_other_deserialize_error() {
	mut client := new_test_client()
	client.text = '{"id":"id","object":"chat.completion","created":18446744073709551615,"model":"m","choices":[{"index":0,"message":{"role":"assistant","content":"ok"},"finish_reason":null}],"usage":{"prompt_tokens":7}}'
	url := 'https://api.test'
	key := 'k'
	response := non_streaming_completion(mut client, &url, &key, sample_request()) or { panic(err) }
	assert response.created == u64(18446744073709551615)
	assert response.usage.prompt_tokens or { u64(0) } == 7 && response.usage.completion_tokens == none
	client.text = '{}'
	non_streaming_completion(mut client, &url, &key, sample_request()) or {
		if err is RequestError {
			assert err.kind == .other
		} else {
			assert false
		}
		return
	}
	assert false
}

fn test_json_value_normalization_and_shared_equality() {
	a := ' {"z":1,"a":{"x":1,"x":18446744073709551615},"z":2} '
	b := '{"a":{"x":18446744073709551615},"z":2}'
	left := json_value(&a) or { panic(err) }
	right := json_value(&b) or { panic(err) }
	assert left == right && left.to_json() == b
	shared_left := shared_json(left)
	shared_right := shared_json(right)
	assert shared_left == shared_right && shared_left.strong_count() == 1
	integer := '1'
	float := '1.0'
	negative_zero := '[-0.0]'
	zero := '[0.0]'
	assert (json_value(&integer) or { panic(err) }) != (json_value(&float) or { panic(err) })
	assert (json_value(&negative_zero) or { panic(err) }) == (json_value(&zero) or { panic(err) })
	ignored := '{"role":"user","content":"ok","tool_calls":1,"tool_calls":2}'
	assert (parse_message(&ignored) or { panic(err) }).role == .user
	parts := '[{"type":"text","text":"ok","image_url":1,"image_url":2}]'
	assert (parse_message_content(&parts) or { panic(err) }).parts[0].text == 'ok'
	duplicate_response := '{"id":"old","id":"new","object":"chat.completion","created":1,"model":"m","choices":[],"usage":{}}'
	normalized := json_value(&duplicate_response) or { panic(err) }
	decoded := parse_response(&normalized) or { panic(err) }
	assert decoded.id == 'new'
	encoded := decoded.to_json()
	assert encoded.contains('"prompt_tokens":null') && !encoded.contains('prompt_tokens_details')
}

fn test_transport_error_paths_release_native_owners() {
	mut client := new_test_client()
	client.send_fail = true
	p := 'p'
	url := 'https://api.test'
	key := 'k'
	request := sample_request()
	non_streaming_chat_completion(mut client, &p, &url, &key, &[]Header{}, &request) or {
		if err is RequestError {
			assert err.kind == .http_send && err.host == 'api.test'
		} else {
			assert false
		}
	}
	assert client.probe.get().future_drops == 1 && client.probe.get().body_drops == 1
	client.send_fail = false
	client.line_error_at = 0
	mut read_failure := stream_chat_completion(mut client, &p, &url, &key, &[]Header{}, &request) or { panic(err) }
	read_failure.next() or { if err is RequestError {
		assert err.kind == .read_response
	} else {
		assert false
	} }
	assert (read_failure.next() or { panic(err) }).kind == .eof
	drop_owned(read_failure)
	assert client.probe.get().future_drops == 2 && client.probe.get().body_drops == 2
}

fn test_embedding_read_status_and_build_error_order() {
	mut client := new_test_client()
	client.status = 400
	client.read_fail = true
	url := 'https://api.test'
	key := 'k'
	texts := []string{}
	read_task := embed(mut client, &url, &key, .text_embedding_3_small, &texts)
	read_task.run() or { assert err.msg() == 'read failure' }
	assert client.probe.get().future_drops == 1 && client.probe.get().body_drops == 1
	client.read_fail = false
	client.text = 'rejected'
	status_task := embed(mut client, &url, &key, .text_embedding_3_small, &texts)
	status_task.run() or { assert err.msg().contains('status: 400') && err.msg().contains('rejected') }
	assert client.probe.get().future_drops == 2 && client.probe.get().body_drops == 2
	client.build_fail = true
	build_task := embed(mut client, &url, &key, .text_embedding_3_small, &texts)
	build_task.run() or { assert err.msg() == 'bad URI' }
	assert client.probe.get().future_drops == 2
}
