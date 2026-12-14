module googleaiclient

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc
import json2
import net.urllib

__global (
	client_drops int
	future_drops int
	body_drops int
	url_drops int
)

struct RecordedRequest {
	method string
	uri string
	body string
	headers []wire.Header
	body_drops_at_send int
}

struct Record {
mut:
	requests []RecordedRequest
	builds int
}

struct Plan implements IClone {
	status u16 = 200
	headers []wire.Header
	body string
	lines []string
	read_failure bool
	send_failure bool
	line_failure int = -1
}

struct FakeClient implements Drop {
mut:
	record arc.Arc[Record]
	plans []Plan
	index int
	build_failure int = -1
	released bool
}

fn (mut client FakeClient) build_request(request HttpRequest) !HttpRequest {
	unsafe {
		mut record := client.record.get()
		record.builds++
		if record.builds == client.build_failure { return error('bad header') }
	}
	return request
}

fn (mut client FakeClient) start_send(request HttpRequest) ResponseFuture {
	unsafe {
		mut record := client.record.get()
		record.requests << RecordedRequest{ method: request.method.clone(), uri: request.uri.clone(), body: request.body.clone(), headers: request.headers.clone(), body_drops_at_send: body_drops }
	}
	assert client.index < client.plans.len
	plan := client.plans[client.index].clone()
	client.index++
	return FakeFuture{ plan: plan }
}

@[markused]
fn (mut client FakeClient) drop() {
	if client.released { return }
	client.released = true
	client_drops++
	client.record.drop()
	for client.plans.len > 0 { drop_owned(client.plans.pop()) }
	unsafe { client.plans.free() }
}

struct FakeFuture implements Drop {
mut:
	plan Plan
	released bool
}

fn (mut future FakeFuture) wait() !HttpResponse {
	if future.plan.send_failure { return error('connection reset') }
	return http_response(future.plan.status, future.plan.headers.clone(), FakeBody{ plan: future.plan.clone() })
}

@[markused]
fn (mut future FakeFuture) drop() {
	if future.released { return }
	future.released = true
	future_drops++
	drop_owned(future.plan)
}

struct FakeBody implements Drop {
mut:
	plan Plan
	index int
	released bool
}

fn (mut body FakeBody) read_to_string() !string {
	if body.plan.read_failure { return error('body read failed') }
	return body.plan.body.clone()
}

fn (mut body FakeBody) next_line() !wire.Line {
	index := body.index
	body.index++
	if index == body.plan.line_failure { return error('line read failed') }
	if index >= body.plan.lines.len { return wire.Line{ eof: true } }
	return wire.Line{ text: body.plan.lines[index].clone() }
}

@[markused]
fn (mut body FakeBody) drop() {
	if body.released { return }
	body.released = true
	body_drops++
	drop_owned(body.plan)
}

struct FakeUrl implements Drop {
mut:
	base string
	pairs []string
	released bool
}

fn (mut url FakeUrl) append_query_pair(name &string, value &string) {
	url.pairs << urllib.query_escape(*name) + '=' + urllib.query_escape(*value)
}

fn (mut url FakeUrl) to_string() string { return url.base + '?' + url.pairs.join('&') }

fn (mut url FakeUrl) host() Text {
	if url.base.starts_with('no-host:') { return Text{} }
	return some_text('example.test')
}

@[markused]
fn (mut url FakeUrl) drop() {
	if url.released { return }
	url.released = true
	url_drops++
	unsafe { url.base.free() }
	for url.pairs.len > 0 { drop_owned(url.pairs.pop()) }
	unsafe { url.pairs.free() }
}

struct FakeUrls {
mut:
	fail bool
}

fn (mut urls FakeUrls) parse(value &string) !NativeUrl {
	if urls.fail { return error('invalid URL') }
	return FakeUrl{ base: value.clone() }
}

struct Encoding {
	model string
	continuation Text
	parts int
	user_text string
}

struct FakeCodecs {
mut:
	encoded []Encoding
	decoded []string
	encode_failure int = -1
}

