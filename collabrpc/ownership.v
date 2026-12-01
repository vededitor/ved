// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

import sync.arc
import time
import sync.stdatomic

__global concurrent_connections = stdatomic.atomic_value(0)

pub fn new_host(services Services) Host {
	$if !ownership ? {
		$compile_error('collabrpc requires V -ownership')
	}
	return Host{ services: arc.new(services) }
}

pub fn (h &Host) clone() Host { return Host{ services: h.services.clone() } }

pub fn (s &Session) clone() Session { return Session{ state: s.state.clone() } }

pub fn (s &Server) clone() Server { return Server{ core: s.core.clone() } }

pub fn (c &MessageContext) clone() MessageContext {
	return MessageContext{ session: c.session.clone(), span_id: c.span_id }
}

@[markused]
pub fn (mut h Host) drop() { h.services.drop() }

@[markused]
pub fn (mut s Session) drop() { s.state.drop() }

@[markused]
pub fn (mut s Server) drop() { s.core.drop() }

@[markused]
pub fn (mut c MessageContext) drop() { c.session.drop() }

@[markused]
pub fn (mut services Services) drop() { services.release(services.callback_token) }

@[markused]
pub fn (mut guard DbHandle) drop() {
	guard.host.services.get().unlock(guard.host.services.get().callback_token, .database, guard.token)
	guard.host.drop()
}

@[markused]
pub fn (mut guard ConnectionPoolGuard) drop() {
	guard.host.services.get().unlock(guard.host.services.get().callback_token, .connection_pool, guard.token)
	guard.host.drop()
}

@[markused]
pub fn (mut guard ConnectionGuard) drop() {
	if guard.global_count {
		concurrent_connections.sub(1)
	} else if guard.count.len > 0 {
		guard.count[0].sub(1)
	}
	guard.count.clear()
}

@[markused]
pub fn (mut response Response) drop() {
	response.responded.drop()
	response.host.drop()
}

@[markused]
pub fn (mut response StreamResponse) drop() {
	response.ended.drop()
	response.host.drop()
}

@[markused]
pub fn (mut job Job) drop() {
	job.active.sub(1)
	job.active.drop()
	job.server.drop()
	job.session.drop()
}

pub fn try_acquire_connection(counter &arc.Atomic[int]) !ConnectionGuard {
	// fetch_add/fetch_sub preserve the source's sequentially consistent cap.
	previous := counter.add(1)
	if previous >= max_concurrent_connections {
		counter.sub(1)
		return error('too many concurrent connections: ${previous + 1}')
	}
	return ConnectionGuard{ count: [counter.clone()] }
}

pub fn new_connection_counter() arc.Atomic[int] { return arc.new_atomic(0) }

pub fn new_session(principal Principal, connection_id u64, host &Host, country ?string, system ?string) Session {
	return Session{ state: arc.new(SessionState{ principal: principal, connection_id: connection_id, host: host.clone(), geoip_country_code: country, system_id: system }) }
}

pub fn (s &Session) user_id() u64 { return s.state.get().principal.user.id }

pub fn (s &Session) is_staff() bool { return s.state.get().principal.user.admin }

pub fn (s &Session) connection_id() u64 { return s.state.get().connection_id }

pub fn (s &Session) debug_string() string {
	return 'Session { user: "${s.state.get().principal.user.username}", connection_id: ${s.connection_id()} }'
}

pub fn (s &Session) db() !DbHandle { return session_db(s) }

pub fn (s &Session) connection_pool() !ConnectionPoolGuard { return session_connection_pool(s) }

pub fn session_db(s &Session) !DbHandle {
	return acquire_db(&s.state.get().host, s.connection_id())
}

pub fn session_connection_pool(s &Session) !ConnectionPoolGuard {
	return acquire_pool(&s.state.get().host)
}

