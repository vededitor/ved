// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekclient

fn test_role_and_model() {
	assert role_from_string('assistant')! == .assistant
	assert Role.tool.wire_name() == 'tool'
	id := 'deepseek-flash'
	flash := model_from_id(&id)!
	assert flash.supports_images()
	assert flash.max_token_count() == 1000000
	assert flash.max_output_tokens()? == u64(384000)
	assert default_fast().id() == id
	assert Model{}.id() == 'deepseek-v4-pro'
	custom := Model{kind: .custom, name: 'custom', max_tokens: 4096}
	assert custom.display_name() == 'custom'
	assert custom.max_output_tokens() == none
}
fn test_message_content_normalization() {
	mut plain := plain_content('one')
	plain.push_part(MessagePart{text: 'two'})
	assert !plain.is_plain
	assert plain.parts.len == 2
	assert plain.parts[0].text == 'one'
	mut multipart := MessageContent{}
	multipart.push_part(MessagePart{text: 'only'})
	assert !multipart.is_plain
	assert content_from_parts([MessagePart{text: 'only'}]).is_plain
	json := '[{"type":"text","text":"one"}]'
	decoded := decode_message_content(&json)!
	assert !decoded.is_plain
	assert decoded.parts.len == 1
}
fn test_request_shape() {
	request := Request{model: 'deepseek-v4-pro', stream: true, thinking: Thinking{kind: .enabled}, reasoning_effort: .high, messages: [RequestMessage{role: .assistant, reasoning_content: 'thought'}]}
	wire := request.to_json()
	assert wire.contains('"content":null')
	assert wire.contains('"thinking":{"type":"enabled"}')
	assert wire.contains('"reasoning_content":"thought"')
	assert !wire.contains('"tools"')
	assert !wire.contains('"max_tokens"')
}
fn test_stream_decode_preserves_cache_counts_and_missing_calls() {
	payload := '{"id":"x","object":"chat.completion.chunk","created":9007199254740993,"model":"deepseek","choices":[{"index":0,"delta":{"role":"assistant","reasoning_content":"thinking"}}],"usage":{"prompt_tokens":10,"completion_tokens":2,"total_tokens":12,"prompt_cache_hit_tokens":7}}'
	event := decode_stream_response(&payload)!
	assert event.created == u64(9007199254740993)
	assert event.choices[0].delta.role? == Role.assistant
	assert event.choices[0].delta.tool_calls == none
	usage := event.usage or { panic('missing usage') }
	assert usage.prompt_cache_hit_tokens == 7
	assert usage.prompt_cache_miss_tokens == 0
}

fn test_model_wire_round_trip() {
	for wire in ['"deepseek-flash"', '"deepseek-v4-pro"',
		'{"custom":{"name":"local","display_name":null,"max_tokens":9007199254740993,"max_output_tokens":null}}',
		'{"custom":{"name":"local","display_name":"Custom","max_tokens":32,"max_output_tokens":12}}'] {
		model := decode_model(&wire)!
		assert model.to_json() == wire
	}
}

fn test_request_round_trip() {
	wire := '{"model":"test","messages":[{"role":"system","content":"test"},{"role":"user","content":[{"type":"image_url","image_url":{"url":"image","detail":"low"}}]},{"role":"assistant","content":null,"tool_calls":[{"id":"a","type":"function","function":{"name":"lookup","arguments":"{}"}}]},{"role":"tool","content":"ok","tool_call_id":"a"}],"stream":true,"max_tokens":9007199254740993,"temperature":0.5,"thinking":{"type":"disabled"},"reasoning_effort":"max","response_format":"json_object","tool_choice":"required","tools":[{"type":"function","function":{"name":"lookup","description":null,"parameters":{"type":"object"}}}]}'
	request := decode_request(&wire)!
	assert request.to_json() == wire
}

fn test_invalid_request_fields() {
	for field in ['"tools":null', '"temperature":"hot"', '"max_tokens":-1', '"thinking":{}',
		'"reasoning_effort":"unknown"', '"response_format":"raw"', '"tool_choice":"invalid"'] {
		wire := '{"model":"x","messages":[],"stream":false,' + field + '}'
		decode_request(&wire) or { continue }
		assert false, field
	}
}

fn test_response_and_stream_round_trip() {
	wire := '{"id":"x","object":"chat","created":1,"model":"flash","choices":[{"index":0,"message":{"role":"assistant","content":"hi"},"finish_reason":"stop"}],"usage":{"prompt_tokens":10,"completion_tokens":2,"total_tokens":12,"prompt_cache_hit_tokens":7,"prompt_cache_miss_tokens":3},"reasoning_content":"thinking"}'
	response := decode_response(&wire)!
	assert response.to_json() == wire
	chunk := '{"id":"x","object":"chunk","created":1,"model":"flash","choices":[{"index":0,"delta":{"role":"assistant","content":null,"tool_calls":[{"index":0,"id":null,"function":{"name":null,"arguments":"{}"}}],"reasoning_content":"thinking"},"finish_reason":null}],"usage":null}'
	event := decode_stream_response(&chunk)!
	assert event.to_json() == chunk
}
