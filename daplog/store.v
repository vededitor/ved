// SPDX-License-Identifier: GPL-3.0-or-later
module daplog

pub fn new_rpc_messages() RpcMessages {
	return RpcMessages{ messages: []string{cap: message_queue_limit} }
}

pub fn (kind MessageKind) label() string {
	return if kind == .send { send_label } else { receive_label }
}

pub fn new_debug_adapter_state(id u64, adapter_name string, session_label string, has_adapter_logs bool) DebugAdapterState {
	return DebugAdapterState{ id: id, adapter_name: adapter_name, session_label: session_label, has_adapter_logs: has_adapter_logs, rpc: new_rpc_messages() }
}

pub fn new_log_store(identity &Entity, mut host Host) LogStore {
	mut rpc := host.unbounded_channel()
	defer { rpc.drop() }
	host.spawn_worker(LogWorker{ receiver: rpc.receiver.clone(), store: identity.downgrade(), kind: .rpc }, true)
	mut logs := host.unbounded_channel()
	defer { logs.drop() }
	host.spawn_worker(LogWorker{ receiver: logs.receiver.clone(), store: identity.downgrade(), kind: .adapter }, true)
	return LogStore{ identity: identity.downgrade(), rpc_tx: rpc.sender.clone(), adapter_log_tx: logs.sender.clone() }
}

pub fn (mut store LogStore) add_project(project &Entity, mut host Host) {
	state := ProjectState{
		project:       project.downgrade()
		subscriptions: [
			host.observe_release(project, ProjectReleaseHandler{ store: store.identity.clone(), project: project.downgrade() }),
			host.subscribe_dap(project, ProjectEventHandler{ store: store.identity.clone(), project: project.downgrade() }),
		]
	}
	for i in 0 .. store.projects.len {
		if store.projects[i].project.id == project.id() {
			store.projects[i] = state
			return
		}
	}
	store.projects << state
}

fn (store &LogStore) state_location(project_id u64, session_id u64) ?StateLocation {
	for i in 0 .. store.projects.len {
		if store.projects[i].project.id == project_id {
			for j in 0 .. store.projects[i].debug_sessions.len {
				if store.projects[i].debug_sessions[j].id == session_id {
					return StateLocation{ project: i, session: j }
				}
			}
			return none
		}
	}
	return none
}

pub fn (store &'a LogStore) get_debug_adapter_state['a, 'b](id &LogStoreEntryIdentifier['b]) ?StateBorrow['a] {
	location := store.state_location(id.project.id, id.session_id) or { return none }
	return StateBorrow{ source: store, location: location, slots: [&store.projects[location.project].debug_sessions[location.session]] }
}

pub fn (mut store LogStore) add_debug_adapter_message(incoming LogStoreMessage, mut host Host) {
	mut message := incoming
	defer { message.release() }
	location := store.state_location(message.id.project.id, message.id.session_id) or { return }
	init_sequence := message.is_initialization()
	kind := if message.kind == .stdin { MessageKind.send } else { MessageKind.receive }
	p := location.project
	s := location.session
	// Push a separator if the kind has changed
	if store.projects[p].debug_sessions[s].rpc.last_message_kind != ?MessageKind(kind) {
		mut separator := get_debug_adapter_entry(mut store.projects[p].debug_sessions[s].rpc.messages, message.id.clone(), kind.label(), .rpc, &store.identity, mut host)
		_ = separator.len
		separator = ''
		store.projects[p].debug_sessions[s].rpc.last_message_kind = kind
	}
	mut entry := get_debug_adapter_entry(mut store.projects[p].debug_sessions[s].rpc.messages, message.id.clone(), message.message.clone(), .rpc, &store.identity, mut host)
	defer { entry = '' }
	if init_sequence {
		if store.projects[p].debug_sessions[s].rpc.last_init_message_kind != ?MessageKind(kind) {
			store.projects[p].debug_sessions[s].rpc.initialization_sequence << kind.label()
			store.projects[p].debug_sessions[s].rpc.last_init_message_kind = kind
		}
		store.projects[p].debug_sessions[s].rpc.initialization_sequence << entry.clone()
	}
	host.notify(&store.identity)
}

pub fn (mut store LogStore) add_debug_adapter_log(incoming LogStoreMessage, mut host Host) {
	mut message := incoming
	defer { message.release() }
	location := store.state_location(message.id.project.id, message.id.session_id) or { return }
	text := if message.kind == .stderr {
		'stderr: ${message.message}'
	} else {
		message.message.clone()
	}
	mut entry := get_debug_adapter_entry(mut store.projects[location.project].debug_sessions[location.session].log_messages, message.id.clone(), text, .adapter, &store.identity, mut host)
	_ = entry.len
	entry = ''
	host.notify(&store.identity)
}

pub fn get_debug_adapter_entry(mut lines []string, id OwnedIdentifier, message string, kind LogKind, store &WeakEntity, mut host Host) string {
	if lines.len > message_queue_limit { lines.delete_many(0, lines.len - message_queue_limit) }
	mut entry := message
	if host.format_dap_log_messages() {
		if pretty := host.pretty_json(&entry) { entry = pretty }
	}
	lines << entry.clone()
	host.emit_entry(store, EntryEvent{ id: id, entry: entry.clone(), kind: kind })
	return entry
}

