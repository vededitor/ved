// SPDX-License-Identifier: GPL-3.0-or-later
// crates/db/src/db.rs, pinned Zed revision 1ee5d079e0c70319134f3579db345be210b808bb.
module appdatabase

import os
import modules.storage.sqlezstatement
import sync.arc

pub const connection_initialize_query = 'PRAGMA foreign_keys=TRUE;'
pub const db_initialize_query = 'PRAGMA journal_mode=WAL; PRAGMA busy_timeout=500; PRAGMA case_sensitive_like=TRUE; PRAGMA synchronous=NORMAL;'
pub const fallback_db_name = 'FALLBACK_MEMORY_DB'
pub const db_file_name = 'db.sqlite'

fn disallow_change(_ uint, _ &string, _ &string) bool { return false }

// A migration registered via `static_connection!` and collected at link time.
pub struct DomainMigration implements IClone {
pub:
	name string
	migrations []string
	dependencies []string
	should_allow_migration_change fn (uint, &string, &string) bool = disallow_change
}

pub interface MigrationConnection {
mut:
	migrate(name &string, migrations &[]string, allow fn (uint, &string, &string) bool) !
}

// Source-local dependency ordering is retained; absent dependency registrations
// are ignored. The source assumes registrations have no dependency cycles.
pub fn topological_sort(registrations &[]DomainMigration) []int {
	mut sorted := []int{}
	mut visited := map[string]bool{}
	for reg in registrations { visit(&reg.name, registrations, mut sorted, mut visited) }
	return sorted
}

fn visit(name &string, registrations &[]DomainMigration, mut sorted []int, mut visited map[string]bool) {
	if *name in visited { return }
	for index, reg in registrations {
		if reg.name != *name { continue }
		for dependency in reg.dependencies { visit(&dependency, registrations, mut sorted, mut visited) }
		visited[reg.name] = true
		sorted << index
		return
	}
}

// Migrator that runs all inventory-registered domain migrations.
pub fn migrate(registrations &[]DomainMigration, mut connection MigrationConnection) ! {
	for index in topological_sort(registrations) {
		reg := registrations[index].clone()
		connection.migrate(&reg.name, &reg.migrations, reg.should_allow_migration_change)!
	}
}

// A native ThreadSafeConnection handle is dropped exactly once, when the last
// Arc clone of the application/domain connection is released.
pub struct NativeConnection implements Drop {
pub:
	id u64
	@[required]
	release fn (u64)
pub mut:
	// Local SQLite hosts can expose the prepared statement API to domains.
	sqlite ?sqlezstatement.Connection
}
pub fn (mut connection NativeConnection) drop() {
	connection.sqlite = none
	connection.release(connection.id)
}

// The shared database connection backing all domain-specific DB wrappers.
// Set as an owned UI2 global per-App. Accessors retain a connection Arc because
// the compiler currently does not reject references escaping borrowed aggregates.
pub struct AppDatabase {
pub:
	connection arc.Arc[NativeConnection]
}
pub fn (db &AppDatabase) clone() AppDatabase { return AppDatabase{connection: db.connection.clone()} }

pub struct Ui2Context {
pub:
	@[required]
	database AppDatabase
	initialized bool = true
}

// Returns the per-App connection if set. Production matches Rust's panic when
// the application has not initialized its database.
pub fn global(context &Ui2Context) arc.Arc[NativeConnection] {
	if !context.initialized { panic('database not initialized') }
	return context.database.connection.clone()
}

pub struct DatabaseState {
pub:
	all_file_db_failed arc.Atomic[bool]
}
pub fn new_database_state() DatabaseState { return DatabaseState{all_file_db_failed: arc.new_atomic(false)} }

// A type that can be used as a database scope for path construction.
pub interface DbScope { scope_name() string }
pub struct ChannelScope {
pub:
	dev_name string
}
pub fn (scope &ChannelScope) scope_name() string { return scope.dev_name.clone() }
// A database scope shared across all release channels.
pub struct GlobalDbScope {}
pub fn (_ GlobalDbScope) scope_name() string { return 'global' }

// Returns the path to the `AppDatabase` SQLite file for the given scope
// under `db_dir`.
pub fn db_path(directory &string, scope &DbScope) string {
	return os.join_path(*directory, '0-${scope.scope_name()}', db_file_name)
}

pub struct ConnectionConfig {
pub:
	name string
	file_backed bool
	db_initialization_query string = db_initialize_query
	connection_initialization_query string = connection_initialize_query
}

// Native Sqlez/Fs methods are dependencies; the fallback control flow and all
// migration ordering live in this module. build must run the supplied ordered
// migrations and must not return before initialization/migrations complete.
pub enum LogLevel { error trace warn }

