// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_ui/src/agent_connection_store.rs.
module agentconnections

import sync
import sync.arc

pub enum AgentConnectionStatus { disconnected connecting connected }
pub enum ConnectionKind { other acp_v1 acp_v2 }
pub enum AgentKind { native_agent custom }
pub enum EventKind { new_version_available loading_status_changed }

pub struct Agent {
pub:
	kind AgentKind
	id string
}

fn (agent &Agent) key() string { return if agent.kind == .native_agent { 'native' } else { 'custom:${agent.id}' } }

pub struct AgentConnectedState {
pub:
	connection arc.Arc[Connection]
}

pub fn (state &AgentConnectedState) clone() AgentConnectedState { return AgentConnectedState{ connection: state.connection.clone() } }

pub struct EntryEvent {
pub:
	kind EventKind
	value ?string
}

struct MutexOwner implements Drop {
mut:
	ptr &sync.Mutex = sync.new_mutex()
}
fn (mut mutex MutexOwner) drop() { mutex.ptr.destroy(); unsafe { free(mutex.ptr) } }

struct Completion {
mut:
	mutex MutexOwner
	status PollStatus
	connections []arc.Arc[Connection]
	error LoadError
}

pub struct ConnectionReceipt {
	completion arc.Arc[Completion]
}

pub fn (receipt &ConnectionReceipt) clone() ConnectionReceipt { return ConnectionReceipt{ completion: receipt.completion.clone() } }

pub fn (receipt &ConnectionReceipt) poll() ConnectionPoll {
	mut state := unsafe { receipt.completion.get() }
	state.mutex.ptr.lock()
	defer { state.mutex.ptr.unlock() }
	if state.status == .connected { return ConnectionPoll{ status: .connected, connection: state.connections[0].clone() } }
	return ConnectionPoll{ status: state.status, error: state.error.clone() }
}

fn (receipt &ConnectionReceipt) complete(connection arc.Arc[Connection]) {
	mut state := unsafe { receipt.completion.get() }
	state.mutex.ptr.lock()
	defer { state.mutex.ptr.unlock() }
	if state.status != .pending { return }
	state.connections << connection
	state.status = .connected
}

fn (receipt &ConnectionReceipt) fail(error LoadError) {
	mut state := unsafe { receipt.completion.get() }
	state.mutex.ptr.lock()
	defer { state.mutex.ptr.unlock() }
	if state.status != .pending { return }
	state.error = error
	state.status = .failed
}

struct EntryState {
	status arc.Atomic[int]
	receipt ConnectionReceipt
mut:
	mutex MutexOwner
	events []EntryEvent
}

pub struct AgentConnectionEntry {
	state arc.Arc[EntryState]
}

pub fn (entry &AgentConnectionEntry) clone() AgentConnectionEntry { return AgentConnectionEntry{ state: entry.state.clone() } }

pub fn (entry &AgentConnectionEntry) wait_for_connection() ConnectionReceipt { return entry.state.get().receipt.clone() }

pub fn (entry &AgentConnectionEntry) status() AgentConnectionStatus {
	return match entry.state.get().status.load() { 1 { .connecting } 2 { .connected } else { .disconnected } }
}

pub fn (entry &AgentConnectionEntry) take_events() []EntryEvent {
	mut state := unsafe { entry.state.get() }
	state.mutex.ptr.lock()
	defer { state.mutex.ptr.unlock() }
	mut result := []EntryEvent{}
	for state.events.len > 0 { result << state.events.pop_left() }
	return result
}

fn (entry &AgentConnectionEntry) emit(event EntryEvent) {
	mut state := unsafe { entry.state.get() }
	state.mutex.ptr.lock()
	state.events << event
	state.mutex.ptr.unlock()
}

pub struct ActiveAcpConnection {
pub:
	agent_id string
	connection arc.Arc[Connection]
}

pub fn (connection &ActiveAcpConnection) clone() ActiveAcpConnection { return ActiveAcpConnection{ agent_id: connection.agent_id.clone(), connection: connection.connection.clone() } }

pub fn (active &ActiveAcpConnection) subscribe_debug_messages() ?DebugSubscription {
	connection := active.connection.get()
	if connection.kind == .acp_v1 || connection.kind == .acp_v2 { return connection.subscribe_debug(connection.id) }
	return none
}

struct ShutdownSender implements Drop {
	flag arc.Atomic[bool]
mut:
	closed bool
}

