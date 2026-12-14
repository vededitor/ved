module proxyhandshakestate

import modules.network.proxyhandshake

// A typed test adapter for httparse's result contract; the production module
// deliberately does not substitute this limited parser for the external crate.
fn fixture_http(input &[]u8, capacity int) !HttpHead {
	assert capacity == 64
	text := input.bytestr()
	end := text.index('\r\n\r\n') or { return HttpHead{} }
	head := text[..end]
	lines := head.split('\r\n')
	if lines.len == 0 || !lines[0].starts_with('HTTP/1.1 ') { return error('invalid HTTP version') }
	if lines.len - 1 > capacity { return error('too many headers') }
	line := lines[0]
	if line.len < 12 { return error('invalid status') }
	mut code := u16(0)
	for c in line[9..12].bytes() {
		if c < `0` || c > `9` { return error('invalid status') }
		code = code * 10 + u16(c - `0`)
	}
	return HttpHead{ complete: true, consumed: end + 4, code: code }
}

fn absent_status(_ &[]u8, _ int) !HttpHead { return HttpHead{ complete: true, consumed: 0 } }

fn spec(scheme proxyhandshake.ProxyScheme, auth bool) proxyhandshake.ProxySpec {
	return proxyhandshake.ProxySpec{
		scheme:      scheme
		host:        'proxy'
		port:        1080
		credentials: if auth {
			?proxyhandshake.Credentials(proxyhandshake.Credentials{'user', 'pass'})
		} else {
			none
		}
	}
}

struct Conversation {
	sends    [][]u8
	leftover []u8
}

fn run(spec &proxyhandshake.ProxySpec, target &Target, server &[]u8, chunk_size int) !Conversation {
	mut handshake := new_with_parser(spec, target, &HttpParser{ parse: fixture_http })!
	mut sends := [][]u8{}
	mut cursor := 0
	mut pending := []u8{}
	for _ in 0 .. 100000 {
		step := handshake.advance(&pending)!
		pending = []u8{}
		match step.kind {
			.send { sends << step.bytes }
			.need_more_input {
				assert cursor < server.len
				end := if cursor + chunk_size < server.len {
					cursor + chunk_size
				} else {
					server.len
				}
				pending = server[cursor..end].clone()
				cursor = end
			}
			.done {
				mut leftover := step.bytes.clone()
				leftover << server[cursor..]
				return Conversation{sends, leftover}
			}
		}
	}
	return error('handshake stalled')
}

fn test_http_request_status_and_leftover() {
	sp := spec(.http, false)
	target := domain('cloud.example.com', 443)
	response := 'HTTP/1.1 200 Connection Established\r\n\r\ntunnel-bytes'.bytes()
	result := run(&sp, &target, &response, response.len) or { panic(err) }
	assert result.sends.len == 1
	request := result.sends[0].bytestr()
	assert request.starts_with('CONNECT cloud.example.com:443 HTTP/1.1\r\n')
	assert request.contains('Host: cloud.example.com:443\r\n')
	assert request.ends_with('\r\n\r\n')
	assert result.leftover.bytestr() == 'tunnel-bytes'
	bad := 'HTTP/1.1 407 Authentication Required\r\nProxy-Authenticate: Basic\r\n\r\n'.bytes()
	run(&sp, &target, &bad, 64) or {
		assert err.code() == int(proxyhandshake.ErrorKind.http_connect_refused)
		return
	}
	assert false
}

fn test_http_basic_auth_and_ipv6_display() {
	sp := spec(.https, true)
	target := ipv6([u8(0x20), 1, 0x0d, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]!, 443)
	response := 'HTTP/1.1 204 Connected\r\n\r\n'.bytes()
	result := run(&sp, &target, &response, 1) or { panic(err) }
	request := result.sends[0].bytestr()
	assert request.starts_with('CONNECT [2001:db8::1]:443 HTTP/1.1\r\n')
	assert request.contains('Proxy-Authorization: Basic dXNlcjpwYXNz\r\n')
}

