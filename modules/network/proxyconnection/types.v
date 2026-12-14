// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/http_proxy/src/proxy/connection.rs.
//! Per-connection logic: parse the first request, decide allowed/denied,
//! either pump bytes through to the upstream or close (with an explanatory
//! 511 for policy denials).
//!
//! Both CONNECT and HTTP forward go through here. After the policy decision,
//! the TCP connection is pinned to the approved destination — directly, or
//! via a CONNECT tunnel through the upstream proxy — and everything becomes
//! opaque byte pumping. We don't parse anything else (chunked encoding,
//! keep-alive HTTP requests after the first, etc.); because the whole
//! connection can only reach the one approved host, later requests the
//! client sends on it cannot escape the policy decision. Per-TCP-connection
//! event granularity, by design.
module proxyconnection

import sync.arc

pub enum StreamKind {
	tcp
	unix
}

pub enum Shutdown {
	read
	write
	both
}

pub interface NativeSocket {
mut:
	duplicate() !NativeSocket
	set_read_timeout(millis ?u64) !
	set_nodelay(enabled bool) !
	read(mut bytes []u8) !int
	write(bytes &[]u8) !int
	flush() !
	shutdown(how Shutdown) !
	drop()
}

/// Top-level entry from the listener thread. Owns the client connection
/// and the runtime state; emits events; never returns errors that escape
/// the connection (those are logged at the listener level).
pub struct Stream implements Drop {
pub:
	kind StreamKind
mut:
	sockets []NativeSocket @[required]
	dropped bool
}

pub fn new_stream(kind StreamKind, socket NativeSocket) Stream {
	return Stream{ kind: kind, sockets: [socket] }
}

fn (mut stream Stream) drop() {
	if stream.dropped { return }
	stream.dropped = true
	for stream.sockets.len > 0 {
		mut socket := stream.sockets.pop()
		drop_owned(socket)
	}
	unsafe { stream.sockets.free() }
}

pub fn (mut stream Stream) try_clone() !Stream {
	return new_stream(stream.kind, stream.sockets[0].duplicate()!)
}

pub fn (mut stream Stream) set_read_timeout(millis ?u64) ! {
	stream.sockets[0].set_read_timeout(millis)!
}

pub fn (mut stream Stream) set_nodelay(enabled bool) ! { stream.sockets[0].set_nodelay(enabled)! }

pub fn (mut stream Stream) read(mut bytes []u8) !int { return stream.sockets[0].read(mut bytes)! }

pub fn (mut stream Stream) write(bytes &[]u8) !int { return stream.sockets[0].write(bytes)! }

pub fn (mut stream Stream) flush() ! { stream.sockets[0].flush()! }

pub fn (mut stream Stream) shutdown(how Shutdown) ! { stream.sockets[0].shutdown(how)! }

pub fn (mut stream Stream) write_all(bytes &[]u8) ! {
	mut offset := 0
	for offset < bytes.len {
		remaining := (*bytes)[offset..].clone()
		count := stream.write(&remaining)!
		if count == 0 { return error('failed to write whole buffer') }
		offset += count
	}
}

fn move_stream(value Stream) Stream { return value }

pub interface Release {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []Release @[required]
	dropped  bool
}

pub fn native_handle(id u64, release Release) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releases: [release] })
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

pub struct Credentials {
pub:
	user     string
	password string
}

pub struct UpstreamProxy {
pub:
	host          string
	port          u16
	auth          ?Credentials
	bypass_config string
}

pub fn (upstream &UpstreamProxy) clone() UpstreamProxy {
	mut auth := ?Credentials(none)
	if upstream.auth != none {
		auth = Credentials{ user: upstream.auth.user.clone(), password: upstream.auth.password.clone() }
	}
	return UpstreamProxy{ host: upstream.host.clone(), port: upstream.port, auth: auth, bypass_config: upstream.bypass_config.clone() }
}

pub struct RuntimeState {
pub:
	allowlist arc.Arc[NativeHandle]
	events    arc.Arc[NativeHandle]
	upstream  ?UpstreamProxy
}

pub struct Header {
pub:
	name  string
	value []u8
}

pub struct HttpRequestHead {
pub:
	complete      bool
	method        ?string
	target        ?string
	minor_version ?u8
	headers       []Header
}

pub struct HttpResponseHead {
pub:
	status ?u16
	reason ?string
}

pub struct Url {
pub:
	host               ?string
	port               ?u16
	known_default_port ?u16
	path               string
	query              ?string
}

