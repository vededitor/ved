// vtest vflags: -ownership
module lsplogstore

fn release_test(_ u64) {}

struct TestHost {
mut:
	workers          []IoWorker
	release_handlers []ProjectReleaseHandler
	project_handlers []ProjectEventHandler
	io_handlers      []IoHandler
	copilot_handlers []CopilotHandler
	events           []EntryEvent
	toggles          []TogglePacket
	logs             []LogPacket
	notifications    int
	local            bool
	connected        bool = true
	globals          []Entity
	queue            []IoMessage
	deliveries       []IoDelivery
	channel_closed   bool
	clock            i64
	servers          []Entity
}

fn (mut host TestHost) channel() Channel {
	return Channel{ sender: new_entity(80, release_test), receiver: new_entity(81, release_test) }
}

fn (mut host TestHost) spawn_io(worker IoWorker) { host.workers << worker }

fn (mut host TestHost) set_global(entity Entity) { host.globals << entity }

fn (mut host TestHost) observe_release(_ &Entity, handler ProjectReleaseHandler) Entity {
	host.release_handlers << handler
	return new_entity(82, release_test)
}

fn (mut host TestHost) subscribe_project(_ &Entity, handler ProjectEventHandler) Entity {
	host.project_handlers << handler
	return new_entity(83, release_test)
}

fn (mut host TestHost) is_local(_ &WeakEntity) bool { return host.local }

fn (mut host TestHost) language_server(_ &WeakEntity, id u64) ?Entity {
	for i in 0 .. host.servers.len {
		if host.servers[i].id() == id { return host.servers[i].clone() }
	}
	return none
}

fn (mut host TestHost) buffer_worktree(_ &WeakEntity, _ u64) ?u64 { return 50 }

fn (mut host TestHost) server_name(_ &WeakEntity, _ u64) ?string { return 'fallback' }

fn (mut host TestHost) on_io(_ &Entity, handler IoHandler) Entity {
	host.io_handlers << handler
	return new_entity(84, release_test)
}

fn (mut host TestHost) on_copilot_log(_ &Entity, handler CopilotHandler) Entity {
	host.copilot_handlers << handler
	return new_entity(85, release_test)
}

fn (mut host TestHost) upstream(_ &WeakEntity) ?Connection {
	if !host.connected { return none }
	return Connection{ client: new_entity(86, release_test), project_id: 12 }
}

fn (mut host TestHost) downstream(_ &LanguageServerKind) ?Connection {
	if !host.connected { return none }
	return Connection{ client: new_entity(87, release_test), project_id: 13 }
}

fn (mut host TestHost) send_toggle(_ &Connection, packet TogglePacket) { host.toggles << packet }

fn (mut host TestHost) send_log(_ &Connection, packet LogPacket) { host.logs << packet }

fn (mut host TestHost) emit(event EntryEvent) { host.events << event }

fn (mut host TestHost) notify() { host.notifications++ }

fn (mut host TestHost) poll_io(_ &Entity) IoPoll {
	if host.queue.len > 0 { return IoPoll{ state: .ready, messages: [host.queue.pop_left()] } }
	return IoPoll{ state: if host.channel_closed { .closed } else { .pending } }
}

fn (mut host TestHost) deliver(delivery IoDelivery) { host.deliveries << delivery }

fn (mut host TestHost) send_io(_ &Entity, message IoMessage) { host.queue << message }

fn (mut host TestHost) now_ns() i64 { return host.clock }

fn test_log_and_trace_severity_filters() {
	for typ in [MessageType.error, .warning, .info, .log, .debug] {
		message := LogMessage{ message: 'x', typ: typ }
		assert message.should_include(.error) == (typ == .error)
		assert message.should_include(.warning) == (typ in [.error, .warning])
		assert message.should_include(.info) == (typ in [.error, .warning, .info])
		assert message.should_include(.log)
	}
	assert !TraceMessage{ message: 'v', is_verbose: true }.should_include(.messages)
	assert TraceMessage{ message: 'v', is_verbose: true }.should_include(.verbose)
	assert !TraceMessage{ message: 'v' }.should_include(.off)
}

fn test_duration_and_group_headers() {
	assert format_duration(499) == '0µs'
	assert format_duration(999_999) == '1000µs'
	assert format_duration(1_000_000) == '1.0ms'
	assert format_duration(1_123_000_000) == '1.12s'
	mut state := RpcLogHeaderState{}
	assert state.header_for_message(.send, none)? == '\n// Send:'
	assert state.header_for_message(.send, none) == none
	assert state.header_for_message(.receive, 1_000_000)? == '\n// Receive (took 1.0ms):'
	assert state.header_for_message(.receive, none)? == '\n// Receive:'
	assert state.header_for_message(.receive, none) == none
}

