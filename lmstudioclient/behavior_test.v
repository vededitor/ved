// vtest vflags: -ownership -gc none
module lmstudioclient

import sync.arc

struct InputLine { line string failure string }
__global (
	lm_requests = []HttpRequest{}
	lm_lines = []InputLine{}
	lm_body = []u8{}
	lm_read_error = ''
	lm_status = u16(200)
	lm_status_text = ''
	lm_line_reads = 0
	lm_body_reads = 0
	lm_releases = []u64{}
	lm_build_error = false
	lm_send_error = false
)
fn release_fixture(id u64) { lm_releases << id }
fn read_line_fixture(_ &NativeLease) !LineRead {
	lm_line_reads++
	if lm_lines.len == 0 { return LineRead{end: true} }
	line := lm_lines.pop_left()
	if line.failure.len > 0 { return error(line.failure) }
	return LineRead{line: line.line.clone()}
}
fn read_body_fixture(_ &NativeLease) ![]u8 {
	lm_body_reads++
	if lm_read_error.len > 0 { return error(lm_read_error.clone()) }
	return lm_body.clone()
}
fn build_fixture(_ &NativeLease, request HttpRequest) !HttpRequest {
	if lm_build_error { return error('build failed') }
	return request
}
fn send_fixture(_ &NativeLease, request HttpRequest) !HttpResponse {
	lm_requests << request
	if lm_send_error { return error('send failed') }
	return response(lm_status, lm_status_text.clone(), Body{owner: arc.new(NativeLease{id: 2, release: release_fixture}), read_line: read_line_fixture, read_all: read_body_fixture})
}
fn fixture_client() HttpClient {
	return HttpClient{owner: arc.new(NativeLease{id: 1, release: release_fixture}), build: build_fixture, send: send_fixture}
}
fn reset_fixture() {
	lm_requests.clear()
	lm_lines.clear()
	lm_body.clear()
	lm_read_error = ''
	lm_status = 200
	lm_status_text = ''
	lm_line_reads = 0
	lm_body_reads = 0
	lm_releases.clear()
	lm_build_error = false
	lm_send_error = false
}

fn test_model_defaults_borrowed_accessors_and_capabilities() {
	name := 'local-model'.to_owned()
	model := new_model(&name, none, none, true, false)
	assert *model.id() == name && *model.display_name() == name
	assert model.max_token_count() == 2048 && model.supports_tool_calls()
	empty := ''.to_owned()
	labelled := new_model(&name, &empty, u64(8192), false, true)
	assert *labelled.display_name() == '' && labelled.supports_images
	cloned := labelled.clone()
	assert *cloned.id() == name && *cloned.display_name() == ''
	encoded := labelled.to_json()
	decoded := decode_model(&encoded) or { panic(err) }
	assert *decoded.display_name() == '' && decoded.max_tokens == 8192
	capabilities := Capabilities{values: ['tool_use', 'vision', 'future']}
	assert capabilities.supports_tool_calls() && capabilities.supports_images()
	assert !Capabilities{values: ['tools', 'Vision']}.supports_images()
}

fn test_content_normalization_owned_parts_and_wire_roundtrip() {
	mut content := empty_message_content()
	content.push_part(MessagePart{text: 'first'.to_owned()})
	assert content.is_plain && content.to_json() == '"first"'
	content.push_part(MessagePart{kind: .image, image_url: ImageUrl{url: 'data:image/png;base64,x'.to_owned()}})
	assert !content.is_plain && content.parts.len == 2
	assert content.parts[1].to_json() == '{"type":"image_url","image_url":{"url":"data:image/png;base64,x"}}'
	content.push_part(MessagePart{text: 'third'.to_owned()})
	assert content.parts.len == 3
	mut image_first := empty_message_content()
	image_first.push_part(MessagePart{kind: .image, image_url: ImageUrl{url: 'uri', detail: 'high'}})
	assert !image_first.is_plain
	assert content_from_parts([MessagePart{text: 'one'}]).is_plain
	assert !content_from_parts([]MessagePart{}).is_plain
	wire := '[{"type":"text","text":"one"}]'
	decoded := decode_message_content(&wire) or { panic(err) }
	assert !decoded.is_plain && decoded.to_json() == wire
	part_wire := '{"type":"image_url","image_url":{"url":"uri","detail":"high"}}'
	assert (decode_message_part(&part_wire) or { panic(err) }).to_json() == part_wire
}

