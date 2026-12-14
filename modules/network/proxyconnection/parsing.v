// SPDX-License-Identifier: GPL-3.0-or-later
module proxyconnection

/// Buffer size for each direction of bidir copy. 64 KiB is the sweet spot
/// for most networks — large enough to keep the pipe full, small enough
/// not to balloon memory under many concurrent connections.
pub const pump_buffer_size = 64 * 1024
/// Cap on request/response header bytes. The proxy runs inside the editor
/// process and its sole client is model-driven code — exactly the party the
/// sandbox distrusts — so an unbounded header read would let a malicious
/// command balloon the editor's memory. 64 KiB is far beyond what real HTTP
/// clients send.
pub const max_header_bytes = 64 * 1024
/// How long to wait for the client's request headers. Pooled connections
/// that never send a request get closed; well-behaved clients retry on a
/// fresh connection. Cleared before the pump phase so long-lived idle
/// tunnels (long polls, slow downloads) are unaffected.
pub const header_read_timeout = u64(60000)
/// Timeout for outbound TCP connects (direct or to the upstream proxy),
/// so a black-holed destination doesn't pin a connection thread for the
/// OS default (~75s or more).
pub const connect_timeout = u64(30000)
/// How long to wait for the upstream proxy's CONNECT response.
pub const upstream_handshake_timeout = u64(30000)

pub fn read_request_headers(mut client Stream) !HeaderRead {
	/// Reads request headers (until `\r\n\r\n`) from the client. Returns the
	/// full buffer (which may include some bytes after the headers) and the
	/// offset where the headers ended. Capped at [`MAX_HEADER_BYTES`].
	// Only scan the new bytes (plus 3 bytes of overlap for a delimiter
	// straddling the read boundary), keeping the search linear overall.

	mut bytes := []u8{cap: 4096}
	mut temporary := []u8{len: 4096}
	mut searched := 0
	for {
		count := client.read(mut temporary)!
		if count == 0 { return error('client closed before sending complete request headers') }
		bytes << temporary[..count]
		scan_start := if searched > 3 { searched - 3 } else { 0 }
		scan := bytes[scan_start..].clone()
		if end := find_double_crlf(&scan) {
			return HeaderRead{ bytes: bytes, end: scan_start + end }
		}
		searched = bytes.len
		if bytes.len > max_header_bytes {
			return error('request headers exceed ${max_header_bytes} bytes')
		}
	}
	return error('unreachable header read')
}

pub fn find_double_crlf(bytes &[]u8) ?int {
	if bytes.len < 4 { return none }
	for i in 0 .. bytes.len - 3 {
		if (*bytes)[i] == `\r` && (*bytes)[i + 1] == `\n` && (*bytes)[i + 2] == `\r` && (*bytes)[i + 3] == `\n` {
			return i + 4
		}
	}
	return none
}

pub fn parse(headers &[]u8, mut host Host) !ParsedRequest {
	// Origin-form request: destination comes from the Host: header,
	// and the bytes are already in the form an origin server expects,
	// so forward them verbatim.

	request := host.parse_request(headers, 64) or { return error('malformed HTTP request: ${err.msg()}') }
	if !request.complete { return error('incomplete HTTP request after \\r\\n\\r\\n boundary') }
	if request.method == none { return error('missing HTTP method') }
	if request.target == none { return error('missing request target') }
	method := request.method.clone()
	target := request.target.clone()
	if method.to_upper() == 'CONNECT' {
		destination := parse_authority_form(&target, mut host)!
		return ParsedRequest{ kind: .connect, host: destination.ip.clone(), port: destination.port }
	}
	if target.starts_with('http://') || target.starts_with('https://') {
		url := parse_absolute_form_target(&target, mut host)!
		bytes := build_origin_form_request(&method, &url, request.minor_version, &request.headers)
		hostname := url.host or { return error('missing host') }
		port := url.port or { url.known_default_port or { return error('missing port') } }
		return ParsedRequest{ kind: .http, method: method, host: hostname, port: port, request_bytes: bytes }
	}
	for header in request.headers {
		if header.name.to_lower() != 'host' { continue }
		value := valid_utf8(&header.value) or { return error('Host: header is not valid UTF-8') }
		destination := parse_host_header(&value, mut host)!
		return ParsedRequest{ kind: .http, method: method, host: destination.ip.clone(), port: destination.port, request_bytes: headers.clone() }
	}
	return error('origin-form request missing Host: header')
}

fn port_number(text &string) !u16 {
	mut value := u32(0)
	mut offset := 0
	if text.starts_with('+') { offset = 1 }
	if offset == text.len { return error('empty port') }
	for index in offset .. text.len {
		character := (*text)[index]
		if character < `0` || character > `9` { return error('invalid port') }
		value = value * 10 + u32(character - `0`)
		if value > 65535 { return error('port out of range') }
	}
	return u16(value)
}