fn (mut sender ShutdownSender) drop() {
	if sender.closed { return }
	sender.closed = true
	sender.flag.store(true)
	unsafe { sender.flag.drop() }
}

struct OwnedConnections implements Drop {
mut:
	connections []arc.Weak[Connection]
}

fn (mut owner OwnedConnections) shutdown() {
	// Cache replacement must not hide a connection retained by an older view or receipt.
	for owner.connections.len > 0 {
		weak := owner.connections.pop_left()
		if connection := weak.upgrade() { connection.get().shutdown(connection.get().id) }
	}
}

fn (mut owner OwnedConnections) drop() {
	owner.shutdown()
	unsafe { owner.connections.free() }
}

struct PendingConnection {
	key string
	entry arc.Weak[EntryState]
	receipt ConnectionReceipt
	server arc.Arc[Server]
	project arc.Arc[Project]
	stop arc.Atomic[bool]
	lease NativeLease
mut:
	completed bool
	versions_closed bool
	statuses_closed bool
}

pub struct AgentConnectionStore {
	project_owner arc.Arc[Project]
mut:
	shutdown ShutdownSender
	owned_connections OwnedConnections
	entries map[string]AgentConnectionEntry
	subscriptions []NativeLease
	jobs []PendingConnection
pub mut:
	notifications u64
}

pub fn new(project arc.Arc[Project], subscriptions []NativeLease) AgentConnectionStore {
	return AgentConnectionStore{
		project_owner: project
		shutdown: ShutdownSender{ flag: arc.new_atomic(false) }
		subscriptions: subscriptions
	}
}

pub fn (mut store AgentConnectionStore) shutdown_connections() {
	store.shutdown.drop()
	store.owned_connections.shutdown()
}

// A retained Entity-style owner avoids returning a view after its store dies.
pub fn (store &AgentConnectionStore) project() arc.Arc[Project] { return store.project_owner.clone() }

pub fn (store &AgentConnectionStore) entry(key &Agent) ?AgentConnectionEntry {
	lookup := key.key()
	if lookup !in store.entries { return none }
	return store.entries[lookup].clone()
}

pub fn (store &AgentConnectionStore) connection_status(key &Agent) AgentConnectionStatus {
	entry := store.entry(key) or { return .disconnected }
	return entry.status()
}

pub fn (store &AgentConnectionStore) agent_version(key &Agent) ?string {
	entry := store.entry(key) or { return none }
	if entry.status() != .connected { return none }
	result := entry.wait_for_connection().poll()
	connection := result.connection or { return none }
	return connection.get().agent_version(connection.get().id)
}

pub fn (store &AgentConnectionStore) active_acp_connections() []ActiveAcpConnection {
	mut active := []ActiveAcpConnection{}
	for key, _ in store.entries {
		entry := store.entries[key].clone()
		if entry.status() != .connected { continue }
		result := entry.wait_for_connection().poll()
		connection := result.connection or { continue }
		if connection.get().kind == .acp_v1 || connection.get().kind == .acp_v2 {
			agent_id := connection.get().agent_id.clone()
			active << ActiveAcpConnection{ agent_id: agent_id, connection: connection }
		}
	}
	return active
}

pub fn (mut store AgentConnectionStore) restart_connection(key Agent, server arc.Arc[Server], mut host ConnectionHost) AgentConnectionEntry {
	lookup := key.key()
	if lookup in store.entries && store.entries[lookup].status() == .connecting { return store.entries[lookup].clone() }
	store.entries.delete(lookup)
	return store.request_connection(key, server, mut host)
}

pub fn (mut store AgentConnectionStore) request_connection(key Agent, server arc.Arc[Server], mut host ConnectionHost) AgentConnectionEntry {
	lookup := key.key()
	if lookup in store.entries { return store.entries[lookup].clone() }
	receipt := ConnectionReceipt{ completion: arc.new(Completion{}) }
	entry := AgentConnectionEntry{ state: arc.new(EntryState{ status: arc.new_atomic(1), receipt: receipt.clone() }) }
	job := store.start_connection(&lookup, &entry, server, receipt, mut host)
	store.entries[lookup] = entry.clone()
	store.jobs << job
	store.notifications++
	return entry
}

pub fn (mut store AgentConnectionStore) handle_agent_servers_updated(external_agents &[]string) {
	mut remove := []string{}
	for key, _ in store.entries {
		if key.starts_with('custom:') && key[7..] !in *external_agents { remove << key.clone() }
	}
	for key in remove { store.entries.delete(key) }
	store.notifications++
}

