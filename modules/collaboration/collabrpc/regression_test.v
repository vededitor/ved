// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module collabrpc

import sync.arc

__global (
	fixture_events        = []string{}
	fixture_packets       = []Packet{}
	fixture_releases      = 0
	fixture_db_locks      = 0
	fixture_pool_locks    = 0
	fixture_transactions  = 0
	fixture_capability    = Capability.read_only
	fixture_mode          = ''
	fixture_stream_index  = 0
	fixture_stream_closed = 0
	fixture_requests      = 0
	fixture_query_limit   = u64(0)
	fixture_time          = i64(100000)
	fixture_poll_mode     = ''
	fixture_poll_commits  = []PollSelection{}
	fixture_receive       = false
)

fn reset_fixture() {
	assert fixture_db_locks == 0
	assert fixture_pool_locks == 0
	assert fixture_transactions == 0
	fixture_events.clear()
	fixture_packets.clear()
	fixture_mode = ''
	fixture_stream_index = 0
	fixture_stream_closed = 0
	fixture_requests = 0
	fixture_query_limit = 0
	fixture_poll_mode = ''
	fixture_poll_commits.clear()
	fixture_time = 100000
}

fn fixture_release(_ u64) { fixture_releases++ }

fn fixture_acquire(_ u64, kind LockKind, _ u64) !u64 {
	if kind == .database {
		fixture_db_locks++
		assert fixture_db_locks == 1
	} else {
		fixture_pool_locks++
		assert fixture_pool_locks == 1
	}
	return 1
}

fn fixture_unlock(_ u64, kind LockKind, _ u64) {
	if kind == .database { fixture_db_locks-- } else { fixture_pool_locks-- }
}

fn fixture_release_transaction(_ u64, _ u64) { fixture_transactions-- }

fn fixture_db(_ u64, _ u64, request &DbRequest) !DbReply {
	fixture_events << 'db:${request.operation}'
	fixture_query_limit = request.payload.limit
	match request.operation {
		.host_for_read_only_project_request, .host_for_mutating_project_request {
			return DbReply{ host_id: 10 }
		}
		.connections_for_buffer_update {
			fixture_capability = request.capability
			return DbReply{ host_id: 10, connection_ids: [u64(20), 21] }
		}
		.get_contacts { return DbReply{ contacts: [Contact{ user_id: 2, kind: .accepted }] } }
		.is_user_busy { return DbReply{ flag: true } }
		.get_notifications {
			mut values := []Notification{}
			for i in 0 .. int(request.payload.limit) { values << Notification{ id: u64(i) } }
			return DbReply{ notifications: values }
		}
		.has_contact { return DbReply{ flag: fixture_mode != 'not_contact' } }
		.call { return DbReply{ room: Room{ id: 3 }, payload: Payload{ room_id: 3 } } }
		.call_failed { return DbReply{ room: Room{ id: 3 } } }
		.update_worktree, .update_repository, .remove_repository, .update_diagnostic_summary,
		.update_worktree_settings, .start_language_server {
			assert fixture_db_locks == 1
			return DbReply{ connection_ids: [u64(10), 20, 21] }
		}
		.project_connection_ids, .room_connection_ids {
			return DbReply{ connection_ids: [u64(10), 20, 21] }
		}
		.get_project {
			return DbReply{ project: Project{ id: 1, host_connection_id: 10, host_features_json: '["capability"]' } }
		}
		.join_project {
			fixture_transactions++
			return DbReply{ transaction_token: u64(11), project: Project{ id: 1, replica_id: 2, collaborators: [Collaborator{ peer_id: u64(10) }], worktrees: [Worktree{ id: 2, root_name: 'root', entries: [Record{ id: 3 }], diagnostic_summaries: [Record{ id: 4 }], settings_files: [SettingFile{ path: 'settings', content: '{}' }] }], repositories: [Repository{ id: 8 }], language_servers: [LanguageServer{ id: 9, name: 'v' }] } }
		}
		.set_user_connected_once { return DbReply{} }
		.incoming_call_for_user { return DbReply{} }
		.send_contact_request {
			return DbReply{ notifications: [Notification{ id: 5, user_id: 2 }] }
		}
		.respond_to_contact_request { return DbReply{} }
		.dismiss_contact_notification { return DbReply{} }
		.remove_contact {
			return DbReply{ flag: fixture_mode == 'accepted', notification_id: u64(8) }
		}
		.get_channel { return DbReply{ channel: Channel{ id: 3 } } }
		.mark_notification_as_read_by_id {
			return DbReply{ notifications: [Notification{ id: 3, user_id: 1 }] }
		}
		.leave_room {
			if fixture_mode == 'leave_room' {
				return DbReply{ present: true, flag: true, room: Room{ id: 3, livekit_room: 'native-room', participants: [Participant{ user_id: 1, peer_id: u64(10) }] } }
			}
			return DbReply{}
		}
		.leave_channel_buffers { return DbReply{} }
		.decline_call { return DbReply{} }
		.connection_lost { return DbReply{} }
		.stale_server_resource_ids { return DbReply{} }
		.delete_stale_channel_chat_participants, .clear_old_worktree_entries,
		.delete_stale_servers {
			return DbReply{}
		}
		else { return error('unexpected fixture operation: ${request.operation}') }
	}
}

