// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc

pub struct ClientPoll implements Owned, Drop {
pub mut:
	status    PollStatus
	failure   string
	clients   []RemoteClient
	cancelled bool
}

@[markused]
pub fn (mut value ClientPoll) drop() {
	value.failure = ''
	for i in 0 .. value.clients.len { value.clients[i].drop() }
	value.clients = []RemoteClient{}
}

pub struct ClientFuture implements Owned, Drop {
mut:
	clients      []RemoteClient
	connections  []Connection
	delegates    []Delegate
	proxy        []NativeOperation
	activity     []Receiver
	cancellation []SignalWait[bool]
	ready        []SignalWait[bool]
	ping         []RequestFuture
	stage        int
	deadline     u64
	failure      string
	cancelled    bool
}

@[markused]
pub fn (mut value ClientFuture) drop() {
	for i in 0 .. value.proxy.len { value.proxy[i].drop() }
	value.proxy = []NativeOperation{}
	for i in 0 .. value.activity.len { value.activity[i].drop() }
	value.activity = []Receiver{}
	for i in 0 .. value.ping.len { value.ping[i].drop() }
	value.ping = []RequestFuture{}
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []Connection{}
	for i in 0 .. value.delegates.len { value.delegates[i].drop() }
	value.delegates = []Delegate{}
	for i in 0 .. value.clients.len { value.clients[i].drop() }
	value.clients = []RemoteClient{}
	for i in 0 .. value.cancellation.len { value.cancellation[i].drop() }
	value.cancellation = []SignalWait[bool]{}
	for i in 0 .. value.ready.len { value.ready[i].drop() }
	value.ready = []SignalWait[bool]{}
	value.failure = ''
}

pub fn new_remote_client(identifier ConnectionIdentifier, connection Connection, cancellation SignalWait[bool], delegate Delegate, app &Application) ClientFuture {
	mut remote := connection
	defer { remote.drop() }
	mut retained_delegate := delegate
	defer { retained_delegate.drop() }
	outgoing, outgoing_receiver := channel(0)
	incoming, incoming_receiver := channel(0)
	activity, activity_receiver := channel(1)
	client := channel_client(incoming_receiver, outgoing, app.host.clone(), 'client', remote.has_wsl_interop())
	unique_identifier := identifier.to_string(app.host.release_channel)
	this := RemoteClient{ owner: arc.new(RemoteData{ app: app.clone(), client: client.clone(), unique_identifier: unique_identifier.clone(), connection_options: remote.connection_options(), path_style: remote.path_style(), platform: remote.remote_platform(), os_version: remote.remote_os_version(), state: [State{ kind: .connecting }] }) }
	C.zrc_lock()
	mut active := unsafe { app.active.get() }
	for key in active.values.keys() {
		if owner := active.values[key].upgrade() {
			mut living := RemoteClient{ owner: owner }
			living.drop()
		} else {
			active.values[key].drop()
			active.values.delete(key)
		}
	}
	if unique_identifier in active.values {
		if owner := active.values[unique_identifier].upgrade() {
			mut old := RemoteClient{ owner: owner }
			old.supersede()
			old.drop()
		}
		active.values[unique_identifier].drop()
	}
	active.values[unique_identifier] = this.owner.downgrade()
	C.zrc_unlock()
	proxy := remote.start_proxy(unique_identifier.clone(), false, incoming, outgoing_receiver, activity, retained_delegate.clone()) or {
		return ClientFuture{ clients: [this], cancellation: [cancellation], stage: 3, failure: err.msg() }
	}
	return ClientFuture{ clients: [this], connections: [remote.clone()], delegates: [retained_delegate.clone()], proxy: [proxy], activity: [activity_receiver], cancellation: [cancellation], ready: [client.wait_for_remote_started()], deadline: app.host.clock() + app.host.initial_timeout() }
}

