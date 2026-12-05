// SPDX-License-Identifier: GPL-3.0-or-later
module proxyconnection

import sync.arc
import encoding.base64

pub fn handle(client Stream, state arc.Arc[RuntimeState], mut host Host) ! {
	// Read until end-of-headers (`\r\n\r\n`). The first request determines
	// the destination for this entire TCP connection.
	// The header timeout must not apply to the pump phase. (Socket options
	// are shared with the `try_clone` handles used by the pump.)
	// Bytes after the request headers — the start of an HTTP request body
	// for forwarding cases, or (for unusually eager clients) bytes pipelined
	// ahead of the CONNECT response. Replayed to the upstream either way.

	defer { drop_owned(state) }
	mut connection := move_stream(client)
	if connection.kind == .tcp {
		connection.set_nodelay(true) or {
			message := '[http_proxy] failed to set TCP_NODELAY on client socket: ${err.msg()}'
			host.log_debug(&message)
		}
	}
	connection.set_read_timeout(header_read_timeout) or {
		message := '[http_proxy] failed to set client header read timeout: ${err.msg()}'
		host.log_debug(&message)
	}
	received := read_request_headers(mut connection)!
	connection.set_read_timeout(none) or {
		message := '[http_proxy] failed to clear client read timeout: ${err.msg()}'
		host.log_debug(&message)
	}
	headers := received.bytes[..received.end].clone()
	request := parse(&headers, mut host)!
	leftover := received.bytes[received.end..].clone()
	if request.kind == .connect {
		return handle_connect(connection, request.host.clone(), request.port, leftover, state.get(), mut host)
	}
	return handle_http_forward(connection, request.method.clone(), request.host.clone(), request.port, request.request_bytes.clone(), leftover, state.get(), mut host)
}

pub fn policy_denial(hostname &string, port u16, state &RuntimeState, mut host Host) ?DenyReason {
	/// The policy check shared by CONNECT and HTTP forward: IP-literal targets
	/// and hosts outside the allowlist are denied. Both checks are skipped when
	/// the allowlist allows any host — that grant means unrestricted egress,
	/// including IP literals (matching the pre-allowlist `allow_network`
	/// behavior).

	if host.allows_any(state.allowlist.get().id) { return none }
	if is_ip_literal(hostname, mut host) {
		return DenyReason{ kind: .ip_literal_rejected, value: '${*hostname}:${port}' }
	}
	if !host.allows(state.allowlist.get().id, hostname) {
		return DenyReason{ kind: .host_not_in_allowlist, value: hostname.clone() }
	}
	return none
}

pub fn plan_route(hostname &string, port u16, state &RuntimeState, mut host Host) RoutePlan {
	/// Decide how to reach `host:port`, resolving and vetting addresses for
	/// direct connections.
	///
	/// Resolution happens here, in the unsandboxed editor process, so this is
	/// also where we keep allowlisted hostnames from smuggling the sandboxed
	/// command onto the local machine or local network: a hostname whose DNS
	/// points into loopback / private / link-local space (DNS rebinding) is
	/// denied, and the connection later uses the vetted addresses rather than
	/// re-resolving. The filter is skipped when the allowlist allows any host,
	/// since that grant means unrestricted egress. Upstream-proxied destinations
	/// aren't resolved locally at all — the upstream does its own resolution
	/// inside the user's trusted network.

	if state.upstream != none {
		upstream := state.upstream.clone()
		if !host.upstream_bypasses(&upstream, hostname, port) {
			return RoutePlan(Route{ kind: .via_upstream, upstream: upstream })
		}
	}
	result := host.pinned_resolve(state.allowlist.get().id, hostname, port)
	if result.forbidden_host != none {
		return RoutePlan(RouteDenied{ reason: DenyReason{ kind: .resolved_to_forbidden_ip, value: result.forbidden_host.clone() } })
	}
	if result.error_message != none {
		return RoutePlan(RouteError{ message: result.error_message.clone() })
	}
	return RoutePlan(Route{ kind: .direct, addresses: result.addresses.clone() })
}

pub fn handle_connect(client Stream, hostname string, port u16, leftover []u8, state &RuntimeState, mut host Host) ! {
	// Per "no proxy here" — close abruptly. Client sees a connection drop.
	// Tell the client the tunnel is up, then replay anything the upstream
	// sent past its CONNECT response and anything the client pipelined ahead
	// of ours.

	service_connection(client, hostname, port, RequestMethod{ kind: .connect }, []u8{}, leftover, state, mut host)!
}