fn fixture_pool(_ u64, _ u64) !PoolSnapshot {
	return PoolSnapshot{
		connections:   [
			PoolConnection{ id: 10, user_id: 1, version: '0.204.1' },
			PoolConnection{ id: 20, user_id: 2, version: '0.204.1' },
			PoolConnection{ id: 21, user_id: 2, admin: true, version: '0.204.1' },
		]
		subscriptions: [Membership{ user_id: 1, channel_id: 3, role: .admin },
			Membership{ user_id: 2, channel_id: 3, role: .guest }]
	}
}

fn fixture_pool_write(_ u64, _ u64, request &PoolMutation) ! {
	fixture_events << 'pool:${request.operation}'
}

fn fixture_peer(_ u64, request &PeerRequest) !PeerReply {
	fixture_events << 'peer:${request.operation}:${request.packet.name}:${request.receiver_id}'
	fixture_packets << request.packet.clone()
	if request.operation == .forward_request {
		assert fixture_db_locks == 0
		return PeerReply{ packet: Packet{ name: 'Ack' } }
	}
	if request.operation == .forward_stream {
		assert fixture_db_locks == 0
		return PeerReply{ stream_token: 9 }
	}
	if request.operation == .end_stream && fixture_mode == 'end_error' {
		return error('end wire failed')
	}
	if request.operation == .respond && fixture_mode == 'send_error' {
		return error('response wire failed')
	}
	if request.operation == .start_request {
		fixture_requests++
		return PeerReply{ request_token: u64(fixture_requests) }
	}
	if request.operation == .poll_requests {
		assert fixture_requests == 2
		if fixture_mode == 'ring_error' { return PeerReply{ error_message: 'unreachable' } }
		return PeerReply{}
	}
	if request.operation == .send && fixture_mode == 'transaction' {
		assert fixture_transactions == 1
	}
	if request.operation == .forward_send && fixture_mode == 'update_worktree' {
		assert fixture_db_locks == 0
	}
	if request.operation == .add_connection { return PeerReply{ connection_id: 10 } }
	return PeerReply{}
}

fn fixture_stream_next(_ u64, _ u64) !StreamEvent {
	fixture_stream_index++
	if fixture_stream_index == 1 { return StreamEvent{ packet: Packet{ name: 'Ack' } } }
	if fixture_mode == 'stream_error' { return error('stream failed') }
	if fixture_mode == 'wrong_type' { return StreamEvent{ packet: Packet{ name: 'Wrong' } } }
	return StreamEvent{ done: true }
}

