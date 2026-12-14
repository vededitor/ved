// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

import sync.arc

fn js(text string) JsonValue { return parse_json(&text) or { panic(err.msg()) } }

fn input_item(text string) ResponseInputItem {
	value := js(text)
	return decode_input_item(&value) or { panic(err.msg()) }
}

fn output_item(text string) ResponseOutputItem {
	value := js(text)
	return decode_output_item(&value) or { panic(err.msg()) }
}

fn summary_value(text string) ResponseSummary {
	value := js(text)
	return decode_response_summary(&value) or { panic(err.msg()) }
}

fn reject_event(text string) {
	result := decode_stream_event(&text) or { return }
	drop_owned(result)
	assert false, 'event should fail: ${text}'
}

fn reject_input(text string) {
	value := js(text)
	result := decode_input_item(&value) or { return }
	drop_owned(result)
	assert false, 'input should fail: ${text}'
}

fn reject_summary(text string) {
	value := js(text)
	result := decode_response_summary(&value) or { return }
	drop_owned(result)
	assert false, 'summary should fail: ${text}'
}

fn reject_compaction(items []JsonValue) {
	result := provider_compaction_state_from_items('provider', items) or { return }
	drop_owned(result)
	assert false, 'compaction should fail'
}

fn test_request_serialization_preserves_input_order_and_omission_rules() {
	mut input := new_response_input([js('{"type":"compaction","encrypted_content":"opaque","large":18446744073709551615}')], [input_item('{"type":"message","role":"user","content":[{"type":"input_text","text":"last"}]}')])
	input.push(input_item('{"type":"compaction_trigger"}'))
	ordered := input.with_leading_item(input_item('{"type":"message","role":"system","content":[{"type":"input_text","text":"first"}]}'))
	request := Request{
		model:               'gpt-test'
		instructions:        'instruction'
		input:               ordered
		include:             [.reasoning_encrypted_content]
		stream:              true
		temperature:         f32(0.5)
		top_p:               f32(1)
		max_output_tokens:   u64(18446744073709551615)
		parallel_tool_calls: false
		tool_choice:         .any
		tools:               [
			ToolDefinition{ kind: .function, name: 'lookup', parameters: js('{"type":"object"}'), strict: false },
			ToolDefinition{ kind: .custom, name: 'grammar', format: CustomToolFormat{ kind: .grammar, syntax: .lark, definition: 'start: "x"' } },
		]
		prompt_cache_key:    'cache'
		reasoning:           ReasoningConfig{ effort: .high, summary: .detailed }
		store:               false
		service_tier:        .default_
		context_management:  [ContextManagement{ compact_threshold: 123 }]
	}
	encoded := request.to_json()
	root := js(encoded)
	fields := root.object() or { panic(err.msg()) }
	assert fields['stream'].text == 'true'
	assert fields['parallel_tool_calls'].text == 'false'
	assert fields['store'].text == 'false'
	assert fields['max_output_tokens'].as_u64() or { 0 } == u64(18446744073709551615)
	assert fields['tool_choice'].as_string() or { '' } == 'required'
	assert fields['service_tier'].as_string() or { '' } == 'default'
	items := fields['input'].array() or { panic(err.msg()) }
	assert items.len == 4
	assert items[0].text.contains('first') && items[1].text.contains('18446744073709551615')
	assert items[2].text.contains('last') && items[3].text == '{"type":"compaction_trigger"}'
	assert encoded.contains('"strict":false') && encoded.contains('"syntax":"lark"')
	assert encoded.contains('"summary":"detailed"') && encoded.contains('"compact_threshold":123')
	drop_owned(request)
	empty := Request{ model: 'empty' }
	assert empty.input.is_empty()
	assert empty.to_json() == '{"model":"empty","stream":false}'
	count := CountTokensRequest{ model: 'count' }
	assert count.to_json() == '{"input":[],"model":"count"}'
	compact := CompactRequest{ model: 'compact' }
	assert compact.to_json() == '{"input":[],"model":"compact"}'
}

