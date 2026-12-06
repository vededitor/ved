// vtest vflags: -ownership
module agentconnections

import sync.arc

fn no_release(_ u64) {}
fn no_version(_ u64) ?string { return 'v1' }
fn debug(id u64) ?DebugSubscription { return DebugSubscription{ history: ['message'], receiver: NativeLease{ id: id, release: no_release } } }
fn project_owner() arc.Arc[Project] { return arc.new(Project{ id: 1, lease: NativeLease{ id: 1, release: no_release } }) }
fn server_owner() arc.Arc[Server] { return arc.new(Server{ id: 2, lease: NativeLease{ id: 2, release: no_release } }) }
fn connection_owner(id u64, kind ConnectionKind, shutdown &arc.Atomic[u64]) arc.Arc[Connection] {
	counter := shutdown.clone()
	return arc.new(Connection{ id: id, kind: kind, agent_id: 'agent-${id}', lease: NativeLease{ id: id, release: no_release }, shutdown: fn [counter] (id u64) { counter.add(id) }, agent_version: no_version, subscribe_debug: debug })
}

struct Host {
mut:
	next_id u64
	starts int
	outcomes []ConnectionPoll
	version ?string
	loading ?string
	send_loading bool
	fail_start bool
}
fn (mut host Host) start(server u64, project u64) !NativeLease {
	host.starts++
	if host.fail_start { return error('failed to start') }
	host.next_id++
	return NativeLease{ id: host.next_id, release: no_release }
}
fn (mut host Host) poll_connection(task u64) ConnectionPoll {
	if host.outcomes.len == 0 { return ConnectionPoll{} }
	return host.outcomes.pop_left()
}
fn (mut host Host) poll_versions(task u64) WatchBatch {
	if version := host.version { host.version = none; return WatchBatch{ values: [OptionalText{ value: version.clone() }] } }
	return WatchBatch{}
}
fn (mut host Host) poll_loading_status(task u64) WatchBatch {
	if host.send_loading { host.send_loading = false; return WatchBatch{ values: [OptionalText{ value: host.loading }] } }
	return WatchBatch{}
}

fn test_connection_dedup_restart_and_retained_receipt() {
	mut store := new(project_owner(), []NativeLease{})
	mut host := Host{}
	key := Agent{ kind: .custom, id: 'a' }
	first := store.request_connection(Agent{ kind: .custom, id: 'a' }, server_owner(), mut host)
	duplicate := store.request_connection(Agent{ kind: .custom, id: 'a' }, server_owner(), mut host)
	restarted := store.restart_connection(Agent{ kind: .custom, id: 'a' }, server_owner(), mut host)
	assert arc.ptr_eq(&first.state, &duplicate.state) && arc.ptr_eq(&first.state, &restarted.state)
	assert host.starts == 1 && store.connection_status(&key) == .connecting
	shutdown := arc.new_atomic(u64(0))
	host.outcomes << ConnectionPoll{ status: .connected, connection: connection_owner(1, .acp_v2, &shutdown) }
	store.poll(mut host)
	assert first.status() == .connected && store.connection_status(&key) == .connected
	receipt := first.wait_for_connection()
	assert receipt.poll().status == .connected
	version := store.agent_version(&key) or { panic('version') }
	assert version == 'v1'
	active := store.active_acp_connections()
	assert active.len == 1 && active[0].agent_id == 'agent-1'
	subscription := active[0].subscribe_debug_messages() or { panic('debug subscription') }
	assert subscription.history == ['message']
	second := store.restart_connection(Agent{ kind: .custom, id: 'a' }, server_owner(), mut host)
	assert !arc.ptr_eq(&first.state, &second.state) && host.starts == 2
	assert receipt.poll().status == .connected
}