pub fn acquire_db(host &Host, session_id u64) !DbHandle {
	service := host.services.get()
	token := service.acquire(service.callback_token, .database, session_id)!
	return DbHandle{ host: host.clone(), token: token }
}

pub fn acquire_pool(host &Host) !ConnectionPoolGuard {
	service := host.services.get()
	token := service.acquire(service.callback_token, .connection_pool, 0)!
	return ConnectionPoolGuard{ host: host.clone(), token: token }
}

pub fn (guard &DbHandle) query(request DbRequest) !DbReply { return db_query(guard, request) }

pub fn db_query(guard &DbHandle, request DbRequest) !DbReply {
	service := guard.host.services.get()
	mut result := service.database(service.callback_token, guard.token, &request)!
	if token := result.transaction_token {
		result.transaction << TransactionGuard{ host: guard.host.clone(), token: token }
	}
	return result
}

pub fn session_query(session &Session, request DbRequest) !DbReply {
	db := session_db(session)!
	return db_query(&db, request)
}

pub fn release_transaction(mut reply DbReply) { reply.transaction.clear() }

@[markused]
pub fn (mut guard TransactionGuard) drop() {
	guard.host.services.get().release_transaction(guard.host.services.get().callback_token, guard.token)
	guard.host.drop()
}

pub fn (guard &ConnectionPoolGuard) snapshot() !PoolSnapshot { return pool_snapshot(guard) }

pub fn pool_snapshot(guard &ConnectionPoolGuard) !PoolSnapshot {
	service := guard.host.services.get()
	return service.pool_read(service.callback_token, guard.token)
}

pub fn (guard &ConnectionPoolGuard) update(change PoolMutation) ! { pool_update(guard, change)! }

pub fn pool_update(guard &ConnectionPoolGuard, change PoolMutation) ! {
	service := guard.host.services.get()
	service.pool_write(service.callback_token, guard.token, &change)!
}

pub fn (host &Host) transmit(request PeerRequest) !PeerReply { return host_transmit(host, request) }

pub fn host_transmit(host &Host, request PeerRequest) !PeerReply {
	service := host.services.get()
	return service.peer(service.callback_token, &request)
}

pub fn new_response(host &Host, receipt u64) Response {
	return Response{ host: host.clone(), receipt: receipt, responded: arc.new_atomic(false) }
}

pub fn new_stream_response(host &Host, receipt u64) StreamResponse {
	return StreamResponse{ host: host.clone(), receipt: receipt, ended: arc.new_atomic(false) }
}

pub fn response_send(response Response, payload Packet) ! {
	response.responded.store(true)
	host_transmit(&response.host, PeerRequest{ operation: .respond, receipt: response.receipt, packet: payload })!
}

pub fn stream_response_send(response &StreamResponse, payload Packet) ! {
	host_transmit(&response.host, PeerRequest{ operation: .respond, receipt: response.receipt, packet: payload })!
}

pub fn stream_response_end(response StreamResponse) ! {
	// Mark ended even when EndStream fails; the request wrapper reports that error.
	host_transmit(&response.host, PeerRequest{ operation: .end_stream, receipt: response.receipt }) or {
		response.ended.store(true)
		return err
	}
	response.ended.store(true)
}

pub fn context_session(context &MessageContext) &Session { return &context.session }

pub fn db_host(guard &DbHandle) &Host { return &guard.host }

pub fn pool_host(guard &ConnectionPoolGuard) &Host { return &guard.host }

pub fn principal_update_span(principal &Principal, host &Host) {
	trace(host, 'info', 'principal', {
		'user_id':  '${principal.user.id}'
		'username': principal.user.username.clone()
		'login':    principal.user.github_login.clone()
	})
}

pub fn trace(host &Host, level string, message string, fields map[string]string) {
	entry := LogEntry{ level: level, message: message, fields: fields }
	service := host.services.get()
	service.log(service.callback_token, &entry)
}

pub fn trace_error(host &Host, message string) {
	trace(host, 'error', message, map[string]string{})
}