fn check_count_arc(request &CountTokensRequest) {
	items := request.input.generated()
	assert (*items)[0].compaction.encrypted_content.strong_count() == 1
	assert request.to_json().contains('secret')
}

fn check_compact_arc(request &CompactRequest) {
	items := request.input.generated()
	assert (*items)[0].compaction.encrypted_content.strong_count() == 1
	assert request.to_json().contains('compact-secret')
}

fn test_consuming_conversions_and_real_arc_weak_lifetimes() {
	owner := shared_text('secret'.to_owned())
	weak := owner.downgrade()
	request := Request{ model: 'source', input: new_response_input([], [ResponseInputItem{ kind: .compaction, compaction: ResponseCompactionItem{ encrypted_content: owner } }]), tools: [ToolDefinition{ name: 'tool' }], prompt_cache_key: 'discarded', stream: true }
	count := request.into_count_tokens_request()
	check_count_arc(&count)
	drop_owned(count)
	assert weak.upgrade() == none
	drop_owned(weak)
	other := shared_text('compact-secret'.to_owned())
	other_weak := other.downgrade()
	request2 := Request{ model: 'source', input: new_response_input([], [ResponseInputItem{ kind: .compaction, compaction: ResponseCompactionItem{ encrypted_content: other } }]), tools: [ToolDefinition{ name: 'discarded' }], prompt_cache_key: 'retained', service_tier: .priority }
	compact := request2.into_compact_request()
	check_compact_arc(&compact)
	drop_owned(compact)
	assert other_weak.upgrade() == none
	drop_owned(other_weak)
	leading := shared_text('old-leading')
	leading_weak := leading.downgrade()
	first := new_response_input([], []).with_leading_item(ResponseInputItem{ kind: .compaction, compaction: ResponseCompactionItem{ encrypted_content: leading } })
	replaced := first.with_leading_item(input_item('{"type":"compaction_trigger"}'))
	assert leading_weak.upgrade() == none
	assert replaced.to_json() == '[{"type":"compaction_trigger"}]'
	drop_owned(replaced)
	drop_owned(leading_weak)
}

fn test_provider_compaction_ownership_formats_and_exact_numbers() {
	owner := 'provider-a'
	state := provider_compaction_state_from_items(owner.clone(), [
		js('{"type":"message"}'),
		js('{"type":"compaction_summary","n":18446744073709551615,"float":1.0,"exponent":1e0}'),
	]) or { panic(err.msg()) }
	assert state.payload.contains('18446744073709551615')
	assert state.payload.contains('1.0') && state.payload.contains('1e0')
	items := provider_compaction_items(&state, &owner) or { panic(err.msg()) }
	assert items.present && items.items.len == 2
	drop_owned(items)
	foreign := ProviderCompactionState{ provider_id: 'other', format: 'unknown', payload: 'not json' }
	ignored := provider_compaction_items(&foreign, &owner) or { panic(err.msg()) }
	assert !ignored.present
	drop_owned(ignored)
	for kind in ['compaction', 'compaction_summary', 'context_compaction'] {
		value := js('{"type":"${kind}"}')
		valid := provider_compaction_state_from_items('owner', [value]) or { panic(err.msg()) }
		drop_owned(valid)
	}
	reject_compaction([])
	reject_compaction([js('null'), js('{"type":3}'), js('{"type":"message"}')])
	bad_format := ProviderCompactionState{ provider_id: owner.clone(), format: 'future', payload: '[]' }
	mut rejected := false
	invalid := provider_compaction_items(&bad_format, &owner) or {
		rejected = true
		CompactionItems{}
	}
	assert rejected
	drop_owned(invalid)
	bad_payload := ProviderCompactionState{ provider_id: owner.clone(), format: compaction_state_format, payload: '{}' }
	mut malformed := false
	invalid2 := provider_compaction_items(&bad_payload, &owner) or {
		malformed = true
		CompactionItems{}
	}
	assert malformed
	drop_owned(invalid2)
}