fn fixture_stream_close(_ u64, _ u64) { fixture_stream_closed++ }

fn fixture_response_type(_ u64, _ &string) !string { return 'Ack' }

fn fixture_now(_ u64) i64 { return fixture_time }

fn fixture_split_worktree(_ u64, message &Packet) ![]Packet { return [message.clone()] }

fn fixture_split_repository(_ u64, project u64, value &Repository) ![]Packet {
	return [Packet{ name: 'UpdateRepository', data: Payload{ project_id: project, id: value.id } }]
}

fn fixture_project_count(_ u64) !i64 {
	assert fixture_pool_locks == 0
	return 3
}

fn fixture_metrics(_ u64, connections int, projects i64) !string {
	assert connections == 2
	assert projects == 3
	return 'connections 2\nshared_projects 3\n'
}

fn fixture_users(_ u64, request &UserRequest) !UserReply {
	fixture_events << 'users:${request.operation}:${request.limit}'
	return UserReply{ users: [User{ id: 1, username: 'self' }, User{ id: 2, username: 'other' }] }
}

fn make_fixture_host() Host {
	return new_host(Services{ callback_token: 1, release: fixture_release, acquire: fixture_acquire, unlock: fixture_unlock, database: fixture_db, pool_read: fixture_pool, pool_write: fixture_pool_write, peer: fixture_peer, stream_next: fixture_stream_next, stream_close: fixture_stream_close, response_type: fixture_response_type, now_us: fixture_now, split_worktree: fixture_split_worktree, split_repository: fixture_split_repository, release_transaction: fixture_release_transaction, project_count: fixture_project_count, metrics: fixture_metrics, users: fixture_users, livekit_enabled: fixture_mode == 'leave_room', livekit: fixture_livekit, protocol_version: 7, connection_poll: fixture_poll, connection_commit: fixture_commit, connection_id_sent: fixture_connection_id })
}

fn fixture_session(host &Host) Session {
	return new_session(Principal{ user: User{ id: 1, username: 'owner', connected_once: true } }, 10, host, none, none)
}

fn lifetime_scope() arc.Weak[Services] {
	host := make_fixture_host()
	other := host.clone()
	session := fixture_session(&host)
	assert other.services.strong_count() == 3
	assert session.user_id() == 1
	return host.services.downgrade()
}

fn test_arc_native_final_release_and_borrows() {
	reset_fixture()
	before := fixture_releases
	weak := lifetime_scope()
	assert fixture_releases == before + 1
	assert weak.upgrade() == none
}

fn test_headers_semver_and_registration_catalogue() {
	for value in ['0', '+7', '4294967295'] {
		values := [value.clone()]
		protocol_version_decode(&values) or { panic(err) }
	}
	for value in ['', ' 7', '-1', '4294967296', '0x7', '7\n'] {
		values := [value.clone()]
		if _ := protocol_version_decode(&values) {
			assert false
		}
	}
	for value in ['0.204.0', '0.204.1-alpha', '0.203.999'] {
		version := parse_version(&value) or { panic(err) }
		assert !can_collaborate(&version)
	}
	for value in ['0.204.1', '0.204.1+build', '0.205.0-alpha', '1.0.0'] {
		version := parse_version(&value) or { panic(err) }
		assert can_collaborate(&version)
	}
	for value in ['01.204.1', '0.204', '0.204.1-01', '0.204.1+', '0.204.1-alpha..beta'] {
		if _ := parse_version(&value) {
			assert false
		}
	}
	encoded := app_version_encode(&Version{ major: 1, minor: 2, patch: 3, prerelease: 'rc.1', metadata: 'build' })
	assert encoded == ['1.2.3-rc.1+build']
	entries := registrations()
	assert entries.len == 176
	mut request_count := 0
	mut message_count := 0
	mut stream_count := 0
	for entry in entries {
		match entry.kind {
			.request { request_count++ }
			.message { message_count++ }
			.stream { stream_count++ }
		}
	}
	assert request_count == 141 && message_count == 33 && stream_count == 2
}

