// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn packet(name string, data Payload) Packet { return Packet{ name: name, data: data } }

pub fn ack(response Response) ! { response_send(response, packet('Ack', Payload{}))! }

pub fn send(host &Host, receiver u64, message Packet) ! {
	host_transmit(host, PeerRequest{ operation: .send, receiver_id: receiver, packet: message })!
}

pub fn forward_send(session &Session, receiver u64, message Packet) ! {
	host_transmit(&session.state.get().host, PeerRequest{ operation: .forward_send, sender_id: session.connection_id(), receiver_id: receiver, packet: message })!
}

pub fn broadcast(sender ?u64, receivers &[]u64, message &Packet, host &Host, forwarded bool) {
	for index in 0 .. receivers.len {
		receiver := receivers[index]
		if value := sender {
			if value == receiver { continue }
		}
		if forwarded {
			host_transmit(host, PeerRequest{ operation: .forward_send, sender_id: sender or { 0 }, receiver_id: receiver, packet: message.clone() }) or { trace_error(host, 'failed to send to ${receiver} ${err.msg()}') }
		} else {
			send(host, receiver, message.clone()) or { trace_error(host, 'failed to send to ${receiver} ${err.msg()}') }
		}
	}
}

pub fn user_connection_ids(pool &PoolSnapshot, user_id u64) []u64 {
	mut ids := []u64{}
	for c in pool.connections { if c.user_id == user_id { ids << c.id } }
	return ids
}

pub fn channel_connection_ids(pool &PoolSnapshot, channel_id u64) []ChannelConnection {
	mut result := []ChannelConnection{}
	for m in pool.subscriptions {
		if m.channel_id == channel_id {
			for c in pool.connections {
				if c.user_id == m.user_id {
					result << ChannelConnection{ connection_id: c.id, user_id: c.user_id, role: m.role }
				}
			}
		}
	}
	return result
}

pub fn user_online(pool &PoolSnapshot, user_id u64) bool {
	for c in pool.connections { if c.user_id == user_id { return true } }
	return false
}

pub fn contact_for_user(user_id u64, busy bool, pool &PoolSnapshot) Contact {
	return Contact{ user_id: user_id, busy: busy, online: user_online(pool, user_id) }
}

pub fn build_initial_contacts_update(contacts []Contact, pool &PoolSnapshot) Payload {
	mut update := Payload{}
	for contact in contacts {
		match contact.kind {
			.accepted { update.contacts << contact_for_user(contact.user_id, contact.busy, pool) }
			.outgoing { update.outgoing_requests << contact.user_id }
			.incoming { update.incoming_requests << contact.user_id }
		}
	}
	return update
}

pub fn build_update_user_channels(channels &ChannelsForUser) Payload {
	return Payload{ channel_memberships: channels.channel_memberships.clone(), observed_buffer_versions: channels.observed_buffer_versions.clone() }
}

pub fn build_channels_update(channels ChannelsForUser) Payload {
	return Payload{ channels: channels.channels.clone(), latest_buffer_versions: channels.latest_buffer_versions.clone(), channel_participants: channels.channel_participants.clone(), channel_invitations: channels.invited_channels.clone() }
}

pub fn room_updated(room &Room, host &Host) {
	mut ids := []u64{}
	for p in room.participants { if peer := p.peer_id { ids << peer } }
	message := packet('RoomUpdated', Payload{ room: room.clone() })
	broadcast(none, &ids, &message, host, false)
}

pub fn channel_updated(channel &Channel, room &Room, host &Host, pool &PoolSnapshot) {
	mut participants := []u64{}
	for participant in room.participants { participants << participant.user_id }
	mut ids := []u64{}
	for c in channel_connection_ids(pool, channel.root_id) {
		if c.role.can_see_channel(channel.visibility) { ids << c.connection_id }
	}
	message := packet('UpdateChannels', Payload{ channel_participants: [ChannelParticipants{ channel_id: channel.id, participant_user_ids: participants }] })
	broadcast(none, &ids, &message, host, false)
}

pub fn channel_buffer_updated(sender_id u64, collaborators []u64, message &Packet, host &Host) {
	broadcast(sender_id, &collaborators, message, host, false)
}

pub fn send_notifications(pool &PoolSnapshot, host &Host, notifications []Notification) {
	for n in notifications {
		for id in user_connection_ids(pool, n.user_id) {
			send(host, id, packet('AddNotification', Payload{ notification: n.clone() })) or { trace_error(host, 'failed to send notification to ${id} ${err.msg()}') }
		}
	}
}

pub fn notify_membership_updated(pool &ConnectionPoolGuard, result MembershipUpdated, user_id u64, host &Host) ! {
	for membership in result.new_channels.channel_memberships {
		pool_update(pool, PoolMutation{ operation: .subscribe, user_id: user_id, channel_id: membership.channel_id, role: membership.role })!
	}
	for channel_id in result.removed_channels {
		pool_update(pool, PoolMutation{ operation: .unsubscribe, user_id: user_id, channel_id: channel_id })!
	}
	user_update := packet('UpdateUserChannels', Payload{ channel_memberships: result.new_channels.channel_memberships.clone() })
	mut channels := build_channels_update(result.new_channels.clone())
	channels.delete_channels = result.removed_channels.clone()
	channels.remove_channel_invitations = [result.channel_id]
	update := packet('UpdateChannels', channels)
	snapshot := pool_snapshot(pool)!
	for id in user_connection_ids(&snapshot, user_id) {
		send(host, id, user_update.clone()) or { trace_error(host, err.msg()) }
		send(host, id, update.clone()) or { trace_error(host, err.msg()) }
	}
}

pub fn update_user_contacts(user_id u64, session &Session) ! {
	db := session_db(session)!
	contacts := db_query(&db, DbRequest{ operation: .get_contacts, user_id: user_id })!
	busy := db_query(&db, DbRequest{ operation: .is_user_busy, user_id: user_id })!
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	contact := contact_for_user(user_id, busy.flag, &snapshot)
	for current in contacts.contacts {
		if current.kind == .accepted {
			for id in user_connection_ids(&snapshot, current.user_id) {
				send(&session.state.get().host, id, packet('UpdateContacts', Payload{ contacts: [contact] })) or { trace_error(&session.state.get().host, err.msg()) }
			}
		}
	}
}

pub fn project_left(project &LeftProject, session &Session) {
	for id in project.connection_ids {
		message := if project.should_unshare {
			packet('UnshareProject', Payload{ project_id: project.id })
		} else {
			packet('RemoveProjectCollaborator', Payload{ project_id: project.id, peer_id: session.connection_id() })
		}
		send(&session.state.get().host, id, message) or { trace_error(&session.state.get().host, err.msg()) }
	}
}

pub fn leave_channel_buffers_for_session(session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .leave_channel_buffers, connection_id: session.connection_id() })!
	for buffer in result.left_buffers {
		message := packet('UpdateChannelBufferCollaborators', Payload{ channel_id: buffer.channel_id, collaborators: buffer.collaborators.clone() })
		channel_buffer_updated(session.connection_id(), buffer.connections.clone(), &message, &session.state.get().host)
	}
}

pub fn user_to_proto(user User) User {
	return User{ id: user.id, username: user.username.clone(), avatar_url: user.avatar_url.clone(), github_login: user.github_login.clone(), name: user.name }
}

pub fn peer_ids(collaborators &[]Collaborator) []u64 {
	mut ids := []u64{}
	for c in collaborators { if id := c.peer_id { ids << id } }
	return ids
}