fn test_serde_tagged_inputs_defaults_unknown_outputs_and_strict_numbers() {
	inputs := [
		'{"type":"message","role":"developer","content":[{"type":"input_image","image_url":"data:x"},{"type":"output_text","text":"answer"},{"type":"refusal","refusal":"no"}],"phase":"final"}',
		'{"type":"function_call","call_id":"c","name":"f","arguments":"{}"}',
		'{"type":"function_call_output","call_id":"c","output":[{"type":"input_text","text":"ok"}]}',
		'{"type":"custom_tool_call","id":"i","call_id":"c","name":"f","input":"x"}',
		'{"type":"custom_tool_call_output","call_id":"c","output":"ok"}',
		'{"type":"reasoning","summary":[{"type":"summary_text","text":"think"}],"content":[{"type":"unknown-part"}],"encrypted_content":"secret"}',
		'{"type":"compaction","id":"i","encrypted_content":"secret"}',
		'{"type":"compaction_trigger"}',
	]
	for text in inputs {
		item := input_item(text)
		encoded := item.to_json()
		parsed := input_item(encoded)
		assert parsed.kind == item.kind
		drop_owned(parsed)
		drop_owned(item)
	}
	reject_input('{"type":"message","role":"user","content":null}')
	reject_input('{"type":"message","role":"invalid","content":[]}')
	reject_input('{"type":"reasoning","summary":[{"type":"future"}]}')
	reject_input('{"type":"function_call","call_id":"c","name":"f","arguments":null}')
	reject_input('{"type":"future"}')
	defaults := summary_value('{"output":[{"type":"function_call"},{"type":"future"},{"type":"reasoning"}]}')
	assert defaults.output[0].function_call.arguments == ''
	assert defaults.output[1].kind == .unknown
	assert defaults.output[2].reasoning.summary.len == 0
	drop_owned(defaults)
	reject_summary('{"output":null}')
	reject_summary('{"output":[{"type":"function_call","arguments":null}]}')
	reject_summary('{"usage":{"input_tokens_details":null}}')
	reject_summary('{"usage":{"input_tokens":1.0}}')
	reject_summary('{"usage":{"output_tokens":-1}}')
	reject_summary('{"usage":{"total_tokens":18446744073709551616}}')
	usage := summary_value('{"usage":{"input_tokens":18446744073709551615,"input_tokens_details":{"cached_tokens":7}}}')
	assert usage.to_json().contains('"input_tokens":18446744073709551615')
	drop_owned(usage)
}

fn test_generic_error_precedence_and_consumed_sse_discriminator() {
	raw := js('{"code":"top","message":"","param":null,"error":{"code":"nested","type":"server_error","message":"nested message","param":{"n":9007199254740993}}}')
	payload := decode_generic_error_payload(&raw) or { panic(err.msg()) }
	failure := payload.into_response_error()
	assert failure.code or { '' } == 'top'
	assert failure.error_type or { '' } == 'server_error'
	assert failure.message == ''
	assert failure.to_json().contains('9007199254740993')
	drop_owned(failure)
	line := '{"type":"error","error":{"type":"invalid_request_error","message":"nested"}}'
	event := decode_stream_event(&line) or { panic(err.msg()) }
	assert event.kind == .generic_error
	assert event.generic_error.top_level.error_type == none
	assert_nested_error(&event.generic_error)
	drop_owned(event)
	empty_value := js('{}')
	empty := decode_generic_error_payload(&empty_value) or { panic(err.msg()) }
	empty_error := empty.into_response_error()
	assert empty_error.message == ''
	drop_owned(empty_error)
}

fn assert_nested_error(payload &GenericStreamErrorPayload) {
	// Exercise the source's Clone derive while leaving the event owner intact.
	copy := payload.clone()
	failure := copy.into_response_error()
	assert failure.error_type or { '' } == 'invalid_request_error'
	drop_owned(failure)
}

