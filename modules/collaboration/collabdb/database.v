// SPDX-License-Identifier: GPL-3.0-or-later
module collabdb

import sync.arc

pub struct ConnectOptions implements IClone {
pub:
	url             string
	max_connections u32
}

// These three resources own native allocations supplied by the database adapter.
// Cloning a handle keeps the SAME allocation alive; it does not clone a pool,
// transaction, or mutex. The adapter's release performs native RAII rollback
// when an uncommitted transaction is abandoned.
pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }

pub struct ResourceHandle implements Drop {
	owner arc.Arc[NativeResource] @[required]
}

pub fn resource_handle(id u64, release fn (u64)) ResourceHandle {
	return ResourceHandle{arc.new(NativeResource{id, release})}
}

pub fn (handle &ResourceHandle) clone() ResourceHandle {
	return ResourceHandle{handle.owner.clone()}
}

pub fn (handle &ResourceHandle) id() u64 { return handle.owner.get().id }

@[markused]
pub fn (mut handle ResourceHandle) drop() { handle.owner.drop() }

pub struct TransactionHandle implements Drop {
	owner arc.Arc[NativeResource] @[required]
}

pub fn transaction_handle(id u64, release fn (u64)) TransactionHandle {
	return TransactionHandle{arc.new(NativeResource{id, release})}
}

pub fn (handle &TransactionHandle) clone() TransactionHandle {
	return TransactionHandle{handle.owner.clone()}
}

pub fn (handle &'a TransactionHandle) deref['a]() &'a NativeResource { return handle.owner.get() }

pub fn (handle &TransactionHandle) owners() u64 { return handle.owner.strong_count() }

@[markused]
pub fn (mut handle TransactionHandle) drop() { handle.owner.drop() }

pub enum LockScope {
	room
	project
}

pub struct LockLease implements Drop {
	mutex_handle  ResourceHandle @[required]
	release_lease fn (u64)       @[required]
mut:
	live bool = true
}

pub fn lock_lease(mutex_handle ResourceHandle, release_lease fn (u64)) LockLease {
	return LockLease{mutex_handle, release_lease, true}
}

@[markused]
pub fn (mut lease LockLease) drop() {
	if lease.live {
		lease.release_lease(lease.mutex_handle.id())
		lease.live = false
	}
	lease.mutex_handle.drop()
}

// All methods are awaited boundaries. A native async executor can drive these
// operations; the transaction and mutex_handle ordering below is independent of it.
// Missing SQL/driver functions have this explicit contract, rather than a
// successful empty implementation of a transaction.
pub interface Host {
mut:
	install_default_drivers()
	connect(options &ConnectOptions) !ResourceHandle
	begin_read_committed(pool &ResourceHandle) !TransactionHandle
	commit(transaction &TransactionHandle) !
	rollback(transaction &TransactionHandle) !
	new_lock(scope LockScope, id i64) !ResourceHandle
	acquire(mutex_handle &ResourceHandle) !LockLease
	room_id_for_project(pool &ResourceHandle, project_id i64) !OptionalRoomId
	before_run() !
}

pub struct Database implements Drop {
	configuration ConnectOptions
mut:
	pool     ResourceHandle @[required]
	rooms    map[i64]ResourceHandle
	projects map[i64]ResourceHandle
pub mut:
	notification_kinds_by_id   map[i64]string
	notification_kinds_by_name map[string]i64
}

// Database gives you a handle that lets you access the database.
// It handles pooling internally.
pub fn new_database(options ConnectOptions, mut host Host) !Database {
	host.install_default_drivers()
	pool := host.connect(&options)!
	return Database{ configuration: options, pool: pool }
}

pub fn (db &'a Database) options['a]() &'a ConnectOptions { return &db.configuration }

// The native test executor can inject delay/failure here, before polling the
// transaction body, exactly as the source's run(future) boundary does.
pub fn (db &Database) run(mut host Host) ! { host.before_run()! }

pub struct TransactionOutcome[T] {
pub mut:
	transaction TransactionHandle @[required]
	value       ?T
	failure     ?string
}

fn execute_with_transaction[T](db &Database, body fn (&TransactionHandle) !T, mut host Host) !TransactionOutcome[T] {
	mut transaction := host.begin_read_committed(&db.pool)!
	mut failure := ?string(none)
	value := if result := body(&transaction) {
		?T(result)
	} else {
		failure = err.msg().clone()
		none
	}
	if transaction.owners() != 1 {
		transaction.drop()
		return error("couldn't complete transaction because it's still in use")
	}
	return TransactionOutcome[T]{transaction, value, failure}
}

fn execute_transaction[T](db &Database, body fn (&TransactionHandle) !T, mut host Host) !T {
	db.run(mut host)!
	mut outcome := db.with_transaction[T](body, mut host)!
	defer { outcome.transaction.drop() }
	if failure := outcome.failure {
		host.rollback(&outcome.transaction)!
		return error(failure)
	}
	host.commit(&outcome.transaction)!
	return outcome.value or { return error('transaction returned no value') }
}

fn (mut db Database) lock_for(scope LockScope, id i64, mut host Host) !ResourceHandle {
	if scope == .room {
		if mutex_handle := db.rooms[id] { return mutex_handle.clone() }
		mutex_handle := host.new_lock(scope, id)!
		db.rooms[id] = mutex_handle.clone()
		return mutex_handle
	}
	if mutex_handle := db.projects[id] { return mutex_handle.clone() }
	mutex_handle := host.new_lock(scope, id)!
	db.projects[id] = mutex_handle.clone()
	return mutex_handle
}

