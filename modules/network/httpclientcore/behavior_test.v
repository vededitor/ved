// vtest vflags: -ownership
module httpclientcore

struct EchoClient {}
fn (echo &EchoClient) user_agent() ?string { return 'test' }
fn (echo &EchoClient) proxy() ?Url { return none }
fn (echo &EchoClient) send(request Request) !Response {
	assert request.method == 'POST'
	assert request.headers[0].name == 'Content-Type'
	assert request.headers[0].value == 'application/json'
	return Response{status: 200, body: request.body}
}

fn test_headers_and_consuming_builder() {
	headers := new_custom_headers([Header{name: 'x-test', value: 'one'}, Header{name: 'x-test', value: 'two'}])
	copy := headers.clone()
	assert headers.eq(&copy) && !headers.is_empty()
	assert headers.iter().len == 2
	request := new_request().uri('https://example.test').extra_headers(&headers).follow_redirects(RedirectPolicy{kind: .follow_limit, limit: 2}).timeout(42).body(AsyncBody{}) or { panic(err) }
	assert request.headers.len == 2
	assert request.headers[0].value == 'one' && request.headers[1].value == 'two'
	assert request.redirects.limit == 2
	assert (request.timeout or { panic('missing') }).milliseconds == 42
}

fn test_pending_transport_and_errors() {
	client := new_client(EchoClient{})
	url := 'https://example.test'
	task := client.post_json(&url, AsyncBody{bytes: 'body'.bytes()})
	response := task.run() or { panic(err) }
	assert response.status == 200 && response.body.bytes.bytestr() == 'body'
	blocked := new_client(new_blocked())
	bad := blocked.get(&url, AsyncBody{}, true)
	if _ := bad.run() { assert false }
	invalid := ''
	invalid_task := client.get(&invalid, AsyncBody{}, false)
	if _ := invalid_task.run() { assert false }
}

fn test_base_url_mappings_and_queries() {
	mut client := new_with_parsed_url(new_client(new_blocked()), 'https://staging.zed.dev', none)
	path := '/models'
	query := [QueryPair{name: 'a b', value: 'x/y'}]
	api := client.build_zed_api_url(&path, &query) or { panic(err) }
	assert api.value == 'https://api-staging.zed.dev/models?a+b=x%2Fy'
	cloud := client.build_zed_cloud_url(&path) or { panic(err) }
	assert cloud.value == 'https://cloud.zed.dev/models'
	llm := client.build_zed_llm_url(&path, &query) or { panic(err) }
	assert llm.value.starts_with('https://llm-staging.zed.dev/')
	client.set_base_url('http://localhost:3000')
	local := client.build_zed_cloud_url_with_query(&path, &query) or { panic(err) }
	assert local.value == 'http://localhost:8787/models?a+b=x%2Fy'
	assert client.base_url() == 'http://localhost:3000'
}
