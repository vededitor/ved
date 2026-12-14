// Zed crates/cloud_api_client/src/websocket/native.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module cloudnativewebsocket

import net.urllib

pub const keepalive_interval_ms = 1000
pub struct Credentials {
pub:
	user_id string
	access_token string
}
pub struct Header {
pub:
	name string
	value string
}
pub struct SocketParts {
pub:
	tx u64
	rx u64
}
pub struct MessageStream {
pub:
	stream u64
	task u64
}
pub enum ReadyKind { keepalive frame closed }
pub struct ReadyEvent {
pub:
	kind ReadyKind
	frame []u8
}
// The native host retains TLS/socket/task/channel ownership. TLS must verify
// platform certificates; the typed forward_frame adapter parses frames.
pub interface WebSocketHost {
	build_zed_cloud_url(path &string) !string
	credentials() ?Credentials
	protocol_version() string
	protocol_version_header_name() string
mut:
	connect_platform_tls(url string, headers []Header) !SocketParts
	new_unbounded_stream() u64
	start_background(parts SocketParts, stream u64) u64
	select_biased(tx u64, rx u64, deadline_ms int) ReadyEvent
	send_ping(tx u64, payload []u8) !
	forward_frame(frame []u8, message_tx u64) bool
	reset_keepalive(interval_ms int)
	yield_now()
	close_parts(parts SocketParts)
	close_stream_sender(stream u64)
}
pub type CloseParts = fn (SocketParts)
fn noop(_ SocketParts) {}
pub struct Connection implements Drop {
mut:
	parts SocketParts
	active bool
	close_parts CloseParts = noop
}
pub fn new_connection(parts SocketParts, close_parts CloseParts) Connection {
	return Connection{parts: parts, active: true, close_parts: close_parts}
}
pub fn (mut connection Connection) drop() {
	if connection.active { connection.close_parts(connection.parts); connection.active = false }
}
pub fn (mut connection Connection) spawn(mut host WebSocketHost) MessageStream {
	if !connection.active { return MessageStream{} }
	stream := host.new_unbounded_stream()
	task := host.start_background(connection.parts, stream)
	connection.active = false
	return MessageStream{stream: stream, task: task}
}
pub fn background_loop(parts SocketParts, stream u64, mut host WebSocketHost) {
	defer {
		host.close_parts(parts)
		host.close_stream_sender(stream)
	}
	host.reset_keepalive(keepalive_interval_ms)
	for {
		// The host selects the ready timer first, just like select_biased.
		ready := host.select_biased(parts.tx, parts.rx, keepalive_interval_ms)
		match ready.kind {
			.keepalive {
				host.send_ping(parts.tx, []u8{}) or { break }
				host.reset_keepalive(keepalive_interval_ms)
			}
			.frame {
				if !host.forward_frame(ready.frame, stream) { break }
			}
			.closed { break }
		}
		host.yield_now()
	}
}
// The caller schedules this connection operation on the native executor.
// A credentials snapshot is moved into the headers, never logged.
pub fn connect(mut host WebSocketHost, close_parts CloseParts) !Connection {
	path := '/client/users/connect'
	url := host.build_zed_cloud_url(&path)!
	parsed := urllib.parse(url.clone())!
	scheme := match parsed.scheme {
		'https' { 'wss' }
		'http' { 'ws' }
		else { return error('invalid URL scheme: ${parsed.scheme}') }
	}
	colon := url.index(':') or { return error('failed to set URL scheme') }
	connect_url := scheme + url[colon..]
	credentials := host.credentials() or { return error('no credentials provided') }
	auth := '${credentials.user_id} ${credentials.access_token}'
	headers := [
		Header{name: 'Authorization', value: auth},
		Header{name: host.protocol_version_header_name(), value: host.protocol_version()},
	]
	// Use the same TLS configuration as the rest of Zed (the platform
	// certificate verifier), instead of yawc's default connector which only
	// trusts the bundled webpki roots and ignores the system trust store.
	parts := host.connect_platform_tls(connect_url, headers)!
	return new_connection(parts, close_parts)
}
