// vtest vflags: -ownership
module reqwestclient

struct Counters {
mut:
	contexts_released  int
	clients_created    int
	clients_released   int
	runtimes_created   int
	runtimes_released  int
	current_handles    int
	runtime_fallbacks  int
	proxy_errors       int
	no_proxy_calls     int
	current_runtime    bool
	fail_runtime       bool
	configs            []ClientBuilder
	readers_created    int
	readers_released   int
	read_polls         int
	starts             int
	request_polls      int
	pending_released   int
	aborts             int
	transport_error    bool
	join_error         bool
	start_error        bool
	malformed_response bool
	request_method     string
	request_uri        string
	request_headers    []Header
	request_bytes      []u8
	request_body_kind  BodyKind
	request_redirect   ?u64
	request_timeout    ?Duration
}

fn context_release(id u64) {
	mut state := unsafe { &Counters(voidptr(id)) }
	state.contexts_released++
}

fn client_release(id u64) {
	mut state := unsafe { &Counters(voidptr(id)) }
	state.clients_released++
}

fn runtime_release(id u64) {
	mut state := unsafe { &Counters(voidptr(id)) }
	state.runtimes_released++
}

fn make_client(id u64, configuration &ClientBuilder) !NativeClient {
	mut state := unsafe { &Counters(voidptr(id)) }
	state.clients_created++
	state.configs << configuration.clone()
	return native_client(native_handle(id, client_release), ClientApi{ start: start_request })
}

fn try_current(id u64) ?NativeHandle {
	mut state := unsafe { &Counters(voidptr(id)) }
	if !state.current_runtime { return none }
	state.current_handles++
	return native_handle(id, runtime_release)
}

fn make_runtime(id u64, workers u32, enable_all bool) !NativeHandle {
	mut state := unsafe { &Counters(voidptr(id)) }
	assert workers == 1 && enable_all
	if state.fail_runtime { return error('runtime creation failed') }
	state.runtimes_created++
	return native_handle(id, runtime_release)
}

fn log_runtime(id u64) {
	mut state := unsafe { &Counters(voidptr(id)) }
	state.runtime_fallbacks++
}

fn validate_proxy_fixture(_ u64, url &Url) ! {
	if url.text.contains('reject') { return error('invalid proxy') }
}

fn no_proxy_fixture(id u64) ?string {
	mut state := unsafe { &Counters(voidptr(id)) }
	state.no_proxy_calls++
	return 'localhost,.example'
}

fn log_proxy_fixture(id u64, _ &Url, message &string) {
	mut state := unsafe { &Counters(voidptr(id)) }
	assert message.contains('invalid proxy')
	state.proxy_errors++
}

fn make_services(state &Counters) Services {
	return services(native_handle(u64(voidptr(state)), context_release), ClientFactoryApi{ build: make_client, validate_proxy: validate_proxy_fixture, no_proxy: no_proxy_fixture, log_proxy_error: log_proxy_fixture }, RuntimeFactoryApi{ try_current: try_current, create: make_runtime, log_fallback: log_runtime })
}

fn exercise_configuration(state &Counters) {
	service := make_services(state)
	copy := service.clone()
	plain := new(&service)
	assert plain.proxy() == none && plain.user_agent() == none
	agent := 'Zed/1.0'
	agent_client := user_agent(&agent, &copy) or { panic(err) }
	// The source user_agent-only constructor configures the native header but
	// From<reqwest::Client> leaves its exposed user_agent field as None.
	assert agent_client.user_agent() == none
	configured := proxy_user_agent_and_read_timeout(Url{ text: 'http://proxy.example:8080/' }, &agent, Duration{ seconds: 90, nanoseconds: 123 }, &service) or { panic(err) }
	assert (configured.proxy() or { panic('proxy') }).text == 'http://proxy.example:8080/'
	assert (configured.user_agent() or { panic('agent') }) == agent
	assert state.runtimes_created == 1 && state.runtime_fallbacks == 3
	assert state.configs[1].default_headers['user-agent'] == agent
	assert state.configs[2].preconfigured_tls && state.configs[2].rustls_tls
	assert (state.configs[2].no_proxy or { '' }) == 'localhost,.example'
	assert (state.configs[2].read_timeout or { panic('timeout') }).nanoseconds == 123
}

fn test_configuration_shared_runtime_and_owned_teardown() {
	configuration := builder(none)
	assert configuration.connect_timeout.seconds == 10
	assert configuration.tcp_keepalive.seconds == 30 && configuration.pool_idle_timeout.seconds == 30
	assert configuration.http2_keep_alive_interval.seconds == 15 && configuration.http2_keep_alive_timeout.seconds == 10
	assert configuration.http2_keep_alive_while_idle && configuration.read_timeout == none
	mut state := Counters{}
	exercise_configuration(&state)
	assert state.clients_created == 3 && state.clients_released == 3
	assert state.runtimes_created == 1 && state.runtimes_released == 1
	assert state.contexts_released == 1
}

