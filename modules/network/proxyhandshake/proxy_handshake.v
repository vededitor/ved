// SPDX-License-Identifier: Apache-2.0
// Port of crates/proxy_handshake/src/proxy_handshake.rs at 1ee5d079.
module proxyhandshake

import encoding.utf8
import strconv

pub const max_http_response_length = 8192

pub enum ProxyScheme {
	http
	https
	socks4
	socks4a
	socks5
	socks5h
}

pub struct Credentials implements IClone {
pub:
	username string
	password string
}

pub fn (credentials &Credentials) str() string {
	return 'Credentials { username: "<redacted>", password: "<redacted>" }'
}

// The url crate is a sibling dependency. This boundary contains its validated,
// percent-encoded components, so callers can provide any conforming URL parser.
pub struct Url implements IClone {
pub:
	scheme   string
	host     string
	port     ?u16
	username string
	password ?string
}

pub struct ProxySpec implements IClone {
pub:
	scheme      ProxyScheme
	host        string
	port        u16
	credentials ?Credentials
}

pub enum TargetKind {
	domain
	address
}

pub struct Target implements IClone {
pub:
	kind TargetKind
	host string
	port u16
}

pub enum ErrorKind {
	unsupported_scheme
	missing_host
	invalid_credentials
	credentials_too_long
	domain_too_long
	domain_contains_control_bytes
	socks4_ipv4_only
	socks4_user_id_contains_nul
	malformed_http_response
	http_connect_refused
	http_response_too_large
	unexpected_socks_version
	auth_method_rejected
	authentication_failed
	socks5_connect_refused
	unknown_address_type
	socks4_connect_refused
}

pub struct ProxyError {
pub:
	kind   ErrorKind
	detail string
	value  u16
}

pub fn (err &ProxyError) code() int { return int(err.kind) }

pub fn (err &ProxyError) msg() string {
	return match err.kind {
		.unsupported_scheme {
			'unsupported proxy scheme `${err.detail}` (expected http, https, socks4, socks4a, socks5, or socks5h)'
		}
		.missing_host { 'proxy URL is missing a host' }
		.invalid_credentials { 'proxy credentials are not valid UTF-8 after percent-decoding' }
		.credentials_too_long { 'SOCKS5 usernames and passwords are limited to 255 bytes' }
		.domain_too_long { 'SOCKS target domains are limited to 255 bytes' }
		.domain_contains_control_bytes { 'target domain contains ASCII control bytes' }
		.socks4_ipv4_only { 'SOCKS4 proxies only support IPv4 targets' }
		.socks4_user_id_contains_nul { 'SOCKS4 user ids cannot contain NUL bytes' }
		.malformed_http_response { 'proxy sent a malformed HTTP response: ${err.detail}' }
		.http_connect_refused { 'proxy refused CONNECT with HTTP status ${err.value}' }
		.http_response_too_large {
			'HTTP response from proxy exceeded ${max_http_response_length} bytes'
		}
		.unexpected_socks_version { 'proxy replied with SOCKS version 0x${u8(err.value):02x}' }
		.auth_method_rejected {
			'SOCKS5 proxy rejected the offered authentication method (selected 0x${u8(err.value):02x})'
		}
		.authentication_failed { 'SOCKS5 proxy rejected the username/password' }
		.socks5_connect_refused {
			'SOCKS5 proxy refused the connection: ${socks5_refusal_message(u8(err.value))}'
		}
		.unknown_address_type { 'SOCKS5 proxy sent unknown address type 0x${u8(err.value):02x}' }
		.socks4_connect_refused {
			'SOCKS4 proxy rejected the connection (code 0x${u8(err.value):02x})'
		}
	}
}

pub fn parse(url &Url) !ProxySpec {
	scheme := match url.scheme {
		'http' { ProxyScheme.http }
		'https' { ProxyScheme.https }
		'socks4' { ProxyScheme.socks4 }
		'socks4a' { ProxyScheme.socks4a }
		'socks5' { ProxyScheme.socks5 }
		'socks5h' { ProxyScheme.socks5h }
		else { return ProxyError{ kind: .unsupported_scheme, detail: url.scheme.clone() } }
	}
	if url.host.len == 0 { return ProxyError{ kind: .missing_host } }
	default_port := match scheme {
		.http { u16(80) }
		.https { u16(443) }
		else { u16(1080) }
	}
	mut credentials := ?Credentials(none)
	if url.username.len > 0 || url.password != none {
		password := url.password or { '' }
		credentials = Credentials{ username: decode_userinfo(&url.username)!, password: decode_userinfo(&password)! }
	}
	return ProxySpec{ scheme: scheme, host: url.host.clone(), port: url.port or { default_port }, credentials: credentials }
}

