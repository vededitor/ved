// SPDX-License-Identifier: Apache-2.0
// Modified V translation of crates/proxy_handshake/src/handshake.rs.
module proxyhandshakestate

import modules.network.proxyhandshake
import encoding.base64

const max_http_response_headers = 64

pub enum TargetKind {
	domain
	ipv4
	ipv6
}

pub struct Target implements IClone {
pub:
	kind    TargetKind
	host    string
	address [16]u8
	port    u16
}

pub fn domain(host string, port u16) Target {
	return Target{ kind: .domain, host: host, port: port }
}

pub fn ipv4(address [4]u8, port u16) Target {
	mut bytes := [16]u8{}
	for i in 0 .. 4 { bytes[i] = address[i] }
	return Target{ kind: .ipv4, address: bytes, port: port }
}

pub fn ipv6(address [16]u8, port u16) Target {
	return Target{ kind: .ipv6, address: address, port: port }
}

// Typed boundary for the external httparse crate. The parser receives exactly
// the source's 64-header capacity. Parsing errors become MalformedHttpResponse.
pub struct HttpHead {
pub:
	complete bool
	consumed int
	code     ?u16
}

pub struct HttpParser {
pub:
	parse fn (&[]u8, int) !HttpHead = missing_http_parser
}

fn missing_http_parser(_ &[]u8, _ int) !HttpHead {
	return error('httparse response-head parser is not connected')
}

pub enum StepKind {
	send
	need_more_input
	done
}

pub struct Step implements Owned {
pub:
	kind  StepKind
	bytes []u8
}

enum ExpectationKind {
	http_response_head
	socks5_method_selection
	socks5_auth_reply
	socks5_connect_reply
	socks4_connect_reply
}

struct Expectation {
	kind    ExpectationKind
	offered u8
}

enum ExchangeKind {
	send
	expect
}

struct Exchange {
	kind        ExchangeKind
	bytes       []u8
	expectation Expectation
}

pub struct Handshake implements Owned {
	parser HttpParser
mut:
	exchanges []Exchange
	input     []u8
}

pub fn new(spec &proxyhandshake.ProxySpec, target &Target) !Handshake {
	return new_with_parser(spec, target, &HttpParser{})
}

pub fn new_with_parser(spec &proxyhandshake.ProxySpec, target &Target, parser &HttpParser) !Handshake {
	if target.kind == .domain {
		for b in target.host.bytes() {
			if b < 0x20 || b == 0x7f {
				return proxyhandshake.ProxyError{ kind: .domain_contains_control_bytes }
			}
		}
	}
	mut exchanges := []Exchange{}
	match spec.scheme {
		.http, .https {
			exchanges << Exchange{ kind: .send, bytes: http_connect_request(target, spec) }
			exchanges << Exchange{ kind: .expect, expectation: Expectation{ kind: .http_response_head } }
		}
		.socks4, .socks4a {
			exchanges << Exchange{ kind: .send, bytes: socks4_connect_request(target, spec)! }
			exchanges << Exchange{ kind: .expect, expectation: Expectation{ kind: .socks4_connect_reply } }
		}
		.socks5, .socks5h {
			method := if spec.credentials != none { u8(2) } else { u8(0) }
			exchanges << Exchange{ kind: .send, bytes: [u8(5), 1, method] }
			exchanges << Exchange{ kind: .expect, expectation: Expectation{.socks5_method_selection, method} }
			if credentials := spec.credentials {
				exchanges << Exchange{ kind: .send, bytes: socks5_auth_request(&credentials)! }
				exchanges << Exchange{ kind: .expect, expectation: Expectation{ kind: .socks5_auth_reply } }
			}
			exchanges << Exchange{ kind: .send, bytes: socks5_connect_request(target)! }
			exchanges << Exchange{ kind: .expect, expectation: Expectation{ kind: .socks5_connect_reply } }
		}
	}
	return Handshake{ parser: *parser, exchanges: exchanges }
}

pub fn (mut handshake Handshake) advance(received &[]u8) !Step {
	handshake.input << *received
	for {
		if handshake.exchanges.len == 0 {
			leftover := handshake.input.clone()
			handshake.input.clear()
			return Step{.done, leftover}
		}
		exchange := handshake.exchanges.pop_left()
		if exchange.kind == .send { return Step{.send, exchange.bytes} }
		// A parsing error consumes this expectation exactly as pop_front in Rust.
		parsed := try_parse(&exchange.expectation, &handshake.input, &handshake.parser)!
		if consumed := parsed.consumed {
			handshake.input.delete_many(0, consumed)
		} else {
			handshake.exchanges.prepend(Exchange{ kind: .expect, expectation: exchange.expectation })
			return Step{ kind: .need_more_input }
		}
	}
}

struct ParseProgress {
	consumed ?int
}

