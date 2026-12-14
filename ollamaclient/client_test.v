// vtest vflags: -ownership
module ollamaclient

import json2
import sync.arc

struct FixtureState { mut: requests []HttpRequest }
struct FixtureCell { mut: state shared FixtureState }
struct FixtureBody implements Drop {
mut:
	chunks [][]u8
	owner arc.Arc[FixtureCell]
	position int
	fail_at int = -1
	closed arc.Atomic[int]
	released bool
}
fn (mut body FixtureBody) drop() {
	if body.released { return }
	body.released = true
	body.closed.add(1)
	body.closed.drop()
	body.owner.drop()
	for body.chunks.len > 0 { drop_owned(body.chunks.pop()) }
	unsafe { body.chunks.free() }
}
fn (mut body FixtureBody) read_chunk() !BodyChunk {
	if body.position == body.fail_at { body.position++; return error('native read error') }
	if body.position == body.chunks.len { return BodyChunk{ eof: true } }
	index := body.position
	body.position++
	return BodyChunk{ bytes: body.chunks[index].clone(), eof: false }
}
struct FixtureClient {
	state arc.Arc[FixtureCell]
	closed arc.Atomic[int]
	chunks [][]u8
	status int = 200
	reason string = 'OK'
	fail_at int = -1
}
fn (client &FixtureClient) send(request HttpRequest) !HttpResponse {
	cell := client.state.get()
	lock cell.state { cell.state.requests << request }
	return HttpResponse{ status: client.status, reason: client.reason.clone(),
		body: new_body(FixtureBody{ owner: client.state.clone(), chunks: client.chunks.clone(), fail_at: client.fail_at, closed: client.closed.clone() }) }
}
fn sample_request() ChatRequest {
	return ChatRequest{ model: 'tiny', messages: [ChatMessage{ role: .user, content: 'hello' }], stream: true }
}
fn delta_json(content string) string {
	return '{"model":"tiny","created_at":"now","message":{"role":"assistant","content":${json2.encode(content)}},"done":false}'
}

fn test_model_defaults_borrowed_names_and_disabled_ownership() {
	name := 'qwen:latest'.to_owned()
	model := new_model(&name, none, true, none, false, none)
	assert *model.id() == name
	assert *model.display_name() == 'qwen'
	assert model.max_token_count() == 4096
	assert model.keep_alive or { panic('keep alive') } == KeepAlive(i64(-1))
	other_name := 'qwen:1'.to_owned()
	other := new_model(&other_name, u64(123), none, none, none, none)
	assert *other.display_name() == 'qwen:1'
	assert !other.has_display_name
	assert other.max_token_count() == 123
	disabled := new_disabled(&name, 'reason'.to_owned())
	assert disabled.disabled or { panic('disabled reason') } == 'reason'
	assert name == 'qwen:latest'
}

fn test_model_show_ordered_duplicates_context_precedence_unicode_and_integer_limits() {
	wire := '{"model_info":{"general.architecture":"a","a.context_length":1024},"model_info":{},"parameters":"num_ctx invalid\\ncomment num_ctx　+18446744073709551615　\\nnum_ctx 7","parameters":"num_ctx -1","capabilities":["TOOLS"],"capabilities":["tools","vision","thinking"],"thinking":{"values":[true,"low"],"default":"low"}}'
	show := decode_model_show(&wire) or { panic(err) }
	assert show.context_length or { 0 } == u64(18446744073709551615)
	assert show.architecture == none
	assert show.supports_tools() && show.supports_vision() && show.supports_thinking()
	thinking := show.thinking or { panic('thinking') }
	assert thinking.values.len == 2 && thinking.default_value == ThinkingValue('low')
	retained := '{"model_info":{"general.architecture":"a","a.context_length":1024},"model_info":{}}'
	assert (decode_model_show(&retained) or { panic(err) }).context_length or { 0 } == 1024
	float_wire := '{"model_info":{"general.architecture":"a","a.context_length":1024.0},"parameters":"num_ctx 18446744073709551616\\nnum_ctx 9x"}'
	assert (decode_model_show(&float_wire) or { panic(err) }).context_length == none
}