pub fn parse_authority_form(input &string, mut host Host) !SocketAddress {
	/// Parse `host:port` (CONNECT authority-form). Port is required, per RFC 9112
	/// §3.2.3.
	///
	/// The port is split off manually rather than via `Url::parse`, because `Url`
	/// elides scheme-default ports — `host:80` parsed with an `http://` prefix
	/// becomes indistinguishable from a missing port, and `CONNECT host:80` is
	/// legitimate (e.g. `ws://` through a proxy). `Url` still canonicalizes the
	/// host part (bracketed IPv6, IDN-to-punycode, lowercasing).

	index := input.last_index(':') or { return error("CONNECT target '${*input}' must include a port") }
	hostname := (*input)[..index].clone()
	port_text := (*input)[index + 1..].clone()
	port := port_number(&port_text) or { return error("CONNECT target '${*input}' has an invalid port") }
	text := 'http://${hostname}'
	parsed := host.parse_url(&text) or { return error("parsing CONNECT target '${*input}': ${err.msg()}") }
	if parsed.host == none { return error("CONNECT target '${*input}' has no host") }
	return SocketAddress{ ip: parsed.host.clone(), port: port }
}

pub fn parse_absolute_form_target(target &string, mut host Host) !Url {
	/// Parse an absolute-form HTTP request target like `http://foo.com/path`.
	/// Returns the parsed URL too, for the origin-form rewrite.
	// `port_or_known_default` covers `http://foo.com` (→ 80) without forcing
	// the agent to spell it.

	parsed := host.parse_url(target) or { return error("parsing absolute-form target '${*target}': ${err.msg()}") }
	if parsed.host == none { return error("absolute-form target '${*target}' has no host") }
	if parsed.port == none && parsed.known_default_port == none {
		return error("absolute-form target '${*target}' has no port")
	}
	return parsed
}

pub fn build_origin_form_request(method &string, url &Url, version ?u8, headers &[]Header) []u8 {
	/// Rewrite an absolute-form proxy request into origin-form for the origin
	/// server.
	///
	/// RFC 9112 §3.2.2 requires origin servers to accept absolute-form, but many
	/// real servers and frameworks don't handle it; every production proxy
	/// rewrites, and so do we. The `Host` header is regenerated from the URL
	/// (per the same section, a proxy must use the URI host and ignore a
	/// mismatched `Host`), and `Proxy-*` headers — which are addressed to us and
	/// may carry credentials (`Proxy-Authorization`) — are stripped rather than
	/// leaked to the origin.
	// `host_str` keeps brackets on IPv6 literals, which is what the Host
	// header wants. `url.port()` is None for scheme-default ports, matching
	// the convention of omitting them.
	// Unreachable in practice: callers parsed the host already.

	mut target := url.path.clone()
	if url.query != none { target += '?' + url.query.clone() }
	mut host_value := ''
	if url.host != none {
		host_value = url.host.clone()
		if port := url.port { host_value += ':${port}' }
	}
	minor := version or { u8(1) }
	mut output := '${*method} ${target} HTTP/1.${minor}\r\nHost: ${host_value}\r\n'.bytes()
	for header in *headers {
		lower := header.name.to_lower()
		if lower == 'host' || lower.starts_with('proxy-') { continue }
		output << header.name.bytes()
		output << ': '.bytes()
		output << header.value
		output << '\r\n'.bytes()
	}
	output << '\r\n'.bytes()
	return output
}

pub fn parse_host_header(input &string, mut host Host) !SocketAddress {
	/// Parse a `Host:` header value into `(host, port)`. Default port is 80
	/// since this is only called for HTTP forward, never CONNECT.

	value := trim_whitespace(input)
	if value.len == 0 { return error('empty Host header') }
	text := 'http://${value}'
	parsed := host.parse_url(&text) or { return error("parsing Host header '${value}': ${err.msg()}") }
	if parsed.host == none { return error("Host header '${value}' has no host") }
	return SocketAddress{ ip: parsed.host.clone(), port: parsed.port or { u16(80) } }
}

pub fn normalize_host(host &string) string {
	/// Normalize a hostname for allowlist matching. Strips brackets from IPv6
	/// literals and a single trailing dot. Lowercasing happens inside the
	/// allowlist matcher.

	stripped := unbracket(host)
	return stripped.trim_right('.')
}

fn unbracket(host &string) string {
	if host.starts_with('[') && host.ends_with(']') { return (*host)[1..host.len - 1].clone() }
	return host.clone()
}

pub fn is_ip_literal(hostname &string, mut host Host) bool {
	/// Whether a hostname is an IP literal, per our policy.
	stripped := unbracket(hostname)
	return host.is_ip(&stripped)
}
