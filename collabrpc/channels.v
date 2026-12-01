// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn subscribe_to_channels(_ Packet, session &Session) ! {
	subscribe_user_to_channels(session.user_id(), session)!
}

pub fn subscribe_user_to_channels(user_id u64, session &Session) ! {
	channels := load_user_channels(user_id, session)!
	pool := session_connection_pool(session)!
	for membership in channels.channel_memberships {
		pool_update(&pool, PoolMutation{ operation: .subscribe, user_id: user_id, channel_id: membership.channel_id, role: membership.role })!
	}
	send(&session.state.get().host, session.connection_id(), packet('UpdateUserChannels', build_update_user_channels(&channels)))!
	send(&session.state.get().host, session.connection_id(), packet('UpdateChannels', build_channels_update(channels)))!
}

fn load_user_channels(user_id u64, session &Session) !ChannelsForUser {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .get_channels_for_user, user_id: user_id })!
	return result.channels_for_user.clone()
}

pub fn create_channel(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .create_channel, user_id: session.user_id(), payload: request.data.clone() })!
	channel := result.channel or { return error('database did not return created channel') }
	response_send(response, packet('CreateChannelResponse', Payload{ channel: channel.clone(), parent_id: request.data.parent_id }))!
	pool := session_connection_pool(session)!
	if membership := result.membership {
		pool_update(&pool, PoolMutation{ operation: .subscribe, user_id: membership.user_id, channel_id: membership.channel_id, role: membership.role })!
		snapshot := pool_snapshot(&pool)!
		for id in user_connection_ids(&snapshot, membership.user_id) {
			send(&session.state.get().host, id, packet('UpdateUserChannels', Payload{ channel_memberships: [membership] }))!
		}
	}
	snapshot := pool_snapshot(&pool)!
	for connection in channel_connection_ids(&snapshot, channel.root_id) {
		if connection.role.can_see_channel(channel.visibility) {
			send(&session.state.get().host, connection.connection_id, packet('UpdateChannels', Payload{ channels: [channel.clone()] }))!
		}
	}
}

pub fn delete_channel(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .delete_channel, user_id: session.user_id(), payload: request.data.clone() })!
	ack(response)!
	// Notify members of removed channels.
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	for connection in channel_connection_ids(&snapshot, result.id) {
		send(&session.state.get().host, connection.connection_id, packet('UpdateChannels', Payload{ delete_channels: result.channel_ids.clone() }))!
	}
}

pub fn invite_channel_member(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .invite_channel_member, user_id: session.user_id(), other_user_id: request.data.user_id, payload: request.data.clone() })!
	channel := result.channel or { return error('database did not return channel invitation') }
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	for id in user_connection_ids(&snapshot, request.data.user_id) {
		send(&session.state.get().host, id, packet('UpdateChannels', Payload{ channel_invitations: [channel.clone()] }))!
	}
	send_notifications(&snapshot, &session.state.get().host, result.notifications.clone())
	ack(response)!
}

pub fn remove_channel_member(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .remove_channel_member, user_id: session.user_id(), other_user_id: request.data.user_id, payload: request.data.clone() })!
	pool := session_connection_pool(session)!
	update := result.membership_update or { return error('database did not return membership update') }
	notify_membership_updated(&pool, update.clone(), request.data.user_id, &session.state.get().host)!
	snapshot := pool_snapshot(&pool)!
	for id in user_connection_ids(&snapshot, request.data.user_id) {
		if notification := result.notification_id {
			send(&session.state.get().host, id, packet('DeleteNotification', Payload{ notification_id: notification })) or { trace_error(&session.state.get().host, err.msg()) }
		}
	}
	ack(response)!
}

pub fn set_channel_visibility(request Packet, response Response, session &Session) ! {
	// Database enforces public descendants; visibility notifications are local.
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .set_channel_visibility, user_id: session.user_id(), payload: request.data.clone() })!
	channel := result.channel or { return error('database did not return channel') }
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	// Snapshot memberships before mutating the subscription map.
	mut users := []u64{}
	for membership in snapshot.subscriptions {
		if membership.channel_id != channel.root_id || membership.user_id in users { continue }
		users << membership.user_id
		mut update := Payload{}
		if membership.role.can_see_channel(channel.visibility) {
			pool_update(&pool, PoolMutation{ operation: .subscribe, user_id: membership.user_id, channel_id: channel.id, role: membership.role })!
			update.channels = [channel.clone()]
		} else {
			pool_update(&pool, PoolMutation{ operation: .unsubscribe, user_id: membership.user_id, channel_id: channel.id })!
			update.delete_channels = [channel.id]
		}
		for id in user_connection_ids(&snapshot, membership.user_id) {
			send(&session.state.get().host, id, packet('UpdateChannels', update.clone()))!
		}
	}
	ack(response)!
}

pub fn set_channel_member_role(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .set_channel_member_role, user_id: session.user_id(), other_user_id: request.data.user_id, payload: request.data.clone() })!
	pool := session_connection_pool(session)!
	if update := result.membership_update {
		notify_membership_updated(&pool, update.clone(), request.data.user_id, &session.state.get().host)!
	} else {
		channel := result.channel or { return error('database did not return invite update') }
		snapshot := pool_snapshot(&pool)!
		for id in user_connection_ids(&snapshot, request.data.user_id) {
			send(&session.state.get().host, id, packet('UpdateChannels', Payload{ channel_invitations: [channel.clone()] }))!
		}
	}
	ack(response)!
}

