// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/channel/src/channel_buffer.rs.
module channelbuffer

import modules.collaboration.channelstore
import modules.collaboration.channelview
import modules.collaboration.dbbuffers
import sync.arc

pub const acknowledge_debounce_interval_ms = u64(250)

pub enum Handler {
	operations
	collaborators
}

pub enum UpdateKind {
	local_operation
	remote_operation
	edited
	other
}

pub struct BufferUpdate {
pub:
	kind UpdateKind
	operation dbbuffers.Operation
	empty_selections bool
}

pub struct Acknowledgement implements IClone {
pub:
	buffer_id u64
	epoch u64
	version []dbbuffers.ClockEntry
	started_ms u64
}

pub fn (ack &Acknowledgement) due(now_ms u64) bool {
	return now_ms - ack.started_ms >= acknowledge_debounce_interval_ms
}

// The host binds the RPC client and the editor entity context. Operations cross
// this boundary in the same wire format used by the channel store.
pub interface Host {
mut:
	register(handler Handler)
	join(channel_id u64) !dbbuffers.JoinedBuffer
	capability(channel_id u64) channelstore.Capability
	open_remote(channel_id u64, buffer_id u64, replica_id u16, capability channelstore.Capability, text string) !arc.Arc[channelstore.NativeBuffer]
	apply(buffer_id u64, operations []dbbuffers.Operation) !
	subscribe(channel_id u64) !channelstore.Subscription
	remove_peer(buffer_id u64, replica_id u16)
	send_operation(channel_id u64, operation dbbuffers.Operation) !
	leave(channel_id u64) !
	version(buffer_id u64) dbbuffers.GlobalVersion
	acknowledge(ack Acknowledgement) !
	detach(ack Acknowledgement)
	find_channel(channel_id u64) ?arc.Arc[channelstore.Channel]
	emit(event channelview.BufferEvent)
	notify()
}

pub fn init(mut host Host) {
	host.register(.operations)
	host.register(.collaborators)
}

pub struct ChannelBuffer implements Owned {
pub:
	channel_id u64
	remote arc.Arc[channelstore.NativeBuffer] @[required]
	users arc.Arc[channelstore.NativeUserStore] @[required]
	buffer_epoch u64
	replica u16
mut:
	online bool
	rejoining bool
	peers map[u64]dbbuffers.Collaborator
	subscription ?channelstore.Subscription
	pending ?Acknowledgement
}

fn validate_operations(operations &[]dbbuffers.Operation) ! {
	for operation in operations {
		if operation.kind == .absent { return error('missing channel buffer operation') }
	}
}

pub fn new(channel_id u64, users arc.Arc[channelstore.NativeUserStore], mut host Host) !ChannelBuffer {
	response := host.join(channel_id)!
	if response.buffer_id == 0 { return error('Buffer id cannot be 0.') }
	validate_operations(&response.operations)!
	replica := u16(response.replica_id)
	capability := host.capability(channel_id)
	remote := host.open_remote(channel_id, response.buffer_id, replica, capability, response.base_text)!
	host.apply(response.buffer_id, response.operations)!
	subscription := host.subscribe(channel_id)!
	mut result := ChannelBuffer{
		channel_id: channel_id
		users: users
		remote: remote
		replica: replica
		buffer_epoch: response.epoch
		subscription: subscription
		online: true
	}
	result.replace_collaborators(response.collaborators, mut host)
	return result
}

pub fn (buffer ChannelBuffer) release(mut host Host) {
	buffer.finish(mut host)
	drop_owned(buffer)
}

fn (buffer &ChannelBuffer) finish(mut host Host) {
	if !buffer.online { return }
	if ack := buffer.pending { host.detach(ack) }
	host.leave(buffer.channel_id) or { eprintln(err) }
}

pub fn (mut buffer ChannelBuffer) connected(mut host Host) {
	buffer.online = true
	buffer.rejoining = false
	if buffer.subscription == none {
		buffer.subscription = host.subscribe(buffer.channel_id) or { return }
		host.emit(.connected)
	}
}

