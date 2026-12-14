// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc

pub enum StateKind {
	connecting
	connected
	heartbeat_missed
	reconnecting
	reconnect_failed
	reconnect_exhausted
	server_not_running
}

pub enum ConnectionState {
	connecting
	connected
	heartbeat_missed
	reconnecting
	disconnected
}

pub struct State implements Owned, Drop {
pub mut:
	kind              StateKind
	missed_heartbeats int
	attempts          int
	failure           string
	connections       []Connection
	delegates         []Delegate
mut:
	multiplex  []NativeOperation
	heartbeats []HeartbeatTask
}

@[markused]
pub fn (mut value State) drop() {
	// Child proxy must be gone before its parent transport/master process.
	for i in 0 .. value.multiplex.len { value.multiplex[i].drop() }
	value.multiplex = []NativeOperation{}
	for i in 0 .. value.heartbeats.len { value.heartbeats[i].drop() }
	value.heartbeats = []HeartbeatTask{}
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []Connection{}
	for i in 0 .. value.delegates.len { value.delegates[i].drop() }
	value.delegates = []Delegate{}
	value.failure = ''
}

pub fn (value &State) str() string {
	return match value.kind {
		.connecting { 'connecting' }
		.connected { 'connected' }
		.heartbeat_missed { 'heartbeat missed' }
		.reconnecting { 'reconnecting' }
		.reconnect_failed { 'reconnect failed' }
		.reconnect_exhausted { 'reconnect exhausted' }
		.server_not_running { 'server not running' }
	}
}

pub fn (value &State) remote_connection() ?Connection {
	if value.can_reconnect() && value.connections.len > 0 { return value.connections[0].clone() }
	return none
}

pub fn (value &State) can_reconnect() bool {
	return value.kind in [.connected, .heartbeat_missed, .reconnect_failed]
}

pub fn (value &State) is_reconnect_failed() bool { return value.kind == .reconnect_failed }

pub fn (value &State) is_reconnect_exhausted() bool { return value.kind == .reconnect_exhausted }

pub fn (value &State) is_server_not_running() bool { return value.kind == .server_not_running }

pub fn (value &State) is_reconnecting() bool { return value.kind == .reconnecting }

pub fn (mut value State) heartbeat_recovered() {
	if value.kind == .heartbeat_missed {
		value.kind = .connected
		value.missed_heartbeats = 0
	}
}

pub fn (mut value State) heartbeat_missed() {
	if value.kind == .connected {
		value.kind = .heartbeat_missed
		value.missed_heartbeats = 1
	} else if value.kind == .heartbeat_missed {
		value.missed_heartbeats++
	}
}

pub fn connection_state_from(value &State) ConnectionState {
	return match value.kind {
		.connecting { .connecting }
		.connected { .connected }
		.heartbeat_missed { .heartbeat_missed }
		.reconnecting, .reconnect_failed { .reconnecting }
		.reconnect_exhausted, .server_not_running { .disconnected }
	}
}

struct RemoteData implements Owned, Drop {
mut:
	app                  Application
	client               ChannelClient
	unique_identifier    string
	connection_options   RemoteConnectionOptions
	path_style           PathStyle
	platform             RemotePlatform
	os_version           ?string
	state                []State
	reconnect_task       []ReconnectWork
	reconnect_generation u64
}

@[markused]
fn (mut value RemoteData) drop() {
	for i in 0 .. value.reconnect_task.len { value.reconnect_task[i].drop() }
	value.reconnect_task = []ReconnectWork{}
	for i in 0 .. value.state.len { value.state[i].drop() }
	value.state = []State{}
	value.client.drop()
	value.app.drop()
	value.unique_identifier = ''
	value.connection_options.drop()
	value.os_version = none
}

pub struct RemoteClient implements Owned, IClone, Drop {
	owner arc.Arc[RemoteData]
}

