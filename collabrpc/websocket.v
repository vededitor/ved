// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

import strconv

pub struct Version implements IClone {
pub:
	major      u64
	minor      u64
	patch      u64
	prerelease string
	metadata   string
	text       string
}

pub fn protocol_version_name() string { return 'x-zed-protocol-version' }

pub fn app_version_name() string { return 'x-zed-app-version' }

pub fn release_channel_name() string { return 'x-zed-release-channel' }

pub fn header_text(values &[]string) !string {
	if values.len == 0 { return error('invalid header') }
	for byte in values[0].bytes() {
		if (byte < 32 && byte != 9) || byte >= 127 { return error('invalid header') }
	}
	return values[0].clone()
}

pub fn protocol_version_decode(values &[]string) !u32 {
	text := header_text(values)!
	number := parse_unsigned(&text, true)!
	if number > 0xffffffff { return error('invalid header') }
	return u32(number)
}

pub fn protocol_version_encode(version u32) []string { return [version.str()] }

pub fn app_version_decode(values &[]string) !Version {
	text := header_text(values)!
	return parse_version(&text)
}

pub fn app_version_encode(version &Version) []string {
	mut text := '${version.major}.${version.minor}.${version.patch}'
	if version.prerelease.len > 0 { text += '-${version.prerelease}' }
	if version.metadata.len > 0 { text += '+${version.metadata}' }
	return [text]
}

pub fn release_channel_decode(values &[]string) !string { return header_text(values) }

pub fn release_channel_encode(value &string) []string {
	for b in value.bytes() { if (b < 32 && b != 9) || b == 127 { panic('invalid header value') } }
	return [value.clone()]
}

fn parse_unsigned(text &string, allow_plus bool) !u64 {
	if text.len == 0 { return error('invalid header') }
	mut start := 0
	if allow_plus && (*text)[0] == `+` { start = 1 }
	if start == text.len { return error('invalid header') }
	for i in start .. text.len {
		if (*text)[i] < `0` || (*text)[i] > `9` { return error('invalid header') }
	}
	return strconv.parse_uint((*text)[start..], 10, 64) or { return error('invalid header') }
}

pub fn parse_version(text &string) !Version {
	parts := text.split('+')
	if parts.len > 2 { return error('invalid semantic version') }
	base := parts[0].clone()
	metadata := if parts.len == 2 { parts[1].clone() } else { '' }
	if parts.len == 2 && !valid_identifiers(&metadata, false) {
		return error('invalid semantic version')
	}
	split := base.index('-') or { base.len }
	main := base[..split]
	prerelease := if split < base.len { base[split + 1..] } else { '' }
	if split < base.len && !valid_identifiers(&prerelease, true) {
		return error('invalid semantic version')
	}
	numbers := main.split('.')
	if numbers.len != 3 { return error('invalid semantic version') }
	mut decoded := []u64{}
	for value in numbers {
		if value.len > 1 && value[0] == `0` { return error('invalid semantic version') }
		decoded << parse_unsigned(&value, false)!
	}
	return Version{ major: decoded[0], minor: decoded[1], patch: decoded[2], prerelease: prerelease, metadata: metadata, text: text.clone() }
}

fn valid_identifiers(text &string, reject_numeric_leading_zero bool) bool {
	if text.len == 0 { return false }
	for identifier in text.split('.') {
		if identifier.len == 0 { return false }
		mut numeric := true
		for b in identifier.bytes() {
			if b < `0` || b > `9` { numeric = false }
			if !((b >= `a` && b <= `z`) || (b >= `A` && b <= `Z`) || (b >= `0` && b <= `9`) || b == `-`) {
				return false
			}
		}
		if reject_numeric_leading_zero && numeric && identifier.len > 1 && identifier[0] == `0` {
			return false
		}
	}
	return true
}