fn exercise_proxy_failure(state &Counters) {
	service := make_services(state)
	agent := 'Agent\t1'
	client := proxy_and_user_agent(Url{ text: 'http://reject.example/' }, &agent, &service) or { panic(err) }
	assert client.proxy() == none && (client.user_agent() or { '' }) == agent
	assert state.proxy_errors == 1 && state.no_proxy_calls == 0
	assert state.configs[0].preconfigured_tls && state.configs[0].proxy == none
	for invalid in ['bad\nagent', 'bad\ragent', '\x00', '\x7f'] {
		if _ := user_agent(&invalid, &service) {
			assert false
		}
	}
	assert state.clients_created == 1
}

fn test_proxy_rejection_fallback_and_header_validation() {
	mut state := Counters{}
	exercise_proxy_failure(&state)
	assert state.clients_released == 1 && state.contexts_released == 1
}

fn use_current_runtime(state &Counters) {
	service := make_services(state)
	client := new(&service)
	assert client.runtime.id() != 0
}

fn fail_runtime_creation(state &Counters) {
	service := make_services(state)
	agent := 'Agent'
	if _ := user_agent(&agent, &service) {
		assert false
	}
}

fn test_current_runtime_and_failed_initialization_cleanup() {
	mut current := Counters{ current_runtime: true }
	use_current_runtime(&current)
	assert current.current_handles == 1 && current.runtimes_created == 0 && current.runtime_fallbacks == 0
	assert current.runtimes_released == 1 && current.clients_released == 1
	mut failed := Counters{ fail_runtime: true }
	fail_runtime_creation(&failed)
	assert failed.clients_created == 1 && failed.clients_released == 1 && failed.contexts_released == 1
}

enum ReaderMode {
	sequence
	eof
	failure
	overrun
}

@[heap]
struct ReaderFixture {
	state &Counters @[required]
	mode  ReaderMode
mut:
	stage int
}

fn reader_release(id u64) {
	reader := unsafe { &ReaderFixture(voidptr(id)) }
	mut state := unsafe { reader.state }
	state.readers_released++
	unsafe { free(reader) }
}

fn read_fixture(id u64, mut destination []u8) !ReadPoll {
	mut reader := unsafe { &ReaderFixture(voidptr(id)) }
	mut state := unsafe { reader.state }
	state.read_polls++
	assert destination.all(it == 0)
	match reader.mode {
		.eof { return ReadPoll{ state: .ready } }
		.failure { return error('reader failed') }
		.overrun { return ReadPoll{ state: .ready, count: destination.len + 1 } }
		.sequence {
			reader.stage++
			if reader.stage == 1 {
				destination[0] = 99
				return ReadPoll{ state: .pending }
			}
			if reader.stage == 2 {
				destination[0] = `a`
				destination[2] = `b`
				return ReadPoll{ state: .ready, count: 3 }
			}
			return ReadPoll{ state: .ready }
		}
	}
}

fn make_reader(state &Counters, mode ReaderMode) AsyncReader {
	mut counters := unsafe { state }
	counters.readers_created++
	reader := &ReaderFixture{ state: state, mode: mode }
	return async_reader(native_handle(u64(voidptr(reader)), reader_release), read_fixture)
}

fn test_stream_pending_initialized_data_eof_and_single_release() {
	mut state := Counters{}
	mut stream := new_stream_reader(make_reader(&state, .sequence))
	assert (stream.poll_next() or { panic(err) }).state == .pending
	assert state.readers_released == 0
	chunk := stream.poll_next() or { panic(err) }
	assert chunk.state == .data && chunk.bytes == [u8(`a`), 0, `b`]
	assert (stream.poll_next() or { panic(err) }).state == .eof
	assert state.readers_released == 1
	assert (stream.poll_next() or { panic(err) }).state == .eof && state.read_polls == 3
}

fn test_stream_error_overrun_and_full_buffer() {
	mut state := Counters{}
	mut failed := new_stream_reader(make_reader(&state, .failure))
	if _ := failed.poll_next() {
		assert false
	}
	assert (failed.poll_next() or { panic(err) }).state == .eof && state.readers_released == 1
	mut invalid := new_stream_reader(make_reader(&state, .overrun))
	if _ := invalid.poll_next() {
		assert false
	}
	assert state.readers_released == 2
	mut reader := make_reader(&state, .eof)
	mut full := []u8{}
	before := state.read_polls
	assert (poll_read_buf(mut reader, mut full) or { panic(err) }).count == 0
	assert state.read_polls == before
	reader.drop()
	assert state.readers_released == 3
}