pub fn rename_channel(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .rename_channel, user_id: session.user_id(), payload: request.data.clone() })!
	channel := result.channel or { return error('database did not return renamed channel') }
	response_send(response, packet('RenameChannelResponse', Payload{ channel: channel.clone() }))!
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	for connection in channel_connection_ids(&snapshot, channel.root_id) {
		if connection.role.can_see_channel(channel.visibility) {
			send(&session.state.get().host, connection.connection_id, packet('UpdateChannels', Payload{ channels: [channel.clone()] }))!
		}
	}
}

pub fn move_channel(request Packet, response Response, session &Session) ! {
	result := channel_order_database(.move_channel, &request, session)!
	send_visible_channels(result.id, &result.channels, session)!
	ack(response)!
}

pub fn reorder_channel(request Packet, response Response, session &Session) ! {
	result := channel_order_database(.reorder_channel, &request, session)!
	if result.channels.len > 0 {
		send_visible_channels(result.channels[0].root_id, &result.channels, session)!
	}
	ack(response)!
}

fn channel_order_database(operation DbOperation, request &Packet, session &Session) !DbReply {
	db := session_db(session)!
	return db_query(&db, DbRequest{ operation: operation, user_id: session.user_id(), payload: request.data.clone() })
}

fn send_visible_channels(root_id u64, channels &[]Channel, session &Session) ! {
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	for connection in channel_connection_ids(&snapshot, root_id) {
		mut visible := []Channel{}
		for channel in channels {
			if connection.role.can_see_channel(channel.visibility) { visible << channel.clone() }
		}
		if visible.len > 0 {
			send(&session.state.get().host, connection.connection_id, packet('UpdateChannels', Payload{ channels: visible }))!
		}
	}
}

pub fn get_channel_members(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	limit := if request.data.limit == 0 { u64(65535) } else { request.data.limit }
	channel := db_query(&db, DbRequest{ operation: .get_channel, user_id: session.user_id(), payload: Payload{ channel_id: request.data.channel_id } })!
	service := session.state.get().host.services.get()
	input := UserRequest{ operation: .search_channel_members, channel: channel.channel, query: request.data.query.clone(), limit: u32(limit) }
	result := service.users(service.callback_token, &input)!
	mut users := []User{}
	for user in result.users { users << user_to_proto(user.clone()) }
	response_send(response, packet('GetChannelMembersResponse', Payload{ members: result.members.clone(), users: users }))!
}

pub fn respond_to_channel_invite(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .respond_to_channel_invite, user_id: session.user_id(), payload: request.data.clone() })!
	pool := session_connection_pool(session)!
	if update := result.membership_update {
		notify_membership_updated(&pool, update.clone(), session.user_id(), &session.state.get().host)!
	} else {
		snapshot := pool_snapshot(&pool)!
		for id in user_connection_ids(&snapshot, session.user_id()) {
			send(&session.state.get().host, id, packet('UpdateChannels', Payload{ remove_channel_invitations: [request.data.channel_id] }))!
		}
	}
	snapshot := pool_snapshot(&pool)!
	send_notifications(&snapshot, &session.state.get().host, result.notifications.clone())
	ack(response)!
}

pub fn join_channel_buffer(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .join_channel_buffer, user_id: session.user_id(), connection_id: session.connection_id(), payload: request.data.clone() })!
	collaborators := result.payload.collaborators.clone()
	response_send(response, packet('JoinChannelBufferResponse', result.payload.clone()))!
	update := packet('UpdateChannelBufferCollaborators', Payload{ channel_id: request.data.channel_id, collaborators: collaborators.clone() })
	channel_buffer_updated(session.connection_id(), peer_ids(&collaborators), &update, &session.state.get().host)
}

pub fn update_channel_buffer(request Packet, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .update_channel_buffer, user_id: session.user_id(), payload: request.data.clone() })!
	channel_buffer_updated(session.connection_id(), result.connection_ids.clone(), &request, &session.state.get().host)
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	mut others := []u64{}
	for connection in channel_connection_ids(&snapshot, request.data.channel_id) {
		if connection.connection_id !in result.connection_ids { others << connection.connection_id }
	}
	update := packet('UpdateChannels', Payload{ latest_buffer_versions: [BufferVersion{ channel_id: request.data.channel_id, epoch: result.epoch, version: result.version.clone() }] })
	broadcast(none, &others, &update, &session.state.get().host, false)
}

pub fn rejoin_channel_buffers(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .rejoin_channel_buffers, user_id: session.user_id(), connection_id: session.connection_id(), payload: request.data.clone() })!
	for buffer in result.buffers {
		update := packet('UpdateChannelBufferCollaborators', Payload{ channel_id: buffer.channel_id, collaborators: buffer.collaborators.clone() })
		channel_buffer_updated(session.connection_id(), peer_ids(&buffer.collaborators), &update, &session.state.get().host)
	}
	response_send(response, packet('RejoinChannelBuffersResponse', Payload{ buffers: result.buffers.clone() }))!
}

pub fn leave_channel_buffer(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .leave_channel_buffer, connection_id: session.connection_id(), payload: request.data.clone() })!
	ack(response)!
	update := packet('UpdateChannelBufferCollaborators', Payload{ channel_id: request.data.channel_id, collaborators: result.collaborators.clone() })
	channel_buffer_updated(session.connection_id(), result.connection_ids.clone(), &update, &session.state.get().host)
}
