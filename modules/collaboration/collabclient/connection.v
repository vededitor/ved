// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import modules.remote.remoteclient

pub fn (value &Client) connect(try_provider bool) Task {
	return task(value.clone(), .connect, NativeRequest{ flag: try_provider })
}

pub fn (value &Client) connect_with_credentials(credentials Credentials) Task {
	return task(value.clone(), .connect_credentials, NativeRequest{ credentials: [credentials] })
}

pub fn (value &Client) establish_connection(credentials Credentials) Task {
	return value.establish_websocket_connection(credentials)
}

pub fn (value &Client) establish_websocket_connection(credentials Credentials) Task {
	return task(value.clone(), .websocket, NativeRequest{ credentials: [credentials] })
}

pub fn (value &Client) rpc_url() Task { return task(value.clone(), .rpc_url, NativeRequest{}) }

fn (mut run Runner) rpc_url(client &Client) !Reply {
	data := client.owner.get()
	if override := data.host.environment.rpc_url {
		mut parsed := run.immediate(&data.host, NativeRequest{ kind: .parse_url, text: override.clone() })!
		defer { parsed.drop() }
		if parsed.failure.len > 0 || parsed.urls.len != 1 {
			return error('invalid rpc url: ${parsed.failure}')
		}
		return parsed.clone()
	}
	mut built := run.immediate(&data.host, NativeRequest{ kind: .build_url, resources: [data.http.clone()], text: '/rpc', second: data.host.settings.server_url.clone() })!
	defer { built.drop() }
	if built.failure.len > 0 { return error(built.failure.clone()) }
	if built.texts.len != 1 { return error('HTTP URL adapter returned no URL') }
	mut url := built.texts[0].clone()
	if channel := data.host.release_channel {
		if channel == .preview {
			url += '?preview=1'
		} else if channel == .nightly {
			url += '?nightly=1'
		}
	}
	mut response := run.require(&data.host, NativeRequest{ kind: .http_get, resources: [data.http.clone()], text: url, flag: false })!
	defer { response.drop() }
	if response.status_code < 300 || response.status_code >= 400 {
		return error('unexpected /rpc response status ${response.status_code}')
	}
	location := header(&response.headers, 'Location') or { return error('missing location header in /rpc response') }
	mut parsed := run.immediate(&data.host, NativeRequest{ kind: .parse_url, text: location.clone() })!
	defer { parsed.drop() }
	if parsed.failure.len > 0 || parsed.urls.len != 1 {
		return error('parsing collab rpc url ${location}: ${parsed.failure}')
	}
	return parsed.clone()
}

fn header(headers &map[string]string, name string) ?string {
	for key in headers.keys() {
		if key.to_lower() == name.to_lower() { return headers[key].clone() }
	}
	return none
}