fn guard_scope(counter &arc.Atomic[int]) {
	mut guards := []ConnectionGuard{}
	for _ in 0 .. 512 { guards << try_acquire_connection(counter) or { panic(err) } }
	assert counter.load() == 512
	if _ := try_acquire_connection(counter) {
		assert false
	}
	assert counter.load() == 512
	guards.clear()
	assert counter.load() == 0
}

fn test_guard_cap_rollback_and_upgrade_rejections() {
	counter := new_connection_counter()
	guard_scope(&counter)
	assert counter.load() == 0
	host := make_fixture_host()
	server := new_server(1, host.clone())
	rejected := handle_websocket_request(WebsocketRequest{ protocol_version: 6 }, &server)
	assert rejected.status == 426
	assert global_connection_count() == 0
	absent := handle_websocket_request(WebsocketRequest{ protocol_version: 7 }, &server)
	assert absent.status == 426
	assert absent.body == 'no version header found'
	old := handle_websocket_request(WebsocketRequest{ protocol_version: 7, app_version: '0.204.0' }, &server)
	assert old.status == 426
	upgrade_scope(&server)
	assert global_connection_count() == 0
}

fn upgrade_scope(server &Server) {
	reply := handle_websocket_request(WebsocketRequest{ protocol_version: 7, app_version: '0.204.1' }, server)
	assert reply.status == 101
	assert global_connection_count() == 1
}

fn response_flag_scope(host &Host) {
	response := new_response(host, 7)
	flag := response.responded.clone()
	fixture_mode = 'send_error'
	response_send(response, packet('Ack', Payload{})) or { assert err.msg() == 'response wire failed' }
	assert flag.load()
	stream := new_stream_response(host, 8)
	ended := stream.ended.clone()
	fixture_mode = 'end_error'
	stream_response_end(stream) or { assert err.msg() == 'end wire failed' }
	assert ended.load()
}

fn test_response_flags_and_stream_errors() {
	reset_fixture()
	host := make_fixture_host()
	response_flag_scope(&host)
	session := fixture_session(&host)
	server := new_server(1, host.clone())
	fixture_mode = 'stream_error'
	envelope := Envelope{ receipt: 9, packet: packet('SearchCommits', Payload{ project_id: 1 }) }
	run_handler(&server, &session, &envelope, 'forward_read_only_project_stream_request') or { assert err.msg() == 'stream failed' }
	assert fixture_stream_closed == 1
	assert fixture_events.any(it.starts_with('peer:respond_error'))
	assert fixture_events.filter(it.starts_with('peer:respond:')).len == 2 // earlier direct send + streamed first item
	assert !fixture_events.any(it.starts_with('peer:end_stream:')) || fixture_events.filter(it.starts_with('peer:end_stream:')).len == 1
}

fn test_read_write_policy_sender_exclusion_and_released_temporary_lock() {
	reset_fixture()
	host := make_fixture_host()
	session := fixture_session(&host)
	forward_read_only_project_request(packet('GetDocumentSymbols', Payload{ project_id: 1 }), new_response(&host, 1), &session) or { panic(err) }
	assert fixture_events[0] == 'db:host_for_read_only_project_request'
	fixture_events.clear()
	update_buffer(packet('UpdateBuffer', Payload{ project_id: 1, operations: [Operation{ kind: .selections }] }), new_response(&host, 2), &session) or { panic(err) }
	assert fixture_capability == .read_only
	update_buffer(packet('UpdateBuffer', Payload{ project_id: 1, operations: [Operation{ kind: .edit }] }), new_response(&host, 3), &session) or { panic(err) }
	assert fixture_capability == .read_write
	fixture_events.clear()
	fixture_mode = 'update_worktree'
	update_worktree(packet('UpdateWorktree', Payload{ project_id: 1 }), new_response(&host, 4), &session) or { panic(err) }
	assert fixture_events.filter(it.starts_with('peer:forward_send:')).len == 2
	assert !fixture_events.any(it == 'peer:forward_send:UpdateWorktree:10')
}

