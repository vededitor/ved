// vtest vflags: -ownership
module oauthcallback

#include "@VMODROOT/modules/network/oauthcallback/handle_probe.h"
fn C.oauth_handle_reset()
fn C.oauth_handle_close(u64)
fn C.oauth_handle_count(u64) int
fn release_test_handle(id u64) { C.oauth_handle_close(id) }
fn handle(id u64) NativeHandle { return NativeHandle{id: id, release: release_test_handle} }

struct TestHost {
mut:
	busy_remaining int
	fatal_bind bool
	non_bind_error_code_one bool
	non_tcp bool
	bind_ports []u16
	tasks []CallbackTask
	requests []string
	responses []Response
	completions []CallbackCompletion
	cancelled bool
	receive_error bool
	response_error bool
	malformed_url bool
	resolve_error bool
	read_error bool
	now u64
	receive_overhead u64
	receive_timeouts []u64
	sleeps []u64
	connect_timeouts []u64
	read_timeouts []u64
	write_timeouts []u64
	read_limits []int
	writes []u8
	errors []string
	warnings []string
}
fn (mut host TestHost) bind(_ &string, port u16) !BoundServer {
	host.bind_ports << port
	if host.non_bind_error_code_one { return error_with_code('non-bind permission error', 1) }
	if host.fatal_bind { return BindError{kind: .other, detail: 'permission denied'} }
	if host.busy_remaining > 0 { host.busy_remaining--; return BindError{kind: .address_in_use, detail: 'address in use'} }
	return BoundServer{handle: handle(1), port: if host.non_tcp { ?u16(none) } else { ?u16(if port == 0 { u16(32123) } else { port }) }}
}
fn (mut _ TestHost) completion_channel() CompletionChannel { return CompletionChannel{sender: [handle(2)], receiver: [handle(3)]} }
fn (mut host TestHost) spawn(task CallbackTask) { host.tasks << task }
fn (mut host TestHost) now_ms() u64 { return host.now }
fn (mut host TestHost) sender_is_cancelled(_ u64) bool { return host.cancelled }
fn (mut host TestHost) recv_timeout(_ u64, timeout u64) !ReceivedRequest {
	host.receive_timeouts << timeout
	if host.receive_error { return error('read failed') }
	if host.requests.len == 0 { host.now += timeout + host.receive_overhead; return ReceivedRequest{} }
	url := host.requests.pop_left()
	return ReceivedRequest{requests: [Request{handle: handle(4), url: url}]}
}
fn (mut host TestHost) respond(_ u64, response Response) ! {
	host.responses << response
	if host.response_error { return error('write failed') }
}
fn (mut host TestHost) send_completion(_ u64, completion CallbackCompletion) { host.completions << completion }
fn (mut host TestHost) parse_url(url &string) !ParsedUrl {
	if host.malformed_url { return error('invalid URL') }
	raw := url.all_after('http://localhost')
	return ParsedUrl{path: raw.all_before('?'), query: if raw.contains('?') { ?string(raw.all_after('?')) } else { ?string(none) }}
}
fn (mut host TestHost) resolve_first(name &string, port u16) !ResolvedAddress {
	if host.resolve_error { return error('could not resolve ${*name}:${port}') }
	return ResolvedAddress{address: SocketAddress{text: '${*name}:${port}'}}
}
fn (mut host TestHost) connect_timeout(_ &SocketAddress, timeout u64) !NativeHandle { host.connect_timeouts << timeout; return handle(5) }
fn (mut host TestHost) set_read_timeout(_ u64, timeout u64) ! { host.read_timeouts << timeout }
fn (mut host TestHost) set_write_timeout(_ u64, timeout u64) ! { host.write_timeouts << timeout }
fn (mut host TestHost) write_all(_ u64, bytes &[]u8) ! { host.writes << *bytes }
fn (mut host TestHost) read_discard(_ u64, limit int) !int { host.read_limits << limit; if host.read_error { return error('ignored drain failure') }; return 0 }
fn (mut host TestHost) sleep_ms(duration u64) { host.sleeps << duration; host.now += duration }
fn (mut host TestHost) log_error(message &string) { host.errors << message.clone() }
fn (mut host TestHost) log_warning(message &string) { host.warnings << message.clone() }

