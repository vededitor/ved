// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

import sync.arc

pub fn new_server(id u64, host Host) Server {
	catalogue := registrations()
	mut seen := map[string]bool{}
	for entry in catalogue {
		if entry.message in seen { panic('registered a handler for the same message twice') }
		seen[entry.message] = true
	}
	return Server{ core: arc.new(ServerCore{ id: id, host: host, handlers: catalogue, teardown: arc.new_atomic(false), connecting: arc.new_atomic(0) }) }
}

pub fn add_handler(mut catalogue []Registration, registration Registration) ! {
	for entry in catalogue {
		if entry.message == registration.message {
			return error('registered a handler for the same message twice')
		}
	}
	catalogue << registration
}

pub fn add_message_handler(mut catalogue []Registration, message string, handler string) ! {
	add_handler(mut catalogue, Registration{ message: message, handler: handler, kind: .message })!
}

pub fn add_request_handler(mut catalogue []Registration, message string, handler string) ! {
	add_handler(mut catalogue, Registration{ message: message, handler: handler, kind: .request })!
}

pub fn add_request_stream_handler(mut catalogue []Registration, message string, handler string) ! {
	add_handler(mut catalogue, Registration{ message: message, handler: handler, kind: .stream })!
}

pub fn server_start(server &Server) ! {
	host := &server.core.get().host
	service := host.services.get()
	session := new_session(Principal{}, 0, host, none, none)
	job := Job{ kind: .cleanup, not_before_us: service.now_us(service.callback_token) + cleanup_timeout_ms * 1000, server: server.clone(), session: session, envelope: Envelope{}, active: arc.new_atomic(1) }
	service.schedule(service.callback_token, job)!
}

pub fn server_teardown(server &Server) {
	host := &server.core.get().host
	host_transmit(host, PeerRequest{ operation: .teardown }) or { trace_error(host, err.msg()) }
	reset_pool(host) or { trace_error(host, err.msg()) }
	server.core.get().teardown.store(true)
}

fn reset_pool(host &Host) ! {
	pool := acquire_pool(host)!
	pool_update(&pool, PoolMutation{ operation: .reset })!
}

pub fn run_job(job Job) ! {
	host := &job.server.core.get().host
	service := host.services.get()
	if service.now_us(service.callback_token) < job.not_before_us {
		return error('executor ran cleanup before its deadline')
	}
	if job.kind == .cleanup {
		cleanup_server(&job.server)!
		return
	}
	start := service.now_us(service.callback_token)
	trace(host, 'info', 'message received', map[string]string{})
	run_handler(&job.server, &job.session, &job.envelope, job.handler.clone()) or {
		record_handler_timing(host, job.envelope.received_at_us, start)
		trace_error(host, 'error handling message: ${err.msg()}')
		return err
	}
	record_handler_timing(host, job.envelope.received_at_us, start)
	trace(host, 'info', 'finished handling message', map[string]string{})
}

fn record_handler_timing(host &Host, received i64, start i64) {
	service := host.services.get()
	now := service.now_us(service.callback_token)
	total := f64(now - received) / 1000
	processing := f64(now - start) / 1000
	entry := LogEntry{
		metrics: {
			'total_duration_ms':      total
			'processing_duration_ms': processing
			'queue_duration_ms':      total - processing
		}
	}
	service.log(service.callback_token, &entry)
}

pub struct RpcError {
pub:
	message    string
	error_code string
}

pub fn (e RpcError) msg() string { return e.message }

pub fn (e RpcError) code() int { return 1 }

fn respond_handler_error(host &Host, receipt u64, err IError) ! {
	code := if err is RpcError { err.error_code.clone() } else { 'Internal' }
	host_transmit(host, PeerRequest{ operation: .respond_error, receipt: receipt, error_code: code, error_message: err.msg() })!
}

pub fn run_handler(server &Server, session &Session, envelope &Envelope, handler string) ! {
	mut kind := HandlerKind.request
	mut found := false
	for entry in server.core.get().handlers {
		if entry.message == envelope.packet.name && entry.handler == handler {
			kind = entry.kind
			found = true
			break
		}
	}
	if !found { return error('no message handler') }
	host := &session.state.get().host
	if kind == .message {
		dispatch_message(handler, envelope.packet.clone(), session)!
		return
	}
	if kind == .stream {
		response := new_stream_response(host, envelope.receipt)
		ended := response.ended.clone()
		forward_read_only_project_stream_request(envelope.packet.clone(), response, session) or {
			respond_handler_error(host, envelope.receipt, err)!
			return err
		}
		if !ended.load() {
			failure := error('handler did not end a response stream')
			respond_handler_error(host, envelope.receipt, failure)!
			return failure
		}
	} else {
		response := new_response(host, envelope.receipt)
		responded := response.responded.clone()
		dispatch_request(handler, envelope.packet.clone(), response, session) or {
			respond_handler_error(host, envelope.receipt, err)!
			return err
		}
		if !responded.load() {
			failure := error('handler did not send a response')
			respond_handler_error(host, envelope.receipt, failure)!
			return failure
		}
	}
}