@[heap]
struct PendingFixture {
	state &Counters @[required]
mut:
	request OutgoingRequest
	stage   int
}

fn pending_release(id u64) {
	mut pending := unsafe { &PendingFixture(voidptr(id)) }
	mut state := unsafe { pending.state }
	state.pending_released++
	pending.request.drop()
	unsafe { free(pending) }
}

fn pending_abort(id u64) {
	pending := unsafe { &PendingFixture(voidptr(id)) }
	mut state := unsafe { pending.state }
	state.aborts++
}

fn start_request(client_id u64, runtime_id u64, request OutgoingRequest) !PendingRequest {
	assert client_id == runtime_id
	mut owned := request
	mut state := unsafe { &Counters(voidptr(client_id)) }
	state.starts++
	state.request_method = owned.method.clone()
	state.request_uri = owned.uri.clone()
	state.request_headers = clone_headers(&owned.headers)
	state.request_redirect = owned.redirect_limit
	state.request_timeout = owned.timeout
	state.request_body_kind = owned.body.kind
	state.request_bytes = owned.body.bytes.clone()
	if state.start_error {
		url := Url{ text: owned.uri.clone() }
		owned.drop()
		return HttpError{ message: 'start failed', url: url }
	}
	pending := &PendingFixture{ state: state, request: owned }
	return pending_request(native_handle(u64(voidptr(pending)), pending_release), PendingApi{ poll: poll_request, abort: pending_abort })
}

fn poll_request(id u64) ![]NativeResponse {
	mut pending := unsafe { &PendingFixture(voidptr(id)) }
	mut state := unsafe { pending.state }
	state.request_polls++
	if state.transport_error {
		return HttpError{ message: 'request failed', url: Url{ text: pending.request.uri.clone() } }
	}
	if state.join_error { return error('join failed') }
	pending.stage++
	if pending.stage == 1 { return []NativeResponse{cap: 3} }
	if state.malformed_response {
		first := native_response(200, 'HTTP/2', []Header{}, make_reader(state, .eof))
		second := native_response(200, 'HTTP/2', []Header{}, make_reader(state, .eof))
		return [first, second]
	}
	reader := make_reader(state, .eof)
	response := native_response(201, 'HTTP/2', [
		Header{ name: 'set-cookie', value: 'a=1'.bytes() },
		Header{ name: 'set-cookie', value: 'b=2'.bytes() },
		Header{ name: 'x-binary', value: [u8(0x80), 0xff] },
	], reader)
	return [response]
}

fn exercise_send(state &Counters) {
	service := make_services(state)
	client := new(&service)
	mut task := client.send(Request{
		method:   'POST'
		uri:      'https://server.example/path'
		headers:  [
			Header{ name: 'x-request', value: 'one'.bytes() },
			Header{ name: 'x-request', value: 'two'.bytes() },
		]
		redirect: RedirectPolicy{ kind: .follow_all }
		timeout:  Duration{ seconds: 7, nanoseconds: 12 }
		body:     bytes_body([
			u8(1),
			2,
		])
	})
	assert state.starts == 0
	assert (task.poll() or { panic(err) }).state == .pending
	assert state.request_method == 'POST' && state.request_uri == 'https://server.example/path'
	assert state.request_headers.len == 2
	assert state.request_headers[0].value == 'one'.bytes() && state.request_headers[1].value == 'two'.bytes()
	assert state.request_bytes == [u8(1), 2]
	assert (state.request_redirect or { 0 }) == 100 && (state.request_timeout or { Duration{} }).nanoseconds == 12
	mut done := task.poll() or { panic(err) }
	assert done.state == .ready && done.responses.len == 1
	assert done.responses[0].status == 201 && done.responses[0].version == 'HTTP/2' && done.responses[0].headers.len == 3
	assert done.responses[0].headers[0].name == 'set-cookie' && done.responses[0].headers[1].name == 'set-cookie'
	assert done.responses[0].headers[0].value == 'a=1'.bytes() && done.responses[0].headers[1].value == 'b=2'.bytes()
	assert done.responses[0].headers[2].value == [u8(0x80), 0xff]
	assert done.responses[0].body.kind == .reader && state.readers_released == 0
	assert state.aborts == 1 && state.pending_released == 1
	mut destination := []u8{len: 8}
	assert (done.responses[0].body.poll_read(mut destination) or { panic(err) }).count == 0
	assert state.readers_released == 0
	done.responses[0].drop()
	assert state.readers_released == 1
	if _ := task.poll() {
		assert false
	}
	assert state.aborts == 1
}