fn test_request_roles_tool_choice_and_conditional_serialization() {
	minimal := ChatCompletionRequest{model: 'm', messages: [ChatMessage{role: .user, content: plain_content('hello')}], stream: true}
	assert minimal.to_json() == '{"model":"m","messages":[{"role":"user","content":"hello"}],"stream":true}'
	assistant := ChatMessage{role: .assistant}
	assert assistant.to_json() == '{"role":"assistant","content":null}'
	definition := ToolDefinition{function: FunctionDefinition{name: 'lookup'}}
	assert definition.to_json() == '{"type":"function","function":{"name":"lookup","description":null,"parameters":null}}'
	other := ToolChoice{kind: .other, definition: definition.clone()}
	assert other.to_json() == definition.to_json()
	for choice in ['"auto"', '"required"', '"none"', definition.to_json()] {
		assert (decode_tool_choice(&choice) or { panic(err) }).to_json() == choice
	}
	tool := ChatMessage{role: .tool, content: plain_content('result'), tool_call_id: 'call-1'}
	tool_wire := tool.to_json()
	assert (decode_chat_message(&tool_wire) or { panic(err) }).to_json() == tool_wire
	request := ChatCompletionRequest{model: 'm', stream_options: StreamOptions{include_usage: true}, max_tokens: i32(99), stop: ['END'], temperature: f32(0.5), tools: [definition.clone()], tool_choice: ToolChoice{kind: .required}}
	encoded := request.to_json()
	assert encoded.contains('"stream_options":{"include_usage":true}')
	assert encoded.contains('"max_tokens":99') && encoded.contains('"stop":["END"]')
	assert encoded.contains('"temperature":0.5') && encoded.contains('"tool_choice":"required"')
	call_wire := '{"role":"assistant","content":null,"tool_calls":[{"id":"a","type":"function","function":{"name":"f","arguments":"{}"}}]}'
	decoded_call := decode_chat_message(&call_wire) or { panic(err) }
	encoded_call := decoded_call.to_json()
	assert encoded_call == call_wire
	mut failures := 0
	for invalid in ['{"role":"user"}', '{"role":"unknown","content":"x"}', '{"role":"assistant","tool_calls":null}'] {
		if message := decode_chat_message(&invalid) { panic('unexpected message ${message.to_json()}') } else { failures++ }
	}
	assert failures == 3
}

fn stream_without_client() EventStream {
	client := fixture_client()
	url := 'http://localhost:1234/api/v0/'.to_owned()
	key := 'secret'.to_owned()
	headers := [Header{name: 'X-Custom', value: 'owned'.to_owned()}]
	return stream_chat_completion(&client, &url, &key, ChatCompletionRequest{model: 'local'.to_owned(), stream: true}, &headers) or { panic(err) }
}
fn consume_stream_scope() {
	mut stream := stream_without_client()
	assert lm_releases == [u64(1)]
	assert lm_line_reads == 0
	first := stream.next() or { panic(err) }
	event := first.event or { panic('missing event') }
	assert event.choices.len == 1
	assert lm_line_reads == 4
	mut failures := 0
	if item := stream.next() { panic('expected API error, got ${item.end}') } else { assert err.msg() == 'denied'; failures++ }
	if item := stream.next() { panic('expected JSON error, got ${item.end}') } else { failures++ }
	if item := stream.next() { panic('expected reader error, got ${item.end}') } else { assert err.msg() == 'reader failed'; failures++ }
	assert failures == 3
	usage := (stream.next() or { panic(err) }).event or { panic('usage event') }
	assert (usage.usage or { panic('usage') }).prompt_tokens == ?u64(3)
	assert (stream.next() or { panic(err) }).end
}
fn test_lazy_sse_filtering_error_events_and_body_ownership() {
	reset_fixture()
	lm_lines << [InputLine{line: ': comment\n'}, InputLine{line: 'data:{"choices":[]}\n'}, InputLine{line: 'data: [DONE]\n'}, InputLine{line: 'data: {"choices":[{"delta":{"content":"hello"}}]}\r\n'}, InputLine{line: 'data: {"error":{"message":"denied"}}\n'}, InputLine{line: 'data: invalid JSON\n'}, InputLine{failure: 'reader failed'}, InputLine{line: 'data: {"usage":{"prompt_tokens":3}}\n'}]
	consume_stream_scope()
	assert lm_releases == [u64(1), 2]
	assert lm_requests[0].url == 'http://localhost:1234/api/v0//chat/completions'
	assert lm_requests[0].headers == [Header{name: 'Content-Type', value: 'application/json'}, Header{name: 'Authorization', value: 'Bearer secret'}, Header{name: 'X-Custom', value: 'owned'}]
	assert lm_body_reads == 0
}