pub fn trace_err[T](operation fn () !T, host &Host) ?T {
	value := operation() or {
		trace_error(host, err.msg())
		return none
	}
	return value
}

fn noop_release(_ u64) {}

fn noop_unlock(_ u64, _ LockKind, _ u64) {}

fn noop_log(_ u64, _ &LogEntry) {}

fn noop_cancel(_ u64, _ u64) {}

fn default_now(_ u64) i64 { return time.now().unix_micro() }

fn missing_acquire(_ u64, _ LockKind, _ u64) !u64 {
	return error('missing adapter: database/connection-pool lock')
}

fn missing_database(_ u64, _ u64, r &DbRequest) !DbReply {
	return error('missing database adapter: ${r.operation}')
}

fn missing_pool_read(_ u64, _ u64) !PoolSnapshot {
	return error('missing adapter: connection pool snapshot')
}

fn missing_pool_write(_ u64, _ u64, _ &PoolMutation) ! {
	return error('missing adapter: connection pool mutation')
}

fn missing_peer(_ u64, r &PeerRequest) !PeerReply {
	return error('missing peer adapter: ${r.operation}')
}

fn missing_users(_ u64, _ &UserRequest) !UserReply { return error('missing adapter: user service') }

fn missing_livekit(_ u64, _ &LiveKitRequest) !LiveKitReply {
	return error('missing adapter: LiveKit')
}

fn missing_split_worktree(_ u64, _ &Packet) ![]Packet {
	return error('missing adapter: split_worktree_update')
}

fn missing_split_repository(_ u64, _ u64, _ &Repository) ![]Packet {
	return error('missing adapter: split_repository_update')
}

fn missing_random(_ u64, _ int) !string { return error('missing adapter: nanoid') }

fn missing_metrics(_ u64, _ int, _ i64) !string { return error('missing adapter: Prometheus') }

fn missing_project_count(_ u64) !i64 {
	return error('missing adapter: project_count_excluding_admins')
}

fn missing_schedule(_ u64, _ Job) !u64 { return error('missing adapter: executor spawn') }

pub fn try_acquire_global_connection() !ConnectionGuard {
	previous := concurrent_connections.add(1)
	if previous >= max_concurrent_connections {
		concurrent_connections.sub(1)
		return error('too many concurrent connections: ${previous + 1}')
	}
	return ConnectionGuard{ global_count: true }
}

pub fn global_connection_count() int { return concurrent_connections.load() }

fn missing_stream_next(_ u64, _ u64) !StreamEvent { return error('missing adapter: stream next') }

fn missing_response_type(_ u64, _ &string) !string {
	return error('missing adapter: protobuf response type')
}

@[markused]
pub fn (mut stream ResponseStream) drop() {
	stream.host.services.get().stream_close(stream.host.services.get().callback_token, stream.token)
	stream.host.drop()
}

pub fn stream_next(stream &ResponseStream) !StreamEvent {
	service := stream.host.services.get()
	event := service.stream_next(service.callback_token, stream.token)!
	if !event.done && event.packet.name != stream.response_type {
		return error('received response of the wrong type')
	}
	return event
}

fn missing_connection_poll(_ u64, _ u64, _ &PollInterest) !ConnectionEvent {
	return error('missing adapter: asynchronous connection event poll')
}

fn missing_connection_commit(_ u64, _ u64, _ PollSelection, _ u64) ! {
	return error('missing adapter: connection event commit')
}

fn noop_connection_id(_ u64, _ u64, _ u64) {}

// release_connection_guard consumes a pending upgrade guard and releases its
// semaphore slot at the end of this ordinary function's ownership scope.
pub fn release_connection_guard(guard ConnectionGuard) { _ = guard.global_count }

// close_response_stream consumes a stream, dropping its native receiver and
// releasing the retained peer service before this function returns.
pub fn close_response_stream(stream ResponseStream) { _ = stream.token }