fn test_http_complete_partial_caps_header_limit_and_large_leftover() {
	sp := spec(.http, false)
	target := domain('example.com', 80)
	for complete in [false, true] {
		mut response := 'HTTP/1.1 200 OK\r\nX-Padding: '.bytes()
		response << []u8{len: proxyhandshake.max_http_response_length + 1024, init: `a`}
		if complete { response << '\r\n\r\n'.bytes() }
		run(&sp, &target, &response, response.len) or {
			assert err.code() == int(proxyhandshake.ErrorKind.http_response_too_large)
			continue
		}
		assert false
	}
	mut headers := 'HTTP/1.1 200 OK\r\n'
	for _ in 0 .. 65 { headers += 'X: a\r\n' }
	headers += '\r\n'
	bytes := headers.bytes()
	run(&sp, &target, &bytes, bytes.len) or { assert err.code() == int(proxyhandshake.ErrorKind.malformed_http_response) }
	mut response := 'HTTP/1.1 200 OK\r\n\r\n'.bytes()
	response << []u8{len: 20000, init: `x`}
	result := run(&sp, &target, &response, response.len) or { panic(err) }
	assert result.leftover.len == 20000
}

fn test_http_missing_status_and_unavailable_parser_fail_explicitly() {
	sp := spec(.http, false)
	target := domain('example.com', 80)
	mut handshake := new_with_parser(&sp, &target, &HttpParser{ parse: absent_status }) or { panic(err) }
	handshake.advance(&[]u8{}) or { panic(err) }
	handshake.advance(&[]u8{}) or { assert err.msg().contains('missing status code') }
	mut missing := new(&sp, &target) or { panic(err) }
	missing.advance(&[]u8{}) or { panic(err) }
	missing.advance(&[]u8{}) or {
		assert err.msg().contains('not connected')
		return
	}
	assert false
}

fn test_socks5_domain_and_authentication() {
	target := domain('cloud.example.com', 443)
	plain := spec(.socks5h, false)
	response := [u8(5), 0, 5, 0, 0, 1, 0, 0, 0, 0, 0, 0, `t`, `u`, `n`, `n`, `e`, `l`]
	result := run(&plain, &target, &response, response.len) or { panic(err) }
	assert result.sends[0] == [u8(5), 1, 0]
	mut expected := [u8(5), 1, 0, 3, 17]
	expected << 'cloud.example.com'.bytes()
	expected << [u8(1), 0xbb]
	assert result.sends[1] == expected
	assert result.leftover.bytestr() == 'tunnel'
	auth := spec(.socks5h, true)
	auth_response := [u8(5), 2, 9, 0, 5, 0, 0, 1, 0, 0, 0, 0, 0, 0]
	authed := run(&auth, &target, &auth_response, 1) or { panic(err) }
	assert authed.sends[0] == [u8(5), 1, 2]
	assert authed.sends[1] == '\x01\x04user\x04pass'.bytes()
	assert authed.sends.len == 3
}

fn test_socks5_addresses_and_reply_lengths() {
	sp := spec(.socks5, false)
	v4 := ipv4([u8(192), 0, 2, 10]!, 443)
	v6 := ipv6([u8(0x20), 1, 0x0d, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]!, 443)
	response := [u8(5), 0, 5, 0, 0, 1, 0, 0, 0, 0, 0, 0]
	four := run(&sp, &v4, &response, 1) or { panic(err) }
	assert four.sends[1] == [u8(5), 1, 0, 1, 192, 0, 2, 10, 1, 0xbb]
	six := run(&sp, &v6, &response, 1) or { panic(err) }
	assert six.sends[1][3] == 4
	assert six.sends[1].len == 22
	mut domain_reply := [u8(5), 0, 5, 0, 0, 3, 4]
	domain_reply << 'host'.bytes()
	domain_reply << [u8(0), 80]
	domain_reply << 'rest'.bytes()
	bound := run(&sp, &v4, &domain_reply, 1) or { panic(err) }
	assert bound.leftover.bytestr() == 'rest'
	mut ipv6_reply := [u8(5), 0, 5, 0, 0, 4]
	ipv6_reply << []u8{len: 18}
	ipv6_reply << `x`
	bound6 := run(&sp, &v6, &ipv6_reply, 1) or { panic(err) }
	assert bound6.leftover == [u8(`x`)]
}

fn test_socks_errors_and_consumed_expectation_on_error() {
	sp := spec(.socks5, false)
	target := domain('example.com', 80)
	for transcript in [[u8(4), 0], [u8(5), 255], [u8(5), 0, 5, 2, 0, 1], [u8(5), 0, 5, 0, 0, 99]] {
		run(&sp, &target, &transcript, 1) or { continue }
		assert false
	}
	mut handshake := new(&sp, &target) or { panic(err) }
	assert (handshake.advance(&[]u8{}) or { panic(err) }).kind == .send
	handshake.advance(&[u8(5), 255]) or { assert err.code() == int(proxyhandshake.ErrorKind.auth_method_rejected) }
	// Rejected method-selection expectation was popped; the queued CONNECT is next.
	assert (handshake.advance(&[]u8{}) or { panic(err) }).kind == .send
	auth := spec(.socks5, true)
	run(&auth, &target, &[u8(5), 2, 1, 1], 1) or {
		assert err.code() == int(proxyhandshake.ErrorKind.authentication_failed)
		return
	}
	assert false
}