fn test_request_tracker_directions_timing_and_ids() {
	mut tracker := RpcRequestTracker{}
	request := '{"id":1,"method":"hello"}'
	response := '{"id":1,"result":null}'
	string_request := '{"id":"1","method":"hello"}'
	assert tracker.observe(.send, &request, 10) == none
	assert tracker.observe(.receive, &string_request, 20) == none
	assert tracker.observe(.send, &response, 30) == none
	assert tracker.observe(.receive, &response, 40)? == 30
	assert tracker.pending_requests.len == 1
	assert tracker.observe(.receive, &response, 50) == none
	assert tracker.observe(.send, &request, 100) == none
	assert tracker.observe(.receive, &response, 90) == none
	assert tracker.pending_requests.len == 1
}

fn test_tracker_invalid_envelopes_and_bounded_eviction() {
	mut tracker := RpcRequestTracker{}
	for text in ['x', '[]', '{"method":"notice"}', '{"id":null}', '{"id":true}', '{"id":1.5}',
		'{"id":2147483648}', '{"id":1,"method":5}'] {
		assert tracker.observe(.send, &text, 1) == none
	}
	assert tracker.pending_requests.len == 0
	for i in 0 .. max_pending_requests {
		tracker.insert(PendingRequestKey{ kind: .send, id: i.str() }, i64(i))
	}
	tracker.insert(PendingRequestKey{ kind: .send, id: '0' }, 9000)
	assert tracker.pending_requests.len == max_pending_requests
	tracker.insert(PendingRequestKey{ kind: .send, id: 'extra' }, 9001)
	assert tracker.pending_requests.len == max_pending_requests
	assert tracker.pending_requests[0].key.id == '0'
	assert tracker.pending_requests[1].key.id == '2'
}

fn test_log_ring_preserves_invisible_messages_and_unicode_trim() {
	mut lines := []LogMessage{}
	for i in 0 .. 2005 {
		push_new_log_message(mut lines, LogMessage{ message: i.str(), typ: .info }, .error) or {}
	}
	assert lines.len == 1999
	assert lines[0].message == '6'
	text := '\u2003  hello\u2003\u0085'
	assert trim_rust_space(&text, true) == '\u2003  hello'
	assert trim_rust_space(&text, false) == 'hello'
}

fn test_stream_ownership_shared_counts_and_remote_toggles() {
	identity := new_entity(1, release_test)
	project := new_entity(2, release_test)
	mut host := TestHost{}
	mut store := init(false, &identity, mut host)
	key := new_key(LanguageServerKind{ tag: .remote, owner: project.downgrade() }, 4)
	store.add_language_server(key.kind.clone(), 4, 'test', none, none, mut host)?
	store.retain_view_log_stream(&key, .rpc, mut host)?
	store.retain_view_log_stream(&key, .rpc, mut host)?
	assert host.toggles.len == 1
	store.set_downstream_log_stream(&key, 9, .rpc, true, mut host)?
	store.release_view_log_stream(&key, .rpc, mut host)?
	store.release_view_log_stream(&key, .rpc, mut host)?
	assert host.toggles.len == 1
	assert store.language_servers[0].state.rpc_state.len == 1
	store.set_downstream_log_stream(&key, 9, .rpc, false, mut host)?
	assert host.toggles.len == 2
	assert !host.toggles[1].enabled
	assert store.language_servers[0].state.rpc_state.len == 0
	assert host.globals.len == 1 && host.workers.len == 1
}

fn test_peer_migration_union_release_and_reconnect_disables() {
	identity := new_entity(1, release_test)
	project := new_entity(2, release_test)
	weak := project.downgrade()
	mut host := TestHost{}
	mut store := new_log_store(false, &identity, mut host)
	key := new_key(LanguageServerKind{ tag: .remote, owner: weak.clone() }, 4)
	store.add_language_server(key.kind.clone(), 4, none, none, none, mut host)?
	store.set_downstream_log_stream(&key, 10, .logs, true, mut host)?
	store.set_downstream_log_stream(&key, 11, .trace, true, mut host)?
	store.update_downstream_peer_id(&weak, 10, 11)
	assert store.language_servers[0].state.downstream_log_streams.len == 1
	assert store.language_servers[0].state.downstream_log_streams[0].kinds.len == 2
	store.release_downstream_log_streams(&weak, 11, mut host)
	assert store.language_servers[0].state.downstream_log_streams.len == 0
	host.toggles = []TogglePacket{}
	store.synchronize_log_streams(&weak, mut host)
	assert host.toggles.len == 3
	for toggle in host.toggles {
		assert !toggle.enabled
	}
}

