// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn livekit_info(session &Session, room string, guest bool) ?LiveKitConnectionInfo {
	service := session.state.get().host.services.get()
	if !service.livekit_enabled { return none }
	input := LiveKitRequest{
		operation: if guest {
			LiveKitOperation.guest_token
		} else {
			LiveKitOperation.room_token
		}
		room:      room
		user_id:   session.user_id()
	}
	result := service.livekit(service.callback_token, &input) or {
		trace_error(&session.state.get().host, err.msg())
		return none
	}
	return LiveKitConnectionInfo{ server_url: result.server_url.clone(), token: result.token.clone(), can_publish: !guest }
}

pub fn create_room(_ Packet, response Response, session &Session) ! {
	service := session.state.get().host.services.get()
	name := service.random_room(service.callback_token, 30)!
	info := livekit_info(session, name.clone(), false)
	room := create_room_database(name, session)!
	response_send(response, packet('CreateRoomResponse', Payload{ room: room, live_kit_connection_info: info }))!
	update_user_contacts(session.user_id(), session)!
}

fn create_room_database(name string, session &Session) !Room {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .create_room, user_id: session.user_id(), connection_id: session.connection_id(), payload: Payload{ name: name } })!
	return result.room.clone()
}

pub fn join_room(request Packet, response Response, session &Session) ! {
	room_id := request.data.id
	channel_id := room_channel_id(room_id, session)!
	if channel := channel_id.value {
		join_channel_internal(channel, response, session)!
		return
	}
	joined := join_room_database(room_id, session)!
	cancel_calls_for_user(room_id, session.user_id(), session)!
	info := livekit_info(session, joined.room.livekit_room.clone(), false)
	response_send(response, packet('JoinRoomResponse', Payload{ room: joined.room.clone(), live_kit_connection_info: info }))!
	update_user_contacts(session.user_id(), session)!
}

fn room_channel_id(room_id u64, session &Session) !OptionalId {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .channel_id_for_room, payload: Payload{ room_id: room_id } })!
	return OptionalId{ value: if result.present { ?u64(result.id) } else { none } }
}

fn join_room_database(room_id u64, session &Session) !DbReply {
	db := session_db(session)!
	mut result := db_query(&db, DbRequest{ operation: .join_room, user_id: session.user_id(), connection_id: session.connection_id(), payload: Payload{ room_id: room_id } })!
	room_updated(&result.room, &session.state.get().host)
	release_transaction(mut result)
	return result
}

fn cancel_calls_for_user(room_id u64, user_id u64, session &Session) ! {
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	for id in user_connection_ids(&snapshot, user_id) {
		send(&session.state.get().host, id, packet('CallCanceled', Payload{ room_id: room_id })) or { trace_error(&session.state.get().host, err.msg()) }
	}
}

pub fn rejoin_room(request Packet, response Response, session &Session) ! {
	result := rejoin_room_database(request, response, session)!
	if channel := result.channel {
		pool := session_connection_pool(session)!
		snapshot := pool_snapshot(&pool)!
		channel_updated(&channel, &result.room, &session.state.get().host, &snapshot)
	}
	update_user_contacts(session.user_id(), session)!
}

fn rejoin_room_database(request Packet, response Response, session &Session) !DbReply {
	db := session_db(session)!
	mut result := db_query(&db, DbRequest{ operation: .rejoin_room, user_id: session.user_id(), connection_id: session.connection_id(), payload: request.data.clone() })!
	response_send(response, packet('RejoinRoomResponse', Payload{ room: result.room.clone(), reshared_projects: result.reshared_projects.clone(), rejoined_projects: result.rejoined_projects.clone() }))!
	room_updated(&result.room, &session.state.get().host)
	for project in result.reshared_projects {
		notify_project_reconnection(&project, session)
		ids := peer_ids(&project.collaborators)
		message := packet('UpdateProject', Payload{ project_id: project.id, worktrees: project.worktrees.clone() })
		broadcast(session.connection_id(), &ids, &message, &session.state.get().host, true)
	}
	notify_rejoined_projects(result.rejoined_projects.clone(), session)!
	release_transaction(mut result)
	return result
}

pub fn notify_rejoined_projects(projects []Project, session &Session) ! {
	for project in projects { notify_project_reconnection(&project, session) }
	for project in projects {
		stream_project_state(&project, session, true)!
		for id in project.removed_repositories {
			send(&session.state.get().host, session.connection_id(), packet('RemoveRepository', Payload{ project_id: project.id, id: id }))!
		}
	}
}

