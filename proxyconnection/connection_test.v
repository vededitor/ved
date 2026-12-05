// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module proxyconnection

import sync.arc

struct SocketState {
mut:
	chunks            [][]u8
	written           []u8
	live              int
	shutdowns         int
	flushes           int
	duplicate_failure bool
	read_failure      bool
	write_failure     bool
	zero_write        bool
	max_write         int
	timeouts          []i64
	nodelay_calls     int
}

struct TestSocket implements Drop {
mut:
	state   arc.Arc[SocketState]
	dropped bool
}

fn make_stream(state &arc.Arc[SocketState]) Stream {
	mut s := unsafe { state.get() }
	s.live++
	return new_stream(.tcp, TestSocket{ state: state.clone() })
}

fn (mut socket TestSocket) duplicate() !NativeSocket {
	mut s := unsafe { socket.state.get() }
	if s.duplicate_failure { return error('duplicate failed') }
	s.live++
	return TestSocket{ state: socket.state.clone() }
}

fn (mut socket TestSocket) set_read_timeout(millis ?u64) ! {
	mut s := unsafe { socket.state.get() }
	s.timeouts << if value := millis { i64(value) } else { i64(-1) }
}

fn (mut socket TestSocket) set_nodelay(_ bool) ! {
	mut s := unsafe { socket.state.get() }
	s.nodelay_calls++
}

fn (mut socket TestSocket) read(mut bytes []u8) !int {
	mut s := unsafe { socket.state.get() }
	if s.read_failure { return error('read failed') }
	if s.chunks.len == 0 { return 0 }
	chunk := s.chunks.pop_left()
	count := if chunk.len < bytes.len { chunk.len } else { bytes.len }
	for i in 0 .. count { bytes[i] = chunk[i] }
	if count < chunk.len { s.chunks.prepend(chunk[count..].clone()) }
	return count
}

fn (mut socket TestSocket) write(bytes &[]u8) !int {
	mut s := unsafe { socket.state.get() }
	if s.write_failure { return error('write failed') }
	if s.zero_write { return 0 }
	count := if s.max_write > 0 && s.max_write < bytes.len { s.max_write } else { bytes.len }
	s.written << (*bytes)[..count]
	return count
}

fn (mut socket TestSocket) flush() ! {
	mut s := unsafe { socket.state.get() }
	s.flushes++
}

fn (mut socket TestSocket) shutdown(how Shutdown) ! {
	assert how == .write
	mut s := unsafe { socket.state.get() }
	s.shutdowns++
}

fn (mut socket TestSocket) drop() {
	if socket.dropped { return }
	socket.dropped = true
	mut s := unsafe { socket.state.get() }
	s.live--
	socket.state.drop()
}

struct TestRelease implements Drop {}

fn (mut _ TestRelease) release(_ u64) {}

fn (mut _ TestRelease) drop() {}

struct TestJoin implements Drop {
	result  u64
	failure bool
}

fn (mut task TestJoin) wait() !u64 {
	if task.failure { return error('panic') }
	return task.result
}

fn (mut _ TestJoin) drop() {}

struct TestHost {
mut:
	any_host        bool
	allowed         bool = true
	forbidden       bool
	route_error     bool
	bypass          bool
	closed_events   bool
	spawn_failure   bool
	join_failure    bool
	ip_literal      bool
	now             u64
	events          []ProxyEvent
	debug           []string
	warnings        []string
	calls           []string
	dialed          []string
	fail_addresses  []string
	remote          arc.Arc[SocketState] = arc.new(SocketState{})
	urls            map[string]Url
	request_method  ?string = 'GET'
	request_target  ?string = '/'
	request_headers []Header
	complete        bool = true
	malformed       bool
	response_status ?u16    = 200
	response_reason ?string = 'OK'
}

fn text_option(value ?string) ?string {
	if value != none { return value.clone() }
	return none
}

fn url_clone(url &Url) Url {
	return Url{ host: text_option(url.host), port: url.port, known_default_port: url.known_default_port, path: url.path.clone(), query: text_option(url.query) }
}

fn (mut h TestHost) parse_request(_ &[]u8, capacity int) !HttpRequestHead {
	assert capacity == 64
	if h.malformed { return error('malformed') }
	return HttpRequestHead{ complete: h.complete, method: text_option(h.request_method), target: text_option(h.request_target), minor_version: 1, headers: h.request_headers.clone() }
}

fn (mut h TestHost) parse_response(_ &[]u8, capacity int) !HttpResponseHead {
	assert capacity == 16
	return HttpResponseHead{ status: h.response_status, reason: text_option(h.response_reason) }
}

fn (mut h TestHost) parse_url(text &string) !Url {
	if *text !in h.urls { return error('invalid URL') }
	value := h.urls[*text]
	return url_clone(&value)
}

