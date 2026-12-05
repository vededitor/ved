// SPDX-License-Identifier: GPL-3.0-or-later
module channelstore

import sync.arc

pub fn (store &ChannelStore) create_channel(name &string, parent_id ?u64, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .create, name: name.trim_left('#'), parent_id: parent_id }))
}

pub fn (mut store ChannelStore) move_channel(channel_id u64, to u64, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .move, channel_id: channel_id, parent_id: to }))
}

pub fn (mut store ChannelStore) reorder_channel(channel_id u64, direction Direction, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .reorder, channel_id: channel_id, direction: direction }))
}

pub fn (mut store ChannelStore) set_channel_visibility(channel_id u64, visibility Visibility, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .visibility, channel_id: channel_id, visibility: visibility }))
}

fn invite_key(channel_id u64, user_id u64) string { return '${channel_id}:${user_id}' }

fn (mut store ChannelStore) membership_request(request Request, failure string, mut host Host) arc.Arc[NativeTask] {
	key := invite_key(request.channel_id, request.user_id)
	if store.outgoing_invites[key] { return host.ready_error(failure) }
	store.outgoing_invites[key] = true
	host.notify()
	return host.schedule(store.work(.rpc, request))
}

pub fn (mut store ChannelStore) invite_member(channel_id u64, user_id u64, role Role, mut host Host) arc.Arc[NativeTask] {
	return store.membership_request(Request{ kind: .invite, channel_id: channel_id, user_id: user_id, role: role }, 'invite request already in progress', mut host)
}

pub fn (mut store ChannelStore) remove_member(channel_id u64, user_id u64, mut host Host) arc.Arc[NativeTask] {
	return store.membership_request(Request{ kind: .remove_member, channel_id: channel_id, user_id: user_id }, 'invite request already in progress', mut host)
}

pub fn (mut store ChannelStore) set_member_role(channel_id u64, user_id u64, role Role, mut host Host) arc.Arc[NativeTask] {
	return store.membership_request(Request{ kind: .set_role, channel_id: channel_id, user_id: user_id, role: role }, 'member request already in progress', mut host)
}

pub fn (mut store ChannelStore) rename(channel_id u64, new_name &string, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .rename, channel_id: channel_id, name: new_name.clone() }))
}

pub fn (mut store ChannelStore) respond_to_channel_invite(channel_id u64, accept bool, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .respond, channel_id: channel_id, accept: accept }))
}

pub fn (store &ChannelStore) fuzzy_search_members(channel_id u64, query string, limit u16, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(Work{ kind: .rpc, client: store.client_handle.clone(), store: store.self_handle.clone(), user_store_weak: [store.user_store.downgrade()], request: Request{ kind: .search, channel_id: channel_id, name: query, limit: u64(limit) } })
}

pub fn (store &ChannelStore) remove_channel(channel_id u64, mut host Host) arc.Arc[NativeTask] {
	return host.schedule(store.work(.rpc, Request{ kind: .remove, channel_id: channel_id }))
}

pub fn (store &ChannelStore) has_pending_channel_invite_response(channel &arc.Arc[Channel]) bool {
	_ = store
	_ = channel
	return false
}

pub fn (store &ChannelStore) has_pending_channel_invite(channel_id u64, user_id u64) bool {
	return store.outgoing_invites[invite_key(channel_id, user_id)]
}

