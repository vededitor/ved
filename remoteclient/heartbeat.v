// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

struct HeartbeatTask implements Owned, Drop {
mut:
	activity     []Receiver
	ping         []RequestFuture
	missed       int
	deadline     u64
	timer_active bool = true
	done         bool
}

fn heartbeat(activity Receiver, now u64) HeartbeatTask {
	return HeartbeatTask{ activity: [activity], deadline: now + heartbeat_interval_ms }
}

@[markused]
fn (mut value HeartbeatTask) drop() {
	for i in 0 .. value.activity.len { value.activity[i].drop() }
	value.activity = []Receiver{}
	for i in 0 .. value.ping.len { value.ping[i].drop() }
	value.ping = []RequestFuture{}
}

fn (mut task HeartbeatTask) poll(client &RemoteClient) {
	if task.done { return }
	data := client.owner.get()
	now := data.app.host.clock()
	mut activity := task.activity[0].poll()
	defer { activity.drop() }
	if task.ping.len == 0 {
		if activity.status == .closed {
			data.app.host.info('remote heartbeat: connection activity channel has been dropped. stopping.')
			task.done = true
			return
		}
		if activity.status == .ready {
			if task.missed != 0 {
				task.missed = 0
				client.handle_heartbeat_result(0)
			}
			task.deadline = now + heartbeat_interval_ms
			task.timer_active = true
			return
		}
		if !task.timer_active || now < task.deadline { return }
		data.app.host.info('Sending heartbeat to server...')
		task.ping << data.client.ping(heartbeat_timeout_ms, now)
	}
	// Activity wins the inner race, including a closed activity channel.
	mut failed := false
	if activity.status == .pending {
		mut response := task.ping[0].poll(now)
		defer { response.drop() }
		if response.status == .pending { return }
		failed = response.failure.len > 0
	}
	task.ping[0].drop()
	task.ping = []RequestFuture{}
	if failed {
		task.missed++
		data.app.host.info('No heartbeat from server after 5s. Missed heartbeat ${task.missed} out of ${max_missed_heartbeats}.')
	} else if task.missed != 0 {
		task.missed = 0
	} else {
		// Rust continues before replacing the completed fused timer in this branch.
		task.timer_active = false
		return
	}
	if client.handle_heartbeat_result(task.missed) {
		task.done = true
		return
	}
	task.deadline = now + heartbeat_interval_ms
	task.timer_active = true
}

// true is ControlFlow::Break.
pub fn (value &RemoteClient) handle_heartbeat_result(missed int) bool {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.state.len == 0 { panic('heartbeat result requires a remote client state') }
	mut state := data.state.pop()
	if missed > 0 { state.heartbeat_missed() } else { state.heartbeat_recovered() }
	value.set_state(state)
	if missed >= max_missed_heartbeats {
		data.app.host.info('Missed last ${missed} heartbeats. Reconnecting...')
		value.reconnect() or { data.app.host.info('failed to start reconnect process after missing heartbeats: ${err.msg()}') }
		return true
	}
	return false
}

pub fn (value &RemoteClient) monitor(operation &NativeOperation) {
	mut result := operation.poll()
	defer { result.drop() }
	if result.status == .pending { return }
	data := value.owner.get()
	if result.reply.failure.len == 0 && result.reply.server_not_running {
		data.app.host.info('failed to reconnect because server is not running')
		value.set_state(State{ kind: .server_not_running })
		return
	}
	if result.reply.failure.len > 0 {
		data.app.host.info('remote io task died with error: ${result.reply.failure}. reconnecting...')
	} else {
		data.app.host.info('proxy process terminated unexpectedly: ${result.reply.code}')
	}
	value.reconnect() or {}
}

pub fn (value &RemoteClient) poll() {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	data.client.read_messages() or { data.app.host.info(err.msg()) }
	if data.reconnect_task.len > 0 {
		generation := data.reconnect_generation
		mut task := data.reconnect_task.pop()
		mut result := task.poll(value)
		if result.states.len > 0 {
			mut state := result.states.pop()
			result.states = []State{}
			result.drop()
			task.drop()
			kind := state.kind
			if data.state.len > 0 && data.state[0].kind == .reconnecting {
				match kind {
					.connected { data.app.host.info('Successfully reconnected') }
					.reconnect_failed {
						data.app.host.info('Reconnect attempt ${state.attempts} failed: ${state.failure}. Starting new attempt...')
					}
					.reconnect_exhausted {
						data.app.host.info('Reconnect attempt failed and all attempts exhausted')
					}
					else {}
				}
				applied := value.try_set_state(state, .reconnecting)
				if applied && kind == .connected { data.app.host.event(.reconnected) }
			} else {
				state.drop()
			}
			if data.state.len > 0 && data.state[0].is_reconnect_failed() {
				value.reconnect() or { data.app.host.info(err.msg()) }
			} else if data.state.len == 0 || !data.state[0].is_reconnect_exhausted() {
				data.app.host.info('State has transition from Reconnecting into new state while attempting reconnect.')
			}
		} else {
			result.drop()
			if generation == data.reconnect_generation {
				data.reconnect_task << task
			} else {
				task.drop()
			}
		}
	}
	if data.state.len > 0 && data.state[0].multiplex.len > 0 {
		mut operation := data.state[0].multiplex[0].clone()
		defer { operation.drop() }
		value.monitor(&operation)
	}
	if data.state.len > 0 && data.state[0].heartbeats.len > 0 {
		mut task := data.state[0].heartbeats.pop()
		task.poll(value)
		if !task.done && data.state.len > 0 && data.state[0].kind in [.connected, .heartbeat_missed] {
			data.state[0].heartbeats << task
		} else {
			task.drop()
		}
	}
}