fn test_headless_forwarding_and_synthetic_rpc_header() {
	identity := new_entity(1, release_test)
	project := new_entity(2, release_test)
	mut host := TestHost{}
	mut store := new_log_store(true, &identity, mut host)
	key := new_key(LanguageServerKind{ tag: .local, owner: project.downgrade() }, 4)
	store.add_language_server(key.kind.clone(), 4, none, none, none, mut host)?
	store.language_servers[0].state.log_level = .error
	store.set_downstream_log_stream(&key, 5, .logs, true, mut host)?
	text := 'info \n'
	store.add_language_server_log(&key, .info, &text, mut host)?
	assert host.events.len == 1 && host.events[0].text == 'info'
	assert host.logs.len == 1 && store.language_servers[0].state.log_messages.len == 0
	store.set_downstream_log_stream(&key, 5, .rpc, true, mut host)?
	request := '{"id":1,"method":"x"}'
	store.on_io(&key, .stdin, &request, 50, mut host)?
	assert host.events.len == 3
	assert host.logs.len == 2
	assert store.language_servers[0].state.rpc_state[0].rpc_messages.len == 0
}

fn test_project_remote_ids_do_not_collide_with_supplementary() {
	identity := new_entity(1, release_test)
	project := new_entity(2, release_test)
	mut host := TestHost{}
	mut store := new_log_store(false, &identity, mut host)
	store.add_project(&project, mut host)
	supplementary := new_key(LanguageServerKind{ tag: .supplementary, owner: project.downgrade() }, 4)
	store.add_language_server(supplementary.kind.clone(), 4, none, none, none, mut host)?
	handler := ProjectEventHandler{ store: identity.downgrade(), project: project.downgrade() }
	event := ProjectEvent{ kind: .server_log, server_id: 4, message: 'remote', log_type: ServerLogType{ kind: .logs } }
	handler.handle(mut store, &event, mut host)
	assert store.language_servers.len == 2
	assert store.language_servers[0].state.log_messages.len == 0
	assert store.language_servers[1].state.log_messages[0].message == 'remote'
	buffer := ProjectEvent{ kind: .buffer_registered, server_id: 4, buffer_id: 8 }
	handler.handle(mut store, &buffer, mut host)
	assert store.language_servers[1].state.name? == 'fallback'
	assert store.language_servers[1].state.worktree_id? == 50
}

fn test_server_generation_and_copilot_replacement() {
	identity := new_entity(1, release_test)
	project := new_entity(2, release_test)
	first := new_entity(4, release_test)
	replacement := new_entity(4, release_test)
	weak := project.downgrade()
	mut host := TestHost{}
	mut store := new_log_store(false, &identity, mut host)
	store.add_project(&project, mut host)
	store.sync_copilot_for_project(&weak, first.clone(), mut host)?
	assert host.io_handlers.len == 1 && host.copilot_handlers.len == 1
	store.sync_copilot_for_project(&weak, first.clone(), mut host)?
	assert host.io_handlers.len == 1 && host.copilot_handlers.len == 1
	store.sync_copilot_for_project(&weak, replacement.clone(), mut host)?
	assert host.io_handlers.len == 2 && host.copilot_handlers.len == 2
	store.sync_copilot_for_project(&weak, none, mut host)?
	assert store.language_servers.len == 0
	store.sync_copilot_for_project(&weak, first.clone(), mut host)?
	assert store.language_servers[0].state.generation == 1
}

fn test_worker_pending_delivery_and_closed_channel() {
	identity := new_entity(1, release_test)
	project := new_entity(2, release_test)
	mut host := TestHost{}
	mut store := new_log_store(false, &identity, mut host)
	key := new_key(LanguageServerKind{ tag: .local, owner: project.downgrade() }, 4)
	store.add_language_server(key.kind.clone(), 4, none, none, none, mut host)?
	mut worker := host.workers.pop()
	assert worker.poll(mut host) == .pending
	host.queue << IoMessage{ key: key.clone(), kind: .stderr, message: 'bad', observed_at: 0 }
	assert worker.poll(mut host) == .ready
	mut delivery := host.deliveries.pop()
	delivery.apply(mut store, mut host)
	assert store.language_servers[0].state.log_messages[0].message == 'bad'
	host.channel_closed = true
	assert worker.poll(mut host) == .closed
	assert worker.poll(mut host) == .closed
}

fn test_owned_clone_borrow_and_weak_expiry() {
	mut original := new_entity(1, release_test)
	weak := original.downgrade()
	mut second := original.clone()
	original.release()
	mut upgraded := weak.upgrade() or { panic('live owner') }
	upgraded.release()
	assert second.lease().id == 1
	second.release()
	assert weak.upgrade() == none
}