pub fn (spec &ProxySpec) remote_dns() bool {
	return spec.scheme in [.http, .https, .socks4a, .socks5h]
}

pub fn (spec &ProxySpec) tls() bool { return spec.scheme == .https }

fn hex_digit(value u8) int {
	if value >= `0` && value <= `9` { return int(value - `0`) }
	if value >= `a` && value <= `f` { return int(value - `a`) + 10 }
	if value >= `A` && value <= `F` { return int(value - `A`) + 10 }
	return -1
}

pub fn decode_userinfo(component &string) !string {
	mut bytes := []u8{cap: component.len}
	mut i := 0
	for i < component.len {
		if (*component)[i] == `%` && i + 2 < component.len {
			a := hex_digit((*component)[i + 1])
			b := hex_digit((*component)[i + 2])
			if a >= 0 && b >= 0 {
				bytes << u8(a * 16 + b)
				i += 3
				continue
			}
		}
		bytes << (*component)[i]
		i++
	}
	result := bytes.bytestr()
	if !utf8.validate_str(result) { return ProxyError{ kind: .invalid_credentials } }
	return result
}

pub fn no_proxy_matches(no_proxy &string, host &string) bool {
	for part in no_proxy.split(',') {
		// Rust str::trim follows Unicode White_Space, not only ASCII whitespace.
		mut entry := part.trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
		if entry.len == 0 { continue }
		if entry == '*' { return true }
		// Bare IPv6 literals also contain colons, so only strip a port
		// when there is exactly one colon and the suffix parses as one.
		if colon := entry.last_index(':') {
			if !entry[..colon].contains(':') {
				suffix := entry[colon + 1..]
				if suffix.len > 0 {
					// Rust's u16 parser accepts one optional leading plus sign.
					digits := suffix.trim_string_left('+')
					if value := strconv.parse_uint(digits, 10, 16) {
						if value <= 65535 { entry = entry[..colon] }
					}
				}
			}
		}
		entry = entry.trim_string_left('*.').trim_string_left('.')
		folded := entry.to_lower_ascii()
		name := host.to_lower_ascii()
		if name == folded || (name.len > folded.len && name[name.len - folded.len - 1] == `.` && name.ends_with(folded)) {
			return true
		}
	}
	return false
}

// The optional Rust drivers distinguish protocol errors from transport errors.
// Their runtime implementations are external, but the public error shape remains
// available for an adapter to forward either failure without discarding its kind.
pub struct TransportError {
pub:
	message string
	os_code int
}

pub fn (err &TransportError) msg() string { return err.message.clone() }

pub fn (err &TransportError) code() int { return err.os_code }

pub type EstablishError = ProxyError | TransportError

pub fn (err &EstablishError) msg() string {
	return match err {
		ProxyError { err.msg() }
		TransportError { err.msg() }
	}
}

pub fn (err &EstablishError) code() int {
	return match err {
		ProxyError { err.code() }
		TransportError { err.code() }
	}
}

pub fn socks5_refusal_message(code u8) string {
	return match code {
		1 { 'general SOCKS server failure' }
		2 { 'connection not allowed by ruleset' }
		3 { 'network unreachable' }
		4 { 'host unreachable' }
		5 { 'connection refused' }
		6 { 'TTL expired' }
		7 { 'command not supported' }
		8 { 'address type not supported' }
		else { 'unknown error code 0x${code:02x}' }
	}
}

// The handshake state machine is defined in another Rust source. Its boundary
// fails explicitly until that sibling is connected; no successful tunnel is faked.
pub struct Handshake implements Owned {
	target Target
}

pub fn new_handshake(spec &ProxySpec, target Target) !Handshake {
	return error('proxyhandshake: sibling handshake implementation is not connected')
}