// A job performs only owned I/O; UI mutations occur later in Delivery.apply.
// Error deliveries are applied too, ensuring pending invites/rejoin flags clear.
pub fn (work Work) perform(mut host Host) !Delivery {
	match work.kind {
		.rpc, .rejoin {
			response := host.rpc(&work.client, &work.request) or {
				return Delivery{ kind: work.kind, request_kind: work.request.kind, channel_id: work.request.channel_id, user_id: work.request.user_id, error_message: err.msg() }
			}
			if work.request.kind == .search {
				if work.user_store_weak.len == 0 { return error('missing user store') }
				_ := work.user_store_weak[0].upgrade() or { return error('user store was released') }
			}
			return Delivery{ kind: work.kind, request_kind: work.request.kind, channel_id: work.request.channel_id, user_id: work.request.user_id, response: response }
		}
		.participants {
			if work.user_store.len == 0 { return error('missing user store') }
			users := host.get_users(&work.user_store[0], work.user_ids.clone())!
			return Delivery{ kind: .participants, participants: work.participants.clone(), users: users }
		}
		.load {
			buffer := work.load_resource(mut host) or {
				return Delivery{ kind: .load, channel_id: work.request.channel_id, error_message: err.msg() }
			}
			return Delivery{ kind: .load, channel_id: work.request.channel_id, buffers: [buffer] }
		}
		.outgoing {
			for task in work.prerequisites {
				operations := host.await_operations(&task)!
				chunks := host.split_operations(operations)
				for chunk in chunks {
					host.send(&work.client, Request{ kind: .update_buffer, channel_id: work.request.channel_id, operations: chunk.clone() }) or {}
				}
			}
			return Delivery{ kind: .outgoing }
		}
		.delayed_disconnect { return Delivery{ kind: .delayed_disconnect } }
		.watch_status, .update_queue, .wait_channels {
			return error('persistent tasks use the store event polling methods')
		}
	}
}

pub fn (delivery Delivery) apply(mut store ChannelStore, mut host Host) !ActionResult {
	if delivery.kind == .rejoin { return store.apply_rejoin(delivery, mut host) }
	if delivery.kind == .delayed_disconnect {
		store.finish_disconnect(mut host)
		return ActionResult{}
	}
	if delivery.kind == .participants {
		store.apply_participants(&delivery.participants, &delivery.users, mut host)
		return ActionResult{}
	}
	if delivery.kind == .load {
		if delivery.error_message.len > 0 {
			store.fail_open(delivery.channel_id)
			return error(delivery.error_message.clone())
		}
		if delivery.buffers.len > 0 {
			store.complete_open(delivery.channel_id, &delivery.buffers[0], mut host)
		}
		mut buffers := []arc.Arc[NativeBuffer]{}
		for buffer in delivery.buffers { buffers << buffer.clone() }
		return ActionResult{ buffers: buffers }
	}
	if delivery.request_kind in [.invite, .remove_member, .set_role] {
		store.outgoing_invites.delete(invite_key(delivery.channel_id, delivery.user_id))
		host.notify()
	}
	if delivery.error_message.len > 0 { return error(delivery.error_message.clone()) }
	if delivery.request_kind in [.create, .rename] {
		channel := delivery.response.channel or { return error('missing channel in response') }
		id := channel.id
		update_task := store.update_channels(UpdateChannels{ channels: [channel.clone()] }, mut host)
		assert update_task.len == 0
		if delivery.request_kind == .create {
			// This event is emitted because the collab panel wants to clear the pending edit state
			// before this frame is rendered. But we can't guarantee that the collab panel's future
			// will resolve before this flush_effects finishes. Synchronously emitting this event
			// ensures that the collab panel will observe this creation before the frame completes
			host.emit(ChannelEvent{ kind: .channel_created, channel_id: id })
		} else {
			// This event is emitted because the collab panel wants to clear the pending edit state
			// before this frame is rendered. But we can't guarantee that the collab panel's future
			// will resolve before this flush_effects finishes. Synchronously emitting this event
			// ensures that the collab panel will observe this creation before the frame complete
			host.emit(ChannelEvent{ kind: .channel_renamed, channel_id: delivery.channel_id })
		}
		return ActionResult{ channel_id: id }
	}
	if delivery.request_kind == .search {
		host.insert_users(&store.user_store, delivery.response.users.clone())!
		mut members := []ChannelMembership{}
		for row in delivery.response.members {
			if user := host.cached_user(&store.user_store, row.user_id) {
				members << ChannelMembership{ user: user, role: row.role, kind: row.kind }
			}
		}
		return ActionResult{ members: members }
	}
	return ActionResult{}
}

fn (work &Work) load_resource(mut host Host) !arc.Arc[NativeBuffer] {
	for task in work.prerequisites { host.wait(&task)! }
	channel := host.lookup_channel(&work.store, work.request.channel_id)!
	if work.user_store.len == 0 { return error('missing user store') }
	return host.load_buffer(channel, work.client.clone(), work.user_store[0].clone(), work.store.clone())!
}