fn test_stream_event_variants_optional_indices_and_strict_required_fields() {
	samples := ['{"type":"response.created","response":{}}',
		'{"type":"response.in_progress","response":{}}',
		'{"type":"response.output_item.added","output_index":0,"item":{"type":"future"}}',
		'{"type":"response.output_item.done","output_index":0,"sequence_number":18446744073709551615,"item":{"type":"message"}}',
		'{"type":"response.content_part.added","item_id":"i","output_index":0,"content_index":1,"part":null}',
		'{"type":"response.content_part.done","item_id":"i","output_index":0,"content_index":1,"part":{}}',
		'{"type":"response.output_text.delta","item_id":"i","output_index":0,"delta":"d"}',
		'{"type":"response.output_text.done","item_id":"i","output_index":0,"text":"d"}',
		'{"type":"response.refusal.delta","item_id":"i","output_index":0,"content_index":1,"delta":"d"}',
		'{"type":"response.refusal.done","item_id":"i","output_index":0,"content_index":1,"refusal":"d"}',
		'{"type":"response.reasoning_summary_part.added","item_id":"i","output_index":0,"summary_index":2}',
		'{"type":"response.reasoning_summary_text.delta","item_id":"i","output_index":0,"summary_index":2,"delta":"d"}',
		'{"type":"response.reasoning_summary_text.done","item_id":"i","output_index":0,"text":"d"}',
		'{"type":"response.reasoning_text.delta","item_id":"i","output_index":0,"content_index":2,"delta":"d"}',
		'{"type":"response.reasoning_text.done","item_id":"i","output_index":0,"content_index":2,"text":"d"}',
		'{"type":"response.reasoning_summary_part.done","item_id":"i","output_index":0,"summary_index":2}',
		'{"type":"response.reasoning.delta","delta":"d"}', '{"type":"response.reasoning.done"}',
		'{"type":"response.function_call_arguments.delta","item_id":"i","output_index":0,"delta":"d"}',
		'{"type":"response.function_call_arguments.done","item_id":"i","output_index":0,"arguments":"d"}',
		'{"type":"response.custom_tool_call_input.delta","item_id":"i","output_index":0,"delta":"d"}',
		'{"type":"response.custom_tool_call_input.done","item_id":"i","output_index":0,"input":"d"}',
		'{"type":"response.completed","response":{}}', '{"type":"response.incomplete","response":{}}',
		'{"type":"response.failed","response":{}}',
		'{"type":"response.error","error":{"message":"failure"}}',
		'{"type":"error","message":"failure"}', '{"type":"future.extension","output_index":false}']
	for i, text in samples {
		event := decode_stream_event(&text) or { panic(err.msg()) }
		assert int(event.kind) == i
		drop_owned(event)
	}
	for text in ['{}', '{"type":5}',
		'{"type":"response.output_text.delta","item_id":"i","output_index":1e0,"delta":"d"}',
		'{"type":"response.output_item.done","output_index":-1,"item":{"type":"message"}}',
		'{"type":"response.output_item.done","output_index":0,"sequence_number":18446744073709551616,"item":{"type":"message"}}',
		'{"type":"response.content_part.done","item_id":"i","output_index":0,"content_index":0}',
		'{"type":"response.refusal.done","item_id":"i","output_index":0,"refusal":"d"}'] {
		reject_event(text)
	}
}

fn check_synthesis(events &[]StreamEvent) {
	assert events.len == 26
	assert events[0].kind == .created && events[1].kind == .in_progress
	assert events[3].kind == .output_text_delta && events[3].delta == 'A'
	assert events[4].kind == .output_text_delta && events[4].delta == 'B'
	assert events[9].kind == .function_call_arguments_done
	assert events[14].kind == .custom_tool_call_input_done
	assert events[17].summary_index == 0 && events[18].summary_index == 2
	assert events[19].content_index or { u64(99) } == 1
	assert events[21].item.kind == .compaction && events[22].item.kind == .compaction
	assert events[23].item.kind == .unknown && events[24].item.kind == .unknown
	assert events[25].kind == .incomplete
}