fn (mut codecs FakeCodecs) encode_request(request &GenerateContentRequest) !string {
	mut text := ''
	if request.contents.len > 0 && request.contents[0].parts.len > 0 {
		part := request.contents[0].parts[0]
		if part is TextPart { text = part.text.clone() }
	}
	codecs.encoded << Encoding{ model: request.model.model_id.clone(), continuation: request.continuation_token.clone(), parts: request.contents.len, user_text: text }
	if codecs.encoded.len == codecs.encode_failure { return error('serde encode failure') }
	return '{"fixture":' + codecs.encoded.len.str() + '}'
}

fn response_candidate(token string, reason string) GenerateContentCandidate {
	return GenerateContentCandidate{
		content: Content{ parts: [Part(TextPart{ text: 'generated heap content'.clone() })] }
		continuation_token: if token.len > 0 { some_text(token.clone()) } else { Text{} }
		finish_reason: if reason.len > 0 { some_text(reason.clone()) } else { Text{} }
	}
}

fn (mut codecs FakeCodecs) decode_response(data &string) !GenerateContentResponse {
	codecs.decoded << data.clone()
	return match *data {
		'plain' { GenerateContentResponse{ has_candidates: true, candidates: [response_candidate('', 'STOP')], usage_metadata: UsageMetadata{ total_token_count: 9 } } }
		'checkpoint' { GenerateContentResponse{ has_candidates: true, candidates: [response_candidate('checkpoint-token'.clone(), '')] } }
		'continue' { GenerateContentResponse{ has_candidates: true, candidates: [response_candidate('', 'CONTINUATION')] } }
		'many' { GenerateContentResponse{ has_candidates: true, candidates: [response_candidate('early-token'.clone(), 'CONTINUATION'), response_candidate('latest-token'.clone(), '')] } }
		'no-candidates' { GenerateContentResponse{} }
		else { return error('invalid response JSON') }
	}
}

fn listed(id string, thinking bool) ListModelEntry {
	return ListModelEntry{ name: 'models/' + id, input_token_limit: 100000, output_token_limit: 8192, supported_generation_methods: ['generateContent'], thinking: thinking }
}

fn (mut codecs FakeCodecs) decode_models(data &string) !ModelsPage {
	return match *data {
		'page1' { ModelsPage{ models: [listed('gemini-3.1-pro-preview', true), listed('gemini-3-image', false), listed('gemini-2.5-flash', true)], next_page_token: some_text('a +/&?'.clone()) } }
		'page2' { ModelsPage{ models: [listed('gemini-3.1-pro-preview', true)], next_page_token: some_text('') } }
		'empty' { ModelsPage{} }
		else { return error('invalid page JSON') }
	}
}

fn (mut codecs FakeCodecs) decode_error(data &string) !GoogleErrorEnvelope {
	return match *data {
		'invalid-key' { GoogleErrorEnvelope{ error: GoogleError{ message: 'denied'.clone(), status: some_text('INVALID_ARGUMENT'.clone()), details: [GoogleErrorDetail{ reason: some_text('API_KEY_INVALID'.clone()) }] } } }
		'prefix-key' { GoogleErrorEnvelope{ error: GoogleError{ message: 'API key not valid. Please pass a valid API key.'.clone() } } }
		'quota' { GoogleErrorEnvelope{ error: GoogleError{ message: 'quota exceeded'.clone(), status: some_text('RESOURCE_EXHAUSTED'.clone()) } } }
		else { return error('invalid error envelope') }
	}
}

struct StringCodec {}

fn (mut codec StringCodec) serialize_string(value &string) !string { return json2.encode(*value) }

fn (mut codec StringCodec) deserialize_string(value &string) !string { return json2.decode[string](*value, strict: true)! }

fn reset_counts() {
	client_drops = 0
	future_drops = 0
	body_drops = 0
	url_drops = 0
}

fn request_for(model string) GenerateContentRequest {
	return GenerateContentRequest{ model: ModelName{ model_id: model }, contents: [Content{ role: .user, parts: [Part(TextPart{ text: 'owned prompt payload'.clone() })] }] }
}

fn fixture_client(plans []Plan, record &arc.Arc[Record]) ClientHandle {
	return client(FakeClient{ record: record.clone(), plans: plans })
}

fn assert_error(err IError, kind core.CompletionErrorKind) {
	assert err is core.LanguageModelCompletionError
	if err is core.LanguageModelCompletionError { assert err.kind == kind }
}

