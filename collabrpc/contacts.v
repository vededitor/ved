// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn ping(_ Packet, response Response, _ &Session) ! { ack(response)! }

pub fn get_users(request Packet, response Response, session &Session) ! {
	service := session.state.get().host.services.get()
	input := UserRequest{ operation: .get_by_ids, ids: request.data.user_ids.clone() }
	result := service.users(service.callback_token, &input)!
	mut users := []User{}
	for user in result.users { users << user_to_proto(user.clone()) }
	response_send(response, packet('UsersResponse', Payload{ users: users }))!
}

pub fn fuzzy_search_users(request Packet, response Response, session &Session) ! {
	service := session.state.get().host.services.get()
	mut users := []User{}
	if request.data.query.len > 0 {
		operation := if request.data.query.len < 3 {
			UserOperation.get_by_github_login
		} else {
			UserOperation.fuzzy_search
		}
		input := UserRequest{ operation: operation, query: request.data.query.clone(), limit: 10 }
		result := service.users(service.callback_token, &input)!
		for user in result.users {
			if user.id != session.user_id() { users << user_to_proto(user.clone()) }
		}
	}
	response_send(response, packet('UsersResponse', Payload{ users: users }))!
}

pub fn request_contact(request Packet, response Response, session &Session) ! {
	requester := session.user_id()
	responder := request.data.responder_id
	if requester == responder { return error('cannot add yourself as a contact') }
	notifications := request_contact_database(requester, responder, session)!
	// Update outgoing contact requests of requester.
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	for id in user_connection_ids(&snapshot, requester) {
		send(&session.state.get().host, id, packet('UpdateContacts', Payload{ outgoing_requests: [responder] }))!
	}
	// Update incoming contact requests of responder.
	for id in user_connection_ids(&snapshot, responder) {
		send(&session.state.get().host, id, packet('UpdateContacts', Payload{ incoming_requests: [requester] }))!
	}
	send_notifications(&snapshot, &session.state.get().host, notifications)
	ack(response)!
}

fn request_contact_database(requester u64, responder u64, session &Session) ![]Notification {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .send_contact_request, user_id: requester, other_user_id: responder })!
	return result.notifications.clone()
}

pub fn respond_to_contact_request(request Packet, response Response, session &Session) ! {
	responder := session.user_id()
	requester := request.data.requester_id
	db := session_db(session)!
	// Protobuf ContactRequestResponse: Accept=0, Decline=1, Block=2, Dismiss=3.
	if request.data.contact_response == 3 {
		db_query(&db, DbRequest{ operation: .dismiss_contact_notification, user_id: responder, other_user_id: requester })!
	} else {
		accept := request.data.contact_response == 0
		result := db_query(&db, DbRequest{ operation: .respond_to_contact_request, user_id: responder, other_user_id: requester, payload: Payload{ accept: accept } })!
		requester_busy := db_query(&db, DbRequest{ operation: .is_user_busy, user_id: requester })!
		responder_busy := db_query(&db, DbRequest{ operation: .is_user_busy, user_id: responder })!
		pool := session_connection_pool(session)!
		snapshot := pool_snapshot(&pool)!
		// Update responder with new contact.
		mut responder_update := Payload{ remove_incoming_requests: [requester] }
		if accept {
			responder_update.contacts << contact_for_user(requester, requester_busy.flag, &snapshot)
		}
		for id in user_connection_ids(&snapshot, responder) {
			send(&session.state.get().host, id, packet('UpdateContacts', responder_update.clone()))!
		}
		// Update requester with new contact.
		mut requester_update := Payload{ remove_outgoing_requests: [responder] }
		if accept {
			requester_update.contacts << contact_for_user(responder, responder_busy.flag, &snapshot)
		}
		for id in user_connection_ids(&snapshot, requester) {
			send(&session.state.get().host, id, packet('UpdateContacts', requester_update.clone()))!
		}
		send_notifications(&snapshot, &session.state.get().host, result.notifications.clone())
	}
	ack(response)!
}

pub fn remove_contact(request Packet, response Response, session &Session) ! {
	requester := session.user_id()
	responder := request.data.user_id
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .remove_contact, user_id: requester, other_user_id: responder })!
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	// Update outgoing contact requests of requester.
	first := if result.flag {
		Payload{ remove_contacts: [responder] }
	} else {
		Payload{ remove_outgoing_requests: [responder] }
	}
	for id in user_connection_ids(&snapshot, requester) {
		send(&session.state.get().host, id, packet('UpdateContacts', first.clone()))!
	}
	// Update incoming contact requests of responder.
	second := if result.flag {
		Payload{ remove_contacts: [requester] }
	} else {
		Payload{ remove_incoming_requests: [requester] }
	}
	for id in user_connection_ids(&snapshot, responder) {
		send(&session.state.get().host, id, packet('UpdateContacts', second.clone()))!
		if notification := result.notification_id {
			send(&session.state.get().host, id, packet('DeleteNotification', Payload{ notification_id: notification }))!
		}
	}
	ack(response)!
}

pub fn get_notifications(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .get_notifications, user_id: session.user_id(), payload: Payload{ limit: notification_count_per_page, before_id: request.data.before_id } })!
	response_send(response, packet('GetNotificationsResponse', Payload{ done: result.notifications.len < notification_count_per_page, notifications: result.notifications.clone() }))!
}

pub fn mark_notification_as_read(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	notifications := db_query(&db, DbRequest{ operation: .mark_notification_as_read_by_id, user_id: session.user_id(), payload: request.data.clone() })!
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	send_notifications(&snapshot, &session.state.get().host, notifications.notifications.clone())
	ack(response)!
}

pub fn send_channel_message(_ Packet, _ Response, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn remove_channel_message(_ Packet, _ Response, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn update_channel_message(_ Packet, _ Response, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn acknowledge_channel_message(_ Packet, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn join_channel_chat(_ Packet, _ Response, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn leave_channel_chat(_ Packet, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn get_channel_messages(_ Packet, _ Response, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn get_channel_messages_by_id(_ Packet, _ Response, _ &Session) ! {
	return error('chat has been removed in the latest version of Zed')
}

pub fn acknowledge_buffer_version(request Packet, session &Session) ! {
	db := session_db(session)!
	// The DB adapter receives the same narrowing cast as Rust: request.epoch as i32.
	db_query(&db, DbRequest{ operation: .observe_buffer_version, user_id: session.user_id(), payload: Payload{ buffer_id: request.data.buffer_id, epoch: u64(i64(i32(request.data.epoch))), version: request.data.version.clone() } })!
}