fn test_nonstreaming_synthesis_order_and_shared_compaction_clones() {
	summary := summary_value('{"status":"incomplete","output":[{"type":"message","id":"m","content":[{"text":"A"},{"text":7},{"text":"B"}]},{"type":"message","content":[{"text":"ignored"}]},{"type":"function_call","id":"f","arguments":"{}"},{"type":"function_call"},{"type":"custom_tool_call","id":"c","input":"raw"},{"type":"reasoning","id":"r","summary":[{"type":"summary_text","text":"S0"},{"type":"future"},{"type":"summary_text","text":"S2"}],"content":[{"type":"future"},{"type":"reasoning_text","text":"C1"}]},{"type":"compaction","encrypted_content":"secret"},{"type":"future"}]}')
	weak := summary.output[6].compaction.encrypted_content.downgrade()
	events := synthesize_events(summary)
	check_synthesis(&events)
	if owner := weak.upgrade() {
		assert owner.strong_count() == 6
		drop_owned(owner)
	} else {
		assert false
	}
	drop_owned(events)
	assert weak.upgrade() == none
	drop_owned(weak)
	for status in ['failed', 'completed', 'unknown'] {
		value := summary_value('{"status":"${status}"}')
		items := synthesize_events(value)
		assert items.len == 3
		assert items[2].kind == if status == 'failed' {
			StreamEventKind.failed
		} else {
			StreamEventKind.completed
		}
		drop_owned(items)
	}
}

__global (
	fixture_next          int
	fixture_created       [256]int
	fixture_dropped       [256]int
	fixture_kind          [256]int
	fixture_requests      []HttpRequest
	fixture_logs          []string
	fixture_lines         []string
	fixture_line_index    int
	fixture_body          string
	fixture_status        int
	fixture_send_pending  int
	fixture_body_pending  int
	fixture_builder_error bool
	fixture_start_error   bool
	fixture_send_error    bool
	fixture_body_error    bool
	fixture_no_host       bool
)

fn native_release(id u64) {
	index := int(id)
	assert fixture_created[index] == 1
	fixture_dropped[index]++
	assert fixture_dropped[index] == 1
}

fn native(kind int) Resource {
	fixture_next++
	assert fixture_next < 256
	fixture_created[fixture_next] = 1
	fixture_kind[fixture_next] = kind
	return Resource{ id: u64(fixture_next), release: native_release }
}

fn assert_alive(resource &Resource, kind int) {
	assert resource.id > 0
	assert fixture_kind[int(resource.id)] == kind
	assert fixture_dropped[int(resource.id)] == 0
}

struct FixtureError implements Owned, Drop {
mut:
	message  StringCell
	resource Resource
}

fn (failure &FixtureError) msg() string { return failure.message.text.clone() }

fn (_ &FixtureError) code() int { return 0 }

@[markused]
fn (mut failure FixtureError) drop() {
	failure.resource.drop()
	release_string(mut failure.message)
}

fn native_error(message string) IError {
	return FixtureError{ message: StringCell{ text: message }, resource: native(4) }
}

fn assert_error_causes_retained() {
	mut count := 0
	for i in 1 .. fixture_next + 1 {
		if fixture_kind[i] == 4 {
			assert fixture_dropped[i] == 0
			count++
		}
	}
	assert count == 1
}

fn transport_validate(request &HttpRequest) !UriInfo {
	if fixture_builder_error { return native_error('invalid HTTP request') }
	assert request.method == 'POST'
	if fixture_no_host { return UriInfo{} }
	return UriInfo{ host: 'api.example' }
}

fn transport_start(client &Resource, request HttpRequest) !Resource {
	assert_alive(client, 1)
	if fixture_start_error {
		drop_owned(request)
		return native_error('start failed')
	}
	fixture_requests << request
	return native(2)
}