fn test_catalog_filter_is_segment_and_ascii_version_based() {
	for valid in ['gemini-3.1-pro-preview', 'gemini-4-hydrogen', 'gemini-003.01-', 'gemini-3-audioish'] {
		assert is_versioned_model(&valid)
		assert !is_excluded_model(&valid)
	}
	for invalid in ['gemini-flash-latest', 'gemini-.3-pro', 'gemini-3.-pro', 'gemini--pro', 'gemini-٣-pro', 'gemini-3', 'Gemini-3-pro', 'gemini-3x-pro'] {
		assert !is_versioned_model(&invalid)
	}
	for family in ['latest', 'image', 'banana', 'tts', 'audio', 'live', 'transcribe', 'customtools', 'computer', 'robotics', 'research', 'omni', 'embedding'] {
		id := 'gemini-4-' + family + '-preview'
		assert is_excluded_model(&id)
	}
}

fn test_model_filter_limits_methods_and_display_presence() {
	for candidate in [ListModelEntry{ name: 'other/gemini-4-pro' }, ListModelEntry{ name: 'models/gemini-4-pro', input_token_limit: 5, output_token_limit: 6 }, ListModelEntry{ name: 'models/gemini-4-pro', input_token_limit: 0, output_token_limit: 6, supported_generation_methods: ['generateContent'] }, ListModelEntry{ name: 'models/gemini-4-pro', input_token_limit: 5, supported_generation_methods: ['generateContent'] }] {
		assert model_from_listed(candidate) == none
	}
	model := model_from_listed(ListModelEntry{ name: 'models/gemini-4-pro'.clone(), display_name: some_text(''), input_token_limit: 5, output_token_limit: 6, supported_generation_methods: ['generateContent'], thinking: false }) or { panic('model') }
	assert model.display_name == '' && model.id == 'gemini-4-pro'
	assert model.max_input_tokens == 5 && model.max_output_tokens == ?u64(6)
	assert !model.supports_thinking() && model.supported_thinking_levels.len == 0
	assert model.default_thinking_level == none
}

fn test_thinking_catalog_ranges_defaults_and_capabilities() {
	for id in ['gemini-2.5-pro', 'gemini-2.5-flash', 'gemini-2.5-flash-lite'] {
		model := model_from_listed(listed(id.clone(), true)) or { panic('model') }
		assert model.supports_thinking() && model.mode.budget_tokens == none
		assert model.supported_thinking_levels.len == 0 && model.default_thinking_level == none
		assert uses_sibling_function_response_media(&id) && lowest_thinking_level(&id) == none
		assert model.supports_disabling_thinking() == (id != 'gemini-2.5-pro')
	}
	minimal := model_from_listed(listed('gemini-3.5-flash-lite', true)) or { panic('model') }
	assert minimal.supported_thinking_levels == [ThinkingLevel.minimal, .low, .medium, .high]
	assert minimal.default_thinking_level == ?ThinkingLevel(.minimal)
	high := model_from_listed(listed('gemini-4-hydrogen', true)) or { panic('model') }
	assert high.supported_thinking_levels == [ThinkingLevel.low, .medium, .high, .xhigh]
	assert high.default_thinking_level == ?ThinkingLevel(.high)
	ordinary := model_from_listed(listed('gemini-9-pro', true)) or { panic('model') }
	assert ordinary.supported_thinking_levels == [ThinkingLevel.low, .medium, .high]
	assert ordinary.default_thinking_level == ?ThinkingLevel(.medium)
	for id in ['gemini-4-carbon', 'gemini-4-argon', 'gemini-4-neon', 'gemini-4-hydrogen'] { assert supports_long_decode(&id) }
	other := 'gemini-4-hydrogen-preview'
	assert !supports_long_decode(&other)
	no_thinking := Model{ id: 'gemini-2.5-flash' }
	assert !no_thinking.supports_thinking() && no_thinking.supports_disabling_thinking()
}