pub fn handle_http_forward(client Stream, method string, hostname string, port u16, request_bytes []u8, leftover []u8, state &RuntimeState, mut host Host) ! {
	service_connection(client, hostname, port, RequestMethod{ kind: .http, verb: method }, request_bytes, leftover, state, mut host)!
}

fn service_connection(client Stream, hostname string, port u16, method RequestMethod, request_bytes []u8, leftover []u8, state &RuntimeState, mut host Host) ! {
	mut connection := move_stream(client)
	normalized := normalize_host(&hostname)
	if reason := policy_denial(&normalized, port, state, mut host) {
		return deny_request(mut connection, state, normalized.clone(), port, method.clone(), reason, mut host)
	}
	planned := plan_route(&normalized, port, state, mut host)
	label := if method.kind == .connect { 'CONNECT' } else { method.verb.clone() }
	if planned is RouteDenied {
		return deny_request(mut connection, state, normalized.clone(), port, method.clone(), planned.reason.clone(), mut host)
	}
	if planned is RouteError {
		message := '[http_proxy] routing failed for ${label} ${normalized}:${port}: ${planned.message}'
		host.log_debug(&message)
		return
	}
	if planned !is Route { return error('invalid route') }
	emit(state, ProxyEvent{ kind: .attempt, host: normalized.clone(), port: port, method: method.clone(), outcome: .allowed }, mut host)
	mut opened := open_route(&planned, &normalized, port, mut host) or {
		message := '[http_proxy] upstream open failed for ${label} ${normalized}:${port}: ${err.msg()}'
		host.log_debug(&message)
		return
	}
	mut upstream := opened.streams.pop()
	upstream.set_nodelay(true) or {
		message := '[http_proxy] failed to set TCP_NODELAY on upstream socket: ${err.msg()}'
		host.log_debug(&message)
	}
	if method.kind == .connect {
		ack := 'HTTP/1.1 200 Connection established\r\n\r\n'.bytes()
		connection.write_all(&ack)!
	}
	connection.write_all(&opened.leftover)!
	if method.kind == .http { upstream.write_all(&request_bytes)! }
	upstream.write_all(&leftover)!
	started := host.now_nanos()
	counts := pump_bidir(connection, upstream, mut host)
	finished := host.now_nanos()
	duration := if finished >= started { (finished - started) / 1000000 } else { u64(0) }
	initial := u64(leftover.len) + if method.kind == .http {
		u64(request_bytes.len)
	} else {
		u64(0)
	}
	emit(state, ProxyEvent{ kind: .completed, host: normalized.clone(), port: port, method: method.clone(), bytes_to_remote: counts.to_remote + initial, bytes_from_remote: counts.from_remote + u64(opened.leftover.len), duration_ms: duration }, mut host)
}

pub fn open_route(route &Route, hostname &string, port u16, mut host Host) !OpenedRoute {
	/// Open the connection that will carry this request's bytes to the origin —
	/// a direct TCP connection to a vetted address, or a CONNECT tunnel through
	/// the upstream proxy. Returns the stream plus any bytes the upstream sent
	/// past its CONNECT response (rare; replayed to the client by the caller).
	///
	/// HTTP forward also goes through a CONNECT tunnel when chaining: handing
	/// the upstream a routable absolute-form byte stream would let later
	/// keep-alive requests on this connection name a different (unapproved)
	/// host and have the upstream route them there. A tunnel pins the whole
	/// connection to the approved `host:port` — and shares the upstream auth
	/// handshake with the CONNECT path.
	// Connect to the addresses pinned when the host was vetted, never
	// re-resolving `host` here — that re-resolution is exactly the
	// DNS-rebinding window `PinnedHost` exists to close.

	if route.kind == .direct {
		stream := connect_to_any(&route.addresses, hostname, port, mut host)!
		return OpenedRoute{ streams: [stream] }
	}
	if route.upstream == none { return error('missing upstream route') }
	upstream := route.upstream.clone()
	return connect_via_upstream(hostname, port, &upstream, mut host)!
}

pub fn connect_to_any(addresses &[]SocketAddress, hostname &string, port u16, mut host Host) !Stream {
	/// Connect to the first address that accepts, with a per-attempt timeout.

	mut last_error := ?string(none)
	for index in 0 .. addresses.len {
		if stream := host.connect_timeout(&(*addresses)[index], connect_timeout) {
			return stream
		} else {
			last_error = err.msg()
		}
	}
	if last_error != none { return error('connect to ${*hostname}:${port}: ${last_error}') }
	return error('no addresses to connect to for ${*hostname}:${port}')
}

