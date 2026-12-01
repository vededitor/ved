// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn forward_request(session &Session, receiver u64, request Packet) !Packet {
	host := &session.state.get().host
	service := host.services.get()
	start := service.now_us(service.callback_token)
	trace(host, 'info', 'start forwarding request', map[string]string{})
	reply := host_transmit(host, PeerRequest{ operation: .forward_request, sender_id: session.connection_id(), receiver_id: receiver, packet: request }) or {
		record_host_wait(host, start)
		trace_error(host, 'error forwarding request')
		return err
	}
	record_host_wait(host, start)
	trace(host, 'info', 'finished forwarding request', map[string]string{})
	return reply.packet.clone()
}

pub fn record_host_wait(host &Host, start i64) {
	service := host.services.get()
	entry := LogEntry{
		message: 'forward request timing'
		metrics: {
			'host_waiting_ms': f64(service.now_us(service.callback_token) - start) / 1000.0
		}
	}
	service.log(service.callback_token, &entry)
}

pub fn forward_request_stream(session &Session, receiver u64, request Packet) !ResponseStream {
	host := &session.state.get().host
	service := host.services.get()
	start := service.now_us(service.callback_token)
	expected := service.response_type(service.callback_token, &request.name)!
	trace(host, 'info', 'start forwarding stream request', map[string]string{})
	reply := host_transmit(host, PeerRequest{ operation: .forward_stream, sender_id: session.connection_id(), receiver_id: receiver, packet: request }) or {
		record_host_wait(host, start)
		trace_error(host, 'error forwarding stream request')
		return err
	}
	record_host_wait(host, start)
	trace(host, 'info', 'finished opening forwarded stream request', map[string]string{})
	return ResponseStream{ host: host.clone(), token: reply.stream_token, response_type: expected }
}

fn lookup_project_host(session &Session, project_id u64, mutating bool) !u64 {
	db := session_db(session)!
	host := db_query(&db, DbRequest{
		operation:     if mutating {
			DbOperation.host_for_mutating_project_request
		} else {
			DbOperation.host_for_read_only_project_request
		}
		connection_id: session.connection_id()
		payload:       Payload{ project_id: project_id }
	})!
	return host.host_id
}

pub fn forward_read_only_project_request(request Packet, response Response, session &Session) ! {
	host_id := lookup_project_host(session, request.data.project_id, false)!
	payload := forward_request(session, host_id, request)!
	response_send(response, payload)!
}

pub fn forward_mutating_project_request(request Packet, response Response, session &Session) ! {
	host_id := lookup_project_host(session, request.data.project_id, true)!
	payload := forward_request(session, host_id, request)!
	response_send(response, payload)!
}

pub fn forward_read_only_project_stream_request(request Packet, response StreamResponse, session &Session) ! {
	host_id := lookup_project_host(session, request.data.project_id, false)!
	values := forward_request_stream(session, host_id, request)!
	for {
		event := stream_next(&values)!
		if event.done { break }
		stream_response_send(&response, event.packet)!
	}
	stream_response_end(response)!
}

pub fn disallow_guest_request(_ Packet, response Response, _ &Session) ! {
	host_transmit(&response.host, PeerRequest{ operation: .respond_error, receipt: response.receipt, error_code: 'Forbidden', error_message: 'request is not allowed for guests' })!
	response.responded.store(true)
}

pub fn lsp_query(request Packet, response Response, session &Session) ! {
	trace(&session.state.get().host, 'info', 'lsp_query message received', {
		'lsp_query_request': request.data.query_name.clone()
	})
	if request.data.query_requires_write {
		forward_mutating_project_request(request, response, session)!
	} else {
		forward_read_only_project_request(request, response, session)!
	}
}

pub fn forward_toggle_lsp_logs(request Packet, session &Session) ! {
	host_id := lookup_project_host(session, request.data.project_id, true)!
	forward_send(session, host_id, request)!
}

pub fn forward_lsp_query_response(request Packet, session &Session) ! {
	session_query(session, DbRequest{ operation: .check_user_is_project_host, connection_id: session.connection_id(), payload: Payload{ project_id: request.data.project_id } })!
	if receiver := request.data.peer_id {
		forward_send(session, receiver, request)!
	} else {
		broadcast_project_message_from_host(request, session)!
	}
}

pub fn create_buffer_for_peer(request Packet, session &Session) ! {
	session_query(session, DbRequest{ operation: .check_user_is_project_host, connection_id: session.connection_id(), payload: Payload{ project_id: request.data.project_id } })!
	receiver := request.data.peer_id or { return error('invalid peer id') }
	forward_send(session, receiver, request)!
}

pub fn create_image_for_peer(request Packet, session &Session) ! {
	create_buffer_for_peer(request, session)!
}

pub fn broadcast_project_message_from_host(request Packet, session &Session) ! {
	connections := session_query(session, DbRequest{ operation: .project_connection_ids, connection_id: session.connection_id(), payload: Payload{ project_id: request.data.project_id, accept: false } })!
	broadcast(session.connection_id(), &connections.connection_ids, &request, &session.state.get().host, true)
}

pub fn update_buffer(request Packet, response Response, session &Session) ! {
	mut capability := Capability.read_only
	for operation in request.data.operations {
		if operation.kind !in [.absent, .selections] { capability = .read_write }
	}
	host_id := buffer_update_recipients(&request, session, capability)!
	if host_id != session.connection_id() { forward_request(session, host_id, request.clone())! }
	ack(response)!
}