fn test_effort_default_content_model_name_and_boolean_helpers() {
	for level in [ThinkingLevel.minimal, .low, .medium, .high, .xhigh] {
		effort := level.value().to_upper()
		assert thinking_level_from_effort(&effort) == ?ThinkingLevel(level)
	}
	bad := ' high '
	assert thinking_level_from_effort(&bad) == none
	assert ThinkingLevel.xhigh.name() == 'Extra High'
	content := default_content()
	assert content.role == .model && content.parts.len == 0
	false_value := false
	true_value := true
	assert is_false(&false_value) && !is_false(&true_value)
	mut codec := StringCodec{}
	model := ModelName{ model_id: 'gemini-3.1-pro-preview'.clone() }
	encoded := model.serialize(mut codec) or { panic(err) }
	assert encoded == '"models/gemini-3.1-pro-preview"'
	decoded := deserialize_model_name(&encoded, mut codec) or { panic(err) }
	assert decoded.model_id == model.model_id
	empty := '"models/"'
	assert (deserialize_model_name(&empty, mut codec) or { panic(err) }).is_empty()
	invalid := '"gemini-3-pro"'
	if _ := deserialize_model_name(&invalid, mut codec) { assert false } else {
		assert err.msg() == 'Expected model name to begin with models/, got: gemini-3-pro'
	}
}

fn test_validation_checks_only_first_user_turn() {
	for request in [GenerateContentRequest{}, GenerateContentRequest{ model: ModelName{ model_id: 'model' } }, GenerateContentRequest{ model: ModelName{ model_id: 'model' }, contents: [Content{ role: .user }] }] {
		if _ := validate_generate_content_request(&request) { assert false }
	}
	model_only := GenerateContentRequest{ model: ModelName{ model_id: 'model' }, contents: [Content{}] }
	validate_generate_content_request(&model_only) or { panic(err) }
	later_empty := GenerateContentRequest{ model: ModelName{ model_id: 'model' }, contents: [Content{ role: .user, parts: [Part(TextPart{ text: 'first' })] }, Content{ role: .user }] }
	validate_generate_content_request(&later_empty) or { panic(err) }
}

fn test_catalog_follows_pages_keeps_order_duplicates_headers_and_owners() {
	reset_counts()
	record := arc.new(Record{})
	mut native := fixture_client([Plan{ body: 'page1' }, Plan{ body: 'page2' }], &record)
	mut codecs := FakeCodecs{}
	mut urls := FakeUrls{}
	base := 'https://example.test///'
	key := '\u00a0 key \u3000'
	extra := [wire.header('X-Extra', 'yes')]
	models := list_models(&native, &base, &key, &extra, mut urls, mut codecs) or { panic(err) }
	assert models.map(it.id) == ['gemini-3.1-pro-preview', 'gemini-2.5-flash', 'gemini-3.1-pro-preview']
	assert models[0].display_name == 'gemini-3.1-pro-preview'
	recorded := record.get()
	assert recorded.requests.len == 2
	assert recorded.requests[0].uri == 'https://example.test/v1beta/models?pageSize=1000'
	assert recorded.requests[1].uri == 'https://example.test/v1beta/models?pageSize=1000&pageToken=a+%2B%2F%26%3F'
	assert recorded.requests[0].method == 'GET' && recorded.requests[0].body == ''
	assert recorded.requests[0].headers[0].name == 'x-goog-api-key' && recorded.requests[0].headers[0].value.bytestr() == 'key'
	assert recorded.requests[0].headers[1].name == 'Accept' && recorded.requests[0].headers[2].name == 'X-Extra'
	assert future_drops == 2 && body_drops == 2 && url_drops == 2
	assert recorded.requests[1].body_drops_at_send == 1
	assert native.strong_count() == 1
	native.drop()
	assert client_drops == 1
}

