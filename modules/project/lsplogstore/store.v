// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogstore

fn rust_whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= 0x2000 && value <= 0x200a)
}

fn trim_rust_space(value &string, end_only bool) string {
	chars := value.runes()
	mut first := 0
	mut last := chars.len
	if !end_only {
		for first < last && rust_whitespace(chars[first]) { first++ }
	}
	for last > first && rust_whitespace(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

pub fn init(on_headless_host bool, identity &Entity, mut host Host) LogStore {
	store := new_log_store(on_headless_host, identity, mut host)
	host.set_global(identity.clone())
	return store
}

pub fn new_log_store(on_headless_host bool, identity &Entity, mut host Host) LogStore {
	channel := host.channel()
	host.spawn_io(IoWorker{ store: identity.downgrade(), receiver: channel.receiver.clone() })
	return LogStore{ identity: identity.downgrade(), on_headless_host: on_headless_host, io_tx: channel.sender.clone() }
}

pub fn (mut store LogStore) add_project(project &Entity, mut host Host) {
	state := ProjectState{
		project:       project.downgrade()
		subscriptions: [
			host.observe_release(project, ProjectReleaseHandler{ store: store.identity.clone(), project: project.downgrade() }),
			host.subscribe_project(project, ProjectEventHandler{ store: store.identity.clone(), project: project.downgrade() }),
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

pub fn (store &LogStore) state_index(key &LanguageServerLogKey) ?int {
	for i in 0 .. store.language_servers.len {
		if store.language_servers[i].key.same(key) { return i }
	}
	return none
}

pub fn (mut store LogStore) get_language_server_state(key &LanguageServerLogKey) ?&LanguageServerState {
	i := store.state_index(key) or { return none }
	return &store.language_servers[i].state
}

pub fn (mut store LogStore) add_language_server(kind LanguageServerKind, server_id u64, name ?string, worktree_id ?u64, server ?Entity, mut host Host) ?&LanguageServerState {
	key := new_key(kind, server_id)
	mut index := store.state_index(&key) or { -1 }
	if index < 0 {
		generation := store.next_server_generation
		store.next_server_generation++
		host.notify()
		state := LanguageServerState{ generation: generation, log_messages: []LogMessage{cap: max_stored_log_entries}, trace_messages: []TraceMessage{cap: max_stored_log_entries} }
		store.language_servers << ServerEntry{ key: key.clone(), state: state }
		index = store.language_servers.len - 1
	}
	if value := name { store.language_servers[index].state.name = value.clone() }
	if value := worktree_id { store.language_servers[index].state.worktree_id = value }
	if owner := server {
		mut is_new := true
		if current := store.language_servers[index].state.server() {
			is_new = !current.same(&owner)
		}
		if is_new {
			store.language_servers[index].state.server_weak = [owner.downgrade()]
			store.language_servers[index].state.io_logs_subscription = []Entity{}
		}
		if store.language_servers[index].state.io_logs_subscription.len == 0 {
			store.language_servers[index].state.io_logs_subscription << host.on_io(&owner, IoHandler{ sender: store.io_tx.clone(), key: key.clone() })
		}
	}
	return store.get_language_server_state(&key)
}

pub fn push_new_log_message(mut lines []LogMessage, message LogMessage, severity MessageType) ?string {
	for lines.len + 1 >= max_stored_log_entries { lines.delete(0) }
	visible := message.should_include(severity)
	text := if visible { ?string(message.message.clone()) } else { none }
	lines << message
	return text
}

pub fn push_new_trace_message(mut lines []TraceMessage, message TraceMessage, severity TraceValue) ?string {
	for lines.len + 1 >= max_stored_log_entries { lines.delete(0) }
	visible := message.should_include(severity)
	text := if visible { ?string(message.message.clone()) } else { none }
	lines << message
	return text
}

pub fn (mut store LogStore) add_language_server_log(key &LanguageServerLogKey, typ MessageType, message &string, mut host Host) ? {
	i := store.state_index(key) or { return none }
	text := trim_rust_space(message, true)
	if store.on_headless_host {
		// Send all messages regardless of the visibility in case of not storing, to notify the receiver anyway
		store.emit_event(EntryEvent{ key: key.clone(), kind: ServerLogType{ kind: .logs, message_type: typ }, text: text }, mut host)
	} else if visible := push_new_log_message(mut store.language_servers[i].state.log_messages, LogMessage{ message: text, typ: typ }, store.language_servers[i].state.log_level) {
		store.emit_event(EntryEvent{ key: key.clone(), kind: ServerLogType{ kind: .logs, message_type: typ }, text: visible }, mut host)
	}
}

pub fn (mut store LogStore) add_language_server_trace(key &LanguageServerLogKey, message &string, verbose_info ?string, mut host Host) ? {
	i := store.state_index(key) or { return none }
	text := trim_rust_space(message, false)
	if store.on_headless_host {
		// Send all messages regardless of the visibility in case of not storing, to notify the receiver anyway
		store.emit_event(EntryEvent{ key: key.clone(), kind: ServerLogType{ kind: .trace, verbose_info: verbose_info }, text: text }, mut host)
	} else if visible := push_new_trace_message(mut store.language_servers[i].state.trace_messages, TraceMessage{ message: text }, .messages) {
		if verbose := verbose_info {
			push_new_trace_message(mut store.language_servers[i].state.trace_messages, TraceMessage{ message: verbose.clone(), is_verbose: true }, .verbose) or {}
		}
		store.emit_event(EntryEvent{ key: key.clone(), kind: ServerLogType{ kind: .trace, verbose_info: verbose_info }, text: visible }, mut host)
	}
}

pub fn (mut store LogStore) add_language_server_rpc(key &LanguageServerLogKey, kind MessageKind, message &string, timing RpcTiming, mut host Host) {
	i := store.state_index(key) or { return }
	if store.language_servers[i].state.rpc_state.len == 0 { return }
	elapsed := if observed_at := timing.observed_at {
		store.language_servers[i].state.rpc_state[0].request_tracker.observe(kind, message, observed_at)
	} else {
		timing.forwarded
	}
	header := store.language_servers[i].state.rpc_state[0].header_state.header_for_message(kind, elapsed)
	if !store.on_headless_host {
		for store.language_servers[i].state.rpc_state[0].rpc_messages.len + 1 >= max_stored_log_entries {
			store.language_servers[i].state.rpc_state[0].rpc_messages.delete(0)
		}
		trimmed := trim_rust_space(message, false)
		text := if prefix := header { '${prefix}\n${trimmed}' } else { trimmed.clone() }
		store.language_servers[i].state.rpc_state[0].rpc_messages << RpcMessage{ message: text }
	}
	if prefix := header {
		// Do not send a synthetic message over the wire, it will be derived from the actual RPC message
		host.emit(EntryEvent{ key: key.clone(), kind: ServerLogType{ kind: .rpc, received: kind == .receive }, text: prefix.clone() })
	}
	store.emit_event(EntryEvent{ key: key.clone(), kind: ServerLogType{ kind: .rpc, received: kind == .receive, elapsed_ns: elapsed }, text: message.clone() }, mut host)
}

pub fn (mut store LogStore) remove_language_server(key &LanguageServerLogKey, mut host Host) {
	if i := store.state_index(key) { store.language_servers.delete(i) }
	host.notify()
}

pub fn (store &'a LogStore) server_logs['a](key &LanguageServerLogKey) ?&'a []LogMessage {
	i := store.state_index(key) or { return none }
	return &store.language_servers[i].state.log_messages
}

pub fn (store &'a LogStore) server_trace['a](key &LanguageServerLogKey) ?&'a []TraceMessage {
	i := store.state_index(key) or { return none }
	return &store.language_servers[i].state.trace_messages
}

pub fn (store &LogStore) server_keys_for_project(project &WeakEntity, lsp_store &WeakEntity) []LanguageServerLogKey {
	mut keys := []LanguageServerLogKey{}
	for i in 0 .. store.language_servers.len {
		if store.language_servers[i].key.is_for_project(project, lsp_store) {
			keys << store.language_servers[i].key.clone()
		}
	}
	return keys
}

pub fn (store &LogStore) has_server_logs(server &ServerSelector, project &WeakEntity, lsp_store &WeakEntity) bool {
	for i in 0 .. store.language_servers.len {
		if !store.language_servers[i].key.is_for_project(project, lsp_store) { continue }
		if id := server.id {
			if store.language_servers[i].key.server_id == id { return true }
		} else if name := server.name {
			if existing := store.language_servers[i].state.name {
				if existing == name { return true }
			}
		}
	}
	return false
}

pub fn (mut store LogStore) on_io(key &LanguageServerLogKey, kind IoKind, message &string, observed_at i64, mut host Host) ? {
	if kind == .stderr {
		store.add_language_server_log(key, .log, message, mut host) or {}
		return
	}
	store.add_language_server_rpc(key, if kind == .stdout { .receive } else { .send }, message, RpcTiming{ observed_at: observed_at }, mut host)
	host.notify()
}

pub fn (mut store LogStore) emit_event(event EntryEvent, mut host Host) {
	if i := store.state_index(&event.key) {
		if event.key.kind.tag != .supplementary && store.language_servers[i].state.has_downstream_log_stream(log_kind_from_server_type(&event.kind)) {
			if connection := host.downstream(&event.key.kind) {
				host.send_log(&connection, LogPacket{ project_id: connection.project_id, server_id: event.key.server_id, message: event.text.clone(), typ: event.kind.clone() })
			}
		}
	}
	host.emit(event)
}

pub fn (mut store LogStore) retain_view_log_stream(key &LanguageServerLogKey, kind LogKind, mut host Host) ? {
	store.update_log_stream_ownership(key, kind, fn [kind] (mut state LanguageServerState) {
		state.view_log_stream_refcounts[kind] = (state.view_log_stream_refcounts[kind] or { 0 }) + 1
	}, mut host)?
}

pub fn (mut store LogStore) release_view_log_stream(key &LanguageServerLogKey, kind LogKind, mut host Host) ? {
	store.update_log_stream_ownership(key, kind, fn [kind] (mut state LanguageServerState) {
		if count := state.view_log_stream_refcounts[kind] {
			if count > 1 {
				state.view_log_stream_refcounts[kind] = count - 1
			} else {
				state.view_log_stream_refcounts.delete(kind)
			}
		}
	}, mut host)?
}

pub fn (mut store LogStore) set_downstream_log_stream(key &LanguageServerLogKey, peer_id u64, kind LogKind, enabled bool, mut host Host) ? {
	store.update_log_stream_ownership(key, kind, fn [peer_id, kind, enabled] (mut state LanguageServerState) {
		for i in 0 .. state.downstream_log_streams.len {
			if state.downstream_log_streams[i].peer_id != peer_id { continue }
			if enabled {
				if kind !in state.downstream_log_streams[i].kinds {
					state.downstream_log_streams[i].kinds << kind
				}
			} else {
				position := state.downstream_log_streams[i].kinds.index(kind)
				if position >= 0 { state.downstream_log_streams[i].kinds.delete(position) }
				if state.downstream_log_streams[i].kinds.len == 0 {
					state.downstream_log_streams.delete(i)
				}
			}
			return
		}
		if enabled {
			state.downstream_log_streams << DownstreamStreams{ peer_id: peer_id, kinds: [kind] }
		}
	}, mut host)?
}

pub fn (mut store LogStore) update_log_stream_ownership(key &LanguageServerLogKey, kind LogKind, update fn (mut LanguageServerState), mut host Host) ? {
	i := store.state_index(key) or { return none }
	was_enabled := store.language_servers[i].state.has_log_stream(kind)
	update(mut store.language_servers[i].state)
	is_enabled := store.language_servers[i].state.has_log_stream(kind)
	if kind == .rpc { store.language_servers[i].state.synchronize_rpc_state() }
	if was_enabled != is_enabled { send_toggle_log_message(key, is_enabled, kind, mut host) }
}

struct StreamRelease {
	key     LanguageServerLogKey @[required]
	peer_id u64
	kind    LogKind
}

pub fn (mut store LogStore) release_downstream_log_streams(project &WeakEntity, peer_id ?u64, mut host Host) {
	mut releases := []StreamRelease{}
	for i in 0 .. store.language_servers.len {
		key := &store.language_servers[i].key
		if key.kind.tag == .local_ssh || key.kind.owner.id != project.id { continue }
		for stream in store.language_servers[i].state.downstream_log_streams {
			if peer := peer_id {
				if peer != stream.peer_id { continue }
			}
			for kind in stream.kinds {
				releases << StreamRelease{ key: key.clone(), peer_id: stream.peer_id, kind: kind }
			}
		}
	}
	for release in releases {
		store.set_downstream_log_stream(&release.key, release.peer_id, release.kind, false, mut host) or {}
	}
}

pub fn (mut store LogStore) update_downstream_peer_id(project &WeakEntity, old_peer_id u64, new_peer_id u64) {
	for i in 0 .. store.language_servers.len {
		if store.language_servers[i].key.kind.tag == .local_ssh || store.language_servers[i].key.kind.owner.id != project.id {
			continue
		}
		mut moved := []LogKind{}
		for j in 0 .. store.language_servers[i].state.downstream_log_streams.len {
			if store.language_servers[i].state.downstream_log_streams[j].peer_id == old_peer_id {
				moved = store.language_servers[i].state.downstream_log_streams[j].kinds.clone()
				store.language_servers[i].state.downstream_log_streams.delete(j)
				break
			}
		}
		if moved.len == 0 { continue }
		mut target := -1
		for j in 0 .. store.language_servers[i].state.downstream_log_streams.len {
			if store.language_servers[i].state.downstream_log_streams[j].peer_id == new_peer_id {
				target = j
				break
			}
		}
		if target < 0 {
			store.language_servers[i].state.downstream_log_streams << DownstreamStreams{ peer_id: new_peer_id, kinds: moved }
		} else {
			for kind in moved {
				if kind !in store.language_servers[i].state.downstream_log_streams[target].kinds {
					store.language_servers[i].state.downstream_log_streams[target].kinds << kind
				}
			}
		}
	}
}

pub fn (store &LogStore) synchronize_log_streams(project &WeakEntity, mut host Host) {
	for i in 0 .. store.language_servers.len {
		if store.language_servers[i].key.kind.tag != .remote || store.language_servers[i].key.kind.owner.id != project.id {
			continue
		}
		// Disables sent while disconnected were lost, but the host may have
		// migrated those obsolete subscriptions to our new peer ID.
		for kind in [LogKind.logs, .trace, .rpc] {
			send_toggle_log_message(&store.language_servers[i].key, store.language_servers[i].state.has_log_stream(kind), kind, mut host)
		}
	}
}

pub fn send_toggle_log_message(key &LanguageServerLogKey, enabled bool, kind LogKind, mut host Host) {
	if key.kind.tag != .remote { return }
	typ := kind.to_proto() or { return }
	owner := key.kind.owner.upgrade() or { return }
	connection := host.upstream(&key.kind.owner) or { return }
	_ = owner.id()
	host.send_toggle(&connection, TogglePacket{ project_id: connection.project_id, log_type: typ, server_id: key.server_id, enabled: enabled })
}

pub fn (mut store LogStore) sync_copilot_for_project(project &WeakEntity, server ?Entity, mut host Host) ? {
	mut p := -1
	for i in 0 .. store.projects.len {
		if store.projects[i].project.id == project.id {
			p = i
			break
		}
	}
	if p < 0 { return none }
	kind := LanguageServerKind{ tag: .supplementary, owner: project.clone() }
	mut supplied := []Entity{}
	if value := server { supplied << value }
	current_id := if supplied.len > 0 { ?u64(supplied[0].id()) } else { none }
	mut current_matches := false
	if supplied.len > 0 {
		key := new_key(kind.clone(), supplied[0].id())
		candidate := supplied[0].clone()
		if i := store.state_index(&key) {
			if current := store.language_servers[i].state.server() {
				current_matches = current.same(&candidate)
			}
		}
	}
	if store.projects[p].copilot_server_id == current_id && current_matches { return }
	store.projects[p].copilot_log_subscription = []Entity{}
	previous_id := store.projects[p].copilot_server_id
	store.projects[p].copilot_server_id = none
	if previous_id != current_id {
		if previous := previous_id {
			key := new_key(kind.clone(), previous)
			store.remove_language_server(&key, mut host)
		}
	}
	if supplied.len == 0 { return }
	owner := supplied.pop()
	id := owner.id()
	key := new_key(kind.clone(), id)
	subscription := host.on_copilot_log(&owner, CopilotHandler{ store: store.identity.clone(), key: key })
	store.add_language_server(kind, id, 'copilot', none, owner, mut host) or { return none }
	store.projects[p].copilot_server_id = id
	store.projects[p].copilot_log_subscription = [subscription]
}