pub fn (mut store LogStore) add_debug_session(incoming_id OwnedIdentifier, session Entity, mut host Host) {
	mut id := incoming_id
	defer { id.release() }
	mut owner := session
	defer { owner.release() }
	mut project_index := -1
	for i in 0 .. store.projects.len {
		if store.projects[i].project.id == id.project.id {
			project_index = i
			break
		}
	}
	if project_index < 0 || store.state_location(id.project.id, id.session_id) != none { return }
	mut snapshot := host.session_snapshot(&owner)
	defer { snapshot.drop() }
	label := session_label(&snapshot, id.session_id)
	state := new_debug_adapter_state(id.session_id, snapshot.adapter_name.clone(), label, snapshot.has_adapter_logs)
	mut insertion := store.projects[project_index].debug_sessions.len
	for i in 0 .. store.projects[project_index].debug_sessions.len {
		if store.projects[project_index].debug_sessions[i].id > id.session_id {
			insertion = i
			break
		}
	}
	store.projects[project_index].debug_sessions.insert(insertion, state)
	store.clean_sessions(mut host)
	if snapshot.clients.len == 0 { return }
	mut client := snapshot.clients[0].clone()
	defer { client.release() }
	host.add_log_handler(&client, .rpc, RawLogHandler{ sender: store.rpc_tx.clone(), project: id.project.clone(), session_id: id.session_id })
	host.add_log_handler(&client, .adapter, RawLogHandler{ sender: store.adapter_log_tx.clone(), project: id.project.clone(), session_id: id.session_id })
}

pub fn (mut store LogStore) clean_sessions(mut host Host) {
	for p in 0 .. store.projects.len {
		mut allowed := u32(10)
		mut s := 0
		for s < store.projects[p].debug_sessions.len {
			if !store.projects[p].debug_sessions[s].is_terminated {
				s++
				continue
			}
			if allowed > 0 { allowed-- }
			if allowed > 0 { s++ } else { store.projects[p].debug_sessions.delete(s) }
		}
	}
	host.notify(&store.identity)
}

pub fn (store &'a LogStore) log_messages_for_session['a, 'b](id &LogStoreEntryIdentifier['b]) ?LinesBorrow['a] {
	location := store.state_location(id.project.id, id.session_id) or { return none }
	return LinesBorrow{ source: store, slots: [&store.projects[location.project].debug_sessions[location.session].log_messages] }
}

pub fn (store &'a LogStore) rpc_messages_for_session['a, 'b](id &LogStoreEntryIdentifier['b]) ?LinesBorrow['a] {
	location := store.state_location(id.project.id, id.session_id) or { return none }
	return LinesBorrow{ source: store, slots: [&store.projects[location.project].debug_sessions[location.session].rpc.messages] }
}

pub fn (store &'a LogStore) initialization_sequence_for_session['a, 'b](id &LogStoreEntryIdentifier['b]) ?LinesBorrow['a] {
	location := store.state_location(id.project.id, id.session_id) or { return none }
	return LinesBorrow{ source: store, slots: [&store.projects[location.project].debug_sessions[location.session].rpc.initialization_sequence] }
}

pub fn (handler &ProjectReleaseHandler) handle(mut store LogStore) {
	mut owner := handler.store.upgrade() or { return }
	defer { owner.release() }
	for i in 0 .. store.projects.len {
		if store.projects[i].project.id == handler.project.id {
			store.projects.delete(i)
			return
		}
	}
}

pub fn (handler &ProjectEventHandler) handle(mut store LogStore, event DapEvent, mut host Host) {
	mut owner := handler.store.upgrade() or { return }
	defer { owner.release() }
	match event.kind {
		.client_started {
			if session := host.session_by_id(&handler.project, event.session_id) {
				store.add_debug_session(OwnedIdentifier{ session_id: event.session_id, project: handler.project.clone() }, session, mut host)
			}
		}
		.client_shutdown {
			if location := store.state_location(handler.project.id, event.session_id) {
				store.projects[location.project].debug_sessions[location.session].is_terminated = true
			}
			store.clean_sessions(mut host)
		}
		.other {}
	}
}

pub fn (handler &RawLogHandler) handle(kind IoKind, command ?string, message &string, mut host Host) {
	host.send_message(&handler.sender, LogStoreMessage{ id: OwnedIdentifier{ session_id: handler.session_id, project: handler.project.clone() }, kind: kind, command: command, message: message.clone() })
}

pub fn (mut delivery StoreDelivery) apply(mut store LogStore, mut host Host) {
	assert store.identity.id == delivery.store_id, 'native update supplied a different store'
	assert delivery.messages.len == 1, 'store delivery must run exactly once'
	message := delivery.messages.pop()
	if delivery.kind == .rpc {
		store.add_debug_adapter_message(message, mut host)
	} else {
		store.add_debug_adapter_log(message, mut host)
	}
}

pub fn (mut worker LogWorker) poll(mut host Host) PollState {
	if worker.done { return .closed }
	if worker.yields.len > 0 {
		mut native := worker.yields[0].native.clone()
		defer { native.release() }
		if host.poll_yield(&native) == .pending { return .pending }
		worker.yields[0].pending = false
		worker.yields = []NativeRequest{}
	}
	mut result := host.poll_message(&worker.receiver)
	defer { result.drop() }
	if result.state == .pending { return .pending }
	if result.state == .closed {
		worker.done = true
		worker.receiver.release()
		worker.store.release()
		return .closed
	}
	if result.messages.len > 0 {
		if mut owner := worker.store.upgrade() {
			host.apply_store_update(&owner, StoreDelivery{ store_id: owner.id(), kind: worker.kind, messages: [result.messages.pop()] })
			owner.release()
		}
		worker.yields << host.begin_yield()
	}
	return .pending
}

fn session_label(snapshot &SessionSnapshot, id u64) string {
	if label := snapshot.label { return label.clone() }
	return 'Session ${id} (child)'
}
