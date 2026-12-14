module sqlezmigrations

import sync.arc

#flag linux -l:libsqlite3.so.0
$if !linux {
	#flag -lsqlite3
}
#include "@VMODROOT/modules/storage/sqlezmigrations/sqlite_abi.h"

@[typedef]
struct C.sqlite3 {}
@[typedef]
struct C.sqlite3_stmt {}
fn C.sqlite3_open(&char, &&C.sqlite3) int
fn C.sqlite3_close(&C.sqlite3) int
fn C.sqlite3_errcode(&C.sqlite3) int
fn C.sqlite3_errmsg(&C.sqlite3) &char
fn C.sqlite3_exec(&C.sqlite3, &char, voidptr, voidptr, voidptr) int
fn C.sqlite3_prepare_v2(&C.sqlite3, &char, int, &&C.sqlite3_stmt, &&char) int
fn C.sqlite3_finalize(&C.sqlite3_stmt) int
fn C.sqlite3_reset(&C.sqlite3_stmt) int
fn C.sqlite3_clear_bindings(&C.sqlite3_stmt) int
fn C.sqlite3_bind_text(&C.sqlite3_stmt, int, &char, int, voidptr) int
fn C.sqlite3_step(&C.sqlite3_stmt) int
fn C.sqlite3_column_count(&C.sqlite3_stmt) int
fn C.sqlite3_column_bytes(&C.sqlite3_stmt, int) int
fn C.sqlite3_column_text(&C.sqlite3_stmt, int) &u8

// The missing sqlformat crate is an explicit dependency. No approximate SQL
// formatter is silently substituted for migration-identity comparisons.
pub type SqlFormatter = fn (&string) !string

pub struct Connection implements Owned, Drop {
	formatter SqlFormatter = missing_formatter
	closed arc.Atomic[int]
mut:
	raw &C.sqlite3 = unsafe { nil }
}

pub fn open_memory(formatter SqlFormatter) !Connection {
	mut connection := Connection{formatter: formatter, closed: arc.new_atomic(0)}
	result := unsafe { C.sqlite3_open(c':memory:', &connection.raw) }
	if result != 0 { return error('cannot open SQLite: ${connection.error_message()}') }
	return connection
}

pub fn missing_formatter(_ &string) !string { return error('sqlformat adapter is not connected') }

pub fn (connection &Connection) close_observer() arc.Atomic[int] { return connection.closed.clone() }

pub fn (mut connection Connection) drop() {
	if unsafe { connection.raw != nil } {
		result := unsafe { C.sqlite3_close(connection.raw) }
		if result == 0 { connection.closed.add(1) }
		connection.raw = unsafe { nil }
	}
}

fn (connection &Connection) error_message() string {
	return unsafe { cstring_to_vstring(C.sqlite3_errmsg(connection.raw)) }
}

pub fn (connection &Connection) last_error() ! {
	code := unsafe { C.sqlite3_errcode(connection.raw) }
	if code !in [0, 100, 101] { return error('SQLite error ${code}: ${connection.error_message()}') }
}

pub struct Row implements IClone { pub: values []string }

// Bound queries are eager native adapters for the sibling query builders. Each
// returned cell owns copied bytes, so no SQLite statement buffer escapes.
pub fn (connection &Connection) query_rows(query_text &string, bindings &[]string) ![]Row {
	return query_rows_impl(connection, query_text, bindings)
}

fn query_rows_impl(connection &Connection, query_text &string, bindings &[]string) ![]Row {
	if query_text.contains('\x00') { return error('Error creating cstr') }
	mut statement := Statement{}
	unsafe { C.sqlite3_prepare_v2(connection.raw, query_text.str, query_text.len, &statement.raw, nil) }
	connection.last_error()!
	for index, value in *bindings {
		unsafe { C.sqlite3_bind_text(statement.raw, index + 1, value.str, value.len, voidptr(-1)) }
		connection.last_error()!
	}
	mut rows := []Row{}
	for {
		code := unsafe { C.sqlite3_step(statement.raw) }
		if code == 101 { break }
		if code != 100 { connection.last_error()!; return error('SQLite query did not return a row') }
		count := unsafe { C.sqlite3_column_count(statement.raw) }
		mut values := []string{}
		for index in 0 .. count {
			length := unsafe { C.sqlite3_column_bytes(statement.raw, index) }
			pointer := unsafe { C.sqlite3_column_text(statement.raw, index) }
			values << if length == 0 { ''.to_owned() } else { unsafe { tos(pointer, length) }.clone() }
		}
		rows << Row{values}
	}
	return rows
}

pub fn (connection &Connection) exec_bound(query_text &string, bindings &[]string) ! {
	_ = connection.query_rows(query_text, bindings)!
}

struct Statement implements Owned, Drop { mut: raw &C.sqlite3_stmt = unsafe { nil } }

fn prepare_statement(connection &Connection, query_text &string) !Statement {
	if query_text.contains('\x00') { return error('Error creating cstr') }
	mut statement := Statement{}
	unsafe { C.sqlite3_prepare_v2(connection.raw, query_text.str, query_text.len, &statement.raw, nil) }
	connection.last_error()!
	return statement
}

fn execute_prepared(statement &Statement, connection &Connection, bindings &[]string) ! {
	unsafe { C.sqlite3_reset(statement.raw); C.sqlite3_clear_bindings(statement.raw) }
	connection.last_error()!
	for index, value in *bindings {
		unsafe { C.sqlite3_bind_text(statement.raw, index + 1, value.str, value.len, voidptr(-1)) }
		connection.last_error()!
	}
	code := unsafe { C.sqlite3_step(statement.raw) }
	if code != 101 { connection.last_error()!; return error('prepared SQLite write did not complete') }
}

fn (mut statement Statement) drop() {
	if unsafe { statement.raw != nil } { unsafe { C.sqlite3_finalize(statement.raw) }; statement.raw = unsafe { nil } }
}