fn test_replaced_connections_are_shutdown_even_if_retained_by_old_views() {
	shutdown := arc.new_atomic(u64(0))
	mut store := new(project_owner(), []NativeLease{})
	mut host := Host{}
	first := store.request_connection(Agent{}, server_owner(), mut host)
	host.outcomes << ConnectionPoll{ status: .connected, connection: connection_owner(1, .acp_v1, &shutdown) }
	store.poll(mut host)
	second := store.restart_connection(Agent{}, server_owner(), mut host)
	host.outcomes << ConnectionPoll{ status: .connected, connection: connection_owner(2, .acp_v2, &shutdown) }
	store.poll(mut host)
	store.shutdown_connections()
	assert shutdown.load() == 3
	assert first.wait_for_connection().poll().status == .connected
	assert second.wait_for_connection().poll().status == .connected
	store.shutdown_connections()
	assert shutdown.load() == 3
}

fn test_failure_removes_cache_but_resolves_shared_receipt() {
	mut store := new(project_owner(), []NativeLease{})
	mut host := Host{}
	key := Agent{ kind: .custom, id: 'failure' }
	entry := store.request_connection(Agent{ kind: .custom, id: 'failure' }, server_owner(), mut host)
	receipt := entry.wait_for_connection()
	host.outcomes << ConnectionPoll{ status: .failed, error: LoadError{ kind: 'authentication', message: 'needs credentials' } }
	store.poll(mut host)
	assert store.entry(&key) == none
	assert entry.status() == .disconnected
	result := receipt.poll()
	assert result.status == .failed && result.error.kind == 'authentication'
	assert result.error.message == 'needs credentials'
}

fn test_loading_version_events_and_stale_completion_identity() {
	shutdown := arc.new_atomic(u64(0))
	mut store := new(project_owner(), []NativeLease{})
	mut host := Host{}
	entry := store.request_connection(Agent{ kind: .custom, id: 'a' }, server_owner(), mut host)
	host.loading = 'starting'
	host.send_loading = true
	store.poll(mut host)
	first_events := entry.take_events()
	assert first_events.len == 1 && first_events[0].kind == .loading_status_changed
	host.version = 'new-version'
	store.poll(mut host)
	version_events := entry.take_events()
	assert version_events.len == 1 && version_events[0].kind == .new_version_available
	replacement := store.request_connection(Agent{ kind: .custom, id: 'a' }, server_owner(), mut host)
	host.outcomes << ConnectionPoll{ status: .connected, connection: connection_owner(1, .other, &shutdown) }
	store.poll(mut host)
	assert entry.status() == .connecting
	assert entry.wait_for_connection().poll().status == .connected
	assert replacement.status() == .connecting
}

fn test_removed_agents_and_shutdown_during_connect() {
	mut store := new(project_owner(), []NativeLease{})
	mut host := Host{}
	native := store.request_connection(Agent{}, server_owner(), mut host)
	custom := store.request_connection(Agent{ kind: .custom, id: 'removed' }, server_owner(), mut host)
	empty := []string{}
	store.handle_agent_servers_updated(&empty)
	native_key := Agent{}
	custom_key := Agent{ kind: .custom, id: 'removed' }
	assert store.entry(&native_key) != none && store.entry(&custom_key) == none
	store.shutdown_connections()
	store.poll(mut host)
	assert native.wait_for_connection().poll().error.message == 'Agent connection owner was released'
	assert custom.wait_for_connection().poll().error.message == 'Agent connection owner was released'
	late := store.request_connection(Agent{ kind: .custom, id: 'late' }, server_owner(), mut host)
	assert late.wait_for_connection().poll().status == .failed
	assert host.starts == 2
}

fn scoped_store(counter &arc.Atomic[u64]) {
	mut store := new(project_owner(), []NativeLease{})
	mut host := Host{}
	entry := store.request_connection(Agent{}, server_owner(), mut host)
	host.outcomes << ConnectionPoll{ status: .connected, connection: connection_owner(7, .acp_v1, counter) }
	store.poll(mut host)
	assert entry.status() == .connected
}

fn test_store_scope_drop_shuts_down_native_connections() {
	shutdown := arc.new_atomic(u64(0))
	scoped_store(&shutdown)
	assert shutdown.load() == 7
}