fn test_query_duplicates_empty_values_errors_and_form_decoding() {
	query := 'code=first&code=&code=last%2B+%26&state=s%3Dt&unknown=x'
	params := parse_query(&query) or { panic(err) }
	assert params.code == 'last+ &' && params.state == 's=t'
	assert query.len > 0
	mut reason := ''
	missing := 'state=value'
	_ := parse_query(&missing) or { reason = err.msg(); OAuthCallbackParams{} }
	assert reason == "missing 'code' parameter in OAuth callback"
	missing_state := 'code=value&state='
	_ := parse_query(&missing_state) or { reason = err.msg(); OAuthCallbackParams{} }
	assert reason == "missing 'state' parameter in OAuth callback"
	failure := 'error=denied&error_description=a+b&error_description=&code=c&state=s'
	_ := parse_query(&failure) or { reason = err.msg(); OAuthCallbackParams{} }
	assert reason == 'OAuth authorization failed: denied (a b)'
	plain_error := 'error=denied'
	_ := parse_query(&plain_error) or { reason = err.msg(); OAuthCallbackParams{} }
	assert reason == 'OAuth authorization failed: denied (no description)'
	malformed := '%Q0%2%F0%90%80x%ED%A0%80%FF'
	assert form_decode(&malformed) == '%Q0%2�x����'
	unicode := '%E2%82%AC+%F0%9F%98%80'
	assert form_decode(&unicode) == '€ 😀'
}

fn test_html_matches_original_theme_and_escapes_both_fields() {
	title := '<Auth & "done">'
	message := "'safe' <script> café"
	page := oauth_callback_page(&title, &message, false)
	assert page.contains('<title>&lt;Auth &amp; &quot;done&quot;&gt; — Zed</title>')
	assert page.contains('&#x27;safe&#x27; &lt;script&gt; café')
	assert page.contains('#a6e3a1') && page.contains('<polyline')
	bad := oauth_callback_page(&title, &message, true)
	assert bad.contains('#f38ba8') && bad.contains('<line x1="18"')
	assert !bad.contains('<script>')
}

fn test_start_and_success_handoff_release_unique_resources() {
	C.oauth_handle_reset()
	mut host := TestHost{requests: ['/callback?code=auth&state=nonce']}
	mut started := start_oauth_callback_server(mut host) or { panic(err) }
	assert started.redirect_uri == 'http://127.0.0.1:32123/callback'
	assert host.bind_ports == [u16(0)] && host.tasks.len == 1
	task := host.tasks.pop()
	task.run(mut host)
	assert host.responses.len == 1 && host.responses[0].status == 200
	assert host.responses[0].headers[1].value == 'timeout=0,max=0'
	assert host.completions.len == 1
	params := (host.completions[0].params or { panic('missing params') }).clone()
	assert params.code == 'auth' && params.state == 'nonce'
	assert C.oauth_handle_count(1) == 1 && C.oauth_handle_count(2) == 1, 'listener=${C.oauth_handle_count(1)} sender=${C.oauth_handle_count(2)}'
	assert C.oauth_handle_count(4) == 1 && C.oauth_handle_count(3) == 0, 'request=${C.oauth_handle_count(4)} receiver=${C.oauth_handle_count(3)}'
	started.receiver.drop()
	assert C.oauth_handle_count(3) == 1
}

fn test_reserved_cancel_path_ignores_configured_path_and_response_failure() {
	C.oauth_handle_reset()
	mut host := TestHost{requests: ['/cancel?ignored=x'], response_error: true}
	config := OAuthCallbackServerConfig{path: '/auth/callback'}
	started := start_oauth_callback_server_with_config(&config, mut host) or { panic(err) }
	assert started.redirect_uri.ends_with('/auth/callback')
	task := host.tasks.pop(); task.run(mut host)
	assert host.responses[0].status == 200 && host.responses[0].body == 'Cancelled'
	assert host.responses[0].headers[1].value == 'close'
	assert host.completions[0].failure or { '' } == 'OAuth callback server was cancelled by another sign-in attempt'
	assert host.errors.len == 1
	assert C.oauth_handle_count(1) == 1 && C.oauth_handle_count(2) == 1, 'listener=${C.oauth_handle_count(1)} sender=${C.oauth_handle_count(2)}'
}

fn test_bad_path_missing_query_and_malformed_url_complete_with_generic_html() {
	for request in ['/other?code=c&state=s', '/callback', '/callback?error=denied'] {
		mut host := TestHost{requests: [request.clone()]}
		_ := start_oauth_callback_server(mut host) or { panic(err) }
		task := host.tasks.pop(); task.run(mut host)
		assert host.responses[0].status == 400
		assert host.responses[0].body.contains('Please try again from Zed.')
		assert host.completions[0].failure != none && host.completions[0].params == none
	}
	mut host := TestHost{requests: ['/callback?code=c&state=s'], malformed_url: true}
	_ := start_oauth_callback_server(mut host) or { panic(err) }
	task := host.tasks.pop(); task.run(mut host)
	assert (host.completions[0].failure or { '' }).starts_with('malformed callback request URL')
}

