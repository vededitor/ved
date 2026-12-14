// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc

enum PoolEntryKind {
	connecting
	connected
}

struct PoolEntry implements Owned, IClone, Drop {
mut:
	kind        PoolEntryKind
	tasks       []arc.Weak[ConnectCell]
	connections []arc.Weak[ConnectionData]
}

@[markused]
fn (mut value PoolEntry) drop() {
	for i in 0 .. value.tasks.len { value.tasks[i].drop() }
	value.tasks = []arc.Weak[ConnectCell]{}
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []arc.Weak[ConnectionData]{}
}

struct PoolData implements Owned, Drop {
mut:
	host    Host
	entries map[string]PoolEntry
}

@[markused]
fn (mut value PoolData) drop() {
	for key in value.entries.keys() { value.entries[key].drop() }
	value.entries = map[string]PoolEntry{}
	value.host.drop()
}

pub struct ConnectionPool implements Owned, IClone, Drop {
	owner arc.Arc[PoolData]
}

pub fn connection_pool(host Host) ConnectionPool {
	return ConnectionPool{ owner: arc.new(PoolData{ host: host }) }
}

pub fn (value &ConnectionPool) clone() ConnectionPool {
	return ConnectionPool{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value ConnectionPool) drop() { value.owner.drop() }

struct ConnectCell implements Owned, Drop {
mut:
	operation []NativeOperation
	result    []Connection
	failure   string
	done      bool
	pool      []arc.Weak[PoolData]
	key       string
}

@[markused]
fn (mut value ConnectCell) drop() {
	for i in 0 .. value.operation.len { value.operation[i].drop() }
	value.operation = []NativeOperation{}
	for i in 0 .. value.result.len { value.result[i].drop() }
	value.result = []Connection{}
	for i in 0 .. value.pool.len { value.pool[i].drop() }
	value.pool = []arc.Weak[PoolData]{}
	value.failure = ''
	value.key = ''
}

pub struct ConnectFuture implements Owned, IClone, Drop {
	owner arc.Arc[ConnectCell]
}

pub fn (value &ConnectFuture) clone() ConnectFuture {
	return ConnectFuture{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value ConnectFuture) drop() { value.owner.drop() }

pub struct ConnectPoll implements Owned, Drop {
pub mut:
	status      PollStatus
	failure     string
	connections []Connection
}

@[markused]
pub fn (mut value ConnectPoll) drop() {
	value.failure = ''
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []Connection{}
}

pub fn (value &ConnectFuture) poll() ConnectPoll {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if !data.done {
		mut result := data.operation[0].poll()
		defer { result.drop() }
		if result.status == .pending { return ConnectPoll{ status: .pending } }
		data.done = true
		if result.reply.failure.len > 0 {
			data.failure = result.reply.failure.clone()
		} else if result.reply.connections.len != 1 {
			data.failure = 'remote transport connect returned no connection'
		} else {
			data.result = [result.reply.connections[0].clone()]
		}
		data.operation[0].drop()
		data.operation = []NativeOperation{}
		if data.pool.len > 0 {
			if owner := data.pool[0].upgrade() {
				mut pool := ConnectionPool{ owner: owner }
				defer { pool.drop() }
				mut inner := unsafe { pool.owner.get() }
				assert data.key in inner.entries && inner.entries[data.key].kind == .connecting
				inner.entries[data.key].drop()
				if data.result.len > 0 {
					inner.entries[data.key] = PoolEntry{ kind: .connected, connections: [data.result[0].owner.downgrade()] }
				} else {
					inner.entries.delete(data.key)
				}
			}
		}
	}
	return ConnectPoll{ status: .ready, failure: data.failure.clone(), connections: data.result.clone() }
}

pub fn (value &ConnectionPool) connect(options RemoteConnectionOptions, known_os ?RemoteOs, delegate Delegate) ConnectFuture {
	mut owned_options := options
	defer { owned_options.drop() }
	mut owned_delegate := delegate
	defer { owned_delegate.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	key := owned_options.pool_key()
	if key in data.entries {
		entry := unsafe { &data.entries[key] }
		if entry.kind == .connecting && entry.tasks.len > 0 {
			if task := entry.tasks[0].upgrade() {
				owned_delegate.set_status('Waiting for existing connection attempt') or { data.host.info(err.msg()) }
				return ConnectFuture{ owner: task }
			}
		} else if entry.connections.len > 0 {
			if owner := entry.connections[0].upgrade() {
				mut existing := Connection{ owner: owner }
				defer { existing.drop() }
				if !existing.has_been_killed() {
					return ConnectFuture{ owner: arc.new(ConnectCell{ done: true, result: [existing.clone()] }) }
				}
			}
		}
		data.entries[key].drop()
		data.entries.delete(key)
	}
	kind := match owned_options.kind {
		.ssh { NativeKind.connect_ssh }
		.wsl { NativeKind.connect_wsl }
		.docker { NativeKind.connect_docker }
	}
	operation := data.host.backend.start(NativeRequest{ kind: kind, options: owned_options.clone(), known_os: if owned_options.kind == .ssh {
		known_os
	} else {
		none
	}, delegates: [owned_delegate.clone()] }) or {
		return ConnectFuture{ owner: arc.new(ConnectCell{ done: true, failure: err.msg() }) }
	}
	future := ConnectFuture{ owner: arc.new(ConnectCell{ operation: [operation], pool: [value.owner.downgrade()], key: key.clone() }) }
	data.entries[key] = PoolEntry{ kind: .connecting, tasks: [future.owner.downgrade()] }
	return future
}

pub fn (value &ConnectionPool) has_active_connection(options &RemoteConnectionOptions) bool {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	key := options.pool_key()
	if key in data.entries && data.entries[key].kind == .connected && data.entries[key].connections.len > 0 {
		if owner := data.entries[key].connections[0].upgrade() {
			mut connection := Connection{ owner: owner }
			defer { connection.drop() }
			return !connection.has_been_killed()
		}
	}
	return false
}

struct ActiveClients implements Owned, Drop {
mut:
	values map[string]arc.Weak[RemoteData]
}

@[markused]
fn (mut value ActiveClients) drop() {
	for key in value.values.keys() { value.values[key].drop() }
	value.values = map[string]arc.Weak[RemoteData]{}
}

pub struct Application implements Owned, IClone, Drop {
	host   Host
	pool   ConnectionPool
	active arc.Arc[ActiveClients]
}

pub fn application(host Host) Application {
	mut value := host
	defer { value.drop() }
	return Application{ host: value.clone(), pool: connection_pool(value.clone()), active: arc.new(ActiveClients{}) }
}

pub fn (value &Application) clone() Application {
	return Application{ host: value.host.clone(), pool: value.pool.clone(), active: value.active.clone() }
}

@[markused]
pub fn (mut value Application) drop() {
	value.host.drop()
	value.pool.drop()
	value.active.drop()
}

pub fn connect(app &Application, options RemoteConnectionOptions, known_os ?RemoteOs, delegate Delegate) ConnectFuture {
	return app.pool.connect(options, known_os, delegate)
}

pub fn has_active_connection(app &Application, options &RemoteConnectionOptions) bool {
	return app.pool.has_active_connection(options)
}

pub fn (value &Application) poll() {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.active.get()
	for key in data.values.keys() {
		if owner := data.values[key].upgrade() {
			mut client := RemoteClient{ owner: owner }
			client.poll()
			client.drop()
		}
	}
	value.host.poll_detached()
}