fn transport_send(future &Resource) !SendPoll {
	assert_alive(future, 2)
	if fixture_send_error { return native_error('send failed') }
	if fixture_send_pending > 0 {
		fixture_send_pending--
		return SendPoll{ pending: true }
	}
	return SendPoll{ responses: [HttpResponse{ status: fixture_status, headers: [Header{ name: 'retry-after', value: '12' }], bodies: [native(3)] }] }
}

fn transport_body(body &Resource) !BodyPoll {
	assert_alive(body, 3)
	if fixture_body_error { return native_error('body failed') }
	if fixture_body_pending > 0 {
		fixture_body_pending--
		return BodyPoll{ pending: true }
	}
	return BodyPoll{ text: fixture_body.clone() }
}

fn transport_line(body &Resource) !LinePoll {
	assert_alive(body, 3)
	if fixture_line_index >= fixture_lines.len { return LinePoll{ end: true } }
	line := fixture_lines[fixture_line_index].clone()
	fixture_line_index++
	if line == '<read-error>' { return native_error('line failed') }
	if line == '<pending>' { return LinePoll{ pending: true } }
	return LinePoll{ text: line }
}

fn transport_log(text &string) { fixture_logs << text.clone() }

fn new_fixture_client() HttpClient {
	return HttpClient{ resource: native(1), host: Host{ validate: transport_validate, start_send: transport_start, poll_send: transport_send, poll_body: transport_body, poll_line: transport_line, log_error: transport_log } }
}

fn reset_native() {
	for i in 1 .. fixture_next + 1 {
		assert fixture_created[i] == fixture_dropped[i]
	}
	fixture_next = 0
	fixture_created = [256]int{}
	fixture_dropped = [256]int{}
	fixture_kind = [256]int{}
	for fixture_requests.len > 0 { drop_owned(fixture_requests.pop()) }
	for fixture_logs.len > 0 { drop_owned(fixture_logs.pop()) }
	for fixture_lines.len > 0 { drop_owned(fixture_lines.pop()) }
	fixture_line_index = 0
	fixture_body = '{}'
	fixture_status = 200
	fixture_send_pending = 0
	fixture_body_pending = 0
	fixture_builder_error = false
	fixture_start_error = false
	fixture_send_error = false
	fixture_body_error = false
	fixture_no_host = false
}

fn assert_native_released() {
	for i in 1 .. fixture_next + 1 {
		assert fixture_created[i] == 1
		assert fixture_dropped[i] == 1, 'native resource ${i} kind ${fixture_kind[i]} was retained'
	}
	for fixture_requests.len > 0 { drop_owned(fixture_requests.pop()) }
	for fixture_logs.len > 0 { drop_owned(fixture_logs.pop()) }
	for fixture_lines.len > 0 { drop_owned(fixture_lines.pop()) }
}

fn retained_input_request(text SharedText, streaming bool) Request {
	return Request{ model: 'model', stream: streaming, input: new_response_input([], [ResponseInputItem{ kind: .compaction, compaction: ResponseCompactionItem{ encrypted_content: text } }]) }
}

fn request_weak(request &Request) arc.Weak[openairesponses.TextData] {
	return request.input.generated_items[0].compaction.encrypted_content.downgrade()
}