fn test_join_project_metadata_stream_order_and_transaction_lifetime() {
	reset_fixture()
	host := make_fixture_host()
	session := fixture_session(&host)
	fixture_mode = 'transaction'
	join_project(packet('JoinProject', Payload{ project_id: 1, features: ['capability'] }), new_response(&host, 1), &session) or { panic(err) }
	assert fixture_transactions == 0
	names := fixture_packets.filter(it.name.len > 0).map(it.name)
	assert names == ['JoinProjectResponse', 'UpdateWorktree', 'UpdateDiagnosticSummary',
		'UpdateWorktreeSettings', 'UpdateRepository', 'UpdateLanguageServer']
	assert fixture_db_locks == 0
}

fn test_contact_discriminants_pagination_and_call_concurrency() {
	reset_fixture()
	host := make_fixture_host()
	session := fixture_session(&host)
	respond_to_contact_request(packet('RespondToContactRequest', Payload{ requester_id: 2, contact_response: 3 }), new_response(&host, 1), &session) or { panic(err) }
	assert fixture_events[0] == 'db:dismiss_contact_notification'
	fixture_events.clear()
	respond_to_contact_request(packet('RespondToContactRequest', Payload{ requester_id: 2, contact_response: 2 }), new_response(&host, 2), &session) or { panic(err) }
	assert fixture_events[0] == 'db:respond_to_contact_request'
	get_notifications(packet('GetNotifications', Payload{}), new_response(&host, 3), &session) or { panic(err) }
	assert fixture_query_limit == 50
	assert !fixture_packets.last().data.done
	fixture_events.clear()
	call(packet('Call', Payload{ room_id: 3, called_user_id: 2 }), new_response(&host, 4), &session) or { panic(err) }
	assert fixture_requests == 2
	assert fixture_events.filter(it.starts_with('peer:cancel_request')).len == 2
}

fn test_metrics_releases_pool_before_db_and_chat_errors() {
	reset_fixture()
	host := make_fixture_host()
	server := new_server(1, host.clone())
	session := fixture_session(&host)
	assert handle_metrics(&server) or { panic(err) } == 'connections 2\nshared_projects 3\n'
	request := Envelope{ receipt: 4, packet: packet('SendChannelMessage', Payload{}) }
	run_handler(&server, &session, &request, 'send_channel_message') or { assert err.msg() == 'chat has been removed in the latest version of Zed' }
	assert fixture_events.any(it.starts_with('peer:respond_error'))
}

fn fixture_poll(_ u64, _ u64, interest &PollInterest) !ConnectionEvent {
	fixture_receive = interest.receive
	if fixture_poll_mode == 'priority' {
		return ConnectionEvent{ token: 1, teardown_changed: true, io_completed: true, incoming: [Envelope{ packet: Packet{ name: 'Ping' } }] }
	}
	if fixture_poll_mode == 'closed' { return ConnectionEvent{ token: 2, stream_closed: true } }
	return ConnectionEvent{}
}

fn fixture_commit(_ u64, _ u64, selection PollSelection, _ u64) ! {
	fixture_poll_commits << selection
}

fn fixture_connection_id(_ u64, _ u64, id u64) { fixture_events << 'oneshot:${id}' }

fn connected_loop(host &Host, server &Server) ConnectionLoop {
	handshake := handle_websocket_request(WebsocketRequest{ protocol_version: 7, app_version: '0.204.1', principal: Principal{ user: User{ id: 1, username: 'owner', connected_once: true } }, send_connection_id: u64(9) }, server)
	assert global_connection_count() == 1
	connection := accept_upgrade(handshake, new_native_connection(host, 99)) or { panic(err) }
	assert global_connection_count() == 0
	assert fixture_events.index('peer:send:Hello:10') < fixture_events.index('oneshot:10')
	assert fixture_events.index('oneshot:10') < fixture_events.index('peer:send:UpdateContacts:10')
	return connection
}