pub fn new_native_connection(host &Host, token u64) NativeConnection {
	return NativeConnection{ host: host.clone(), token: token }
}

@[markused]
pub fn (mut connection NativeConnection) drop() {
	connection.host.services.get().release_connection(connection.host.services.get().callback_token, connection.token)
	connection.host.drop()
}

pub fn handle_connection(upgrade Upgrade, connection NativeConnection) !ConnectionLoop {
	server := &upgrade.server
	if server.core.get().teardown.load() { return error('server is tearing down') }
	host := &server.core.get().host
	principal_update_span(&upgrade.request.principal, host)
	mut fields := map[string]string{}
	if user_agent := upgrade.request.user_agent { fields['user_agent'] = user_agent.clone() }
	if release_channel := upgrade.request.release_channel {
		fields['release_channel'] = release_channel.clone()
	}
	if country := upgrade.request.country_code { fields['geoip_country_code'] = country.clone() }
	trace(host, 'info', 'handle connection', fields)
	added := host_transmit(host, PeerRequest{ operation: .add_connection, receiver_id: connection.token })!
	session := new_session(upgrade.request.principal.clone(), added.connection_id, host, upgrade.request.country_code, upgrade.request.system_id)
	version := upgrade.request.app_version or { return error('missing application version') }
	send_initial_client_update_with_sender(server, added.connection_id, &version, &session, upgrade.request.send_connection_id)!
	// Returning transfers the socket, session and server; the upgrade's connection
	// guard drops here after the initial update, exactly as in the Rust future.
	return ConnectionLoop{ server: server.clone(), session: session, connection: connection, active: arc.new_atomic(0) }
}

pub fn send_initial_client_update(server &Server, connection_id u64, zed_version &string, session &Session) ! {
	send_initial_client_update_with_sender(server, connection_id, zed_version, session, none)!
}

pub fn send_initial_client_update_with_sender(server &Server, connection_id u64, zed_version &string, session &Session, sender ?u64) ! {
	host := &server.core.get().host
	send(host, connection_id, packet('Hello', Payload{ peer_id: connection_id }))!
	trace(host, 'info', 'sent hello message', map[string]string{})
	if token := sender {
		service := host.services.get()
		service.connection_id_sent(service.callback_token, token, connection_id)
	}
	user := &session.state.get().principal.user
	if !user.connected_once {
		send(host, connection_id, packet('ShowContacts', Payload{}))!
		db := acquire_db(host, 0)!
		db_query(&db, DbRequest{ operation: .set_user_connected_once, user_id: user.id, payload: Payload{ accept: true } })!
	}
	contacts := initial_contacts(user.id, host)!
	initial_pool_update(connection_id, user.id, user.admin, zed_version, contacts, host)!
	incoming := initial_incoming_call(user.id, host)!
	if incoming.present {
		send(host, connection_id, packet('IncomingCall', incoming.payload.clone()))!
	}
	update_user_contacts(user.id, session)!
}

fn initial_contacts(user_id u64, host &Host) ![]Contact {
	db := acquire_db(host, 0)!
	result := db_query(&db, DbRequest{ operation: .get_contacts, user_id: user_id })!
	return result.contacts.clone()
}

fn initial_pool_update(connection_id u64, user_id u64, admin bool, version &string, contacts []Contact, host &Host) ! {
	pool := acquire_pool(host)!
	pool_update(&pool, PoolMutation{ operation: .add, connection: PoolConnection{ id: connection_id, user_id: user_id, admin: admin, version: version.clone() } })!
	snapshot := pool_snapshot(&pool)!
	send(host, connection_id, packet('UpdateContacts', build_initial_contacts_update(contacts, &snapshot)))!
}

fn initial_incoming_call(user_id u64, host &Host) !DbReply {
	db := acquire_db(host, 0)!
	return db_query(&db, DbRequest{ operation: .incoming_call_for_user, user_id: user_id })
}