fn test_model_show_strict_types_unknowns_and_capability_case() {
	for invalid in ['[]', '{"capabilities":null}', '{"capabilities":[2]}', '{"parameters":3}', '{"thinking":{"values":[1],"default":true}}'] {
		if _ := decode_model_show(&invalid) { assert false }
	}
	wire := '{"unknown":{"nested":[true,{"quote":"x,}\\\""}]},"capabilities":["Tools"],"thinking":null}'
	show := decode_model_show(&wire) or { panic(err) }
	assert !show.supports_tools() && show.context_length == none
	assert model_show_expecting() == 'a ModelShow object'
}

fn test_request_tagged_wire_omission_and_delta_required_fields() {
	request := ChatRequest{
		model: 'm"'
		messages: [ChatMessage{ role: .assistant, content: '', thinking: 'why' }, ChatMessage{ role: .system, content: 'rules' }, ChatMessage{ role: .tool, tool_name: 'f', content: 'ok', images: ['base64'] }]
		keep_alive: '5m'
		options: ChatOptions{ num_ctx: 12, num_predict: -1, stop: []string{} }
		tools: [OllamaTool{ function: OllamaFunctionTool{ name: 'f', parameters: JsonValue{ raw: '{"type":"object"}' } } }]
		think: ThinkingValue(false)
	}
	encoded := encode_request(&request) or { panic(err) }
	assert encoded.contains('"role":"assistant","content":"","tool_calls":null,"thinking":"why"')
	assert encoded.contains('"role":"system","content":"rules"}')
	assert encoded.contains('"keep_alive":"5m"') && encoded.contains('"think":false')
	assert encoded.contains('"num_predict":-1') && !encoded.contains('temperature')
	assert encoded.contains('"description":null') && encoded.contains('"type":"function"')
	wire := delta_json('café')
	delta := decode_delta(&wire) or { panic(err) }
	assert delta.message.content == 'café' && delta.message.tool_calls == none
	for invalid in ['{}', '{"model":"m","created_at":"n","message":{"role":"user","content":"x"},"done":"false"}', '{"model":"m","model":"m","created_at":"n","message":{"role":"user","content":"x"},"done":false}'] {
		if _ := decode_delta(&invalid) { assert false }
	}
}

fn exercise_stream(client &HttpClient) {
	url := 'http://fixture/'
	key := ' secret '
	mut stream := stream_chat_completion(client, &url, &key, sample_request(), &[Header{ name: 'X-Custom', value: 'test' }]) or { panic(err) }
	first := stream.next() or { panic(err) }
	assert (first.delta or { panic('first delta') }).message.content == 'café'
	if _ := stream.next() { assert false } else { assert err.msg().contains('Unable to parse chat response') }
	third := stream.next() or { panic(err) }
	assert (third.delta or { panic('third delta') }).message.content == 'final'
	assert (stream.next() or { panic(err) }).delta == none
}
fn test_lazy_stream_chunk_boundaries_blank_lines_crlf_and_cleanup() {
	state := arc.new(FixtureCell{})
	closed := arc.new_atomic(0)
	wire := delta_json('café') + '\r\n\n' + delta_json('final')
	client := FixtureClient{ state: state.clone(), closed: closed.clone(), chunks: [wire[..37].bytes(), wire[37..wire.len - 4].bytes(), wire[wire.len - 4..].bytes()] }
	exercise_stream(&client)
	assert closed.load() == 1
	assert state.strong_count() == 2
	cell := state.get()
	rlock cell.state {
		assert cell.state.requests.len == 1
		assert cell.state.requests[0].uri == 'http://fixture//api/chat'
		assert cell.state.requests[0].headers[1].value == 'Bearer  secret '
		assert cell.state.requests[0].headers[2].name == 'X-Custom'
	}
}
fn test_listing_show_error_precedence_and_native_body_cleanup() {
	state := arc.new(FixtureCell{})
	closed := arc.new_atomic(0)
	url := 'local'
	listing := '{"models":[{"name":"m","modified_at":"now","size":7,"digest":"hash","details":{"format":"gguf","family":"x","parameter_size":"1B","quantization_level":"Q4"}}]}'
	client := FixtureClient{ state: state.clone(), closed: closed.clone(), chunks: [listing.bytes()] }
	models := get_models(&client, &url, none, &[]Header{}) or { panic(err) }
	assert models.len == 1 && models[0].size == 7 && models[0].details.families == none
	assert closed.load() == 1 && state.strong_count() == 2
	show_client := FixtureClient{ state: state.clone(), closed: closed.clone(), chunks: ['{"capabilities":["vision"]}'.bytes()] }
	model := 'm"\n'
	show := show_model(&show_client, &url, none, &model, &[]Header{}) or { panic(err) }
	assert show.supports_vision()
	assert closed.load() == 2
	cell := state.get()
	rlock cell.state { assert cell.state.requests[1].body == '{"model":"m\\\"\\n"}' }
	failure := FixtureClient{ state: state.clone(), closed: closed.clone(), status: 500, reason: 'Internal Server Error', chunks: ['bad'.bytes()] }
	if _ := get_models(&failure, &url, none, &[]Header{}) { assert false } else { assert err.msg() == 'Failed to connect to Ollama API: 500 Internal Server Error bad' }
	assert closed.load() == 3
	read_failure := FixtureClient{ state: state.clone(), closed: closed.clone(), status: 500, fail_at: 0 }
	if _ := get_models(&read_failure, &url, none, &[]Header{}) { assert false } else { assert err.msg() == 'native read error' }
	assert closed.load() == 4
}
fn test_invalid_utf8_and_early_stream_drop_release_reader() {
	state := arc.new(FixtureCell{})
	closed := arc.new_atomic(0)
	client := FixtureClient{ state: state.clone(), closed: closed.clone(), chunks: [[u8(255), 10]] }
	url := 'local'
	mut stream := stream_chat_completion(&client, &url, none, sample_request(), &[]Header{}) or { panic(err) }
	if _ := stream.next() { assert false } else { assert err.msg().contains('UTF-8') }
	stream.drop()
	assert closed.load() == 1 && state.strong_count() == 2
	stream.drop()
	assert closed.load() == 1
}