pub struct SocketAddress {
pub:
	ip   string
	port u16
}

pub struct PinnedResult {
pub:
	addresses      []SocketAddress
	forbidden_host ?string
	error_message  ?string
}

pub enum DenyKind {
	ip_literal_rejected
	host_not_in_allowlist
	resolved_to_forbidden_ip
}

pub struct DenyReason {
pub:
	kind  DenyKind
	value string
}

pub fn (reason &DenyReason) clone() DenyReason {
	return DenyReason{ kind: reason.kind, value: reason.value.clone() }
}

pub enum RequestKind {
	connect
	http
}

pub struct RequestMethod {
pub:
	kind RequestKind
	verb string
}

pub fn (method &RequestMethod) clone() RequestMethod {
	return RequestMethod{ kind: method.kind, verb: method.verb.clone() }
}

pub enum EventKind {
	attempt
	completed
}

pub enum Outcome {
	allowed
	denied
}

pub struct ProxyEvent {
pub:
	kind              EventKind
	host              string
	port              u16
	method            RequestMethod
	outcome           Outcome
	reason            ?DenyReason
	bytes_to_remote   u64
	bytes_from_remote u64
	duration_ms       u64
}

/// How an approved request will reach its destination.
/// Connect directly to one of the addresses pinned when the host was
/// resolved and vetted.
/// Tunnel through the upstream proxy with a CONNECT handshake.
pub enum RouteKind {
	direct
	via_upstream
}

pub struct Route {
pub:
	kind      RouteKind
	addresses []SocketAddress
	upstream  ?UpstreamProxy
}

/// Policy denial — respond with 511.
pub struct RouteDenied {
pub:
	reason DenyReason
}

/// Network-level failure — close silently, per "no proxy here".
pub struct RouteError {
pub:
	message string
}

pub type RoutePlan = Route | RouteDenied | RouteError

/// Parsed first request from the client.
/// Request bytes (line + headers) to forward to the origin.
/// Absolute-form requests are rewritten to origin-form (see
/// [`build_origin_form_request`]); origin-form requests pass
/// through verbatim.
pub struct ParsedRequest {
pub:
	kind          RequestKind
	host          string
	port          u16
	method        string
	request_bytes []u8
}

pub struct HeaderRead {
pub:
	bytes []u8
	end   int
}

pub struct OpenedRoute {
mut:
	streams []Stream @[required]
pub:
	leftover []u8
}

pub interface NativeJoin {
mut:
	wait() !u64
	drop()
}

pub struct PumpJoin implements Drop {
mut:
	handles []NativeJoin @[required]
}

pub fn pump_join(handle NativeJoin) PumpJoin { return PumpJoin{ handles: [handle] } }

fn (mut task PumpJoin) drop() {
	for task.handles.len > 0 {
		mut native_join := task.handles.pop()
		drop_owned(native_join)
	}
	unsafe { task.handles.free() }
}

pub fn (mut task PumpJoin) join() !u64 {
	mut native_join := task.handles.pop()
	defer { drop_owned(native_join) }
	return native_join.wait()!
}

pub struct PumpJob {
mut:
	streams []Stream @[required]
}

fn move_job(job PumpJob) PumpJob { return job }

pub fn (job PumpJob) run() u64 {
	mut captures := move_job(job)
	to := captures.streams.pop()
	from := captures.streams.pop()
	return copy_one_way(from, to)
}

pub interface Host {
mut:
	parse_request(bytes &[]u8, header_capacity int) !HttpRequestHead
	parse_response(bytes &[]u8, header_capacity int) !HttpResponseHead
	parse_url(text &string) !Url
	is_ip(text &string) bool
	allows_any(policy_id u64) bool
	allows(policy_id u64, host &string) bool
	pinned_resolve(policy_id u64, host &string, port u16) PinnedResult
	upstream_bypasses(upstream &UpstreamProxy, host &string, port u16) bool
	upstream_display(upstream &UpstreamProxy) string
	resolve_upstream(host &string, port u16) ![]SocketAddress
	connect_timeout(address &SocketAddress, millis u64) !Stream
	human_explanation(reason &DenyReason) string
	proxy_status_error(reason &DenyReason) string
	send_event(sender_id u64, event ProxyEvent) !
	now_nanos() u64
	spawn_pump(job PumpJob, name &string, stack_size u64) !PumpJoin
	log_debug(message &string)
	log_warning(message &string)
}