fn notify_project_reconnection(project &Project, session &Session) {
	for collaborator in project.collaborators {
		if id := collaborator.peer_id {
			send(&session.state.get().host, id, packet('UpdateProjectCollaborator', Payload{ project_id: project.id, old_peer_id: project.old_connection_id, peer_id: session.connection_id() })) or { trace_error(&session.state.get().host, err.msg()) }
		}
	}
}

pub fn leave_room(_ Packet, response Response, session &Session) ! {
	leave_room_for_session(session, session.connection_id())!
	ack(response)!
}

pub fn set_room_participant_role(request Packet, response Response, session &Session) ! {
	name := set_room_role_database(&request, session)!
	service := session.state.get().host.services.get()
	if service.livekit_enabled {
		can_publish := request.data.role.can_use_microphone()
		input := LiveKitRequest{ operation: .update_participant, room: name, user_id: request.data.user_id, can_subscribe: true, can_publish: can_publish, can_publish_data: can_publish }
		service.livekit(service.callback_token, &input) or { trace_error(&session.state.get().host, err.msg()) }
	}
	ack(response)!
}

fn set_room_role_database(request &Packet, session &Session) !string {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .set_room_participant_role, user_id: session.user_id(), other_user_id: request.data.user_id, payload: request.data.clone() })!
	room_updated(&result.room, &session.state.get().host)
	return result.room.livekit_room.clone()
}

pub fn call(request Packet, response Response, session &Session) ! {
	called := request.data.called_user_id
	incoming := begin_call_database(&request, session)!
	update_user_contacts(called, session)!
	ids := online_ids(called, session)!
	calls := begin_calls(&ids, &incoming, session)!
	for _ in 0 .. calls.tokens.len {
		result := host_transmit(&session.state.get().host, PeerRequest{ operation: .poll_requests, request_tokens: calls.tokens.clone() })!
		if result.error_message.len == 0 {
			ack(response)!
			return
		}
		trace_error(&session.state.get().host, result.error_message.clone())
	}
	fail_call(request.data.room_id, called, session)!
	update_user_contacts(called, session)!
	return error('failed to ring user')
}

fn begin_call_database(request &Packet, session &Session) !Packet {
	{
		db := session_db(session)!
		result := db_query(&db, DbRequest{ operation: .has_contact, user_id: session.user_id(), other_user_id: request.data.called_user_id })!
		if !result.flag { return error("cannot call a user who isn't a contact") }
	}
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .call, user_id: session.user_id(), other_user_id: request.data.called_user_id, connection_id: session.connection_id(), payload: request.data.clone() })!
	room_updated(&result.room, &session.state.get().host)
	return packet('IncomingCall', result.payload.clone())
}

fn online_ids(user_id u64, session &Session) ![]u64 {
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	return user_connection_ids(&snapshot, user_id)
}

fn begin_calls(ids &[]u64, incoming &Packet, session &Session) !RequestGroup {
	mut tokens := []u64{}
	for i in 0 .. ids.len {
		result := host_transmit(&session.state.get().host, PeerRequest{ operation: .start_request, receiver_id: ids[i], packet: incoming.clone() }) or {
			for token in tokens {
				host_transmit(&session.state.get().host, PeerRequest{ operation: .cancel_request, request_tokens: [token] }) or {}
			}
			return err
		}
		tokens << result.request_token
	}
	return RequestGroup{ host: session.state.get().host.clone(), tokens: tokens }
}

@[markused]
pub fn (mut group RequestGroup) drop() { cancel_request_group(mut group) }

fn cancel_request_group(mut group RequestGroup) {
	for token in group.tokens {
		host_transmit(&group.host, PeerRequest{ operation: .cancel_request, request_tokens: [token] }) or {}
	}
	group.tokens.clear()
	group.host.drop()
}

fn fail_call(room_id u64, called u64, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .call_failed, other_user_id: called, payload: Payload{ room_id: room_id } })!
	room_updated(&result.room, &session.state.get().host)
}

pub fn cancel_call(request Packet, response Response, session &Session) ! {
	{
		db := session_db(session)!
		result := db_query(&db, DbRequest{ operation: .cancel_call, connection_id: session.connection_id(), other_user_id: request.data.called_user_id, payload: request.data.clone() })!
		room_updated(&result.room, &session.state.get().host)
	}
	cancel_calls_for_user(request.data.room_id, request.data.called_user_id, session)!
	ack(response)!
	update_user_contacts(request.data.called_user_id, session)!
}