pub fn connect_via_upstream(hostname &string, port u16, upstream &UpstreamProxy, mut host Host) !OpenedRoute {
	/// Open a TCP connection to the upstream proxy and complete a CONNECT
	/// handshake to (host, port). Returns once the upstream has confirmed `200`,
	/// along with any bytes it sent past its response headers.
	// Read upstream's response status line + headers (up to \r\n\r\n).
	// Bytes past the response headers already belong to the tunnel (an
	// origin could in principle speak first); hand them back for replay.

	display := host.upstream_display(upstream)
	addresses := host.resolve_upstream(&upstream.host, upstream.port) or { return error('resolving upstream proxy ${display}: ${err.msg()}') }
	mut stream := connect_to_any(&addresses, &upstream.host, upstream.port, mut host) or { return error('connect to upstream proxy ${display}: ${err.msg()}') }
	stream.set_read_timeout(upstream_handshake_timeout) or {
		message := '[http_proxy] failed to set upstream handshake timeout: ${err.msg()}'
		host.log_debug(&message)
	}
	mut auth_header := ''
	if upstream.auth != none {
		credentials := '${upstream.auth.user}:${upstream.auth.password}'
		auth_header = 'Proxy-Authorization: Basic ${base64.encode_str(credentials)}\r\n'
	}
	request := 'CONNECT ${*hostname}:${port} HTTP/1.1\r\nHost: ${*hostname}:${port}\r\n${auth_header}\r\n'.bytes()
	stream.write_all(&request)!
	mut bytes := []u8{cap: 512}
	mut temporary := []u8{len: 512}
	mut header_end := 0
	for {
		count := stream.read(mut temporary)!
		if count == 0 { return error('upstream closed before responding to CONNECT') }
		bytes << temporary[..count]
		if end := find_double_crlf(&bytes) {
			header_end = end
			break
		}
		if bytes.len > max_header_bytes {
			return error('upstream CONNECT response headers exceed ${max_header_bytes} bytes')
		}
	}
	headers := bytes[..header_end].clone()
	response := host.parse_response(&headers, 16) or { return error('malformed upstream CONNECT response: ${err.msg()}') }
	status := response.status or { return error('upstream CONNECT response missing status code') }
	if status != 200 {
		reason := response.reason or { '' }
		return error('upstream CONNECT refused: HTTP ${status} ${reason}')
	}
	stream.set_read_timeout(none) or {
		message := '[http_proxy] failed to clear upstream handshake timeout: ${err.msg()}'
		host.log_debug(&message)
	}
	return OpenedRoute{ streams: [stream], leftover: bytes[header_end..].clone() }
}

pub fn deny_request(mut client Stream, state &RuntimeState, hostname string, port u16, method RequestMethod, reason DenyReason, mut host Host) ! {
	/// Send a 511 response with `Via` and `Proxy-Status` headers and an
	/// explanatory body. Closes the connection afterwards.

	emit(state, ProxyEvent{ kind: .attempt, host: hostname, port: port, method: method, outcome: .denied, reason: reason.clone() }, mut host)
	explanation := host.human_explanation(&reason)
	body := "Request blocked by the Zed sandbox network policy.\n\n  Reason: ${explanation}\n\n  This is not a network or server failure — it's a policy decision.\n  To proceed, ask the user to approve the host on the next terminal call.\n"
	status_error := host.proxy_status_error(&reason)
	details := proxy_status_details(&reason, mut host)
	response := 'HTTP/1.1 511 Network Authentication Required\r\nVia: 1.1 zed-sandbox-proxy\r\nProxy-Status: zed-sandbox-proxy; error=${status_error}; details="${details}"\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: ${body.len}\r\nConnection: close\r\n\r\n${body}'.bytes()
	client.write_all(&response)!
}

pub fn proxy_status_details(reason &DenyReason, mut host Host) string {
	return host.human_explanation(reason).replace('\r', ' ').replace('\n', ' ').replace('"', "'")
}

pub fn emit(state &RuntimeState, event ProxyEvent, mut host Host) {
	// Unbounded send is sync and never blocks. Only fails if the receiver
	// has been dropped, which we silently ignore — events are diagnostic,
	// not load-bearing.
	host.send_event(state.events.get().id, event) or {}
}