fn test_count_and_compact_http_requests_headers_pending_states_and_cleanup() {
	reset_native()
	fixture_body = '{"input_tokens":18446744073709551615}'
	fixture_send_pending = 1
	fixture_body_pending = 1
	client := new_fixture_client()
	provider := 'Provider'
	url := 'https://api.example/v1'
	key := ' \n\u0085\u00a0\u1680\u2000secret-key\u2028\u2029\u202f\u205f\u3000 \t '
	headers := [Header{ name: 'X-Test', value: 'extra' }]
	mut task := count_input_tokens(&client, &provider, &url, &key, CountTokensRequest{ model: 'model' }, &headers)
	assert fixture_requests.len == 0
	first := task.poll()
	assert first.pending
	drop_owned(first)
	assert fixture_requests.len == 1
	assert fixture_requests[0].url == 'https://api.example/v1/responses/input_tokens'
	assert fixture_requests[0].headers[1].value == 'Bearer secret-key'
	assert fixture_requests[0].headers[2].name == 'X-Test'
	second := task.poll()
	assert second.pending
	drop_owned(second)
	result := task.poll()
	assert result.done && result.errors.len == 0
	assert result.outputs[0].tokens == u64(18446744073709551615)
	drop_owned(result)
	drop_owned(task)
	drop_owned(client)
	assert_native_released()
	reset_native()
	fixture_body = '{"output":[{"type":"compaction","encrypted_content":"opaque"}]}'
	client2 := new_fixture_client()
	mut compact := compact_response(&client2, &provider, &url, &key, CompactRequest{ model: 'model' }, &headers)
	mut compact_result := compact.poll()
	assert compact_result.done && compact_result.errors.len == 0
	assert fixture_requests[0].url.ends_with('/responses/compact')
	assert compact_result.outputs[0].compacted.created_at == 0
	assert compact_result.outputs[0].compacted.output.len == 1
	drop_owned(compact_result)
	drop_owned(compact)
	drop_owned(client2)
	assert_native_released()
}

fn test_http_failure_categories_headers_and_host_fallback() {
	for mode in 0 .. 5 {
		reset_native()
		fixture_builder_error = mode == 0
		fixture_start_error = mode == 1
		fixture_send_error = mode == 2
		fixture_body_error = mode == 3
		fixture_status = if mode == 4 { 429 } else { 200 }
		fixture_body = 'rate limited'
		fixture_no_host = mode == 2
		client := new_fixture_client()
		provider := 'Provider'
		url := 'opaque-api-base'
		key := 'key'
		headers := []Header{}
		mut task := count_input_tokens(&client, &provider, &url, &key, CountTokensRequest{ model: 'model' }, &headers)
		result := task.poll()
		assert result.done && result.errors.len == 1
		expected := if mode in [1, 2] {
			RequestErrorKind.http_send
		} else if mode == 4 {
			RequestErrorKind.http_response_error
		} else {
			RequestErrorKind.other
		}
		assert result.errors[0].kind == expected
		if mode < 4 { assert_error_causes_retained() }
		if mode == 2 {
			assert result.errors[0].host == 'opaque-api-base'
		}
		if mode == 4 {
			assert result.errors[0].status_code == 429
			assert result.errors[0].body == 'rate limited'
			assert result.errors[0].headers[0].value == '12'
		}
		drop_owned(result)
		drop_owned(task)
		drop_owned(client)
		assert_native_released()
	}
}

fn test_cancellation_drops_unpolled_send_and_read_captures() {
	for stage in 0 .. 3 {
		reset_native()
		fixture_send_pending = if stage == 1 { 10 } else { 0 }
		fixture_body_pending = 10
		client := new_fixture_client()
		provider := 'Provider'
		url := 'https://api.example'
		key := 'key'
		headers := []Header{}
		request := retained_input_request(shared_text('captured'), false)
		weak := request_weak(&request)
		mut task := stream_response(&client, &provider, &url, &key, request, &headers)
		if owner := weak.upgrade() {
			assert owner.strong_count() == 2
			drop_owned(owner)
		} else {
			assert false
		}
		if stage > 0 {
			result := task.poll()
			assert result.pending
			drop_owned(result)
		}
		assert fixture_requests.len == if stage == 0 { 0 } else { 1 }
		drop_owned(task)
		assert weak.upgrade() == none
		drop_owned(weak)
		drop_owned(client)
		assert_native_released()
	}
}

fn take_stream(mut poll TaskPoll) ResponseStream {
	assert poll.done && poll.errors.len == 0 && poll.outputs.len == 1
	mut output := poll.outputs.pop()
	return output.streams.pop()
}