// Foreground work is scheduled concurrently to avoid mutually forwarding clients
// deadlocking. Earlier messages are started first, but pending requests do not
// prevent the other side's response from being processed. Background and
// foreground jobs share the same 256-permit count.
pub fn poll_connection(mut connection ConnectionLoop) !bool {
	if connection.phase == .finished { return true }
	host := &connection.server.core.get().host
	service := host.services.get()
	if connection.phase == .reconnect {
		now := service.now_us(service.callback_token)
		if now >= connection.reconnect_at_us {
			finish_connection_lost(&connection.session)!
			connection.phase = .finished
			return true
		}
		if connection.server.core.get().teardown.load() {
			connection.phase = .finished
			return true
		}
		return false
	}
	mut reserved := false
	count := connection.active.load()
	if count < max_concurrent_handlers {
		reserved = connection.active.compare_and_swap(count, count + 1)
	}
	interest := PollInterest{ receive: reserved, active_handlers: connection.active.load() }
	event := service.connection_poll(service.callback_token, connection.session.connection_id(), &interest) or {
		if reserved { connection.active.sub(1) }
		return err
	}
	// This ordering is the source select_biased! ordering.
	if event.teardown_changed || connection.server.core.get().teardown.load() {
		if reserved { connection.active.sub(1) }
		service.connection_commit(service.callback_token, connection.session.connection_id(), .teardown, event.token)!
		cancel_foreground(mut connection)
		connection.phase = .finished
		return true
	}
	if event.io_completed {
		if reserved { connection.active.sub(1) }
		service.connection_commit(service.callback_token, connection.session.connection_id(), .io, event.token)!
		if event.io_error.len > 0 { trace_error(host, event.io_error.clone()) }
		begin_connection_lost(mut connection)!
		return false
	}
	if event.completed_handlers.len > 0 {
		if reserved { connection.active.sub(1) }
		service.connection_commit(service.callback_token, connection.session.connection_id(), .foreground, event.token)!
		for token in event.completed_handlers {
			index := connection.foreground.index(token)
			if index >= 0 { connection.foreground.delete(index) }
		}
		return false
	}
	if event.stream_closed {
		if reserved { connection.active.sub(1) }
		service.connection_commit(service.callback_token, connection.session.connection_id(), .closed, event.token)!
		begin_connection_lost(mut connection)!
		return false
	}
	if !reserved { return false }
	if event.incoming.len == 0 {
		connection.active.sub(1)
		return false
	}
	if event.incoming.len != 1 {
		connection.active.sub(1)
		return error('connection adapter must yield one envelope per reserved permit')
	}
	service.connection_commit(service.callback_token, connection.session.connection_id(), .incoming, event.token) or {
		connection.active.sub(1)
		return err
	}
	message := event.incoming[0].clone()
	for registration in connection.server.core.get().handlers {
		if registration.message == message.packet.name {
			job := Job{ kind: .message, server: connection.server.clone(), session: connection.session.clone(), envelope: message.clone(), handler: registration.handler.clone(), active: connection.active.clone() }
			token := service.schedule(service.callback_token, job)!
			if !message.background { connection.foreground << token }
			return false
		}
	}
	connection.active.sub(1)
	trace_error(host, 'no message handler')
	return false
}

fn cancel_foreground(mut connection ConnectionLoop) {
	service := connection.server.core.get().host.services.get()
	for token in connection.foreground { service.cancel(service.callback_token, token) }
	connection.foreground.clear()
}

fn begin_connection_lost(mut connection ConnectionLoop) ! {
	cancel_foreground(mut connection)
	connection_lost(&connection.session)!
	service := connection.server.core.get().host.services.get()
	connection.reconnect_at_us = service.now_us(service.callback_token) + reconnect_timeout_ms * 1000
	connection.phase = .reconnect
}

pub fn connection_lost(session &Session) ! {
	host := &session.state.get().host
	host_transmit(host, PeerRequest{ operation: .disconnect, receiver_id: session.connection_id() })!
	remove_connection_from_pool(session)!
	db := session_db(session)!
	db_query(&db, DbRequest{ operation: .connection_lost, connection_id: session.connection_id() }) or { trace_error(host, err.msg()) }
}

fn remove_connection_from_pool(session &Session) ! {
	pool := session_connection_pool(session)!
	pool_update(&pool, PoolMutation{ operation: .remove, connection: PoolConnection{ id: session.connection_id() } })!
}

pub fn finish_connection_lost(session &Session) ! {
	host := &session.state.get().host
	leave_room_for_session(session, session.connection_id()) or { trace_error(host, err.msg()) }
	leave_channel_buffers_for_session(session) or { trace_error(host, err.msg()) }
	online := user_is_online(session)!
	if !online {
		db := session_db(session)!
		result := db_query(&db, DbRequest{ operation: .decline_call, user_id: session.user_id(), payload: Payload{ accept: false } }) or {
			trace_error(host, err.msg())
			DbReply{}
		}
		if result.present { room_updated(&result.room, host) }
	}
	update_user_contacts(session.user_id(), session)!
}

fn user_is_online(session &Session) !bool {
	pool := session_connection_pool(session)!
	snapshot := pool_snapshot(&pool)!
	return user_online(&snapshot, session.user_id())
}

@[markused]
pub fn (mut connection ConnectionLoop) drop() { release_connection_loop(mut connection) }

fn release_connection_loop(mut connection ConnectionLoop) {
	cancel_foreground(mut connection)
	connection.connection.drop()
	connection.session.drop()
	connection.server.drop()
	connection.active.drop()
}
