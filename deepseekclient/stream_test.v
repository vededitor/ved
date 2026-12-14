// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -enable-globals -ownership
module deepseekclient

__global (
	line_index int
	client_releases int
	body_releases int
)

fn release_fixture(id u64) {
	if id == 1 { client_releases++ } else { body_releases++ }
}

fn fixture_line(lease &NativeLease) !LineRead {
	assert lease.id == 2
	line_index++
	return match line_index {
		1 { LineRead{line: ': ping\n'} }
		2 { LineRead{line: 'data: [DONE]\r\n'} }
		3 { LineRead{line: 'data: bad\n'} }
		4 { return error('read failed') }
		5 { LineRead{line: 'data: {"id":"x","object":"chunk","created":1,"model":"flash","choices":[]}\r\n'} }
		else { LineRead{end: true} }
	}
}

fn fixture_build(_ &NativeLease, request HttpRequest) !HttpRequest {
	assert request.method == 'POST'
	assert request.url == 'https://example.invalid/chat/completions'
	assert request.headers[0].value == 'application/json'
	assert request.headers[1].value == 'Bearer example'
	assert request.headers[2].name == 'X-Test'
	assert request.body.contains('"stream":true')
	return request
}

fn fixture_error_body(_ &NativeLease) ![]u8 {
	return 'unavailable'.bytes()
}

fn fixture_send(_ &NativeLease, request HttpRequest) !HttpResponse {
	if request.body.contains('"model":"error"') {
		return response(503, '503 Service Unavailable', Body{
			owner: native_lease(2, release_fixture)
			read_all: fixture_error_body
		})
	}
	return response(200, 'OK', Body{
		owner: native_lease(2, release_fixture)
		read_line: fixture_line
	})
}

fn fixture_stream(model string) !EventStream {
	client := HttpClient{
		owner: native_lease(1, release_fixture)
		build: fixture_build
		send: fixture_send
	}
	url := 'https://example.invalid'
	key := '\u2003example\t'
	headers := [Header{name: 'X-Test', value: 'mock'}]
	return stream_completion(&client, &url, &key, Request{model: model, stream: true}, &headers)
}

fn consume_fixture_stream() ! {
	mut stream := fixture_stream('flash')!
	assert client_releases == 1
	assert body_releases == 0
	mut failures := 0
	for _ in 0 .. 2 {
		stream.next() or {
			if failures == 1 { assert err.msg() == 'read failed' }
			failures++
			continue
		}
	}
	assert failures == 2
	item := stream.next()!
	event := item.event or { return error('missing event') }
	assert event.id == 'x'
	assert stream.next()!.end
}

fn test_stream_outlives_client_and_recovers_after_errors() {
	client_releases = 0
	body_releases = 0
	line_index = 0
	consume_fixture_stream()!
	assert body_releases == 1
}

fn test_http_failure_propagates_status_and_releases_body() {
	client_releases = 0
	body_releases = 0
	fixture_stream('error') or {
		assert err.msg() == 'Failed to connect to DeepSeek API: 503 Service Unavailable unavailable'
		assert client_releases == 1
		assert body_releases == 1
		return
	}
	assert false
}
