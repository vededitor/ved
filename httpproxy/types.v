// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/http_proxy/src/proxy.rs.
module httpproxy

import sync.arc

pub const max_concurrent_connections = 256

pub enum RequestKind { connect http }
pub struct RequestMethod implements IClone {
 pub:
 kind RequestKind
 verb string
 connect_name string = 'CONNECT'
}
pub fn (method &'a RequestMethod) as_str['a]() &'a string {
	if method.kind == .connect { return &method.connect_name }
	return &method.verb
}

pub enum DenyKind { host_not_in_allowlist ip_literal_rejected resolved_to_forbidden_ip }
pub struct DenyReason implements IClone { pub: kind DenyKind value string }
pub fn (reason &DenyReason) proxy_status_error() string { return 'destination_ip_prohibited' }
pub fn (reason &DenyReason) human_explanation() string {
	return match reason.kind {
		.host_not_in_allowlist { "host '${reason.value}' is not in this conversation's network allowlist" }
		.ip_literal_rejected { "target '${reason.value}' is an IP literal; only hostnames are permitted by sandbox policy" }
		.resolved_to_forbidden_ip { "host '${reason.value}' resolves only to loopback/private/link-local addresses, which sandbox policy blocks" }
	}
}

pub enum Outcome { allowed denied }
pub enum EventKind { ready request_attempt request_completed }
pub struct ProxyEvent implements IClone {
pub:
	kind EventKind
	host string
	port u16
	method RequestMethod
	outcome Outcome
	reason ?DenyReason
	bytes_to_remote u64
	bytes_from_remote u64
	duration_ms u64
}

pub interface EventSender { send(event ProxyEvent) ! }
pub struct Events { pub: sender EventSender }

// The external allowlist retains policy state; this module never bypasses it.
pub interface Allowlist { allows_any() bool allows(host &string) bool }
pub struct Policy { pub: allowlist Allowlist }

pub struct UpstreamProxy implements IClone {
pub:
	host string
	port u16
	username ?string
	password ?string
	bypasses []string
}

pub enum StreamKind { tcp unix }
pub interface SocketApi { close() }
pub struct ClientStream implements Drop { pub: kind StreamKind mut: sockets []SocketApi }
pub fn own_stream(kind StreamKind, socket SocketApi) ClientStream { return ClientStream{kind: kind, sockets: [socket]} }
pub fn (mut stream ClientStream) drop() {
	for stream.sockets.len > 0 { socket := stream.sockets.pop(); socket.close(); drop_owned(socket) }
	unsafe { stream.sockets.free() }
}

pub interface ListenerApi {
	accept() !ClientStream
	port() !u16
	close()
}
pub struct Listener implements Drop { mut: apis []ListenerApi }
pub fn own_listener(api ListenerApi) Listener { return Listener{apis: [api]} }
pub fn (listener &Listener) accept() !ClientStream { return listener.apis[0].accept()! }
pub fn (listener &Listener) port() !u16 { return listener.apis[0].port()! }
pub fn (mut listener Listener) drop() {
	for listener.apis.len > 0 { api := listener.apis.pop(); api.close(); drop_owned(api) }
	unsafe { listener.apis.free() }
}

pub interface ThreadApi {
	join() !
	close()
}
pub struct ThreadHandle implements Drop { mut: apis []ThreadApi }
pub fn own_thread(api ThreadApi) ThreadHandle { return ThreadHandle{apis: [api]} }
pub fn (handle &ThreadHandle) join() ! { handle.apis[0].join()! }
pub fn (mut handle ThreadHandle) drop() {
	for handle.apis.len > 0 { api := handle.apis.pop(); api.close(); drop_owned(api) }
	unsafe { handle.apis.free() }
}

// Native socket/thread/filesystem calls and the sibling connection::handle
// operation. Thread creation consumes its task even when spawning fails, so
// that the task's owned stream and connection slot are released on failure.
pub interface Platform {
	bind_tcp_loopback(port u16) !Listener
	bind_unix(path &string) !Listener
	spawn_listener(task ListenerTask, name &string, stack_size int) !ThreadHandle
	spawn_connection(task ConnectionTask, name &string, stack_size int) !
	handle_connection(stream ClientStream, state arc.Arc[RuntimeState]) !
	create_dir_all(path &string) !
	path_exists(path &string) bool
	remove_file(path &string) !
	remove_dir(path &string) !
	wake_tcp(port u16) !
	wake_unix(path &string) !
	temp_dir() string
	process_id() int
	unix_nanos() u64
	next_socket_counter() u64
	log(level &string, message &string)
}

pub struct NativePlatform { pub: api Platform }

pub struct ProxyConfig {
pub:
	allowlist arc.Arc[Policy]
	upstream ?UpstreamProxy
	events arc.Arc[Events]
	platform arc.Arc[NativePlatform]
}

pub struct RuntimeState {
pub:
	allowlist arc.Arc[Policy]
	upstream ?UpstreamProxy
	events arc.Arc[Events]
	platform arc.Arc[NativePlatform]
	active_connections arc.Atomic[int]
}

pub struct ProxyHandle implements Drop {
	port_number u16
	socket_path_value string
	has_socket_path bool
	cleanup_directory string
	has_cleanup_directory bool
	shutdown arc.Atomic[bool]
	platform arc.Arc[NativePlatform]
mut:
	listener_thread []ThreadHandle
	dropped bool
}

pub struct ListenerTask {
	listener Listener
	state arc.Arc[RuntimeState]
	shutdown arc.Atomic[bool]
	unix_socket bool
}

pub struct ConnectionSlot implements Drop { state arc.Arc[RuntimeState] }
pub fn (mut slot ConnectionSlot) drop() { slot.state.get().active_connections.sub(1); slot.state.drop() }

pub struct ConnectionTask {
	stream ClientStream
	state arc.Arc[RuntimeState]
	slot ConnectionSlot
}