pub fn (mut value ClientFuture) poll() ClientPoll {
	if value.stage == 4 { return ClientPoll{ status: .closed } }
	if value.cancellation.len > 0 && value.cancellation[0].poll().status != .pending {
		value.drop()
		value.stage = 4
		value.cancelled = true
		return ClientPoll{ status: .ready, cancelled: true }
	}
	if value.stage == 3 {
		failure := value.failure.clone()
		if value.clients.len > 0 {
			value.clients[0].owner.get().app.host.info('failed to establish connection: ${failure}')
		}
		value.drop()
		value.stage = 4
		return ClientPoll{ status: .ready, failure: failure }
	}
	data := value.clients[0].owner.get()
	now := data.app.host.clock()
	data.client.read_messages() or { data.app.host.info(err.msg()) }
	if value.stage == 0 {
		status := value.ready[0].poll().status
		if status == .ready {
			value.stage = 1
			value.ping << data.client.ping(heartbeat_timeout_ms, now)
		} else {
			mut io := value.proxy[0].poll()
			defer { io.drop() }
			if status == .closed {
				mut failure := 'remote client exited before becoming ready'
				if io.status != .pending {
					failure += if io.reply.failure.len > 0 {
						', error=${io.reply.failure}'
					} else {
						', exit_code=${io.reply.code}'
					}
				}
				value.failure = failure
				value.stage = 3
			} else if now >= value.deadline || io.status != .pending {
				value.failure = if io.status != .pending {
					if io.reply.failure.len > 0 {
						'Client exited with error ${io.reply.failure}'
					} else {
						'Client exited with exit_code ${io.reply.code}'
					}
				} else {
					'client did not become ready within the timeout'
				}
				value.stage = 3
			} else {
				return ClientPoll{ status: .pending }
			}
		}
	}
	if value.stage == 3 { return value.poll() }
	// The monitor is active while the initial ping is awaited, as in cx.spawn.
	value.clients[0].monitor(&value.proxy[0])
	mut ping := value.ping[0].poll(now)
	defer { ping.drop() }
	if ping.status == .pending { return ClientPoll{ status: .pending } }
	if ping.failure.len > 0 {
		value.failure = ping.failure.clone()
		value.stage = 3
		return value.poll()
	}
	mut state := State{ kind: .connected, connections: [value.connections[0].clone()], delegates: [value.delegates[0].clone()], multiplex: [value.proxy[0].clone()], heartbeats: [heartbeat(value.activity.pop(), now)] }
	C.zrc_lock()
	mut target := unsafe { value.clients[0].owner.get() }
	for i in 0 .. target.state.len { target.state[i].drop() }
	target.state = [state]
	C.zrc_unlock()
	telemetry := Telemetry{ name: 'Remote Connection Established', connection_type: data.connection_options.connection_type(), remote_os: data.platform.os.display_name(), remote_os_version: if text := data.os_version {
		text.clone()
	} else {
		none
	}, remote_arch: data.platform.arch.as_str() }
	data.app.host.telemetry(data.app.host.backend.resource.resource(), &telemetry)
	result := value.clients[0].clone()
	value.drop()
	value.stage = 4
	return ClientPoll{ status: .ready, clients: [result] }
}

pub struct ShutdownTask implements Owned, Drop {
mut:
	state         []State
	client        ChannelClient
	host          Host
	send_shutdown bool
	started       bool
	deadline      u64
	done          bool
}

@[markused]
pub fn (mut value ShutdownTask) drop() {
	for i in 0 .. value.state.len { value.state[i].drop() }
	value.state = []State{}
	value.client.drop()
	value.host.drop()
}

pub fn (value &RemoteClient) shutdown_processes(send_shutdown bool) ?ShutdownTask {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.state.len == 0 { return none }
	mut state := data.state.pop()
	if state.kind != .connected {
		state.drop()
		return none
	}
	return ShutdownTask{ state: [state], client: data.client.clone(), host: data.app.host.clone(), send_shutdown: send_shutdown }
}

pub fn (mut value ShutdownTask) poll() PollStatus {
	if value.done { return .closed }
	if !value.started {
		value.started = true
		if value.send_shutdown {
			value.client.send(envelope(.shutdown_remote_server, 'ShutdownRemoteServer')) or { value.host.info(err.msg()) }
			value.deadline = value.host.clock() + 50
		}
	}
	if value.send_shutdown && value.host.clock() < value.deadline { return .pending }
	value.drop()
	value.done = true
	return .ready
}

pub fn (value &RemoteClient) supersede() {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.state.len == 0 || !(data.state[0].can_reconnect() || data.state[0].is_reconnecting()) {
		return
	}
	data.app.host.info('a new connection took over the remote server ${data.unique_identifier}, stopping this client')
	for i in 0 .. data.reconnect_task.len { data.reconnect_task[i].drop() }
	data.reconnect_task = []ReconnectWork{}
	data.reconnect_generation++
	value.set_state(State{ kind: .server_not_running })
}

pub fn (value &RemoteClient) force_heartbeat_timeout(attempts int) {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.state.len == 0 {
		data.app.host.info('ignoring forced heartbeat timeout, not connected')
		return
	}
	mut state := data.state.pop()
	// The Rust pattern match follows state.take(): an ignored non-connected state stays absent.
	if state.kind != .connected {
		state.drop()
		data.app.host.info('ignoring forced heartbeat timeout, not connected')
		return
	}
	if attempts == 0 {
		state.kind = .heartbeat_missed
		state.missed_heartbeats = max_missed_heartbeats
	} else {
		state.kind = .reconnect_failed
		state.attempts = attempts
		state.failure = 'forced heartbeat timeout'
		for i in 0 .. state.multiplex.len { state.multiplex[i].drop() }
		state.multiplex = []NativeOperation{}
		for i in 0 .. state.heartbeats.len { state.heartbeats[i].drop() }
		state.heartbeats = []HeartbeatTask{}
	}
	value.set_state(state)
	value.reconnect() or { data.app.host.info('forcing heartbeat timeout: ${err.msg()}') }
}