fn test_connection_biased_selection_and_reconnect_timeout() {
	reset_fixture()
	host := make_fixture_host()
	server := new_server(1, host.clone())
	mut first := connected_loop(&host, &server)
	fixture_poll_mode = 'priority'
	assert poll_connection(mut first) or { panic(err) }
	assert fixture_poll_commits == [PollSelection.teardown]
	assert first.active.load() == 0
	reset_fixture()
	mut second := connected_loop(&host, &server)
	second.active.store(256)
	assert !(poll_connection(mut second) or { panic(err) })
	assert !fixture_receive
	second.active.store(0)
	fixture_poll_mode = 'closed'
	assert !(poll_connection(mut second) or { panic(err) })
	assert second.phase == .reconnect
	assert fixture_poll_commits == [PollSelection.closed]
	fixture_time += 30000000
	server.core.get().teardown.store(true)
	// Timeout is the first select branch when timeout and teardown are both ready.
	assert poll_connection(mut second) or { panic(err) }
	assert fixture_events.contains('db:leave_room')
	assert fixture_events.contains('db:leave_channel_buffers')
}

fn test_stream_downcast_and_successful_end_are_incremental() {
	reset_fixture()
	host := make_fixture_host()
	session := fixture_session(&host)
	fixture_mode = 'wrong_type'
	forward_read_only_project_stream_request(packet('SearchCommits', Payload{ project_id: 1 }), new_stream_response(&host, 1), &session) or { assert err.msg() == 'received response of the wrong type' }
	assert fixture_stream_closed == 1
	assert fixture_events.filter(it.starts_with('peer:respond:')).len == 1
	fixture_mode = ''
	fixture_stream_index = 0
	fixture_events.clear()
	forward_read_only_project_stream_request(packet('SearchCommits', Payload{ project_id: 1 }), new_stream_response(&host, 2), &session) or { panic(err) }
	assert fixture_stream_closed == 2
	assert fixture_events.filter(it.starts_with('peer:respond:')).len == 1
	assert fixture_events.last().starts_with('peer:end_stream:')
}

fn test_channel_role_permissions_and_proto_mapping() {
	roles := [ChannelRole.admin, .member, .guest, .banned, .talker]
	for index, role in roles {
		assert channel_role_to_proto(role) == index
		assert channel_role_from_proto(i32(index)) == role
		assert role.can_see_channel(.public_channel) == (role != .banned)
		assert role.can_see_channel(.members) == (role in [.admin, .member])
		assert role.can_use_microphone() == (role in [.admin, .member, .talker])
	}
	assert channel_role_from_proto(999) == .admin
	assert default_channel_role() == .member
	assert default_channel_visibility() == .members
	assert channel_visibility_from_proto(999) == .public_channel
	assert channel_visibility_to_proto(.members) == 1
}

fn fixture_livekit(_ u64, request &LiveKitRequest) !LiveKitReply {
	fixture_events << 'livekit:${request.operation}:${request.room}'
	return LiveKitReply{ server_url: 'https://livekit.invalid', token: 'token' }
}

fn test_leave_room_takes_livekit_name_before_room_notification() {
	reset_fixture()
	fixture_mode = 'leave_room'
	host := make_fixture_host()
	session := fixture_session(&host)
	leave_room_for_session(&session, session.connection_id()) or { panic(err) }
	mut count := 0
	for value in fixture_packets {
		if value.name == 'RoomUpdated' {
			payload := value.data.clone()
			room := payload.room or { panic('missing room') }
			assert room.livekit_room == ''
			count++
		}
	}
	assert count == 1
	assert fixture_events.contains('livekit:remove_participant:native-room')
	assert fixture_events.contains('livekit:delete_room:native-room')
}