fn test_model_wire_optional_empty_name_thinking_and_keep_alive_roundtrip() {
	text := '{"name":"model","display_name":"","max_tokens":22,"keep_alive":"30s","thinking":{"values":[false,"high"],"default":false},"supports_tools":false,"disabled":"why"}'
	model := decode_model(&text) or { panic(err) }
	assert model.has_display_name && *model.display_name() == ''
	assert model.keep_alive or { panic('keep alive') } == KeepAlive('30s')
	wire := encode_model(&model)
	assert wire.contains('"display_name":""') && wire.contains('"supports_vision":null')
	decoded := decode_model(&wire) or { panic(err) }
	assert decoded.thinking or { panic('thinking') }.default_value == ThinkingValue(false)
	assert decoded.disabled or { panic('disabled') } == 'why'
	minimal := '{"name":"plain","max_tokens":0}'
	plain := decode_model(&minimal) or { panic(err) }
	assert !plain.has_display_name && *plain.display_name() == 'plain'
	assert plain.keep_alive == none && plain.max_token_count() == 0
}

fn tool_delta(calls string) string {
	return '{"model":"tiny","created_at":"now","message":{"role":"assistant","content":"","tool_calls":' + calls + '},"done":false}'
}

fn test_tool_calls_reject_duplicate_known_fields() {
	for calls in [
		'[{"id":"a","id":"b","function":{"name":"f","arguments":{}}}]',
		'[{"id":"a","function":{"name":"f","name":"g","arguments":{}}}]',
		'[{"id":"a","function":{"name":"f","arguments":{},"arguments":null}}]',
	] {
		wire := tool_delta(calls)
		if _ := decode_delta(&wire) { assert false } else { assert err.msg().contains('duplicate') }
	}
}

fn test_tool_calls_preserve_nested_arguments_and_order() {
	args := '{"n":18446744073709551615,"items":[1,{"text":"a,]b"}]}'
	wire := tool_delta('[ {"id":"a","function":{"name":"f","arguments":' + args +
		'}}, {"id":"b","function":{"name":"g","arguments":null}} ]')
	delta := decode_delta(&wire)!
	calls := delta.message.tool_calls or { panic('missing calls') }
	assert calls.len == 2
	assert calls[0].id == 'a'
	assert calls[0].function.arguments.raw == args
	assert calls[1].id == 'b'
	assert calls[1].function.arguments.raw == 'null'
}
