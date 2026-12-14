// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn cleanup_server(server &Server) ! {
	host := &server.core.get().host
	trace(host, 'info', 'cleanup timeout expired, retrieving stale rooms', map[string]string{})
	cleanup_query(server, .delete_stale_channel_chat_participants, Payload{}) or { trace_error(host, err.msg()) }
	resources := cleanup_query(server, .stale_server_resource_ids, Payload{}) or {
		trace_error(host, err.msg())
		DbReply{}
	}
	for channel_id in resources.channel_ids {
		refreshed := cleanup_query(server, .clear_stale_channel_buffer_collaborators, Payload{ channel_id: channel_id }) or {
			trace_error(host, err.msg())
			continue
		}
		for id in refreshed.connection_ids {
			send(host, id, packet('UpdateChannelBufferCollaborators', Payload{ channel_id: channel_id, collaborators: refreshed.collaborators.clone() })) or { trace_error(host, err.msg()) }
		}
	}
	for room_id in resources.ids {
		refreshed := cleanup_query(server, .clear_stale_room_participants, Payload{ room_id: room_id }) or {
			trace_error(host, err.msg())
			continue
		}
		room_updated(&refreshed.room, host)
		if channel := refreshed.channel {
			pool := acquire_pool(host)!
			snapshot := pool_snapshot(&pool)!
			channel_updated(&channel, &refreshed.room, host, &snapshot)
		}
		mut contacts := []u64{}
		for user_id in refreshed.stale_user_ids { if user_id !in contacts { contacts << user_id } }
		for user_id in refreshed.canceled_user_ids {
			if user_id !in contacts { contacts << user_id }
		}
		{
			pool := acquire_pool(host)!
			snapshot := pool_snapshot(&pool)!
			for user_id in refreshed.canceled_user_ids {
				for id in user_connection_ids(&snapshot, user_id) {
					send(host, id, packet('CallCanceled', Payload{ room_id: room_id })) or { trace_error(host, err.msg()) }
				}
			}
		}
		for user_id in contacts { cleanup_user_contacts(user_id, host) }
		service := host.services.get()
		if service.livekit_enabled && refreshed.room.participants.len == 0 {
			request := LiveKitRequest{ operation: .delete_room, room: refreshed.room.livekit_room.clone() }
			service.livekit(service.callback_token, &request) or { trace_error(host, err.msg()) }
		}
	}
	cleanup_query(server, .delete_stale_channel_chat_participants, Payload{}) or { trace_error(host, err.msg()) }
	cleanup_query(server, .clear_old_worktree_entries, Payload{}) or { trace_error(host, err.msg()) }
	cleanup_query(server, .delete_stale_servers, Payload{}) or { trace_error(host, err.msg()) }
}

fn cleanup_query(server &Server, operation DbOperation, payload Payload) !DbReply {
	db := acquire_db(&server.core.get().host, 0)!
	return db_query(&db, DbRequest{ operation: operation, server_id: server.core.get().id, environment: server.core.get().host.services.get().environment.clone(), payload: payload })
}

fn cleanup_user_contacts(user_id u64, host &Host) {
	mut busy_ok := true
	busy := cleanup_contact_query(.is_user_busy, user_id, host) or {
		trace_error(host, err.msg())
		busy_ok = false
		DbReply{}
	}
	mut contacts_ok := true
	contacts := cleanup_contact_query(.get_contacts, user_id, host) or {
		trace_error(host, err.msg())
		contacts_ok = false
		DbReply{}
	}
	if busy_ok && contacts_ok {
		pool := acquire_pool(host) or {
			trace_error(host, err.msg())
			return
		}
		snapshot := pool_snapshot(&pool) or {
			trace_error(host, err.msg())
			return
		}
		updated := contact_for_user(user_id, busy.flag, &snapshot)
		for contact in contacts.contacts {
			if contact.kind == .accepted {
				for id in user_connection_ids(&snapshot, contact.user_id) {
					send(host, id, packet('UpdateContacts', Payload{ contacts: [updated] })) or { trace_error(host, err.msg()) }
				}
			}
		}
	}
}

fn cleanup_contact_query(operation DbOperation, user_id u64, host &Host) !DbReply {
	db := acquire_db(host, 0)!
	return db_query(&db, DbRequest{ operation: operation, user_id: user_id })
}