fn (mut h TestHost) is_ip(text &string) bool {
	return h.ip_literal || *text in ['127.0.0.1', '::1']
}

fn (mut h TestHost) allows_any(_ u64) bool { return h.any_host }

fn (mut h TestHost) allows(_ u64, _ &string) bool { return h.allowed }

fn (mut h TestHost) pinned_resolve(_ u64, name &string, port u16) PinnedResult {
	h.calls << 'pin:${*name}:${port}'
	if h.forbidden { return PinnedResult{ forbidden_host: name.clone() } }
	if h.route_error { return PinnedResult{ error_message: 'dns failed' } }
	return PinnedResult{ addresses: [SocketAddress{ ip: '198.51.100.7', port: port }] }
}

fn (mut h TestHost) upstream_bypasses(_ &UpstreamProxy, _ &string, _ u16) bool { return h.bypass }

fn (mut h TestHost) upstream_display(upstream &UpstreamProxy) string {
	return '${upstream.host}:${upstream.port}'
}

fn (mut h TestHost) resolve_upstream(name &string, port u16) ![]SocketAddress {
	h.calls << 'resolve:${*name}'
	return [SocketAddress{ ip: '192.0.2.9', port: port }]
}

fn (mut h TestHost) connect_timeout(address &SocketAddress, millis u64) !Stream {
	assert millis == 30000
	h.dialed << '${address.ip}:${address.port}'
	if address.ip in h.fail_addresses { return error('unreachable') }
	return make_stream(&h.remote)
}

fn (mut h TestHost) human_explanation(reason &DenyReason) string { return reason.value.clone() }

fn (mut h TestHost) proxy_status_error(_ &DenyReason) string { return 'destination_ip_prohibited' }

fn (mut h TestHost) send_event(_ u64, event ProxyEvent) ! {
	if h.closed_events {
		drop_owned(event)
		return error('closed')
	}
	h.events << event
}

fn (mut h TestHost) now_nanos() u64 {
	h.now += 1500000
	return h.now
}

fn (mut h TestHost) spawn_pump(job PumpJob, name &string, stack_size u64) !PumpJoin {
	assert *name == 'http-proxy-pump-out' && stack_size == 128 * 1024
	if h.spawn_failure {
		drop_owned(job)
		return error('spawn failed')
	}
	result := job.run()
	return pump_join(TestJoin{ result: result, failure: h.join_failure })
}

fn (mut h TestHost) log_debug(message &string) { h.debug << message.clone() }

fn (mut h TestHost) log_warning(message &string) { h.warnings << message.clone() }

fn runtime(upstream ?UpstreamProxy) arc.Arc[RuntimeState] {
	return arc.new(RuntimeState{ allowlist: native_handle(1, TestRelease{}), events: native_handle(2, TestRelease{}), upstream: upstream })
}

fn test_request_headers_delimiter_crosses_reads_and_retains_body() {
	state := arc.new(SocketState{ chunks: ['GET / HTTP/1.1\r\nX: y\r\n\r'.bytes(), '\nbody'.bytes()] })
	mut client := make_stream(&state)
	result := read_request_headers(mut client) or { panic(err) }
	assert result.bytes[result.end..].bytestr() == 'body'
	assert result.bytes[..result.end].bytestr().ends_with('\r\n\r\n')
}

fn test_header_limit_and_eof_are_errors() {
	state := arc.new(SocketState{ chunks: [[]u8{len: 65537, init: `x`}] })
	mut client := make_stream(&state)
	read_request_headers(mut client) or { assert err.msg().contains('exceed 65536') }
	empty := arc.new(SocketState{})
	mut closed := make_stream(&empty)
	read_request_headers(mut closed) or { assert err.msg().contains('closed before') }
}

fn test_authority_default_ports_and_normalization() {
	mut h := TestHost{ urls: {
		'http://Example.COM': Url{ host: 'example.com', known_default_port: 80, path: '/' }
		'http://[::1]':       Url{ host: '[::1]', known_default_port: 80, path: '/' }
	} }
	target := 'Example.COM:80'
	destination := parse_authority_form(&target, mut h) or { panic(err) }
	assert destination.ip == 'example.com' && destination.port == 80
	ipv6 := '[::1]:443'
	assert (parse_authority_form(&ipv6, mut h) or { panic(err) }).port == 443
	raw := '[::1]'
	assert normalize_host(&raw) == '::1'
	dotted := 'Example.COM...'
	assert normalize_host(&dotted) == 'Example.COM'
	missing := 'example.com'
	parse_authority_form(&missing, mut h) or {
		assert err.msg().contains('must include a port')
		return
	}
	assert false
}

