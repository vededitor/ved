// SPDX-License-Identifier: GPL-3.0-or-later
module oauthcallback

pub fn bind_callback_server(config &OAuthCallbackServerConfig, mut host Host) !BoundServer {
	// Ephemeral ports always succeed; skip the cancel-retry dance entirely.
	if config.preferred_port == 0 {
		return host.bind(&config.host, 0) or { return error('Failed to bind loopback listener for OAuth callback on ${config.host}:0: ${err.msg()}') }
	}
	if server := try_bind_with_cancel(&config.host, config.preferred_port, mut host) {
		return server
	} else {
		primary_error := err.msg()
		fallback := config.fallback_port or { return error('Failed to bind loopback listener for OAuth callback on ${config.host}:${config.preferred_port}: ${primary_error}') }
		message := 'OAuth callback port ${config.host}:${config.preferred_port} unavailable; falling back to port ${fallback}'
		host.log_warning(&message)
		return try_bind_with_cancel(&config.host, fallback, mut host) or { return error('Failed to bind loopback listener for OAuth callback on ${config.host}:${config.preferred_port} or ${config.host}:${fallback}: ${err.msg()}') }
	}
}

pub fn try_bind_with_cancel(hostname &string, port u16, mut host Host) !BoundServer {
	addr := '${*hostname}:${port}'
	mut cancel_attempted := false
	mut last_error := 'unknown bind error'.to_owned()
	for _ in 0 .. bind_max_attempts {
		if server := host.bind(hostname, port) {
			return server
		} else {
			is_address_in_use := if err is BindError { err.kind == .address_in_use } else { false }
			if !is_address_in_use { return error('Failed to bind loopback listener for OAuth callback on ${addr}: ${err.msg()}') }
			last_error = err.msg()
			if !cancel_attempted {
				cancel_attempted = true
				send_cancel_request(hostname, port, mut host) or {
					message := 'Failed to cancel previous OAuth callback server on ${addr}: ${err.msg()}'
					host.log_warning(&message)
				}
			}
			host.sleep_ms(bind_retry_delay_ms)
		}
	}
	return error('OAuth callback port ${addr} remained in use after ${bind_max_attempts} attempts: ${last_error}')
}

pub fn send_cancel_request(hostname &string, port u16, mut host Host) ! {
	resolved := host.resolve_first(hostname, port)!
	address := resolved.address or { return error('could not resolve ${*hostname}:${port}') }
	mut stream := host.connect_timeout(&address, cancel_request_timeout_ms)!
	defer { stream.drop() }
	host.set_read_timeout(stream.id, cancel_request_timeout_ms)!
	host.set_write_timeout(stream.id, cancel_request_timeout_ms)!
	request_line := 'GET /cancel HTTP/1.1\r\n'.bytes()
	host.write_all(stream.id, &request_line)!
	host_line := 'Host: ${*hostname}:${port}\r\n'.bytes()
	host.write_all(stream.id, &host_line)!
	connection_line := 'Connection: close\r\n\r\n'.bytes()
	host.write_all(stream.id, &connection_line)!
	// Drain the response so the server can close cleanly. We don't care
	// about the body; errors here are harmless.
	_ := host.read_discard(stream.id, 64) or { 0 }
}