pub fn (value &RemoteClient) clone() RemoteClient {
	return RemoteClient{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value RemoteClient) drop() { value.owner.drop() }

pub fn (value &RemoteClient) state_is(predicate fn (&State) bool) bool {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	return data.state.len > 0 && predicate(&data.state[0])
}

pub fn (value &RemoteClient) try_set_state(replacement State, expected StateKind) bool {
	mut next := replacement
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.state.len == 0 || data.state[0].kind != expected {
		next.drop()
		return false
	}
	data.state[0].drop()
	data.state = []State{}
	data.state << next
	data.app.host.changed()
	return true
}

pub fn (value &RemoteClient) set_state(replacement State) {
	mut next := replacement
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	data.app.host.info("setting state to '${next.str()}'")
	for i in 0 .. data.state.len { data.state[i].drop() }
	data.state = []State{}
	kind := next.kind
	data.state << next
	if kind in [.reconnect_exhausted, .server_not_running] {
		data.app.host.emit(data.app.host.backend.resource.resource(), &RemoteEvent{ kind: .disconnected, server_not_running: kind == .server_not_running })
	}
	data.app.host.changed()
}

pub fn (value &RemoteClient) remote_connection() ?Connection {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	if data.state.len > 0 { return data.state[0].remote_connection() }
	return none
}

pub fn (value &RemoteClient) connection() ?Connection {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	if data.state.len > 0 && data.state[0].kind == .connected && data.state[0].connections.len > 0 {
		return data.state[0].connections[0].clone()
	}
	return none
}

pub fn (value &RemoteClient) connection_state() ConnectionState {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	return if data.state.len > 0 { connection_state_from(&data.state[0]) } else { .disconnected }
}

pub fn (value &RemoteClient) is_disconnected() bool {
	return value.connection_state() == .disconnected
}

pub fn (value &RemoteClient) shell() ?string {
	if mut connection := value.remote_connection() {
		defer { connection.drop() }
		return connection.shell()
	}
	return none
}

pub fn (value &RemoteClient) default_system_shell() ?string {
	if mut connection := value.remote_connection() {
		defer { connection.drop() }
		return connection.default_system_shell()
	}
	return none
}

pub fn (value &RemoteClient) shares_network_interface() bool {
	if mut connection := value.remote_connection() {
		defer { connection.drop() }
		return connection.shares_network_interface()
	}
	return false
}

pub fn (value &RemoteClient) has_wsl_interop() bool {
	if mut connection := value.remote_connection() {
		defer { connection.drop() }
		return connection.has_wsl_interop()
	}
	return false
}

pub fn (value &RemoteClient) build_command(program ?string, args &[]string, env &map[string]string, cwd ?string, forward ?PortForward, interactive Interactive) !CommandTemplate {
	mut connection := value.remote_connection() or { return error('no remote connection') }
	defer { connection.drop() }
	return connection.build_command(program, args, env, cwd, forward, interactive)
}

pub fn (value &RemoteClient) build_stdio_command(command RemoteCommand) !StdioCommand {
	mut connection := value.remote_connection() or { return error('no remote connection') }
	defer { connection.drop() }
	return connection.build_stdio_command(command)
}

pub fn (value &RemoteClient) tcp_proxy_commands(address SocketAddress, timeout u64, program ?string, args &[]string) ![]CommandTemplate {
	mut connection := value.remote_connection() or { return error('no remote connection') }
	defer { connection.drop() }
	return connection.tcp_proxy_commands(address, timeout, program, args)
}

pub fn (value &RemoteClient) build_forward_ports_command(forwards []PortForward) !CommandTemplate {
	mut connection := value.remote_connection() or { return error('no remote connection') }
	defer { connection.drop() }
	return connection.build_forward_ports_command(forwards)
}

pub fn (value &RemoteClient) upload_directory(source string, destination string) !NativeOperation {
	mut connection := value.remote_connection() or { return error('no remote connection') }
	defer { connection.drop() }
	return connection.upload_directory(source, destination)
}

pub fn (value &RemoteClient) proto_client() ChannelClient {
	return value.owner.get().client.clone()
}

pub fn (value &'a RemoteClient) connection_options['a]() &'a RemoteConnectionOptions {
	return &value.owner.get().connection_options
}

pub fn (value &RemoteClient) path_style() PathStyle { return value.owner.get().path_style }

pub fn (value &RemoteClient) remote_platform() RemotePlatform { return value.owner.get().platform }

pub fn (value &RemoteClient) remote_os_version() ?string {
	return if text := value.owner.get().os_version { text.clone() } else { none }
}

pub fn (value &RemoteClient) connection_type() string {
	return value.owner.get().connection_options.connection_type()
}

pub fn (value &RemoteClient) force_disconnect() !NativeOperation {
	mut connection := value.remote_connection() or { return error('no active remote connection to disconnect') }
	defer { connection.drop() }
	return connection.kill()
}