fn buffer_update_recipients(request &Packet, session &Session, capability Capability) !u64 {
	db := session_db(session)!
	connections := db_query(&db, DbRequest{ operation: .connections_for_buffer_update, connection_id: session.connection_id(), capability: capability, payload: Payload{ project_id: request.data.project_id } })!
	broadcast(session.connection_id(), &connections.connection_ids, request, &session.state.get().host, true)
	return connections.host_id
}

pub fn forward_project_search_chunk(request Packet, response Response, session &Session) ! {
	receiver := request.data.peer_id or { return error('missing peer_id') }
	result := host_transmit(&session.state.get().host, PeerRequest{ operation: .forward_request, sender_id: session.connection_id(), receiver_id: receiver, packet: request })!
	response_send(response, result.packet.clone())!
}

pub fn update_project(request Packet, response Response, session &Session) ! {
	result := session_query(session, DbRequest{ operation: .update_project, connection_id: session.connection_id(), payload: request.data.clone() })!
	broadcast(session.connection_id(), &result.connection_ids, &request, &session.state.get().host, true)
	if result.present { room_updated(&result.room, &session.state.get().host) }
	ack(response)!
}

pub fn update_worktree(request Packet, response Response, session &Session) ! {
	update_project_records(request, response, session, .update_worktree)!
}

pub fn update_repository(request Packet, response Response, session &Session) ! {
	update_project_records(request, response, session, .update_repository)!
}

pub fn remove_repository(request Packet, response Response, session &Session) ! {
	update_project_records(request, response, session, .remove_repository)!
}

fn update_project_records(request Packet, response Response, session &Session, operation DbOperation) ! {
	result := session_query(session, DbRequest{ operation: operation, connection_id: session.connection_id(), payload: request.data.clone() })!
	broadcast(session.connection_id(), &result.connection_ids, &request, &session.state.get().host, true)
	ack(response)!
}

pub fn update_diagnostic_summary(request Packet, session &Session) ! {
	update_project_message(request, session, .update_diagnostic_summary)!
}

pub fn update_worktree_settings(request Packet, session &Session) ! {
	update_project_message(request, session, .update_worktree_settings)!
}

pub fn start_language_server(request Packet, session &Session) ! {
	update_project_message(request, session, .start_language_server)!
}

fn update_project_message(request Packet, session &Session, operation DbOperation) ! {
	result := session_query(session, DbRequest{ operation: operation, connection_id: session.connection_id(), payload: request.data.clone() })!
	broadcast(session.connection_id(), &result.connection_ids, &request, &session.state.get().host, true)
}

pub fn update_language_server(request Packet, session &Session) ! {
	db := session_db(session)!
	if request.data.metadata_updated && request.data.capabilities != none {
		db_query(&db, DbRequest{ operation: .update_server_capabilities, payload: request.data.clone() })!
	}
	result := db_query(&db, DbRequest{ operation: .project_connection_ids, connection_id: session.connection_id(), payload: Payload{ project_id: request.data.project_id, accept: true } })!
	broadcast(session.connection_id(), &result.connection_ids, &request, &session.state.get().host, true)
}

pub fn follow(request Packet, response Response, session &Session) ! {
	room_id := request.data.room_id
	project_id := request.data.optional_project_id
	leader := request.data.leader_id or { return error('invalid leader id') }
	check_follow_participants(room_id, leader, session)!
	payload := forward_request(session, leader, request)!
	response_send(response, payload)!
	if project := project_id { update_follow(.follow, room_id, project, leader, session)! }
}

pub fn unfollow(request Packet, session &Session) ! {
	room_id := request.data.room_id
	project_id := request.data.optional_project_id
	leader := request.data.leader_id or { return error('invalid leader id') }
	check_follow_participants(room_id, leader, session)!
	forward_send(session, leader, request)!
	if project := project_id { update_follow(.unfollow, room_id, project, leader, session)! }
}

fn check_follow_participants(room_id u64, leader u64, session &Session) ! {
	db := session_db(session)!
	db_query(&db, DbRequest{ operation: .check_room_participants, connection_id: session.connection_id(), other_connection_id: leader, payload: Payload{ room_id: room_id } })!
}

fn update_follow(operation DbOperation, room_id u64, project_id u64, leader u64, session &Session) ! {
	db := session_db(session)!
	room := db_query(&db, DbRequest{ operation: operation, connection_id: session.connection_id(), other_connection_id: leader, payload: Payload{ room_id: room_id, project_id: project_id } })!
	room_updated(&room.room, &session.state.get().host)
}

pub fn update_followers(request Packet, session &Session) ! {
	db := session_db(session)!
	operation := if request.data.optional_project_id != none {
		DbOperation.project_connection_ids
	} else {
		DbOperation.room_connection_ids
	}
	result := db_query(&db, DbRequest{ operation: operation, connection_id: session.connection_id(), payload: Payload{ room_id: request.data.room_id, project_id: request.data.optional_project_id or { 0 }, accept: true } })!
	// Do not send view updates back to that view's current leader.
	for receiver in result.connection_ids {
		if receiver == session.connection_id() { continue }
		if omit := request.data.omit_leader_id {
			if receiver == omit { continue }
		}
		forward_send(session, receiver, request.clone())!
	}
}
