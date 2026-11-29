// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

import encoding.utf8

// Every native resource is retained by a real owning bridge token. Numeric
// request IDs are lookup keys only. clone must retain the native object and the
// bridge destructor must release it. This source has no WeakEntity captures.
pub interface NativeLease {
	native_id() u64
	clone() NativeLease
}

// Preparation and execution are separate because source save_workspace treats
// a preparation failure as fatal while logging individual breakpoint/toolchain
// insertion failures and continuing the transaction.
pub interface NativeStatement {
	execute(bindings []SqlValue) !
	select(bindings []SqlValue) ![]SqlRow
}

pub interface NativeConnection {
	clone() NativeConnection
	lease() NativeLease
	prepare(query_text string) !NativeStatement
	debug_log(message string)
}

pub interface NativeKeyValueStore {
	clone() NativeKeyValueStore
	lease() NativeLease
	read(scope ?string, key string) !OptionalValue[string]
	write(scope ?string, key string, value string) !
}

pub struct OptionalValue[T] implements IClone {
pub:
	value ?T
}

pub struct SqlNull {}

pub type SqlValue = SqlNull | []u8 | f64 | i64 | string

pub struct SqlRow implements IClone {
pub:
	values []SqlValue
}

pub struct Connection {
pub:
	native ?NativeConnection
	lease  ?NativeLease
}

pub fn new_connection(native NativeConnection) Connection {
	return Connection{ native: native, lease: native.lease() }
}

pub fn (connection &Connection) clone() Connection {
	if native := connection.native {
		if lease := connection.lease {
			return Connection{ native: native.clone(), lease: lease.clone() }
		}
		return Connection{ native: native.clone() }
	}
	return Connection{}
}

pub fn (connection &Connection) require_native() ! {
	if lease := connection.lease {
		if lease.native_id() == 0 {
			return error('WorkspaceDb has an invalid native connection lease')
		}
	} else {
		return error('WorkspaceDb has no owning native connection lease')
	}
	if connection.native == none { return error('WorkspaceDb SQLite adapter is not installed') }
}

pub fn (connection &Connection) prepare(query_text string) !NativeStatement {
	connection.require_native()!
	if native := connection.native { return native.prepare(query_text)! }
	return error('WorkspaceDb SQLite adapter is not installed')
}

pub fn (connection &Connection) select(query_text string, bindings []SqlValue) ![]SqlRow {
	statement := connection.prepare(query_text)!
	return statement.select(bindings)!
}

pub fn (connection &Connection) select_one(query_text string, bindings []SqlValue) !OptionalValue[SqlRow] {
	rows := connection.select(query_text, bindings)!
	if rows.len == 0 { return OptionalValue[SqlRow]{} }
	return OptionalValue[SqlRow]{ value: rows[0].clone() }
}

pub fn (connection &Connection) execute(query_text string, bindings []SqlValue) ! {
	statement := connection.prepare(query_text)!
	statement.execute(bindings)!
}

pub fn (connection &Connection) debug_log(message string) {
	if native := connection.native { native.debug_log(message) }
}

pub struct KeyValueStore {
pub:
	native ?NativeKeyValueStore
	lease  ?NativeLease
pub mut:
	logs []string
}

pub fn new_key_value_store(native NativeKeyValueStore) KeyValueStore {
	return KeyValueStore{ native: native, lease: native.lease() }
}

pub fn (store &KeyValueStore) clone() KeyValueStore {
	if native := store.native {
		if lease := store.lease {
			return KeyValueStore{ native: native.clone(), lease: lease.clone() }
		}
		return KeyValueStore{ native: native.clone() }
	}
	return KeyValueStore{}
}

pub fn (store &KeyValueStore) read(scope ?string, key string) !OptionalValue[string] {
	if lease := store.lease {
		if lease.native_id() == 0 { return error('KeyValueStore native lease is invalid') }
	} else {
		return error('KeyValueStore native lease is not installed')
	}
	if native := store.native { return native.read(scope, key)! }
	return error('KeyValueStore adapter is not installed')
}

pub fn (store &KeyValueStore) write(scope ?string, key string, value string) ! {
	if lease := store.lease {
		if lease.native_id() == 0 { return error('KeyValueStore native lease is invalid') }
	} else {
		return error('KeyValueStore native lease is not installed')
	}
	if native := store.native {
		native.write(scope, key, value)!
		return
	}
	return error('KeyValueStore adapter is not installed')
}

pub struct WorkspaceDb {
pub:
	connection Connection
pub mut:
	logs []string
	// A native DB executor drains this FIFO. Dropping a returned TaskHandle never
	// drops its queued write; this matches ThreadSafeConnection.write.
	writes        []WriteJob
	write_results map[u64]WriteResult
	next_task_id  u64 = 1
	registration  ?DatabaseRegistration
}

pub struct DatabaseRegistration implements IClone {
pub:
	name                  string
	migrations            []string
	dependencies          []string
	allow_change_callback string
}

// Rust: persistence.rs:557 Domain.NAME and persistence.rs:1146 static_connection!.
pub fn workspace_database_name() string { return 'WorkspaceDb' }