fn (mut run Runner) establish_websocket_connection(client &Client, credentials &Credentials) !Reply {
	data := client.owner.get()
	mut resolved := run.rpc_url(client)!
	defer { resolved.drop() }
	url := resolved.urls[0].clone()
	if url.scheme != 'http' && url.scheme != 'https' {
		return error('invalid rpc url: ${url.text}')
	}
	rpc_host := url.host or { return error('missing host in rpc url') }
	port := url.port or { if url.scheme == 'https' { u16(443) } else { u16(80) } }
	mut use_proxy := false
	if _ := data.host.proxy {
		mut excluded := run.immediate(&data.host, NativeRequest{ kind: .excluded_from_proxy, text: rpc_host.clone() })!
		defer { excluded.drop() }
		if excluded.failure.len > 0 { return error(excluded.failure.clone()) }
		use_proxy = !excluded.flag
	}
	mut stream := run.raw(&data.host, NativeRequest{
		kind: if use_proxy {
			.connect_proxy
		} else {
			.connect_tcp
		}
		text: rpc_host
		port: port
		urls: if use_proxy {
			if proxy := data.host.proxy { [proxy.clone()] } else { []ParsedUrl{} }
		} else {
			[]ParsedUrl{}
		}
	})!
	defer { stream.drop() }
	if stream.failure.len > 0 { return stream.clone() }
	if stream.resources.len != 1 { return error('TCP/proxy adapter returned no stream') }
	if run.once() { data.host.log('connected to rpc endpoint ${url.text}') }
	websocket_url := (if url.scheme == 'https' { 'wss' } else { 'ws' }) + url.text[url.scheme.len..]
	mut request := run.immediate(&data.host, NativeRequest{ kind: .websocket_request, text: websocket_url })!
	defer { request.drop() }
	if request.failure.len > 0 { return request.clone() }
	mut headers := request.headers.clone()
	headers['Authorization'] = credentials.authorization_header()
	headers['x-zed-protocol-version'] = data.host.protocol_version.str()
	headers['x-zed-app-version'] = data.host.app_version.clone()
	headers['x-zed-release-channel'] = if channel := data.host.release_channel {
		channel.str()
	} else {
		'unknown'
	}
	if user_agent := data.host.user_agent { headers['User-Agent'] = user_agent.clone() }
	mut system := run.immediate(&data.host, NativeRequest{ kind: .telemetry_system_id, resources: [data.telemetry.clone()] })!
	defer { system.drop() }
	mut metrics := run.immediate(&data.host, NativeRequest{ kind: .telemetry_metrics_id, resources: [data.telemetry.clone()] })!
	defer { metrics.drop() }
	if system.texts.len > 0 { headers['x-zed-system-id'] = system.texts[0].clone() }
	if metrics.texts.len > 0 { headers['x-zed-metrics-id'] = metrics.texts[0].clone() }
	if !valid_header_values(&headers) {
		return Reply{ failure: 'failed to parse header value', error_kind: .invalid_header }
	}
	mut response := run.raw(&data.host, NativeRequest{
		kind:      .websocket_handshake
		resources: stream.resources.clone()
		headers:   headers
		text:      (if url.scheme == 'https' {
			'wss'
		} else {
			'ws'
		}) + url.text[url.scheme.len..]
		flag:      true
	})!
	defer { response.drop() }
	if response.failure.len > 0 && response.status_code == 401 {
		response.error_kind = .unauthorized
	} else if response.failure.len > 0 && response.status_code == 426 {
		response.error_kind = .upgrade_required
	}
	return response.clone()
}

fn (mut run Runner) connect(client &Client, try_provider bool) !Reply {
	data := client.owner.get()
	mut initial := run.snapshot(Reply{ status: data.status.current() })
	defer { initial.drop() }
	if initial.status.kind in [.connected, .connecting, .reconnecting] { return Reply{} }
	if initial.status.kind == .upgrade_required {
		return Reply{ failure: 'client auth and connect: upgrade required', error_kind: .upgrade_required }
	}
	was_disconnected := initial.status.kind in [.signed_out, .authenticated]
	mut signed := run.sign_in(client, try_provider)!
	defer { signed.drop() }
	if run.once() {
		client.set_status(Status{ kind: if was_disconnected { .connecting } else { .reconnecting } })!
	}
	return run.connect_with_credentials(client, &signed.credentials[0])
}

