// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

struct ReconnectWork implements Owned, Drop {
mut:
	attempts    int
	stage       int
	connections []Connection
	delegates   []Delegate
	operations  []NativeOperation
	connecting  []ConnectFuture
	proxy       []NativeOperation
	activity    []Receiver
	ready       []SignalWait[bool]
	resync      []RequestFuture
	deadline    u64
}

@[markused]
fn (mut value ReconnectWork) drop() {
	for i in 0 .. value.proxy.len { value.proxy[i].drop() }
	value.proxy = []NativeOperation{}
	for i in 0 .. value.operations.len { value.operations[i].drop() }
	value.operations = []NativeOperation{}
	for i in 0 .. value.connecting.len { value.connecting[i].drop() }
	value.connecting = []ConnectFuture{}
	for i in 0 .. value.activity.len { value.activity[i].drop() }
	value.activity = []Receiver{}
	for i in 0 .. value.resync.len { value.resync[i].drop() }
	value.resync = []RequestFuture{}
	for i in 0 .. value.ready.len { value.ready[i].drop() }
	value.ready = []SignalWait[bool]{}
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []Connection{}
	for i in 0 .. value.delegates.len { value.delegates[i].drop() }
	value.delegates = []Delegate{}
}

struct ReconnectPoll implements Owned, Drop {
mut:
	states []State
}

@[markused]
fn (mut value ReconnectPoll) drop() {
	for i in 0 .. value.states.len { value.states[i].drop() }
	value.states = []State{}
}

fn (value &ReconnectWork) failed(message string, host &Host) ReconnectPoll {
	value.delegates[0].set_status(message.clone()) or { host.info(err.msg()) }
	return ReconnectPoll{ states: [State{ kind: .reconnect_failed, attempts: value.attempts, failure: message, connections: [value.connections[0].clone()], delegates: [value.delegates[0].clone()] }] }
}

pub fn (value &RemoteClient) reconnect() ! {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.state.len == 0 || !data.state[0].can_reconnect() {
		state := if data.state.len == 0 { 'no state set' } else { data.state[0].str() }
		message := 'aborting reconnect, because not in state that allows reconnecting: ${state}'
		data.app.host.info(message.clone())
		return error(message)
	}
	mut state := data.state.pop()
	defer { state.drop() }
	attempts := (if state.kind == .reconnect_failed { state.attempts } else { 0 }) + 1
	for i in 0 .. state.multiplex.len { state.multiplex[i].drop() }
	state.multiplex = []NativeOperation{}
	for i in 0 .. state.heartbeats.len { state.heartbeats[i].drop() }
	state.heartbeats = []HeartbeatTask{}
	if attempts > max_reconnect_attempts {
		data.app.host.info('Failed to reconnect to after ${max_reconnect_attempts} attempts, giving up')
		value.set_state(State{ kind: .reconnect_exhausted })
		return
	}
	value.set_state(State{ kind: .reconnecting })
	data.app.host.info('Trying to reconnect to remote server... Attempt ${attempts}')
	mut work := ReconnectWork{ attempts: attempts, connections: [state.connections[0].clone()], delegates: [state.delegates[0].clone()] }
	// Native kill begins in the task's first poll, retaining transport/delegate meanwhile.
	for i in 0 .. data.reconnect_task.len { data.reconnect_task[i].drop() }
	data.reconnect_task = [work]
	data.reconnect_generation++
}

fn (mut work ReconnectWork) poll(client &RemoteClient) ReconnectPoll {
	data := client.owner.get()
	host := &data.app.host
	now := host.clock()
	if work.stage == 0 {
		operation := work.connections[0].kill() or { return work.failed('Failed to kill remote_connection process: ${err.msg()}', host) }
		work.operations << operation
		work.stage = 1
	}
	if work.stage == 1 {
		mut result := work.operations[0].poll()
		defer { result.drop() }
		if result.status == .pending { return ReconnectPoll{} }
		if result.reply.failure.len > 0 {
			return work.failed('Failed to kill remote_connection process: ${result.reply.failure}', host)
		}
		work.operations[0].drop()
		work.operations = []NativeOperation{}
		work.connecting << data.app.pool.connect(work.connections[0].connection_options(), work.connections[0].remote_platform().os, work.delegates[0].clone())
		work.stage = 2
	}
	if work.stage == 2 {
		mut result := work.connecting[0].poll()
		defer { result.drop() }
		if result.status == .pending { return ReconnectPoll{} }
		if result.failure.len > 0 { return work.failed(result.failure.clone(), host) }
		outgoing, outgoing_receiver := channel(0)
		incoming, incoming_receiver := channel(0)
		activity, activity_receiver := channel(1)
		proxy := result.connections[0].start_proxy(data.unique_identifier.clone(), true, incoming, outgoing_receiver, activity, work.delegates[0].clone()) or { return work.failed(err.msg(), host) }
		work.connections[0].drop()
		work.connections = [result.connections[0].clone()]
		work.connecting[0].drop()
		work.connecting = []ConnectFuture{}
		work.proxy << proxy
		work.activity << activity_receiver
		work.ready << data.client.reconnect(incoming_receiver, outgoing)
		work.resync << data.client.resync(host.reconnect_timeout(), now)
		work.deadline = now + host.reconnect_timeout()
		work.stage = 3
	}
	client.monitor(&work.proxy[0])
	data.client.read_messages() or { host.info(err.msg()) }
	if work.stage == 3 {
		status := work.ready[0].poll().status
		if status == .closed {
			return work.failed('Remote connection closed before becoming ready', host)
		}
		if status == .pending {
			if now >= work.deadline {
				return work.failed('Timed out waiting for remote connection', host)
			}
			return ReconnectPoll{}
		}
		work.stage = 4
	}
	mut resync := work.resync[0].poll(now)
	defer { resync.drop() }
	if resync.status == .pending { return ReconnectPoll{} }
	if resync.failure.len > 0 { return work.failed(resync.failure.clone(), host) }
	return ReconnectPoll{ states: [State{ kind: .connected, connections: [work.connections[0].clone()], delegates: [work.delegates[0].clone()], multiplex: [work.proxy[0].clone()], heartbeats: [heartbeat(work.activity.pop(), now)] }] }
}