fn test_catalog_error_boundaries_and_host_fallback() {
	base := 'https://example.test'
	key := 'key'
	headers := []wire.Header{}
	for plan in [Plan{ send_failure: true }, Plan{ read_failure: true }, Plan{ body: 'invalid' }, Plan{ status: 400, body: 'invalid-key' }] {
		reset_counts()
		record := arc.new(Record{})
		mut native := fixture_client([plan.clone()], &record)
		mut codecs := FakeCodecs{}
		mut urls := FakeUrls{}
		if _ := list_models(&native, &base, &key, &headers, mut urls, mut codecs) { assert false } else {
			kind := if plan.send_failure { core.CompletionErrorKind.http_send } else if plan.read_failure { core.CompletionErrorKind.api_read_response_error } else if plan.status == 400 { core.CompletionErrorKind.provider_rejection } else { core.CompletionErrorKind.deserialize_response }
			assert_error(err, kind)
			if err is core.LanguageModelCompletionError {
				if plan.send_failure { assert err.host == 'example.test' }
				if plan.status == 400 { assert err.category.kind == .authentication }
			}
		}
		assert future_drops == 1 && url_drops == 1
		assert body_drops == if plan.send_failure { 0 } else { 1 }
		native.drop()
		assert client_drops == 1
	}
	record := arc.new(Record{})
	mut native := fixture_client([Plan{ send_failure: true }], &record)
	mut codecs := FakeCodecs{}
	mut urls := FakeUrls{}
	no_host := 'no-host:catalog'
	if _ := list_models(&native, &no_host, &key, &headers, mut urls, mut codecs) { assert false } else {
		if err is core.LanguageModelCompletionError { assert err.host == no_host }
	}
	urls.fail = true
	if _ := list_models(&native, &base, &key, &headers, mut urls, mut codecs) { assert false } else { assert_error(err, .other) }
	native.drop()
}

fn test_provider_error_classification_retry_header_and_fallback() {
	mut codecs := FakeCodecs{}
	for raw in ['12', '+17', '0', '18446744073709551615'] {
		body := 'quota'
		problem := completion_error_from_response(429, &[wire.header('rEtRy-AfTeR', raw.clone())], &body, mut codecs)
		assert problem.retry_after != none && problem.category.kind == .rate_limit
		assert problem.raw_code == ?string('RESOURCE_EXHAUSTED') && problem.message == 'quota exceeded'
	}
	for raw in [' 12', '12 ', '-1', '', '+', '1.0', '18446744073709551616', 'Sat, 05 Dec 2026 12:00:00 GMT'] {
		body := 'quota'
		problem := completion_error_from_response(429, &[wire.header('Retry-After', raw.clone())], &body, mut codecs)
		assert problem.retry_after == none
	}
	for body in ['invalid-key', 'prefix-key', 'API key not valid. raw server body'] {
		problem := completion_error_from_response(400, &[]wire.Header{}, &body, mut codecs)
		assert problem.category.kind == .authentication && problem.provider == 'Google AI'
	}
	body := 'invalid-key'
	assert completion_error_from_response(403, &[]wire.Header{}, &body, mut codecs).category.kind == .permission
	raw := '<html>bad gateway</html>'
	problem := completion_error_from_response(503, &[wire.header('Retry-After', 'no'), wire.header('Retry-After', '9')], &raw, mut codecs)
	assert problem.message == raw && problem.raw_code == none && problem.retry_after == none
	assert problem.category.kind == .overloaded
	invalid := [wire.Header{ name: 'Retry-After', value: [u8(0xff)] }]
	assert completion_error_from_response(500, &invalid, &raw, mut codecs).retry_after == none
}

fn test_short_stream_exact_framing_done_tolerance_and_client_release() {
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([Plan{ lines: [': comment', 'data:plain', 'data: [DONE]', 'data: \t[DONE]\u00a0', 'data: checkpoint', 'data: plain'] }], &record)
	weak := native.downgrade()
	mut codecs := FakeCodecs{}
	base := 'https://example.test/'
	key := ' key '
	headers := [wire.header('X-Extra', 'yes')]
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-3.1-pro-preview'), &headers, mut codecs) or { panic(err) }
	assert !weak.is_alive() && client_drops == 1 && future_drops == 1 && body_drops == 0
	assert record.get().requests[0].uri == 'https://example.test//v1beta/models/gemini-3.1-pro-preview:streamGenerateContent?alt=sse&key=key'
	assert record.get().requests[0].headers[0].name == 'Content-Type' && record.get().requests[0].headers[1].name == 'X-Extra'
	assert codecs.encoded[0].model == '' && codecs.encoded[0].user_text == 'owned prompt payload'
	first := stream.next(mut codecs) or { panic(err) }
	assert first.values[0].candidates[0].continuation_token.value == 'checkpoint-token'
	second := stream.next(mut codecs) or { panic(err) }
	assert second.values[0].usage_metadata or { panic('usage') }.total_token_count == ?u64(9)
	assert (stream.next(mut codecs) or { panic(err) }).eof
	assert codecs.decoded == ['checkpoint', 'plain']
	assert body_drops == 0
	stream.drop()
	assert body_drops == 1
}