fn test_absolute_request_rewrite_strips_proxy_credentials() {
	url := Url{ host: '[::1]', port: 8080, path: '/path', query: 'q=one' }
	method := 'POST'
	headers := [Header{ name: 'hOsT', value: 'wrong.example'.bytes() },
		Header{ name: 'Proxy-Authorization', value: 'secret'.bytes() },
		Header{ name: 'Proxy-Connection', value: 'keep-alive'.bytes() },
		Header{ name: 'X-Trace', value: 'yes'.bytes() }]
	bytes := build_origin_form_request(&method, &url, none, &headers)
	assert bytes.bytestr() == 'POST /path?q=one HTTP/1.1\r\nHost: [::1]:8080\r\nX-Trace: yes\r\n\r\n'
}

fn test_parse_connect_absolute_and_origin_dispatch() {
	mut h := TestHost{ request_method: 'connect', request_target: 'example.com:443', urls: {
		'http://example.com':   Url{ host: 'example.com', known_default_port: 80, path: '/' }
		'http://example.com/a': Url{ host: 'example.com', known_default_port: 80, path: '/a' }
	} }
	bytes := 'request'.bytes()
	connected := parse(&bytes, mut h) or { panic(err) }
	assert connected.kind == .connect && connected.port == 443
	h.request_method = 'GET'
	h.request_target = 'http://example.com/a'
	absolute := parse(&bytes, mut h) or { panic(err) }
	assert absolute.request_bytes.bytestr().starts_with('GET /a HTTP/1.1')
	h.request_target = '/a'
	h.request_headers = [Header{ name: 'Host', value: ' example.com '.bytes() }]
	origin := parse(&bytes, mut h) or { panic(err) }
	assert origin.request_bytes == bytes && origin.port == 80
}

fn test_policy_and_route_keep_allowlist_and_pinned_dns_boundaries() {
	mut h := TestHost{}
	state := runtime(none)
	ip := '127.0.0.1'
	denied := policy_denial(&ip, 80, state.get(), mut h) or { panic('expected denial') }
	assert denied.kind == .ip_literal_rejected
	h.any_host = true
	assert policy_denial(&ip, 80, state.get(), mut h) == none
	name := 'example.com'
	route := plan_route(&name, 443, state.get(), mut h)
	assert route is Route
	if route is Route {
		assert route.addresses[0].ip == '198.51.100.7'
	}
	h.forbidden = true
	blocked := plan_route(&name, 443, state.get(), mut h)
	assert blocked is RouteDenied
	chained := runtime(UpstreamProxy{ host: 'proxy', port: 3128 })
	h.calls.clear()
	via := plan_route(&name, 443, chained.get(), mut h)
	assert via is Route
	assert h.calls.len == 0
	h.bypass = true
	_ = plan_route(&name, 443, chained.get(), mut h)
	assert h.calls[0] == 'pin:example.com:443'
}

fn test_connect_to_any_preserves_attempt_order() {
	mut h := TestHost{ fail_addresses: ['192.0.2.1'] }
	addresses := [SocketAddress{ ip: '192.0.2.1', port: 80 }, SocketAddress{ ip: '192.0.2.2', port: 80 }]
	name := 'example.com'
	mut stream := connect_to_any(&addresses, &name, 80, mut h) or { panic(err) }
	assert h.dialed == ['192.0.2.1:80', '192.0.2.2:80']
	stream.drop()
	assert h.remote.get().live == 0
}

fn test_upstream_connect_auth_timeout_and_leftover() {
	remote := arc.new(SocketState{ chunks: ['HTTP/1.1 200 OK\r\n\r\nearly'.bytes()] })
	mut h := TestHost{ remote: remote.clone() }
	upstream := UpstreamProxy{ host: 'proxy', port: 3128, auth: Credentials{ user: 'name', password: 'pass' } }
	name := 'example.com'
	mut opened := connect_via_upstream(&name, 443, &upstream, mut h) or { panic(err) }
	assert opened.leftover.bytestr() == 'early'
	assert remote.get().written.clone().bytestr() == 'CONNECT example.com:443 HTTP/1.1\r\nHost: example.com:443\r\nProxy-Authorization: Basic bmFtZTpwYXNz\r\n\r\n'
	assert remote.get().timeouts == [i64(30000), -1]
	mut stream := opened.streams.pop()
	stream.drop()
	assert remote.get().live == 0
}

fn test_denial_response_and_event_sanitization() {
	client_state := arc.new(SocketState{})
	mut client := make_stream(&client_state)
	mut h := TestHost{}
	state := runtime(none)
	reason := DenyReason{ kind: .host_not_in_allowlist, value: 'host "quoted"\r\nblocked' }
	deny_request(mut client, state.get(), 'host', 80, RequestMethod{ kind: .http, verb: 'GET' }, reason, mut h) or { panic(err) }
	text := client_state.get().written.clone().bytestr()
	assert text.starts_with('HTTP/1.1 511 Network Authentication Required\r\n')
	assert text.contains('details="host \'quoted\'  blocked"')
	assert h.events.len == 1 && h.events[0].outcome == .denied
}