fn (mut run Runner) connect_with_credentials(client &Client, credentials &Credentials) !Reply {
	data := client.owner.get()
	mut start := run.snapshot(Reply{ number: data.host.now() })
	defer { start.drop() }
	mut connection := run.establish_websocket_connection(client, credentials) or {
		if is_pending(err) {
			if data.host.now() >= start.number + connection_timeout_ms {
				client.set_status(Status{ kind: .connection_error })!
				return Reply{ result_kind: .timeout }
			}
			return err
		}
		client.set_status(Status{ kind: .connection_error })!
		return Reply{ failure: 'client auth and connect: ${err.msg()}', error_kind: .other }
	}
	defer { connection.drop() }
	if connection.failure.len > 0 {
		client.set_status(Status{
			kind: if connection.error_kind == .upgrade_required {
				.upgrade_required
			} else {
				.connection_error
			}
		})!
		return Reply{ failure: 'client auth and connect: ${connection.failure}', error_kind: connection.error_kind }
	}
	mut established := run.set_connection(client, &connection) or {
		if is_pending(err) {
			if data.host.now() >= start.number + connection_timeout_ms {
				client.set_status(Status{ kind: .connection_error })!
				return Reply{ result_kind: .timeout }
			}
			return err
		}
		client.set_status(Status{ kind: .connection_error })!
		return Reply{ failure: 'client auth and connect: ${err.msg()}' }
	}
	defer { established.drop() }
	return established.clone()
}

fn (mut run Runner) set_connection(client &Client, connection &Reply) !Reply {
	data := client.owner.get()
	if run.once() { data.host.log('add connection to peer') }
	mut added := run.immediate(&data.host, NativeRequest{ kind: .peer_add_connection, resources: [data.peer.clone()], bytes: [], urls: [], text: '', second: '', credentials: [], message: Envelope{}, user_id: 0 }.with_resources(connection.resources.clone()))!
	defer { added.drop() }
	if added.failure.len > 0 { return error(added.failure.clone()) }
	if added.resources.len != 2 {
		return error('peer adapter must return IO and incoming stream owners')
	}
	mut io := run.concurrent(&data.host, NativeRequest{ kind: .peer_io, resources: [added.resources[0].clone()] })!
	defer { io.drop() }
	mut io_progress := io.operations[0].poll()
	defer { io_progress.drop() }
	if run.once() { data.host.log('waiting for server hello') }
	mut first := run.raw(&data.host, NativeRequest{ kind: .peer_next, resources: [added.resources[1].clone()] })!
	defer { first.drop() }
	if first.failure.len == 0 && !first.ended && first.messages.len > 0 && run.once() {
		data.host.log('got server hello')
	}
	mut failure := ''
	if first.failure.len > 0 {
		failure = first.failure.clone()
	} else if first.ended || first.messages.len == 0 {
		failure = 'no hello message received'
	} else if first.messages[0].type_name != 'Hello' {
		failure = 'invalid hello message received: "${first.messages[0].type_name}"'
	} else if first.messages[0].peer_id == none {
		failure = 'invalid peer id'
	}
	if failure.len > 0 {
		run.immediate_void(&data.host, NativeRequest{ kind: .peer_disconnect, resources: [data.peer.clone()], connection_id: added.connection_id })!
		return error(failure)
	}
	peer_id := first.messages[0].peer_id or { panic('validated peer id') }
	if run.once() {
		data.host.log('set status to connected (connection id: ${added.connection_id}, peer id: ${peer_id})')
		client.set_status(Status{ kind: .connected, connection_id: added.connection_id, peer_id: peer_id })!
	}
	if run.once() {
		data.host.detach(task(client.clone(), .incoming_reader, NativeRequest{ resources: [added.resources[1].clone()] }))!
	}
	if run.once() {
		data.host.detach(task(client.clone(), .io_monitor, NativeRequest{ status: Status{ kind: .connected, connection_id: added.connection_id, peer_id: peer_id } }).with_operations(io.operations.clone()))!
	}
	return Reply{}
}

fn (value NativeRequest) with_resources(resources []remoteclient.NativeHandle) NativeRequest {
	mut request := value
	request.resources << resources
	return request
}

// http::HeaderValue rejects C0 controls except HTAB, and rejects DEL.
fn valid_header_values(headers &map[string]string) bool {
	for name in headers.keys() {
		for byte in headers[name].bytes() {
			if (byte < 32 && byte != 9) || byte == 127 { return false }
		}
	}
	return true
}