fn test_timeout_receiver_cancellation_and_io_error_close_without_spurious_response() {
	for mode in 0 .. 3 {
		C.oauth_handle_reset()
		mut host := TestHost{cancelled: mode == 0, receive_error: mode == 2}
		_ := start_oauth_callback_server(mut host) or { panic(err) }
		task := host.tasks.pop(); task.run(mut host)
		assert host.responses.len == 0
		assert host.completions.len == if mode == 2 { 1 } else { 0 }
		if mode == 1 { assert host.now == callback_timeout_ms }
		assert C.oauth_handle_count(1) == 1 && C.oauth_handle_count(2) == 1, 'listener=${C.oauth_handle_count(1)} sender=${C.oauth_handle_count(2)}'
	}
}

fn test_bind_retries_cancel_once_then_fallback_and_native_timeouts() {
	C.oauth_handle_reset()
	mut host := TestHost{busy_remaining: 10, read_error: true}
	config := OAuthCallbackServerConfig{preferred_port: 1455, fallback_port: 8765}
	_ := bind_callback_server(&config, mut host) or { panic(err) }
	assert host.bind_ports.len == 11 && host.bind_ports[10] == 8765
	assert host.sleeps.len == 10 && host.connect_timeouts == [u64(2000)]
	assert host.read_timeouts == [u64(2000)] && host.write_timeouts == [u64(2000)]
	assert host.read_limits == [64]
	assert host.writes.bytestr() == 'GET /cancel HTTP/1.1\r\nHost: 127.0.0.1:1455\r\nConnection: close\r\n\r\n'
	assert host.warnings.len == 1 && C.oauth_handle_count(5) == 1
	mut fatal := TestHost{fatal_bind: true}
	name := 'localhost'
	mut message := ''
	_ := try_bind_with_cancel(&name, 90, mut fatal) or { message = err.msg(); BoundServer{handle: handle(6)} }
	assert fatal.bind_ports.len == 1 && fatal.sleeps.len == 0 && fatal.writes.len == 0
	assert message.contains('permission denied')
}

fn test_failed_cancel_does_not_prevent_rebind_and_non_tcp_releases_listener() {
	mut retry := TestHost{busy_remaining: 1, resolve_error: true}
	name := 'localhost'
	_ := try_bind_with_cancel(&name, 1455, mut retry) or { panic(err) }
	assert retry.bind_ports.len == 2 && retry.warnings.len == 1 && retry.sleeps.len == 1
	C.oauth_handle_reset()
	mut host := TestHost{non_tcp: true}
	mut message := ''
	_ := start_oauth_callback_server(mut host) or { message = err.msg(); StartedServer{receiver: handle(6)} }
	assert message == 'server not bound to a TCP address'
	assert host.tasks.len == 0 && C.oauth_handle_count(1) == 1
}

fn test_non_bind_error_with_matching_numeric_code_does_not_cancel_or_retry() {
	mut host := TestHost{non_bind_error_code_one: true}
	name := 'localhost'
	if server := try_bind_with_cancel(&name, 1455, mut host) {
		drop_owned(server)
		assert false, 'a non-bind error must be returned immediately'
	} else {
		assert err.msg() == 'Failed to bind loopback listener for OAuth callback on localhost:1455: non-bind permission error'
	}
	assert host.bind_ports == [u16(1455)]
	assert host.sleeps.len == 0 && host.connect_timeouts.len == 0
	assert host.writes.len == 0 && host.warnings.len == 0
}

fn test_callback_timeout_across_clock_rollover() {
	C.oauth_handle_reset()
	mut host := TestHost{ now: max_u64 - 250 }
	_ := start_oauth_callback_server(mut host) or { panic(err) }
	task := host.tasks.pop()
	task.run(mut host)
	assert host.receive_timeouts.len == 240
	assert host.now == callback_timeout_ms - 251
	assert host.completions.len == 0 && host.responses.len == 0
	assert C.oauth_handle_count(1) == 1 && C.oauth_handle_count(2) == 1
}

fn test_callback_wait_is_limited_to_remaining_time() {
	mut host := TestHost{ now: 123, receive_overhead: 1 }
	_ := start_oauth_callback_server(mut host) or { panic(err) }
	task := host.tasks.pop()
	task.run(mut host)
	assert host.receive_timeouts.len == 240
	assert host.receive_timeouts[0] == 500
	assert host.receive_timeouts.last() == 261
	assert host.now == 123 + callback_timeout_ms + 1
}