fn test_models_enum_parsing_defaults_headers_and_ignored_timeout() {
	reset_fixture()
	lm_body = '{"data":[{"id":"m","object":"model","type":"vlm","publisher":"local","compatibility_type":"gguf","state":"not-loaded","max_context_length":8192,"capabilities":["vision","tool_use"]},{"id":"e","object":"model","type":"embeddings","publisher":"local","compatibility_type":"mlx","state":"loading"}]}'.bytes()
	client := fixture_client()
	url := 'http://localhost:1234/api/v0'
	headers := []Header{}
	models := get_models(&client, &url, none, u64(1), &headers) or { panic(err) }
	assert models.len == 2 && models[0].model_type == .vlm && models[0].state == .not_loaded
	assert models[0].capabilities.supports_images() && models[0].capabilities.supports_tool_calls()
	assert models[0].max_context_length == ?u64(8192)
	assert models[1].capabilities.values.len == 0 && models[1].arch == none
	assert lm_body_reads == 1
	assert lm_requests[0].method == 'GET' && lm_requests[0].url.ends_with('/models')
	assert lm_requests[0].headers == [Header{name: 'Accept', value: 'application/json'}]
	mut failures := 0
	for invalid in ['{}', '{"data":[{}]}', '{"data":[{"id":"m","object":"m","type":"invalid","publisher":"p","compatibility_type":"mlx","state":"loaded"}]}'] {
		if unexpected := decode_models(&invalid) { panic('unexpected models ${unexpected.data.len}') } else { failures++ }
	}
	assert failures == 3
}

fn test_http_build_send_status_read_and_parse_error_ordering() {
	reset_fixture()
	client := fixture_client()
	url := 'http://localhost:1234/api/v0'
	headers := []Header{}
	mut failures := 0
	lm_build_error = true
	if models := get_models(&client, &url, none, none, &headers) { panic('unexpected models ${models.len}') } else { assert err.msg() == 'build failed'; failures++ }
	assert lm_requests.len == 0
	lm_build_error = false
	lm_send_error = true
	if models := get_models(&client, &url, none, none, &headers) { panic('unexpected models ${models.len}') } else { assert err.msg() == 'send failed'; failures++ }
	lm_send_error = false
	lm_status = 403
	lm_status_text = '403 Forbidden'
	lm_body = 'denied'.bytes()
	if stream := stream_chat_completion(&client, &url, none, ChatCompletionRequest{}, &headers) { panic('unexpected stream ${stream.body.owner.strong_count()}') } else { assert err.msg() == 'Failed to connect to LM Studio API: 403 Forbidden denied'; failures++ }
	if models := get_models(&client, &url, none, none, &headers) { panic('unexpected models ${models.len}') } else { assert err.msg() == 'Failed to connect to LM Studio API: 403 Forbidden denied'; failures++ }
	lm_read_error = 'body failed'
	if models := get_models(&client, &url, none, none, &headers) { panic('unexpected models ${models.len}') } else { assert err.msg() == 'body failed'; failures++ }
	lm_read_error = ''
	lm_status = 200
	lm_body = 'bad JSON'.bytes()
	if models := get_models(&client, &url, none, none, &headers) { panic('unexpected models ${models.len}') } else { assert err.msg().starts_with('Unable to parse LM Studio models response:'); failures++ }
	assert failures == 6
}