pub fn register_workspace_database(mut db WorkspaceDb) DatabaseRegistration {
	registration := DatabaseRegistration{
		name:                  workspace_database_name()
		migrations:            workspace_database_migrations()
		dependencies:          []string{}
		allow_change_callback: 'workspacepersistence.should_allow_migration_change'
	}
	db.registration = registration.clone()
	return registration
}

// Rust: persistence.rs:1139
pub fn should_allow_migration_change(_index int, old string, new string) bool {
	return old.starts_with('CREATE TABLE ssh_connections') && new.starts_with('CREATE TABLE ssh_connections')
}

pub fn (mut db WorkspaceDb) log(message string) { db.logs << message }

fn sql_int(value i64) SqlValue { return SqlValue(value) }

fn sql_bool(value bool) SqlValue { return SqlValue(i64(if value { 1 } else { 0 })) }

fn sql_text(value &string) SqlValue { return SqlValue(value.clone()) }

fn sql_optional_text(value ?string) SqlValue {
	if text := value { return sql_text(text) }
	return SqlNull{}
}

fn sql_optional_u64(value ?u64) SqlValue {
	if number := value { return sql_int(i64(number)) }
	return SqlNull{}
}

fn sql_optional_i64(value ?i64) SqlValue {
	if number := value { return sql_int(number) }
	return SqlNull{}
}

fn sql_optional_u16(value ?u16) SqlValue {
	if number := value { return sql_int(i64(number)) }
	return SqlNull{}
}

fn sql_optional_bool(value ?bool) SqlValue {
	if number := value { return sql_bool(number) }
	return SqlNull{}
}

pub fn (row &SqlRow) value(index int) !SqlValue {
	if index < 0 || index >= row.values.len {
		return error('SQLite column ${index} is unavailable')
	}
	return row.values[index]
}

pub fn (row &SqlRow) text(index int) !string {
	value := row.value(index)!
	if value is string {
		if !utf8.validate_str(value.clone()) {
			return error('SQLite text column ${index} is not UTF-8')
		}
		return value.clone()
	}
	if value is SqlNull { return '' }
	if value is []u8 {
		text := value.bytestr()
		if !utf8.validate_str(text.clone()) {
			return error('SQLite text column ${index} is not UTF-8')
		}
		return text
	}
	if value is i64 { return value.str() }
	if value is f64 { return value.str() }
	return error('SQLite column ${index} is not text')
}

pub fn (row &SqlRow) path(index int) !string {
	value := row.value(index)!
	if value is []u8 { return value.bytestr() }
	if value is string { return value.clone() }
	if value is SqlNull { return '' }
	return error('SQLite column ${index} is not a native path')
}

pub fn (row &SqlRow) integer(index int) !i64 {
	value := row.value(index)!
	if value is i64 { return value }
	if value is f64 { return i64(value) }
	if value is SqlNull { return 0 }
	if value is string { return value.i64() }
	if value is []u8 { return value.bytestr().i64() }
	return error('SQLite column ${index} is not an integer')
}

pub fn (row &SqlRow) boolean(index int) !bool { return i32(row.integer(index)!) != 0 }

pub fn (row &SqlRow) optional_text(index int) !OptionalValue[string] {
	value := row.value(index)!
	if value is SqlNull { return OptionalValue[string]{} }
	return OptionalValue[string]{ value: row.text(index)! }
}

pub fn (row &SqlRow) optional_integer(index int) !OptionalValue[i64] {
	value := row.value(index)!
	if value is SqlNull { return OptionalValue[i64]{} }
	return OptionalValue[i64]{ value: row.integer(index)! }
}

pub fn (row &SqlRow) optional_u64(index int) !OptionalValue[u64] {
	value := row.optional_integer(index)!.value
	if number := value { return OptionalValue[u64]{ value: u64(number) } }
	return OptionalValue[u64]{}
}

pub fn (row &SqlRow) optional_u16(index int) !OptionalValue[u16] {
	value := row.optional_integer(index)!.value
	if number := value { return OptionalValue[u16]{ value: u16(number) } }
	return OptionalValue[u16]{}
}

pub fn (row &SqlRow) optional_bool(index int) !OptionalValue[bool] {
	value := row.optional_integer(index)!.value
	if number := value { return OptionalValue[bool]{ value: i32(number) != 0 } }
	return OptionalValue[bool]{}
}

pub fn (row &SqlRow) optional_blob(index int) !OptionalValue[[]u8] {
	value := row.value(index)!
	if value is SqlNull { return OptionalValue[[]u8]{} }
	if value is []u8 { return OptionalValue[[]u8]{ value: value.clone() } }
	if value is string { return OptionalValue[[]u8]{ value: value.bytes() } }
	return error('SQLite column ${index} is not a blob')
}

// A source Bind invocation is a local, ordered binding transformation. Native
// preparation/execution consumes this buffer only after the V bindings succeed.
pub struct Statement implements IClone {
pub mut:
	bindings []SqlValue
}

pub fn (mut statement Statement) bind(value SqlValue, start_index int) !int {
	if start_index <= 0 { return error('SQLite bindings are one based') }
	for statement.bindings.len < start_index { statement.bindings << SqlNull{} }
	statement.bindings[start_index - 1] = value
	return start_index + 1
}