fn test_send_lazy_header_multiplicity_redirect_timeout_and_response() {
	mut state := Counters{}
	exercise_send(&state)
	assert state.clients_released == 1 && state.runtimes_released == 1 && state.contexts_released == 1
}

fn abandon_send(state &Counters, start bool) {
	service := make_services(state)
	client := new(&service)
	mut task := client.send(Request{ method: 'POST', uri: 'https://server.example', body: reader_body(make_reader(state, .sequence)), redirect: RedirectPolicy{ kind: .no_follow } })
	if start {
		assert (task.poll() or { panic(err) }).state == .pending
	}
	assert !task.finished
}

fn test_cancellation_before_and_after_spawn_releases_reader() {
	mut before := Counters{}
	abandon_send(&before, false)
	assert before.starts == 0 && before.aborts == 0 && before.readers_released == 1
	assert before.clients_released == 1 && before.runtimes_released == 1
	mut after := Counters{}
	abandon_send(&after, true)
	assert after.starts == 1 && after.aborts == 1 && after.pending_released == 1 && after.readers_released == 1
	assert (after.request_redirect or { 9 }) == 0
}

fn fail_send(state &Counters, transport bool) {
	service := make_services(state)
	client := new(&service)
	mut task := client.send(Request{ method: 'GET', uri: 'https://server.example/?monkey=secret&key=&key=value', redirect: RedirectPolicy{ kind: .follow_limit, limit: 3 }, body: empty_body() })
	if _ := task.poll() {
		assert false
	} else {
		if transport {
			assert err.msg().contains('monkey=REDACTED&key=&key=REDACTED') && !err.msg().contains('secret')
		} else {
			assert err.msg() == 'join failed'
		}
	}
	assert state.aborts == 1 && state.pending_released == 1 && (state.request_redirect or { 0 }) == 3
}

fn test_transport_redaction_and_join_error_abort_cleanup() {
	mut transport := Counters{ transport_error: true }
	fail_send(&transport, true)
	assert transport.clients_released == 1 && transport.runtimes_released == 1
	mut join := Counters{ join_error: true }
	fail_send(&join, false)
	assert join.clients_released == 1 && join.runtimes_released == 1
}

fn reject_malformed_responses(state &Counters) {
	service := make_services(state)
	client := new(&service)
	mut task := client.send(Request{ method: 'GET', uri: 'https://server.example/', body: empty_body() })
	assert (task.poll() or { panic(err) }).state == .pending
	if _ := task.poll() {
		assert false
	} else {
		assert err.msg().contains('more than one response')
	}
	assert state.readers_created == 2 && state.readers_released == 2
	assert state.aborts == 1 && state.pending_released == 1 && task.finished
}

fn test_malformed_native_response_batch_drops_every_reader() {
	mut state := Counters{ malformed_response: true }
	reject_malformed_responses(&state)
	assert state.clients_released == 1 && state.runtimes_released == 1 && state.contexts_released == 1
}

fn reject_start_error(state &Counters) {
	service := make_services(state)
	client := new(&service)
	mut task := client.send(Request{ method: 'POST', uri: 'https://server.example/?monkey=secret&key=&key=value', body: reader_body(make_reader(state, .eof)) })
	if _ := task.poll() {
		assert false
	} else {
		assert err.msg().contains('start failed')
		assert err.msg().contains('monkey=REDACTED&key=&key=REDACTED') && !err.msg().contains('secret')
	}
	assert state.starts == 1 && state.request_polls == 0 && task.finished
	assert state.aborts == 0 && state.pending_released == 0
	assert state.readers_created == 1 && state.readers_released == 1
	assert state.request_uri.contains('secret')
}

fn test_start_http_error_redaction_and_consumed_request_cleanup() {
	mut state := Counters{ start_error: true }
	reject_start_error(&state)
	assert state.clients_released == 1 && state.runtimes_released == 1 && state.contexts_released == 1
}

fn test_redaction_unanchored_regex_empty_query_fragments_and_ownership() {
	for pair in [
		['https://a.test/?key=abc&x=2&key=def', 'https://a.test/?key=REDACTED&x=2&key=REDACTED'],
		['https://a.test/?monkey=abc&key=&KEY=x&%6bey=y',
			'https://a.test/?monkey=REDACTED&key=&KEY=x&%6bey=y'],
		['https://a.test/path#key=secret', 'https://a.test/path#key=secret'],
		['https://a.test/?key=&key=', 'https://a.test/?key=&key='],
	] {
		original := HttpError{ message: 'failed', url: Url{ text: pair[0].clone() } }
		redacted := redact_error(&original)
		assert (redacted.url or { panic('url') }).text == pair[1]
		assert (original.url or { panic('original') }).text == pair[0]
	}
	plain := HttpError{ message: 'no URL' }
	assert redact_error(&plain).msg() == 'no URL'
}