fn test_socks4_ipv4_domain_rejection_and_ignored_reply_version() {
	sp := spec(.socks4, false)
	target := ipv4([u8(192), 0, 2, 10]!, 443)
	response := [u8(99), 0x5a, 0, 0, 0, 0, 0, 0]
	four := run(&sp, &target, &response, 1) or { panic(err) }
	assert four.sends[0] == [u8(4), 1, 1, 0xbb, 192, 0, 2, 10, 0]
	auth := spec(.socks4a, true)
	domain_target := domain('cloud.example.com', 443)
	name := run(&auth, &domain_target, &response, 1) or { panic(err) }
	mut expected := [u8(4), 1, 1, 0xbb, 0, 0, 0, 1]
	expected << 'user\x00cloud.example.com\x00'.bytes()
	assert name.sends[0] == expected
	run(&sp, &target, &[u8(0), 0x5b, 0, 0, 0, 0, 0, 0], 8) or {
		assert err.code() == int(proxyhandshake.ErrorKind.socks4_connect_refused)
		return
	}
	assert false
}

fn test_constructor_limits_and_protocol_control_bytes() {
	for scheme in [proxyhandshake.ProxyScheme.http, .socks4a, .socks5h] {
		sp := spec(scheme, false)
		for value in 0 .. 33 {
			c := if value == 32 { u8(127) } else { u8(value) }
			target := domain('bad' + [c].bytestr() + '.example', 443)
			new(&sp, &target) or {
				assert err.code() == int(proxyhandshake.ErrorKind.domain_contains_control_bytes)
				continue
			}
			assert false
		}
	}
	long := domain('a'.repeat(256), 443)
	sp := spec(.socks5, false)
	new(&sp, &long) or { assert err.code() == int(proxyhandshake.ErrorKind.domain_too_long) }
	bad_user := proxyhandshake.ProxySpec{ scheme: .socks4, credentials: proxyhandshake.Credentials{'a\x00b', ''} }
	target := domain('example.com', 80)
	new(&bad_user, &target) or { assert err.code() == int(proxyhandshake.ErrorKind.socks4_user_id_contains_nul) }
	long_user := proxyhandshake.ProxySpec{ scheme: .socks5, credentials: proxyhandshake.Credentials{'ä'.repeat(128), ''} }
	new(&long_user, &target) or { assert err.code() == int(proxyhandshake.ErrorKind.credentials_too_long) }
	four := spec(.socks4, false)
	v6 := ipv6([16]u8{}, 80)
	new(&four, &v6) or {
		assert err.code() == int(proxyhandshake.ErrorKind.socks4_ipv4_only)
		return
	}
	assert false
}

fn test_transcript_chunking_property_and_repeated_done() {
	target := domain('cloud.example.com', 443)
	for scheme in [proxyhandshake.ProxyScheme.http, .socks5h, .socks4a] {
		sp := spec(scheme, true)
		mut transcript := []u8{}
		match scheme {
			.http {
				transcript = 'HTTP/1.1 200 Connection Established\r\nVia: test\r\n\r\nleftover-bytes'.bytes()
			}
			.socks5h {
				transcript = [u8(5), 2, 1, 0, 5, 0, 0, 3, 4]
				transcript << 'host'.bytes()
				transcript << [u8(0), 80]
				transcript << 'leftover-bytes'.bytes()
			}
			else { transcript = '\x00\x5a\x00\x00\x00\x00\x00\x00leftover-bytes'.bytes() }
		}
		baseline := run(&sp, &target, &transcript, transcript.len) or { panic(err) }
		for chunk in 1 .. 17 {
			actual := run(&sp, &target, &transcript, chunk) or { panic(err) }
			assert actual.sends == baseline.sends
			assert actual.leftover == baseline.leftover
		}
	}
	mut done := Handshake{}
	assert (done.advance(&[u8(1), 2]) or { panic(err) }).bytes == [u8(1), 2]
	assert (done.advance(&[]u8{}) or { panic(err) }).bytes.len == 0
}