fn try_parse(expectation &Expectation, input &[]u8, parser &HttpParser) !ParseProgress {
	match expectation.kind {
		.http_response_head { return parse_http_response_head(input, parser) }
		.socks5_method_selection {
			if input.len < 2 { return ParseProgress{} }
			if input[0] != 5 {
				return proxyhandshake.ProxyError{ kind: .unexpected_socks_version, value: input[0] }
			}
			if input[1] != expectation.offered {
				return proxyhandshake.ProxyError{ kind: .auth_method_rejected, value: input[1] }
			}
			return ParseProgress{ consumed: 2 }
		}
		.socks5_auth_reply {
			if input.len < 2 { return ParseProgress{} }
			if input[1] != 0 { return proxyhandshake.ProxyError{ kind: .authentication_failed } }
			return ParseProgress{ consumed: 2 }
		}
		.socks5_connect_reply {
			if input.len < 4 { return ParseProgress{} }
			if input[0] != 5 {
				return proxyhandshake.ProxyError{ kind: .unexpected_socks_version, value: input[0] }
			}
			if input[1] != 0 {
				return proxyhandshake.ProxyError{ kind: .socks5_connect_refused, value: input[1] }
			}
			address_length := match input[3] {
				1 { 4 }
				4 { 16 }
				3 {
					if input.len < 5 { return ParseProgress{} }
					1 + int(input[4])
				}
				else {
					return proxyhandshake.ProxyError{ kind: .unknown_address_type, value: input[3] }
				}
			}
			total := 4 + address_length + 2
			if input.len < total { return ParseProgress{} }
			return ParseProgress{ consumed: total }
		}
		.socks4_connect_reply {
			if input.len < 8 { return ParseProgress{} }
			if input[1] != 0x5a {
				return proxyhandshake.ProxyError{ kind: .socks4_connect_refused, value: input[1] }
			}
			return ParseProgress{ consumed: 8 }
		}
	}
}

fn parse_http_response_head(input &[]u8, parser &HttpParser) !ParseProgress {
	parsed := parser.parse(input, max_http_response_headers) or { return proxyhandshake.ProxyError{ kind: .malformed_http_response, detail: err.msg() } }
	if parsed.complete {
		if parsed.consumed > proxyhandshake.max_http_response_length {
			return proxyhandshake.ProxyError{ kind: .http_response_too_large }
		}
		code := parsed.code or { return proxyhandshake.ProxyError{ kind: .malformed_http_response, detail: 'missing status code' } }
		if code < 200 || code >= 300 {
			return proxyhandshake.ProxyError{ kind: .http_connect_refused, value: code }
		}
		return ParseProgress{ consumed: parsed.consumed }
	}
	if input.len > proxyhandshake.max_http_response_length {
		return proxyhandshake.ProxyError{ kind: .http_response_too_large }
	}
	return ParseProgress{}
}

fn address_text(target &Target) string {
	if target.kind == .domain { return target.host.clone() }
	if target.kind == .ipv4 {
		return '${target.address[0]}.${target.address[1]}.${target.address[2]}.${target.address[3]}'
	}
	// Rust SocketAddr brackets the canonical IPv6 display in CONNECT targets.
	mut groups := [8]u16{}
	for i in 0 .. 8 {
		groups[i] = (u16(target.address[i * 2]) << 8) | u16(target.address[i * 2 + 1])
	}
	if groups[0] == 0 && groups[1] == 0 && groups[2] == 0 && groups[3] == 0 && groups[4] == 0 && groups[5] == 0xffff {
		return '[::ffff:${target.address[12]}.${target.address[13]}.${target.address[14]}.${target.address[15]}]'
	}
	mut best_start := -1
	mut best_len := 1
	mut i := 0
	for i < 8 {
		if groups[i] != 0 {
			i++
			continue
		}
		start := i
		for i < 8 && groups[i] == 0 { i++ }
		if i - start > best_len {
			best_start = start
			best_len = i - start
		}
	}
	mut result := ''
	i = 0
	for i < 8 {
		if i == best_start {
			result += '::'
			i += best_len
			continue
		}
		if result.len > 0 && !result.ends_with(':') { result += ':' }
		result += '${groups[i]:x}'
		i++
	}
	return '[${result}]'
}

fn http_connect_request(target &Target, spec &proxyhandshake.ProxySpec) []u8 {
	host := '${address_text(target)}:${target.port}'
	mut request := 'CONNECT ${host} HTTP/1.1\r\nHost: ${host}\r\nProxy-Connection: Keep-Alive\r\n'
	if value := spec.credentials {
		plain := '${value.username}:${value.password}'
		encoded := base64.encode_str(plain)
		request += 'Proxy-Authorization: Basic ${encoded}\r\n'
	}
	request += '\r\n'
	return request.bytes()
}

fn socks5_auth_request(credentials &proxyhandshake.Credentials) ![]u8 {
	if credentials.username.len > 255 || credentials.password.len > 255 {
		return proxyhandshake.ProxyError{ kind: .credentials_too_long }
	}
	mut request := [u8(1), u8(credentials.username.len)]
	request << credentials.username.bytes()
	request << u8(credentials.password.len)
	request << credentials.password.bytes()
	return request
}

fn socks5_connect_request(target &Target) ![]u8 {
	mut request := [u8(5), 1, 0]
	match target.kind {
		.domain {
			if target.host.len > 255 { return proxyhandshake.ProxyError{ kind: .domain_too_long } }
			request << u8(3)
			request << u8(target.host.len)
			request << target.host.bytes()
		}
		.ipv4 {
			request << u8(1)
			for i in 0 .. 4 { request << target.address[i] }
		}
		.ipv6 {
			request << u8(4)
			for b in target.address { request << b }
		}
	}
	request << u8(target.port >> 8)
	request << u8(target.port & 255)
	return request
}

fn socks4_connect_request(target &Target, spec &proxyhandshake.ProxySpec) ![]u8 {
	user_id := if value := spec.credentials { value.username.clone() } else { '' }
	if user_id.contains('\x00') {
		return proxyhandshake.ProxyError{ kind: .socks4_user_id_contains_nul }
	}
	mut request := [u8(4), 1, u8(target.port >> 8), u8(target.port & 255)]
	match target.kind {
		.ipv4 {
			for i in 0 .. 4 { request << target.address[i] }
			request << user_id.bytes()
			request << u8(0)
		}
		.ipv6 { return proxyhandshake.ProxyError{ kind: .socks4_ipv4_only } }
		.domain {
			request << [u8(0), 0, 0, 1]
			request << user_id.bytes()
			request << u8(0)
			request << target.host.bytes()
			request << u8(0)
		}
	}
	return request
}
