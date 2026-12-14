// SPDX-License-Identifier: GPL-3.0-or-later
module channelstore

import sync.arc
import modules.collaboration.dbbuffers

pub fn (store &ChannelStore) has_open_channel_buffer(channel_id u64) bool {
	if handle := store.opened_buffers[channel_id] {
		if handle is OpenBuffer {
			if _ := handle.buffer.upgrade() { return true }
		}
	}
	return false
}

pub fn (mut store ChannelStore) open_channel_buffer(channel_id u64, mut host Host) arc.Arc[NativeTask] {
	return store.open_channel_resource(channel_id, 'notes', mut host)
}

/// Asynchronously open a given resource associated with a channel.
///
/// Make sure that the resource is only opened once, even if this method
/// is called multiple times with the same channel id while the first task
/// is still running.
pub fn (mut store ChannelStore) open_channel_resource(channel_id u64, resource_name string, mut host Host) arc.Arc[NativeTask] {
	if handle := store.opened_buffers[channel_id] {
		match handle {
			OpenBuffer {
				if buffer := handle.buffer.upgrade() {
					return host.wrap_open(host.ready_buffer(buffer), resource_name)
				}
			}
			LoadingBuffer { return host.wrap_open(handle.task.clone(), resource_name) }
		}
		store.opened_buffers.delete(channel_id)
	}
	ready := store.wait_for_channels(10000, mut host)
	task := host.schedule(Work{ kind: .load, client: store.client_handle.clone(), store: store.self_handle.clone(), user_store: [store.user_store.clone()], request: Request{ channel_id: channel_id }, prerequisites: [ready], resource_name: resource_name.clone() })
	store.opened_buffers[channel_id] = LoadingBuffer{ task: task.clone() }
	host.watch_open(task.clone(), store.self_handle.clone(), channel_id)
	return host.wrap_open(task, resource_name)
}

pub fn (mut store ChannelStore) complete_open(channel_id u64, buffer &arc.Arc[NativeBuffer], mut host Host) {
	_ = host
	store.opened_buffers[channel_id] = OpenBuffer{ buffer: buffer.downgrade() }
}

pub fn (mut store ChannelStore) fail_open(channel_id u64) {
	store.opened_buffers.delete(channel_id)
}

pub fn (mut store ChannelStore) handle_status(status Status, mut host Host) []arc.Arc[NativeTask] {
	match status {
		.connected { return [store.handle_connect(mut host)] }
		.signed_out, .upgrade_required { store.handle_disconnect(false, mut host) }
		.other { store.handle_disconnect(true, mut host) }
	}
	return []arc.Arc[NativeTask]{}
}

pub fn (mut store ChannelStore) handle_connect(mut host Host) arc.Arc[NativeTask] {
	store.channel_index.clear()
	store.invitations.clear()
	store.participants.clear()
	store.channel_index.clear()
	store.outgoing_invites.clear()
	store.disconnect_task.clear()
	mut versions := []dbbuffers.ChannelVersion{}
	for _, handle in store.opened_buffers {
		if handle is OpenBuffer {
			if buffer := handle.buffer.upgrade() {
				// Block on_buffer_update from sending UpdateChannelBuffer messages
				// until the rejoin completes. This prevents a race condition where
				// edits made during the rejoin async gap could inflate the server
				// version, causing offline edits to be filtered out by serialize_ops.
				host.set_rejoining(&buffer, true)
				snapshot := host.buffer_snapshot(&buffer)
				versions << dbbuffers.ChannelVersion{ channel_id: buffer.get().channel_id, epoch: snapshot.epoch, version: dbbuffers.version_to_wire(&snapshot.version) }
			}
		}
	}
	if versions.len == 0 { return host.ready_ok() }
	return host.schedule(store.work(.rejoin, Request{ kind: .rejoin, buffers: versions }))
}

pub fn (mut store ChannelStore) apply_rejoin(delivery Delivery, mut host Host) !ActionResult {
	if delivery.error_message.len > 0 {
		// Clear rejoining flag on all buffers since the rejoin failed
		for _, handle in store.opened_buffers {
			if handle is OpenBuffer {
				if buffer := handle.buffer.upgrade() { host.set_rejoining(&buffer, false) }
			}
		}
		return error(delivery.error_message.clone())
	}
	mut removed := []u64{}
	for id, handle in store.opened_buffers {
		match handle {
			LoadingBuffer {}
			OpenBuffer {
				buffer := handle.buffer.upgrade() or {
					removed << id
					continue
				}
				mut found := -1
				for index, remote in delivery.response.buffers {
					if remote.channel_id == buffer.get().channel_id {
						found = index
						break
					}
				}
				if found >= 0 {
					remote := &delivery.response.buffers[found]
					version := dbbuffers.version_from_wire(&remote.version)
					host.replace_collaborators(&buffer, remote.collaborators.clone())
					outgoing := host.serialize_operations(&buffer, version)
					host.decode_apply_operations(&buffer, remote.operations.clone()) or {
						host.log_error(err.msg())
						host.disconnect(&buffer)
						removed << id
						continue
					}
					host.connected(&buffer)
					outgoing_task := host.schedule(Work{ kind: .outgoing, client: store.client_handle.clone(), store: store.self_handle.clone(), request: Request{ channel_id: buffer.get().channel_id }, prerequisites: [outgoing] })
					host.detach(outgoing_task)
					continue
				}
				host.disconnect(&buffer)
				removed << id
			}
		}
	}
	for id in removed { store.opened_buffers.delete(id) }
	return ActionResult{}
}

pub fn (mut store ChannelStore) handle_disconnect(wait_for_reconnect bool, mut host Host) {
	host.notify()
	store.did_subscribe = false
	// If we're waiting for reconnect, set rejoining=true on all buffers immediately.
	// This prevents operations from being sent during the reconnection window,
	// before handle_connect has a chance to run and capture the version.
	if wait_for_reconnect {
		for _, handle in store.opened_buffers {
			if handle is OpenBuffer {
				if buffer := handle.buffer.upgrade() { host.set_rejoining(&buffer, true) }
			}
		}
	}
	if store.disconnect_task.len == 0 {
		store.disconnect_task << host.schedule(Work{
			kind:    .delayed_disconnect
			client:  store.client_handle.clone()
			store:   store.self_handle.clone()
			wait_ms: if wait_for_reconnect {
				reconnect_timeout_ms
			} else {
				u64(0)
			}
		})
	}
}

pub fn (mut store ChannelStore) finish_disconnect(mut host Host) {
	for _, handle in store.opened_buffers {
		if handle is OpenBuffer {
			if buffer := handle.buffer.upgrade() { host.disconnect(&buffer) }
		}
	}
}