pub interface DatabaseHost {
mut:
	create_dir_all(path &string) !
	build(config &ConnectionConfig, registrations &[]DomainMigration, order &[]int) !NativeConnection
	log(level LogLevel, message &string)
}

// Opens the production database and runs all inventory-registered
// migrations in dependency order.
pub fn new_database(directory &string, scope &DbScope, stateless bool, registrations &[]DomainMigration, state &DatabaseState, mut host DatabaseHost) AppDatabase {
	return AppDatabase{connection: open_db(directory, scope, stateless, registrations, state, mut host)}
}

// Open or create a database at the given directory path.
// This will retry a couple times if there are failures. If opening fails once, the db directory
// is moved to a backup folder and a new one is created. If that fails, a shared in memory db is created.
// In either case, static variables are set so that the user can be notified.
// The pinned implementation below makes one file-build attempt; its older
// retry/backup comment above is preserved without inventing extra behavior.
pub fn open_db(directory &string, scope &DbScope, stateless bool, registrations &[]DomainMigration, state &DatabaseState, mut host DatabaseHost) arc.Arc[NativeConnection] {
	if stateless { return open_fallback_db(registrations, mut host) }
	path := db_path(directory, scope)
	parent := os.dir(path)
	mut directory_ready := true
	host.create_dir_all(&parent) or {
		message := 'Could not create db directory: ${err.msg()}'
		host.log(.error, &message)
		directory_ready = false
	}
	if directory_ready {
		if connection := open_main_db(&path, registrations, mut host) { return connection }
	}
	// Set another static ref so that we can escalate the notification
	state.all_file_db_failed.store(true)
	// If still failed, create an in memory db with a known name
	return open_fallback_db(registrations, mut host)
}

pub fn open_main_db(path &string, registrations &[]DomainMigration, mut host DatabaseHost) ?arc.Arc[NativeConnection] {
	message := 'Opening database ${*path}'
	host.log(.trace, &message)
	config := ConnectionConfig{name: path.clone(), file_backed: true}
	order := topological_sort(registrations)
	connection := host.build(&config, registrations, &order) or {
		failure := err.msg()
		host.log(.error, &failure)
		return none
	}
	return arc.new(connection)
}

pub fn open_fallback_db(registrations &[]DomainMigration, mut host DatabaseHost) arc.Arc[NativeConnection] {
	message := 'Opening fallback in-memory database'
	host.log(.warn, &message)
	config := ConnectionConfig{name: fallback_db_name, file_backed: false}
	order := topological_sort(registrations)
	connection := host.build(&config, registrations, &order) or {
		panic('Fallback in memory database failed. Likely initialization queries or migrations have fundamental errors: ${err.msg()}')
	}
	return arc.new(connection)
}

// Implements a basic DB wrapper for a given domain. Static inventory registration
// becomes an explicit list of DomainMigration values passed to the application.
pub struct DomainConnection {
	connection arc.Arc[NativeConnection]
}
pub fn (wrapper &'a DomainConnection) deref['a]() &'a NativeConnection { return wrapper.connection.get() }
pub fn (wrapper &DomainConnection) clone() DomainConnection { return DomainConnection{connection: wrapper.connection.clone()} }
pub fn domain_global(context &Ui2Context) DomainConnection {
	if !context.initialized { panic('database not initialized') }
	return DomainConnection{connection: context.database.connection.clone()}
}

// A queued operation can own connection leases and release them even when the
// task is discarded before execution.
pub interface WriteOperation {
	execute() !
}

struct CallbackWrite {
	@[required]
	callback fn () !
}

fn (write &CallbackWrite) execute() ! {
	write.callback()!
}

pub struct WriteTask implements Owned {
	@[required]
	action WriteOperation
}
pub interface BackgroundHost {
mut:
	detach(task WriteTask)
	log_error(message &string)
}
pub fn write_and_log(action fn () !, mut host BackgroundHost) {
	queue_write(CallbackWrite{callback: action}, mut host)
}

pub fn queue_write(action WriteOperation, mut host BackgroundHost) {
	host.detach(WriteTask{action: action})
}
pub fn (task WriteTask) run(mut host BackgroundHost) {
	defer { drop_owned(task) }
	task.action.execute() or {
		message := err.msg()
		host.log_error(&message)
	}
}

pub struct MissingDatabaseHost {}
pub fn (mut _ MissingDatabaseHost) create_dir_all(_ &string) ! { return error('filesystem directory creation is not connected') }
pub fn (mut _ MissingDatabaseHost) build(_ &ConnectionConfig, _ &[]DomainMigration, _ &[]int) !NativeConnection { return error('native Sqlez database builder is not connected') }
pub fn (mut _ MissingDatabaseHost) log(_ LogLevel, _ &string) {}
