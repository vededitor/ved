// SPDX-License-Identifier: GPL-3.0-or-later
module rpcpeer

import sync.arc

pub struct IoTask implements Drop {
mut:
	trace         []TraceSink
	started       bool
	peer          Peer
	id            ConnectionId
	responses     arc.Arc[ResponseTable]
	streams       arc.Arc[ResponseTable]
	outgoing      arc.Arc[NativeHandle]
	incoming      arc.Arc[NativeHandle]
	transport     arc.Arc[NativeHandle]
	keepalive_at  u64
	receive_at    u64
	write_at      u64
	processing_at u64
	writing       bool
	pinging       bool
	processing    []Message
	finished      bool
}

fn (mut task IoTask) finish() {
	if task.finished { return }
	task.finished = true
	task.responses.get().close()
	task.streams.get().close()
	task.peer.disconnect(task.id)
	if task.started { task.log('handle io future: end') }
	task.peer.owner.drop()
	task.responses.drop()
	task.streams.drop()
	task.outgoing.drop()
	task.incoming.drop()
	task.transport.drop()
	for task.processing.len > 0 { drop_owned(task.processing.pop()) }
}

// Drives the translated biased-select loop. Native polling must install a
// wake; the executor also wakes at next_deadline(). No busy loop is required.
pub fn (mut task IoTask) poll(now_ms u64, mut runtime Runtime) !bool {
	if task.finished { return true }
	if !task.started {
		task.started = true
		task.log('handle io future: start')
		// Send messages on this frequency so the connection isn't closed.
		task.keepalive_at = now_ms + keepalive_interval_ms
		// Disconnect if we don't receive messages at least this frequently.
		task.receive_at = now_ms + receive_timeout_ms
	}
	for {
		if task.writing {
			status := runtime.poll_write(&task.transport) or {
				task.finish()
				return error(if task.pinging {
					'failed to send keepalive: ${err}'
				} else {
					'failed to write RPC message: ${err}'
				})
			}
			if status == .ready {
				task.log(if task.pinging {
					'keepalive interval: done pinging'
				} else {
					'outgoing rpc message: done writing'
				})
				task.log(if task.pinging {
					'keepalive interval: resetting after pinging'
				} else {
					'keepalive interval: resetting after sending message'
				})
				task.writing = false
				task.keepalive_at = now_ms + keepalive_interval_ms
				continue
			}
			if now_ms >= task.write_at {
				task.log(if task.pinging {
					'keepalive interval: pinging timed out'
				} else {
					'outgoing rpc message: writing timed out'
				})
				task.finish()
				return error(if task.pinging {
					'timed out sending keepalive'
				} else {
					'timed out writing message'
				})
			}
			return false
		}
		if task.processing.len > 0 {
			status := runtime.poll_incoming_send(&task.incoming, &task.processing[0]) or {
				task.finish()
				return err
			}
			if status == .ready {
				task.log('incoming rpc message: processed')
				for task.processing.len > 0 { drop_owned(task.processing.pop()) }
				continue
			}
			if status == .closed {
				task.log('incoming rpc message: channel closed')
				task.finish()
				return true
			}
			if now_ms >= task.processing_at {
				task.log('incoming rpc message: processing timed out')
				task.finish()
				return error('timed out processing incoming message')
			}
			return false
		}
		mut outgoing := runtime.poll_message(&task.outgoing)
		if outgoing.state == .closed {
			task.log('outgoing rpc message: channel closed')
			task.finish()
			return true
		}
		if outgoing.state == .ready {
			if outgoing.values.len != 1 {
				task.finish()
				return error('channel returned invalid message count')
			}
			task.log('outgoing rpc message: writing')
			runtime.begin_write(&task.transport, outgoing.values.pop()) or {
				task.finish()
				return error('failed to write RPC message: ${err}')
			}
			task.writing = true
			task.pinging = false
			task.write_at = now_ms + write_timeout_ms
			continue
		}
		if now_ms >= task.keepalive_at {
			task.log('keepalive interval: pinging')
			runtime.begin_write(&task.transport, Message{ kind: .ping }) or {
				task.finish()
				return error('failed to send keepalive: ${err}')
			}
			task.writing = true
			task.pinging = true
			task.write_at = now_ms + write_timeout_ms
			continue
		}
		mut incoming := runtime.poll_read(&task.transport) or {
			task.finish()
			return error('error reading rpc message from socket: ${err}')
		}
		if incoming.state == .closed {
			task.finish()
			return error('error reading rpc message from socket: connection closed')
		}
		if incoming.state == .ready {
			task.log('incoming rpc message: received')
			task.log('receive timeout: resetting')
			task.receive_at = now_ms + receive_timeout_ms
			if incoming.values.len != 1 {
				task.finish()
				return error('reader returned invalid message count')
			}
			message := incoming.values.pop()
			if message.kind == .envelope {
				task.log('incoming rpc message: processing')
				task.processing << message
				task.processing_at = now_ms + write_timeout_ms
			}
			continue
		}
		if now_ms >= task.receive_at {
			task.log('receive timeout: delay between messages too long')
			task.finish()
			return error('delay between messages too long')
		}
		return false
	}
	return false
}

pub fn (task &IoTask) next_deadline() u64 {
	if !task.started { return 0 }
	if task.writing { return task.write_at }
	if task.processing.len > 0 { return task.processing_at }
	return if task.keepalive_at < task.receive_at { task.keepalive_at } else { task.receive_at }
}

@[markused]
fn (mut task IoTask) drop() {
	if task.started { task.finish() }
	task.peer.owner.drop()
	task.responses.drop()
	task.streams.drop()
	task.outgoing.drop()
	task.incoming.drop()
	task.transport.drop()
	for task.trace.len > 0 { drop_owned(task.trace.pop()) }
	unsafe { task.trace.free() }
	unsafe { task.processing.free() }
}

fn (task &IoTask) log(message string) {
	task.trace[0].emit(LogEvent{ connection: task.id, message: message })
}