pub fn can_collaborate(version &Version) bool {
	// v0.204.1 was the first version after the auto-update bug.
	// Reject older clients to encourage upgrading.
	if version.major > 0 { return true }
	if version.minor != 204 { return version.minor > 204 }
	if version.patch != 1 { return version.patch > 1 }
	return version.prerelease.len == 0
}

pub struct Route {
pub:
	path           string
	method         string
	authentication bool
	handler        string
}

pub struct Router implements Drop {
pub:
	server Server
	routes []Route
}

pub fn routes(server Server) Router {
	return Router{
		server: server
		routes: [
			Route{ path: '/rpc', method: 'GET', authentication: true, handler: 'handle_websocket_request' },
			Route{ path: '/metrics', method: 'GET', authentication: false, handler: 'handle_metrics' },
		]
	}
}

@[markused]
pub fn (mut router Router) drop() { router.server.drop() }

pub struct WebsocketRequest implements IClone {
pub:
	send_connection_id ?u64
	protocol_version   u32
	app_version        ?string
	release_channel    ?string
	socket_address     string
	principal          Principal
	user_agent         ?string
	country_code       ?string
	system_id          ?string
}

pub struct Upgrade implements Drop {
pub:
	server  Server
	request WebsocketRequest
	guard   []ConnectionGuard
}

pub struct Handshake {
pub:
	status int
	body   string
pub mut:
	upgrades []Upgrade
}

pub fn handle_websocket_request(request WebsocketRequest, server &Server) Handshake {
	if request.protocol_version != server.core.get().host.services.get().protocol_version {
		return Handshake{ status: 426, body: 'client must be upgraded' }
	}
	text := request.app_version or { return Handshake{ status: 426, body: 'no version header found' } }
	version := parse_version(&text) or { return Handshake{ status: 400, body: 'invalid header' } }
	if !can_collaborate(&version) {
		return Handshake{ status: 426, body: 'client must be upgraded' }
	}
	// Acquire the connection guard before the WebSocket upgrade.
	guard := try_acquire_global_connection() or { return Handshake{ status: 503, body: 'Too many concurrent connections' } }
	return Handshake{ status: 101, upgrades: [Upgrade{ server: server.clone(), request: request, guard: [guard] }] }
}

@[markused]
pub fn (mut upgrade Upgrade) drop() {
	upgrade.guard.clear()
	upgrade.server.drop()
}

pub fn handle_metrics(server &Server) !string {
	connections := non_admin_connection_count(&server.core.get().host)!
	service := server.core.get().host.services.get()
	projects := service.project_count(service.callback_token)!
	return service.metrics(service.callback_token, connections, projects)
}

fn non_admin_connection_count(host &Host) !int {
	pool := acquire_pool(host)!
	snapshot := pool_snapshot(&pool)!
	mut count := 0
	for connection in snapshot.connections { if !connection.admin { count++ } }
	return count
}

pub enum SocketMessageKind {
	text
	binary
	ping
	pong
	close
	raw_frame
}

pub struct CloseFrame implements IClone {
pub:
	code   u16
	reason string
}

pub struct SocketMessage implements IClone {
pub:
	kind        SocketMessageKind
	text        string
	bytes       []u8
	close_frame ?CloseFrame
}

pub fn to_axum_message(message SocketMessage) !SocketMessage {
	// Tungstenite raw frames cannot occur when reading complete WebSocket messages.
	if message.kind == .raw_frame {
		return error('received an unexpected frame while reading the message')
	}
	return message
}

pub fn to_tungstenite_message(message SocketMessage) SocketMessage {
	assert message.kind != .raw_frame
	return message
}

// accept_upgrade consumes the unique successful handshake and transfers its
// pre-upgrade connection guard into the connection future.
pub fn accept_upgrade(handshake Handshake, connection NativeConnection) !ConnectionLoop {
	if handshake.status != 101 || handshake.upgrades.len != 1 {
		return error('handshake was not upgraded')
	}
	mut pending := handshake
	upgrade := pending.upgrades.pop()
	return handle_connection(upgrade, connection)
}
