// vtest vflags: -ownership
module openaibatches

import modules.llm.providers.openaiclient

struct MemoryBody {
	text string
}
fn (mut body MemoryBody) read_to_string() !string { return body.text.clone() }
fn (mut body MemoryBody) next_line() !openaiclient.Line { return openaiclient.Line{eof: true} }
fn (mut body MemoryBody) drop() {}

struct PendingResponse {
mut:
	responses []openaiclient.HttpResponse
}
fn (mut pending PendingResponse) wait() !openaiclient.HttpResponse { return pending.responses.pop() }
fn (mut pending PendingResponse) drop() { pending.responses.clear() }

struct FakeClient {
mut:
	status u16 = 200
	response string
	last_method string
	last_uri string
	last_body string
	last_auth string
}
fn (mut client FakeClient) build_request(request openaiclient.HttpRequest) !openaiclient.HttpRequest {
	return request
}
fn (mut client FakeClient) start_send(request openaiclient.HttpRequest) openaiclient.ResponseFuture {
	client.last_method = request.method.clone()
	client.last_uri = request.uri.clone()
	client.last_body = request.body.clone()
	for header in request.headers {
		if header.name == 'Authorization' { client.last_auth = header.value.bytestr() }
	}
	return PendingResponse{responses: [openaiclient.http_response(client.status, client.status.str(),
		[openaiclient.header('x-request-id', 'test-id')], MemoryBody{client.response.clone()})]}
}

const batch_json = '{"id":"batch_1","object":"batch","endpoint":"/v1/chat/completions","input_file_id":"file_1","completion_window":"24h","status":"validating","created_at":18446744073709551615}'

fn test_batch_wire_defaults_roundtrip_and_strict_errors() {
	batch := batch_from_json(&batch_json)!
	assert batch.created_at == u64(18446744073709551615)
	assert batch.in_progress_at == none && batch.request_counts == none
	text := batch.to_json()
	assert text.contains('"metadata":null')
	roundtrip := batch_from_json(&text)!
	assert roundtrip.created_at == batch.created_at
	request := new_create_batch_request('file_1')
	assert !request.to_json().contains('metadata')
	duplicate := batch_json.replace('"id":"batch_1"', '"id":"batch_1","id":"again"')
	if _ := batch_from_json(&duplicate) { assert false }
	negative := batch_json.replace('18446744073709551615', '-1')
	if _ := batch_from_json(&negative) { assert false }
	missing := '{}'
	if _ := batch_from_json(&missing) { assert false }
}

fn test_jsonl_empty_lines_and_first_invalid_item() {
	text := '\n  \r\n{"id":"r1","custom_id":"one","error":{"code":"failed","message":"bad"}}\n\u2003\n{"id":"r2","custom_id":"two","response":null,"error":null}\n'
	items := parse_batch_output(&text)!
	assert items.len == 2
	problem := items[0].error or { panic('missing error') }
	assert problem.code == 'failed'
	assert items[1].response == none
	invalid := text + '{"id":9,"custom_id":"bad"}'
	if _ := parse_batch_output(&invalid) { assert false }
}

fn test_multipart_bytes_headers_and_request_paths() {
	url := 'https://example.test/v1'
	key := '\u2003 secret \t'
	filename := 'batch.jsonl'
	request := upload_request(&url, &key, &filename, [u8(0), 255, 10], u64(42))
	assert request.uri == 'https://example.test/v1/files'
	assert request.headers[0].value.bytestr() == 'Bearer secret'
	assert request.body.starts_with('------WebKitFormBoundary2a\r\n')
	assert request.body.bytes().contains(u8(255))
	assert request.body.ends_with('\r\n------WebKitFormBoundary2a--\r\n')
	mut client := FakeClient{response: batch_json}
	created := create_batch(mut client, &url, &key, new_create_batch_request('file_1'))!
	assert created.id == 'batch_1' && client.last_method == 'POST'
	assert client.last_uri.ends_with('/batches') && client.last_auth == 'Bearer secret'
	id := 'batch_1'
	_ = retrieve_batch(mut client, &url, &key, &id)!
	assert client.last_method == 'GET' && client.last_uri.ends_with('/batches/batch_1')
	client.response = 'result\n'
	assert download_file(mut client, &url, &key, &id)! == 'result\n'
	assert client.last_uri.ends_with('/files/batch_1/content')
	client.status = 429
	client.response = 'rate limit'
	download_file(mut client, &url, &key, &id) or {
		assert err is openaiclient.RequestError
		if err is openaiclient.RequestError {
			assert err.status_code == 429 && err.body == 'rate limit'
			assert err.headers[0].name == 'x-request-id'
		}
		return
	}
	assert false
}