pub fn (mut buffer ChannelBuffer) set_rejoining(value bool) {
	buffer.rejoining = value
}

pub fn (buffer &ChannelBuffer) remote_id() u64 { return buffer.remote.get().id }

pub fn (buffer &ChannelBuffer) user_store() arc.Arc[channelstore.NativeUserStore] {
	return buffer.users.clone()
}

pub fn peer_key(peer dbbuffers.ConnectionId) u64 {
	return (u64(peer.owner_id) << 32) | u64(peer.id)
}

pub fn (mut buffer ChannelBuffer) replace_collaborators(collaborators []dbbuffers.Collaborator, mut host Host) {
	mut peers := map[u64]dbbuffers.Collaborator{}
	for collaborator in collaborators {
		peers[peer_key(collaborator.peer_id)] = collaborator
	}
	for key, previous in buffer.peers {
		if key !in peers {
			host.remove_peer(buffer.remote_id(), u16(previous.replica_id))
		}
	}
	buffer.peers = peers
	host.emit(.collaborators_changed)
	host.notify()
}

pub fn (buffer &ChannelBuffer) handle_update_channel_buffer(operations []dbbuffers.Operation, mut host Host) ! {
	validate_operations(&operations)!
	host.notify()
	host.apply(buffer.remote_id(), operations)!
}

pub fn (mut buffer ChannelBuffer) handle_update_channel_buffer_collaborators(peers []dbbuffers.Collaborator, mut host Host) {
	buffer.replace_collaborators(peers, mut host)
}

pub fn (buffer &ChannelBuffer) on_buffer_update(update BufferUpdate, always_active bool, mut host Host) {
	match update.kind {
		.local_operation {
			if buffer.rejoining || (always_active && update.operation.kind == .update_selections
				&& update.empty_selections) { return }
			host.send_operation(buffer.channel_id, update.operation) or { eprintln(err) }
		}
		.edited { host.emit(.buffer_edited) }
		else {}
	}
}

// Capture the clock at scheduling time. Replacing this value cancels the old timer.
pub fn (mut buffer ChannelBuffer) acknowledge_buffer_version(now_ms u64, mut host Host) {
	version := host.version(buffer.remote_id())
	buffer.pending = Acknowledgement{
		started_ms: now_ms
		buffer_id: buffer.remote_id()
		epoch: buffer.epoch()
		version: dbbuffers.version_to_wire(&version)
	}
}

pub fn (mut buffer ChannelBuffer) poll(now_ms u64, mut host Host) {
	if ack := buffer.pending {
		if !ack.due(now_ms) { return }
		buffer.pending = none
		host.acknowledge(ack) or {}
	}
}

pub fn (buffer &ChannelBuffer) epoch() u64 { return buffer.buffer_epoch }

pub fn (buffer &ChannelBuffer) buffer() arc.Arc[channelstore.NativeBuffer] {
	return buffer.remote.clone()
}

pub fn (buffer &ChannelBuffer) collaborators() map[u64]dbbuffers.Collaborator {
	return buffer.peers.clone()
}

pub fn (buffer &ChannelBuffer) channel(mut host Host) ?arc.Arc[channelstore.Channel] {
	return host.find_channel(buffer.channel_id)
}

pub fn (mut buffer ChannelBuffer) disconnect(mut host Host) {
	if !buffer.online { return }
	buffer.online = false
	buffer.rejoining = false
	buffer.subscription = none
	host.emit(.disconnected)
	host.notify()
}

pub fn (_ &ChannelBuffer) channel_changed(mut host Host) {
	host.emit(.channel_changed)
	host.notify()
}

pub fn (buffer &ChannelBuffer) is_connected() bool { return buffer.online }

pub fn (buffer &ChannelBuffer) replica_id() u16 { return buffer.replica }