fn test_short_stream_can_continue_after_decode_and_line_errors() {
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([Plan{ lines: ['data: invalid', 'ignored-error-slot', 'data: plain'], line_failure: 1 }], &record)
	mut codecs := FakeCodecs{}
	base := 'https://example.test'
	key := 'k'
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-3-pro'), &[]wire.Header{}, mut codecs) or { panic(err) }
	if _ := stream.next(mut codecs) { assert false } else { assert_error(err, .deserialize_response) }
	if _ := stream.next(mut codecs) { assert false } else { assert_error(err, .api_read_response_error) }
	assert !(stream.next(mut codecs) or { panic(err) }).eof
	stream.drop()
	assert body_drops == 1
}

fn test_long_decode_uses_latest_checkpoint_and_preserves_captured_request() {
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([Plan{ lines: ['data: checkpoint', 'data: many'] }, Plan{ lines: ['data: plain'] }], &record)
	weak := native.downgrade()
	mut codecs := FakeCodecs{}
	base := 'https://example.test'
	key := ' key '
	extra := [wire.header('Extra', 'kept')]
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-4-hydrogen'.clone()), &extra, mut codecs) or { panic(err) }
	assert weak.is_alive() && client_drops == 0
	first := stream.next(mut codecs) or { panic(err) }
	assert !first.values[0].candidates[0].continuation_token.present
	second := stream.next(mut codecs) or { panic(err) }
	assert !second.values[0].candidates[0].continuation_token.present && !second.values[0].candidates[1].continuation_token.present
	assert second.values[0].candidates[0].finish_reason.value == 'CONTINUATION'
	third := stream.next(mut codecs) or { panic(err) }
	assert !third.eof
	assert codecs.encoded.len == 2 && codecs.encoded[1].continuation.value == 'latest-token'
	assert codecs.encoded[1].model == '' && codecs.encoded[1].user_text == 'owned prompt payload'
	assert record.get().requests[1].headers[1].name == 'Extra'
	assert record.get().requests[0].uri == record.get().requests[1].uri
	assert record.get().requests[1].body_drops_at_send == 0 && body_drops == 1
	assert (stream.next(mut codecs) or { panic(err) }).eof
	assert !weak.is_alive() && client_drops == 1 && body_drops == 2 && future_drops == 2
	stream.drop()
	assert body_drops == 2
}

fn test_long_decode_checkpoint_requires_reason_and_fresh_token_each_hop() {
	base := 'https://example.test'
	key := 'key'
	for first_lines in [['data: checkpoint'], ['data: continue'], ['data: no-candidates']] {
		reset_counts()
		record := arc.new(Record{})
		native := fixture_client([Plan{ lines: first_lines.clone() }], &record)
		mut codecs := FakeCodecs{}
		mut stream := stream_generate_content(native, &base, &key, request_for('gemini-4-carbon'), &[]wire.Header{}, mut codecs) or { panic(err) }
		assert !(stream.next(mut codecs) or { panic(err) }).eof
		assert (stream.next(mut codecs) or { panic(err) }).eof
		assert record.get().requests.len == 1 && body_drops == 1 && client_drops == 1
		stream.drop()
	}
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([Plan{ lines: ['data: checkpoint', 'data: continue'] }, Plan{ lines: ['data: continue'] }], &record)
	mut codecs := FakeCodecs{}
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-4-neon'), &[]wire.Header{}, mut codecs) or { panic(err) }
	assert !(stream.next(mut codecs) or { panic(err) }).eof
	assert !(stream.next(mut codecs) or { panic(err) }).eof
	assert !(stream.next(mut codecs) or { panic(err) }).eof
	assert (stream.next(mut codecs) or { panic(err) }).eof
	assert codecs.encoded.len == 2 && codecs.encoded[1].continuation.value == 'checkpoint-token'
	assert body_drops == 2 && client_drops == 1
	stream.drop()
}