fn test_stream_line_filters_error_recovery_owned_provider_and_body_lifetime() {
	reset_native()
	fixture_lines = [': comment', 'event: ignored', 'data:', 'data: [DONE]', 'data:[DONE]extra',
		'data: {"type":"response.output_text.delta","item_id":"m","output_index":0,"delta":"A"}',
		'<read-error>', '<pending>', 'data:{"type":"future.extension"}']
	client := new_fixture_client()
	provider := 'Provider'
	url := 'https://api.example'
	key := 'key'
	headers := []Header{}
	request := retained_input_request(shared_text('request-capture'), true)
	weak := request_weak(&request)
	mut task := stream_response(&client, &provider, &url, &key, request, &headers)
	mut ready := task.poll()
	mut stream := take_stream(mut ready)
	drop_owned(ready)
	assert weak.upgrade() == none
	drop_owned(weak)
	drop_owned(task)
	drop_owned(client)
	assert fixture_dropped[3] == 0
	bad := stream.next()
	assert bad.errors.len == 1 && bad.errors[0].kind == .deserialize_response
	assert bad.errors[0].provider == 'Provider'
	assert fixture_logs.len == 1 && fixture_logs[0].contains('[DONE]extra')
	drop_owned(bad)
	text := stream.next()
	assert text.events.len == 1 && text.events[0].delta == 'A'
	drop_owned(text)
	read_error := stream.next()
	assert read_error.errors.len == 1 && read_error.errors[0].kind == .read_response
	assert_error_causes_retained()
	drop_owned(read_error)
	pending := stream.next()
	assert pending.pending
	drop_owned(pending)
	unknown := stream.next()
	assert unknown.events.len == 1 && unknown.events[0].kind == .unknown
	drop_owned(unknown)
	end := stream.next()
	assert end.end
	drop_owned(end)
	drop_owned(stream)
	assert_native_released()
}

fn test_nonstreaming_response_completion_errors_and_abandoned_stream_cleanup() {
	for mode in 0 .. 3 {
		reset_native()
		fixture_body = if mode == 0 {
			'{"status":"failed","output":[]}'
		} else if mode == 1 {
			'malformed'
		} else {
			'{"input_tokens":1.0}'
		}
		client := new_fixture_client()
		provider := 'Provider'
		url := 'https://api.example'
		key := 'key'
		headers := []Header{}
		if mode == 2 {
			mut task := count_input_tokens(&client, &provider, &url, &key, CountTokensRequest{ model: 'm' }, &headers)
			result := task.poll()
			assert result.errors.len == 1 && result.errors[0].kind == .other
			assert fixture_logs.len == 0
			drop_owned(result)
			drop_owned(task)
		} else {
			mut task := stream_response(&client, &provider, &url, &key, Request{ model: 'm' }, &headers)
			mut result := task.poll()
			if mode == 0 {
				mut stream := take_stream(mut result)
				assert fixture_dropped[3] == 1
				first := stream.next()
				assert first.events[0].kind == .created
				drop_owned(first)
				second := stream.next()
				assert second.events[0].kind == .in_progress
				drop_owned(second)
				third := stream.next()
				assert third.events[0].kind == .failed
				drop_owned(third)
				drop_owned(stream)
			} else {
				assert result.errors.len == 1 && result.errors[0].kind == .other
				assert fixture_logs.len == 1
			}
			drop_owned(result)
			drop_owned(task)
		}
		drop_owned(client)
		assert_native_released()
	}
	reset_native()
	client := new_fixture_client()
	provider := 'Provider'
	url := 'https://api.example'
	key := 'key'
	headers := []Header{}
	mut task := stream_response(&client, &provider, &url, &key, Request{ model: 'm', stream: true }, &headers)
	mut result := task.poll()
	stream := take_stream(mut result)
	drop_owned(result)
	drop_owned(task)
	drop_owned(client)
	assert fixture_dropped[3] == 0
	drop_owned(stream)
	assert_native_released()
}
