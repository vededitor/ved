// SPDX-License-Identifier: GPL-3.0-or-later
// crates/db/src/kvp.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module dbkvp

import modules.storage.appdatabase
import modules.storage.sqlezstatement as sql
import sync.arc

const base_schema = 'CREATE TABLE IF NOT EXISTS kv_store(
	key TEXT PRIMARY KEY,
	value TEXT NOT NULL
) STRICT;'

const scoped_schema = 'CREATE TABLE IF NOT EXISTS scoped_kv_store(
	namespace TEXT NOT NULL,
	key TEXT NOT NULL,
	value TEXT NOT NULL,
	PRIMARY KEY(namespace, key)
) STRICT;'

pub fn domain() appdatabase.DomainMigration {
	return appdatabase.DomainMigration{name: 'KeyValueStore', migrations: [base_schema, scoped_schema]}
}

pub fn global_domain() appdatabase.DomainMigration {
	return appdatabase.DomainMigration{name: 'GlobalKeyValueStore', migrations: [base_schema]}
}

pub struct KeyValueStore implements Owned {
	connection arc.Arc[appdatabase.NativeConnection]
}

pub fn from_app_db(db &appdatabase.AppDatabase) KeyValueStore {
	return KeyValueStore{connection: db.connection.clone()}
}

pub fn (store &KeyValueStore) clone() KeyValueStore {
	return KeyValueStore{connection: store.connection.clone()}
}

// An absent row differs from an existing row with an empty string.
pub struct StoredValue {
pub:
	value ?string
}

fn execute(db &appdatabase.NativeConnection, query string, params []string) !StoredValue {
	if db.sqlite == none { return error('SQLite connection is not installed') }
	mut statement := sql.prepare(db.sqlite, &query)!
	for i, param in params { statement.bind_text(i + 1, &param)! }
	if statement.step()! == .done { return StoredValue{} }
	return StoredValue{value: sql.into_column(statement.column_text(0)!)}
}

const read_sql = 'SELECT value FROM kv_store WHERE key = (?)'
const write_sql = 'INSERT OR REPLACE INTO kv_store(key, value) VALUES ((?), (?))'
const delete_sql = 'DELETE FROM kv_store WHERE key = (?)'

pub fn (store &KeyValueStore) read_kvp(key string) !StoredValue {
	return execute(store.connection.get(), read_sql, [key])
}

pub fn (store &KeyValueStore) write_kvp(key string, value string) ! {
	$if debug { eprintln('Writing key-value pair for key ${key}') }
	store.write_kvp_inner(key, value)!
}

fn (store &KeyValueStore) write_kvp_inner(key string, value string) ! {
	execute(store.connection.get(), write_sql, [key, value])!
}

pub fn (store &KeyValueStore) delete_kvp(key string) ! {
	execute(store.connection.get(), delete_sql, [key])!
}

pub struct ScopedKeyValueStore['a] {
	store     &'a KeyValueStore
	namespace &'a string
}

pub fn (store &'a KeyValueStore) scoped['a](namespace &'a string) ScopedKeyValueStore['a] {
	return ScopedKeyValueStore['a]{store: store, namespace: namespace}
}

pub fn (scope &ScopedKeyValueStore['a]) read['a](key string) !StoredValue {
	return execute(scope.store.connection.get(),
		'SELECT value FROM scoped_kv_store WHERE namespace = (?) AND key = (?)',
		[scope.namespace.clone(), key]) or { return error('Failed to read from scoped_kv_store: ${err}') }
}

pub fn (scope &ScopedKeyValueStore['a]) write['a](key string, value string) ! {
	execute(scope.store.connection.get(),
		'INSERT OR REPLACE INTO scoped_kv_store(namespace, key, value) VALUES ((?), (?), (?))',
		[scope.namespace.clone(), key, value]) or { return error('Failed to write to scoped_kv_store: ${err}') }
}

pub fn (scope &ScopedKeyValueStore['a]) delete['a](key string) ! {
	execute(scope.store.connection.get(),
		'DELETE FROM scoped_kv_store WHERE namespace = (?) AND key = (?)',
		[scope.namespace.clone(), key]) or { return error('Failed to delete from scoped_kv_store: ${err}') }
}

pub fn (scope &ScopedKeyValueStore['a]) delete_all['a]() ! {
	execute(scope.store.connection.get(), 'DELETE FROM scoped_kv_store WHERE namespace = (?)',
		[scope.namespace.clone()]) or { return error('Failed to delete_all from scoped_kv_store: ${err}') }
}

pub struct Dismissable {
pub:
	key string
}

pub fn (item &Dismissable) dismissed(cx &appdatabase.Ui2Context, mut host appdatabase.BackgroundHost) bool {
	store := KeyValueStore{connection: appdatabase.global(cx)}
	result := store.read_kvp(item.key.clone()) or {
		message := err.msg()
		host.log_error(&message)
		return false
	}
	return result.value != none
}

struct DismissalWrite implements Owned {
	store KeyValueStore
	key   string
	value bool
}

fn (write &DismissalWrite) execute() ! {
	if write.value {
		write.store.write_kvp(write.key.clone(), '1')!
	} else {
		write.store.delete_kvp(write.key.clone())!
	}
}

pub fn (item &Dismissable) set_dismissed(value bool, cx &appdatabase.Ui2Context, mut host appdatabase.BackgroundHost) {
	appdatabase.queue_write(DismissalWrite{
		store: KeyValueStore{connection: appdatabase.global(cx)}
		key: item.key.clone()
		value: value
	}, mut host)
}

pub struct GlobalKeyValueStore implements Owned {
	connection arc.Arc[appdatabase.NativeConnection]
}

pub fn (store &'a GlobalKeyValueStore) deref['a]() &'a appdatabase.NativeConnection {
	return store.connection.get()
}

pub fn (store &GlobalKeyValueStore) read_kvp(key string) !StoredValue {
	return execute(store.deref(), read_sql, [key])
}

pub fn (store &GlobalKeyValueStore) write_kvp(key string, value string) ! {
	$if debug { eprintln('Writing global key-value pair for key ${key}') }
	store.write_kvp_inner(key, value)!
}

fn (store &GlobalKeyValueStore) write_kvp_inner(key string, value string) ! {
	execute(store.deref(), write_sql, [key, value])!
}

pub fn (store &GlobalKeyValueStore) delete_kvp(key string) ! {
	execute(store.deref(), delete_sql, [key])!
}
