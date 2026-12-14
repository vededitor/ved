// SPDX-License-Identifier: GPL-3.0-or-later
module mistralclient
import sync.arc

struct Counter { mut: closed int requests []HttpRequest }
struct CounterCell { mut: data shared Counter }
struct InputLine implements IClone { value ?string error_message ?string }
struct TestBody { mut: counter arc.Arc[CounterCell] lines []InputLine position int closed bool full_text string read_error bool }
fn (mut body TestBody) next_line() !ReadLine {
	if body.position == body.lines.len { return ReadLine{} }
	line := &body.lines[body.position]
	body.position++
	if message := line.error_message { return error(message) }
	return ReadLine{line: if value := line.value { value.clone() } else { none }}
}
fn (mut body TestBody) read_to_string() !string { if body.read_error { return error('body read failed') }; return body.full_text.clone() }
fn (mut body TestBody) close() {
	if body.closed { return }; body.closed = true
	cell := body.counter.get(); lock cell.data { cell.data.closed++ }
	body.counter.drop()
	drop_owned(body.lines)
	drop_owned(body.full_text)
}
struct TestClient { counter arc.Arc[CounterCell] lines []InputLine status int = 200 body string read_error bool }
fn (client &TestClient) send(request HttpRequest) !HttpResponse {
	cell := client.counter.get(); lock cell.data { cell.data.requests << request }
	return HttpResponse{status: client.status, body: new_body(TestBody{counter: client.counter.clone(), lines: client.lines.clone(), full_text: client.body.clone(), read_error: client.read_error})}
}
fn simple_request() Request { return Request{model: 'codestral-latest', messages: [RequestMessage{role: .user, content: MessageContent{text: 'hello'}}], stream: true} }
fn test_roles_models_and_custom_defaults() {
	for name in ['user', 'assistant', 'system', 'tool'] { role := role_from_string(name.clone()) or { panic(err) }; assert role_to_string(role) == name }
	if _ := role_from_string('invalid') { assert false } else { assert err.msg() == "invalid role 'invalid'" }
	models := all_models()
	assert models.len == 9
	for model in models {
		if model.kind == .custom { continue }
		id := model.id(); parsed := from_id(&id) or { panic(err) }
		assert parsed.kind == model.kind
		assert model.supports_tools()
		assert model.max_token_count() == match model.kind { .codestral_latest { u64(128000) } .zai_glm_latest { u64(1048576) } else { u64(256000) } }
	}
	assert default_fast().kind == .mistral_small_latest
	assert !Model{kind: .zai_glm_latest}.supports_disabling_thinking()
	assert !Model{}.supports_images()
	custom := Model{kind: .custom, name: 'custom', max_tokens: 23}
	assert custom.display_name() == 'custom'
	assert !custom.supports_tools() && !custom.supports_images() && !custom.supports_thinking()
	assert custom.max_output_tokens() == none
	encoded := encode_model(&custom); assert encoded.contains('"display_name":null'); decoded := decode_model(&encoded) or { panic(err) }
	assert decoded.max_token_count() == 23 && decoded.name == 'custom'
}
fn test_content_transition_and_request_wire_roundtrip() {
	mut content := empty()
	content.push_part(MessagePart{text: 'hello'}); content.push_part(MessagePart{text: ' world'})
	assert content.kind == .plain && content.text == 'hello world'
	content.push_part(MessagePart{kind: .image_url, image_url: 'data:image/example'})
	content.push_part(MessagePart{kind: .thinking, thinking: [ThinkingPart{text: 'reason'}]})
	assert content.kind == .multipart && content.parts.len == 3
	assert content.parts[0].text == 'hello world'
	request := Request{model: 'model', messages: [RequestMessage{role: .user, content: content}, RequestMessage{role: .assistant, tool_calls: [ToolCall{id: 'call', content: ToolCallContent{function: FunctionContent{name: 'tool', arguments: '{}'}}}]}, RequestMessage{role: .tool, tool_content: 'result', tool_call_id: 'call'}], stream: true, stream_options: StreamOptions{stream_tool_calls: false}, max_tokens: 12, response_format: ResponseFormat{kind: .json_object}, tool_choice: ToolChoice{kind: .required}, parallel_tool_calls: false, reasoning_effort: .high}
	encoded := encode_request(&request) or { panic(err) }
	assert encoded.contains('"response_format":"json_object"')
	assert encoded.contains('"stream_tool_calls":false') && !encoded.contains('"tools"')
	decoded := decode_request(&encoded) or { panic(err) }
	assert decoded.messages.len == 3
	first_content := decoded.messages[0].content or { panic('content') }
	assert first_content.parts.len == 3
	assert decoded.messages[1].tool_calls[0].content.function.name == 'tool'
	assert decoded.messages[2].tool_call_id == 'call'
	assert decoded.reasoning_effort or { ReasoningEffort.none } == .high
}
fn test_function_tool_choice_and_empty_content_transition() {
	mut content := empty(); content.push_part(MessagePart{kind: .image_url, image_url: 'image'})
	assert content.parts.len == 1
	request := Request{model: 'model', messages: [], stream: false, tools: [ToolDefinition{function: FunctionDefinition{name: 'fn'}}], tool_choice: ToolChoice{kind: .function, function: ToolDefinition{function: FunctionDefinition{name: 'fn'}}}}
	encoded := encode_request(&request) or { panic(err) }
	assert encoded.contains('"description":null') && encoded.contains('"parameters":null')
	decoded := decode_request(&encoded) or { panic(err) }
	assert decoded.tools[0].function.name == 'fn'
	choice := decoded.tool_choice or { panic('choice') }; assert choice.kind == .function
}
fn test_response_parsing_and_required_fields() {
	text := '{"id":"r","created":1,"model":"m","choices":[{"index":0,"delta":{"role":"assistant","content":[{"type":"text","text":"hi"},{"type":"thinking","thinking":[{"type":"text","text":"reason"}]}],"tool_calls":[{"index":0,"function":{"arguments":"{}"}}]},"finish_reason":null}],"usage":{"prompt_tokens":2,"completion_tokens":3,"total_tokens":5}}'
	response := decode_response(&text) or { panic(err) }; assert response.object == ''
	encoded := encode_response(&response)
	assert encoded.contains('"id":null') && encoded.contains('"name":null')
	delta := &response.choices[0].delta
	assert delta.role or { Role.user } == .assistant
	content := delta.content or { panic('content') }; assert content.parts.len == 2
	usage := response.usage or { panic('usage') }; assert usage.total_tokens == 5
	decoded := decode_response(&encoded) or { panic(err) }; assert decoded.id == 'r'
	invalid := '{"created":1,"model":"m","choices":[]}'
	if _ := decode_response(&invalid) { assert false }
}
fn consume_stream(client &HttpClient) {
	url := mistral_api_url; key := '  key　\n'; headers := [Header{name: 'X-Custom', value: 'custom'}]
	mut stream := stream_completion(client, &url, &key, simple_request(), 'affinity', &headers) or { panic(err) }
	first := stream.next() or { panic(err) }; first_response := first.response or { panic('response') }; assert first_response.id == 'one'
	if _ := stream.next() { assert false } else { assert err.msg().len > 0 }
	if _ := stream.next() { assert false } else { assert err.msg() == 'line read error' }
	after_done := stream.next() or { panic(err) }; after_response := after_done.response or { panic('after DONE') }; assert after_response.id == 'two'
	end := stream.next() or { panic(err) }; assert end.response == none
}
fn test_stream_headers_filtering_errors_and_final_body_release() {
	counter := arc.new(CounterCell{})
	client := HttpClient(TestClient{counter: counter.clone(), lines: [InputLine{value: ': comment'}, InputLine{value: 'data:{"ignored":true}'}, InputLine{value: 'data: {"id":"one","created":0,"model":"m","choices":[]}'}, InputLine{value: 'data: invalid'}, InputLine{error_message: 'line read error'}, InputLine{value: 'data: [DONE]'}, InputLine{value: 'data: {"id":"two","created":0,"model":"m","choices":[]}' }]})
	consume_stream(&client)
	cell := counter.get(); rlock cell.data {
		assert cell.data.closed == 1 && cell.data.requests.len == 1
		request := &cell.data.requests[0]
		assert request.method == 'POST' && request.uri == mistral_api_url + '/chat/completions'
		assert request.headers[1].value == 'Bearer key'
		assert request.headers[2].name == 'x-affinity' && request.headers[3].name == 'X-Custom'
	}
}
fn test_unsuccessful_http_status_and_read_error_release_body() {
	counter := arc.new(CounterCell{})
	url := mistral_api_url; key := 'key'; headers := []Header{}
	client := HttpClient(TestClient{counter: counter.clone(), status: 429, body: 'limit'})
	if _ := stream_completion(&client, &url, &key, simple_request(), none, &headers) { assert false } else { assert err.msg() == 'Failed to connect to Mistral API: 429 limit' }
	failing := HttpClient(TestClient{counter: counter.clone(), status: 500, read_error: true})
	if _ := stream_completion(&failing, &url, &key, simple_request(), none, &headers) { assert false } else { assert err.msg() == 'body read failed' }
	cell := counter.get(); rlock cell.data { assert cell.data.closed == 2 }
}