fn test_bidirectional_pump_partial_writes_counts_and_owner_release() {
	client := arc.new(SocketState{ chunks: ['upload'.bytes()], max_write: 2 })
	remote := arc.new(SocketState{ chunks: ['download'.bytes()], max_write: 3 })
	mut h := TestHost{}
	counts := pump_bidir(make_stream(&client), make_stream(&remote), mut h)
	assert counts.to_remote == 6 && counts.from_remote == 8
	assert client.get().written.clone().bytestr() == 'download' && remote.get().written.clone().bytestr() == 'upload'
	assert client.get().shutdowns == 1 && remote.get().shutdowns == 1
	assert client.get().live == 0 && remote.get().live == 0
}

fn test_pump_spawn_and_clone_failures_release_every_make_stream() {
	client := arc.new(SocketState{})
	remote := arc.new(SocketState{})
	mut h := TestHost{ spawn_failure: true }
	counts := pump_bidir(make_stream(&client), make_stream(&remote), mut h)
	assert counts.to_remote == 0 && counts.from_remote == 0
	assert client.get().live == 0 && remote.get().live == 0
	mut c := unsafe { client.get() }
	c.duplicate_failure = true
	h.spawn_failure = false
	_ = pump_bidir(make_stream(&client), make_stream(&remote), mut h)
	assert client.get().live == 0 && remote.get().live == 0
}

fn test_full_connect_pipeline_replays_initial_bytes_and_consumes_state() {
	client := arc.new(SocketState{ chunks: [
		'CONNECT example.com:443 HTTP/1.1\r\n\r\nbody'.bytes(),
		'tail'.bytes(),
	] })
	remote := arc.new(SocketState{ chunks: ['reply'.bytes()] })
	mut h := TestHost{ remote: remote.clone(), request_method: 'CONNECT', request_target: 'example.com:443', urls: {
		'http://example.com': Url{ host: 'example.com', known_default_port: 80, path: '/' }
	} }
	state := runtime(none)
	weak := state.downgrade()
	handle(make_stream(&client), state, mut h) or { panic(err) }
	assert weak.upgrade() == none
	assert client.get().timeouts == [i64(60000), -1]
	assert client.get().written.clone().bytestr() == 'HTTP/1.1 200 Connection established\r\n\r\nreply'
	assert remote.get().written.clone().bytestr() == 'bodytail'
	assert h.events.len == 2 && h.events[1].bytes_to_remote == 8 && h.events[1].bytes_from_remote == 5 && h.events[1].duration_ms == 1
	assert client.get().live == 0 && remote.get().live == 0
}

fn test_http_forward_counts_headers_and_body_without_connect_ack() {
	client := arc.new(SocketState{ chunks: ['tail'.bytes()] })
	remote := arc.new(SocketState{ chunks: ['response'.bytes()] })
	mut h := TestHost{ remote: remote.clone() }
	state := runtime(none)
	headers := 'GET / HTTP/1.1\r\nHost: example.com\r\n\r\n'.bytes()
	body := 'body'.bytes()
	expected := u64(headers.len + body.len + 4)
	handle_http_forward(make_stream(&client), 'GET', 'example.com', 80, headers, body, state.get(), mut h) or { panic(err) }
	assert client.get().written.clone().bytestr() == 'response'
	assert remote.get().written.clone().bytestr().ends_with('\r\n\r\nbodytail')
	assert h.events[1].bytes_to_remote == expected && h.events[1].bytes_from_remote == 8
}

fn test_routing_errors_close_silently_and_event_delivery_failure_is_ignored() {
	client := arc.new(SocketState{})
	mut h := TestHost{ route_error: true }
	state := runtime(none)
	handle_connect(make_stream(&client), 'example.com', 443, []u8{}, state.get(), mut h) or { panic(err) }
	assert client.get().live == 0 && client.get().written.len == 0 && h.events.len == 0
	h.route_error = false
	h.closed_events = true
	handle_connect(make_stream(&client), 'example.com', 443, []u8{}, state.get(), mut h) or { panic(err) }
	assert h.events.len == 0 && client.get().live == 0
}

fn test_copy_failure_does_not_count_unwritten_bytes_and_half_closes() {
	from := arc.new(SocketState{ chunks: ['data'.bytes()] })
	to := arc.new(SocketState{ write_failure: true })
	assert copy_one_way(make_stream(&from), make_stream(&to)) == 0
	assert to.get().shutdowns == 1 && from.get().live == 0 && to.get().live == 0
}