// A guard owns the mutex lease independently of the Database. Returning it
// keeps updates serialized until the caller has sent its dependent messages.
pub struct TransactionGuard[T] implements Owned, Drop {
mut:
	values []T
	leases []LockLease
}

pub fn transaction_guard[T](value T, lease LockLease) TransactionGuard[T] {
	return TransactionGuard[T]{ values: [value], leases: [lease] }
}

pub fn (guard &'a TransactionGuard[T]) deref['a, T]() &'a T { return &guard.values[0] }

pub fn (mut guard TransactionGuard[T]) deref_mut[T]() &T { return &guard.values[0] }

// A regular consuming function keeps ownership transfer visible to the checker.
pub fn into_inner[T](value TransactionGuard[T]) T {
	mut guard := value
	result := guard.values.pop()
	drop_owned(guard)
	return result
}

@[markused]
pub fn (mut guard TransactionGuard[T]) drop[T]() {
	drop_owned(guard.values)
	drop_owned(guard.leases)
}

fn execute_room_transaction[T](mut db Database, room_id i64, body fn (&TransactionHandle) !T, mut host Host) !TransactionGuard[T] {
	db.run(mut host)!
	mut mutex_handle := db.lock_for(.room, room_id, mut host)!
	lease := host.acquire(&mutex_handle)!
	mutex_handle.drop()
	mut outcome := db.with_transaction[T](body, mut host)!
	defer { outcome.transaction.drop() }
	if failure := outcome.failure {
		host.rollback(&outcome.transaction)!
		return error(failure)
	}
	host.commit(&outcome.transaction)!
	value := outcome.value or { return error('transaction returned no value') }
	return transaction_guard[T](value, lease)
}

fn execute_project_transaction[T](mut db Database, project_id i64, body fn (&TransactionHandle) !T, mut host Host) !TransactionGuard[T] {
	room := host.room_id_for_project(&db.pool, project_id)!
	room_id := room.value
	db.run(mut host)!
	mut mutex_handle := if id := room_id {
		db.lock_for(.room, id, mut host)!
	} else {
		db.lock_for(.project, project_id, mut host)!
	}
	lease := host.acquire(&mutex_handle)!
	mutex_handle.drop()
	mut outcome := db.with_transaction[T](body, mut host)!
	defer { outcome.transaction.drop() }
	if failure := outcome.failure {
		host.rollback(&outcome.transaction)!
		return error(failure)
	}
	host.commit(&outcome.transaction)!
	value := outcome.value or { return error('transaction returned no value') }
	return transaction_guard[T](value, lease)
}

pub struct RoomValue[T] {
pub:
	room_id i64
	value   T
}

// An optional room is discovered by the transaction itself. Its mutex_handle is
// acquired AFTER the body and BEFORE commit, unlike room_transaction above.
fn execute_optional_room_transaction[T](mut db Database, body fn (&TransactionHandle) !OptionalRoomValue[T], mut host Host) !OptionalTransactionGuard[T] {
	db.run(mut host)!
	mut outcome := db.with_transaction[OptionalRoomValue[T]](body, mut host)!
	defer { outcome.transaction.drop() }
	if failure := outcome.failure {
		host.rollback(&outcome.transaction)!
		return error(failure)
	}
	optional := outcome.value or { return error('transaction returned no result') }
	if result := optional.value {
		mut mutex_handle := db.lock_for(.room, result.room_id, mut host)!
		lease := host.acquire(&mutex_handle)!
		mutex_handle.drop()
		host.commit(&outcome.transaction)!
		return OptionalTransactionGuard[T]{ guards: [transaction_guard[T](result.value, lease)] }
	}
	host.commit(&outcome.transaction)!
	return OptionalTransactionGuard[T]{}
}

pub struct OptionalRoomId {
pub:
	value ?i64
}

pub struct OptionalRoomValue[T] {
pub:
	value ?RoomValue[T]
}

pub struct OptionalTransactionGuard[T] {
mut:
	guards []TransactionGuard[T]
}

pub fn (result &OptionalTransactionGuard[T]) is_some[T]() bool { return result.guards.len > 0 }

pub fn (mut result OptionalTransactionGuard[T]) take[T]() ?TransactionGuard[T] {
	if result.guards.len == 0 { return none }
	return result.guards.pop()
}

pub fn (db &Database) with_transaction[T](body fn (&TransactionHandle) !T, mut host Host) !TransactionOutcome[T] {
	return execute_with_transaction[T](db, body, mut host)
}

pub fn (db &Database) transaction[T](body fn (&TransactionHandle) !T, mut host Host) !T {
	return execute_transaction[T](db, body, mut host)
}

pub fn (mut db Database) room_transaction[T](room_id i64, body fn (&TransactionHandle) !T, mut host Host) !TransactionGuard[T] {
	return execute_room_transaction[T](mut db, room_id, body, mut host)
}

pub fn (mut db Database) project_transaction[T](project_id i64, body fn (&TransactionHandle) !T, mut host Host) !TransactionGuard[T] {
	return execute_project_transaction[T](mut db, project_id, body, mut host)
}

pub fn (mut db Database) optional_room_transaction[T](body fn (&TransactionHandle) !OptionalRoomValue[T], mut host Host) !OptionalTransactionGuard[T] {
	return execute_optional_room_transaction[T](mut db, body, mut host)
}

@[markused]
pub fn (mut db Database) drop() {
	db.pool.drop()
	db.rooms.clear()
	db.projects.clear()
}