fn test_long_decode_emits_one_error_then_releases_state() {
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([Plan{ lines: ['data: invalid', 'data: plain'] }], &record)
	weak := native.downgrade()
	mut codecs := FakeCodecs{}
	base := 'https://example.test'
	key := 'key'
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-4-argon'), &[]wire.Header{}, mut codecs) or { panic(err) }
	if _ := stream.next(mut codecs) { assert false } else { assert_error(err, .deserialize_response) }
	assert (stream.next(mut codecs) or { panic(err) }).eof
	assert !weak.is_alive() && body_drops == 1 && client_drops == 1
	stream.drop()
}

fn test_long_decode_replacement_failure_drops_previous_body_and_client() {
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([Plan{ lines: ['data: many'] }, Plan{ send_failure: true }], &record)
	weak := native.downgrade()
	mut codecs := FakeCodecs{}
	base := 'https://example.test/base'
	key := 'key'
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-4-carbon'), &[]wire.Header{}, mut codecs) or { panic(err) }
	assert !(stream.next(mut codecs) or { panic(err) }).eof
	if _ := stream.next(mut codecs) { assert false } else {
		assert_error(err, .http_send)
		if err is core.LanguageModelCompletionError { assert err.host == base }
	}
	assert record.get().requests[1].body_drops_at_send == 0
	assert body_drops == 1 && future_drops == 2 && client_drops == 1 && !weak.is_alive()
	assert (stream.next(mut codecs) or { panic(err) }).eof
	stream.drop()
}

fn test_stream_setup_failure_categories_release_all_native_owners() {
	base := 'https://example.test'
	key := 'key'
	for plan in [Plan{ send_failure: true }, Plan{ status: 429, body: 'quota' }, Plan{ status: 500, read_failure: true }] {
		reset_counts()
		record := arc.new(Record{})
		native := fixture_client([plan.clone()], &record)
		weak := native.downgrade()
		mut codecs := FakeCodecs{}
		if _ := stream_generate_content(native, &base, &key, request_for('gemini-4-carbon'), &[]wire.Header{}, mut codecs) { assert false } else {
			assert_error(err, if plan.send_failure { .http_send } else if plan.read_failure { .api_read_response_error } else { .provider_rejection })
		}
		assert !weak.is_alive() && client_drops == 1 && future_drops == 1
		assert body_drops == if plan.send_failure { 0 } else { 1 }
	}
	reset_counts()
	record := arc.new(Record{})
	native := fixture_client([], &record)
	mut codecs := FakeCodecs{ encode_failure: 1 }
	if _ := stream_generate_content(native, &base, &key, request_for('gemini-4-carbon'), &[]wire.Header{}, mut codecs) { assert false } else { assert_error(err, .serialize_request) }
	assert client_drops == 1 && future_drops == 0
	reset_counts()
	native2 := client(FakeClient{ record: record.clone(), build_failure: 1 })
	mut codecs2 := FakeCodecs{}
	if _ := stream_generate_content(native2, &base, &key, request_for('gemini-4-carbon'), &[]wire.Header{}, mut codecs2) { assert false } else { assert_error(err, .build_request_body) }
	assert client_drops == 1 && future_drops == 0
	reset_counts()
	native3 := fixture_client([], &record)
	if _ := stream_generate_content(native3, &base, &key, GenerateContentRequest{}, &[]wire.Header{}, mut codecs2) { assert false } else { assert_error(err, .other) }
	assert client_drops == 1 && future_drops == 0
}

fn test_cancelled_long_stream_and_real_arc_clone_release_once() {
	reset_counts()
	record := arc.new(Record{})
	mut native := fixture_client([Plan{}], &record)
	mut clone := native.clone()
	weak := native.downgrade()
	assert native.strong_count() == 2
	clone.drop()
	assert native.strong_count() == 1 && weak.is_alive()
	mut codecs := FakeCodecs{}
	base := 'https://example.test'
	key := 'key'
	mut stream := stream_generate_content(native, &base, &key, request_for('gemini-4-carbon'), &[]wire.Header{}, mut codecs) or { panic(err) }
	assert weak.is_alive()
	stream.drop()
	stream.drop()
	assert !weak.is_alive() && client_drops == 1 && future_drops == 1 && body_drops == 1
}