fn (store &AgentConnectionStore) start_connection(key &string, entry &AgentConnectionEntry, server arc.Arc[Server], receipt ConnectionReceipt, mut host ConnectionHost) PendingConnection {
	if store.shutdown.closed {
		receipt.fail(LoadError{ message: 'Agent connection owner was released' })
		return PendingConnection{ key: key.clone(), entry: entry.state.downgrade(), receipt: receipt, server: server, project: store.project_owner.clone(), stop: arc.new_atomic(true), lease: NativeLease{ id: 0, release: release_nothing }, completed: true, versions_closed: true, statuses_closed: true }
	}
	lease := host.start(server.get().id, store.project_owner.get().id) or {
		receipt.fail(LoadError{ message: err.msg() })
		return PendingConnection{ key: key.clone(), entry: entry.state.downgrade(), receipt: receipt, server: server, project: store.project_owner.clone(), stop: store.shutdown.flag.clone(), lease: NativeLease{ id: 0, release: release_nothing }, completed: true, versions_closed: true, statuses_closed: true }
	}
	return PendingConnection{ key: key.clone(), entry: entry.state.downgrade(), receipt: receipt, server: server, project: store.project_owner.clone(), stop: store.shutdown.flag.clone(), lease: lease }
}

fn (store &AgentConnectionStore) current_entry(job &PendingConnection) ?AgentConnectionEntry {
	if job.key !in store.entries { return none }
	owner := job.entry.upgrade() or { return none }
	entry := store.entries[job.key].clone()
    if !arc.ptr_eq(&owner, &entry.state) { return none }
    return entry
}

// Polls the source's three detached workers: connection, version updates and
// loading-status updates. The executor owns scheduling; this method never waits.
pub fn (mut store AgentConnectionStore) poll(mut host ConnectionHost) {
	count := store.jobs.len
	for _ in 0 .. count {
		mut job := store.jobs.pop_left()
		if !job.completed {
			if job.stop.load() {
				job.receipt.fail(LoadError{ message: 'Agent connection owner was released' })
				job.completed = true
			} else {
				result := host.poll_connection(job.lease.id)
				match result.status {
					.pending {}
					.connected {
						if connection := result.connection {
							if store.shutdown.closed {
								connection.get().shutdown(connection.get().id)
								job.receipt.fail(LoadError{ message: 'Agent connection owner was released' })
							} else {
								live_count := store.owned_connections.connections.len
								for _ in 0 .. live_count {
									weak := store.owned_connections.connections.pop_left()
									if retained := weak.upgrade() { _ = retained.get().id; store.owned_connections.connections << weak }
								}
								store.owned_connections.connections << connection.downgrade()
								job.receipt.complete(connection)
							}
						} else { job.receipt.fail(LoadError{ message: 'Agent server returned no connection' }) }
						job.completed = true
					}
					.failed { job.receipt.fail(result.error); job.completed = true }
				}
			}
			if job.completed {
				if entry := store.current_entry(&job) {
					result := job.receipt.poll()
					if entry.status() == .connecting {
						entry.state.get().status.store(if result.status == .connected { 2 } else { 0 })
						store.notifications++
					}
					if result.status == .failed { store.entries.delete(job.key) }
					store.notifications++
				}
			}
		}
		if job.completed && job.lease.id == 0 {
			if entry := store.current_entry(&job) {
				entry.state.get().status.store(0)
				store.entries.delete(job.key)
				store.notifications++
			}
		}
		if !job.versions_closed {
			batch := host.poll_versions(job.lease.id)
			job.versions_closed = batch.closed
			for i in 0 .. batch.values.len {
				if version := batch.values[i].value {
					if entry := store.current_entry(&job) {
						entry.emit(EntryEvent{ kind: .new_version_available, value: version.clone() })
						store.entries.delete(job.key)
						store.notifications++
					}
					job.versions_closed = true
					break
				}
			}
		}
		if !job.statuses_closed {
			batch := host.poll_loading_status(job.lease.id)
			job.statuses_closed = batch.closed
			for i in 0 .. batch.values.len {
				if entry := store.current_entry(&job) {
					entry.emit(EntryEvent{ kind: .loading_status_changed, value: batch.values[i].value })
					store.notifications++
				}
			}
		}
		if !job.completed || !job.versions_closed || !job.statuses_closed { store.jobs << job }
	}
}