pub fn decline_call(request Packet, session &Session) ! {
	{
		db := session_db(session)!
		result := db_query(&db, DbRequest{ operation: .decline_call, user_id: session.user_id(), payload: Payload{ room_id: request.data.room_id, accept: true } })!
		if !result.present { return error('declining call') }
		room_updated(&result.room, &session.state.get().host)
	}
	cancel_calls_for_user(request.data.room_id, session.user_id(), session)!
	update_user_contacts(session.user_id(), session)!
}

pub fn update_participant_location(request Packet, response Response, session &Session) ! {
	if request.data.location == none { return error('invalid location') }
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .update_room_participant_location, connection_id: session.connection_id(), payload: request.data.clone() })!
	room_updated(&result.room, &session.state.get().host)
	ack(response)!
}

pub fn join_channel(request Packet, response Response, session &Session) ! {
	join_channel_internal(request.data.channel_id, response, session)!
}

pub fn join_channel_response(response Response, result Payload) ! {
	response_send(response, packet('JoinRoomResponse', result))!
}

pub fn join_room_response(response Response, result Payload) ! {
	response_send(response, packet('JoinRoomResponse', result))!
}

pub fn join_channel_internal(channel_id u64, response Response, session &Session) ! {
	// Reopening before RECONNECT_TIMEOUT must evict the previous room connection.
	stale := stale_room_connection(session)!
	if connection := stale.value { leave_room_for_session(session, connection)! }
	joined := join_channel_database(channel_id, response, session)!
	channel := joined.channel or { return error('channel not returned') }
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	channel_updated(&channel, &joined.room, &session.state.get().host, &snapshot)
	update_user_contacts(session.user_id(), session)!
}

fn stale_room_connection(session &Session) !OptionalId {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .stale_room_connection, user_id: session.user_id() })!
	return OptionalId{ value: if result.present { ?u64(result.id) } else { none } }
}

fn join_channel_database(channel_id u64, response Response, session &Session) !DbReply {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .join_channel, user_id: session.user_id(), connection_id: session.connection_id(), payload: Payload{ channel_id: channel_id } })!
	info := livekit_info(session, result.room.livekit_room.clone(), result.payload.role == .guest)
	response_send(response, packet('JoinRoomResponse', Payload{ room: result.room.clone(), channel: result.channel, live_kit_connection_info: info }))!
	pool := session_connection_pool(session)!
	if update := result.membership_update {
		notify_membership_updated(&pool, update.clone(), session.user_id(), &session.state.get().host)!
	}
	room_updated(&result.room, &session.state.get().host)
	return result
}

pub fn leave_room_for_session(session &Session, connection_id u64) ! {
	left := leave_room_database(session, connection_id)!
	if !left.present { return }
	mut contacts := [session.user_id()]
	if channel := left.channel {
		pool := session_connection_pool(session)!
		snapshot := pool_snapshot(&pool)!
		channel_updated(&channel, &left.room, &session.state.get().host, &snapshot)
	}
	for user_id in left.canceled_user_ids {
		cancel_calls_for_user(left.room.id, user_id, session)!
		if user_id !in contacts { contacts << user_id }
	}
	for user_id in contacts { update_user_contacts(user_id, session)! }
	service := session.state.get().host.services.get()
	if service.livekit_enabled {
		remove := LiveKitRequest{ operation: .remove_participant, room: left.detached_livekit_room.clone(), user_id: session.user_id() }
		service.livekit(service.callback_token, &remove) or { trace_error(&session.state.get().host, err.msg()) }
		if left.flag {
			delete := LiveKitRequest{ operation: .delete_room, room: left.detached_livekit_room.clone() }
			service.livekit(service.callback_token, &delete) or { trace_error(&session.state.get().host, err.msg()) }
		}
	}
}

fn leave_room_database(session &Session, connection_id u64) !DbReply {
	db := session_db(session)!
	mut result := db_query(&db, DbRequest{ operation: .leave_room, connection_id: connection_id })!
	if result.present {
		for project in result.left_projects { project_left(&project, session) }
		// Rust takes livekit_room before taking/sending the remaining Room.
		result.detached_livekit_room = result.room.livekit_room.clone()
		result.room.livekit_room = ''
		room_updated(&result.room, &session.state.get().host)
	}
	release_transaction(mut result)
	return result
}
