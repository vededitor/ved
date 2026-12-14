module sqlezstatement

import encoding.utf8
import sync.arc

#flag linux -l:libsqlite3.so.0
$if !linux {
	#flag -lsqlite3
}
#include "@VMODROOT/modules/storage/sqlezstatement/sqlite_abi.h"

@[typedef]
struct C.sqlite3 {}
@[typedef]
struct C.sqlite3_stmt {}
fn C.sqlite3_open(&char, &&C.sqlite3) int
fn C.sqlite3_close(&C.sqlite3) int
fn C.sqlite3_errcode(&C.sqlite3) int
fn C.sqlite3_errmsg(&C.sqlite3) &char
fn C.sqlite3_prepare_v2(&C.sqlite3, &char, int, &&C.sqlite3_stmt, &&char) int
fn C.sqlite3_stmt_readonly(&C.sqlite3_stmt) int
fn C.sqlite3_sql(&C.sqlite3_stmt) &char
fn C.sqlite3_reset(&C.sqlite3_stmt) int
fn C.sqlite3_finalize(&C.sqlite3_stmt) int
fn C.sqlite3_bind_parameter_count(&C.sqlite3_stmt) int
fn C.sqlite3_bind_blob(&C.sqlite3_stmt, int, voidptr, int, voidptr) int
fn C.sqlite3_bind_double(&C.sqlite3_stmt, int, f64) int
fn C.sqlite3_bind_int(&C.sqlite3_stmt, int, int) int
fn C.sqlite3_bind_int64(&C.sqlite3_stmt, int, i64) int
fn C.sqlite3_bind_null(&C.sqlite3_stmt, int) int
fn C.sqlite3_bind_text(&C.sqlite3_stmt, int, &char, int, voidptr) int
fn C.sqlite3_column_blob(&C.sqlite3_stmt, int) voidptr
fn C.sqlite3_column_bytes(&C.sqlite3_stmt, int) int
fn C.sqlite3_column_double(&C.sqlite3_stmt, int) f64
fn C.sqlite3_column_int(&C.sqlite3_stmt, int) int
fn C.sqlite3_column_int64(&C.sqlite3_stmt, int) i64
fn C.sqlite3_column_text(&C.sqlite3_stmt, int) &u8
fn C.sqlite3_column_type(&C.sqlite3_stmt, int) int
fn C.sqlite3_step(&C.sqlite3_stmt) int

// Native-backed sibling Connection adapter. Statement keeps an Arc lease on
// the native handle, so native lifetime safety does not depend on an escaped
// aggregate reference being rejected by the current ownership checker.
pub struct NativeConnection implements Owned, Drop {
mut:
	raw &C.sqlite3 = unsafe { nil }
}
@[heap]
pub struct Connection implements Owned {
	native arc.Arc[NativeConnection]
pub mut:
	write_capable bool = true
}
pub fn open_memory() !Connection {
	path := ':memory:'
	return open(&path)
}

pub fn open(path &string) !Connection {
	if path.contains('\x00') { return error('nul byte in SQLite path') }
	mut native := NativeConnection{}
	unsafe { C.sqlite3_open(&char(path.str), &native.raw) }
	native.last_error()!
	return Connection{native: arc.new(native)}
}
pub fn (connection &Connection) can_write() bool { return connection.write_capable }
pub fn (connection &Connection) last_error() ! {
	connection.native.get().last_error()!
}
fn (connection &NativeConnection) last_error() ! {
	code := unsafe { C.sqlite3_errcode(connection.raw) }
	if code == 0 || code == 100 || code == 101 { return }
	message := unsafe { cstring_to_vstring(C.sqlite3_errmsg(connection.raw)) }
	return error('Sqlite call failed with code ${code}: ${message}')
}
pub fn (mut connection NativeConnection) drop() {
	if unsafe { connection.raw != nil } {
		unsafe { C.sqlite3_close(connection.raw) }
		connection.raw = unsafe { nil }
	}
}

pub enum StepResult { row done }
pub enum SqlType { text integer blob float null }

// An explicit owning aggregate keeps ownership visible after unwrapping a
// fallible native call in the current compiler. The contained V storage owns its
// bytes; it never aliases the SQLite statement's column buffer.
pub struct ColumnSnapshot[T] implements Owned {
pub:
	value T
}
pub fn into_column[T](snapshot ColumnSnapshot[T]) T { return snapshot.value }

@[heap]
pub struct Statement['a] implements Owned, Drop {
pub mut:
	raw_statements []&C.sqlite3_stmt
mut:
	current_index int
	connection arc.Arc[NativeConnection]
}

pub fn prepare['a](connection &'a Connection, query &string) !Statement['a] {
	if query.contains('\x00') { return error('Error creating cstr: nul byte found in provided data') }
	mut statement := Statement['a]{connection: connection.native.clone()}
	mut start := 0
	for start < query.len {
		remaining := query[start..].trim_space()
		if remaining == ';' || remaining.len == 0 { break }
		mut raw := &C.sqlite3_stmt(unsafe { nil })
		mut tail := &char(unsafe { nil })
		unsafe { C.sqlite3_prepare_v2(connection.native.get().raw, &char(query.str + start), query.len - start, &raw, &tail) }
		connection.last_error() or { return error('Prepare call failed for query:\n${*query}: ${err}') }
		statement.raw_statements << raw
		if !connection.can_write() && unsafe { C.sqlite3_stmt_readonly(raw) == 0 } {
			sql := unsafe { cstring_to_vstring(C.sqlite3_sql(raw)) }
			return error('Write statement prepared with connection that is not write capable. SQL:\n${sql} ')
		}
		next := unsafe { int(uint(tail) - uint(query.str)) }
		if next <= start || next > query.len { return error('Parsing remaining sql') }
		start = next
	}
	return statement
}
fn (statement &Statement['a]) current_statement['a]() &C.sqlite3_stmt { return statement.raw_statements[statement.current_index] }
pub fn (mut statement Statement['a]) reset['a]() {
	for raw in statement.raw_statements { unsafe { C.sqlite3_reset(raw) } }
	statement.current_index = 0
}
pub fn (statement &Statement['a]) parameter_count['a]() int {
	mut count := 0
	for raw in statement.raw_statements {
		n := unsafe { C.sqlite3_bind_parameter_count(raw) }
		if n > count { count = n }
	}
	return count
}
fn (statement &Statement['a]) bind_index_with['a](index int, binder fn (&C.sqlite3_stmt)) ! {
	mut any_succeed := false
	for raw in statement.raw_statements {
		if index <= unsafe { C.sqlite3_bind_parameter_count(raw) } {
			binder(raw)
			statement.connection.get().last_error() or { return error('Failed to bind value at index ${index}: ${err}') }
			any_succeed = true
		}
	}
	if !any_succeed { return error('Failed to bind parameters') }
}
pub fn (statement &Statement['a]) bind_blob['a](index int, blob &[]u8) ! {
	statement.bind_index_with(index, fn [index, blob] (raw &C.sqlite3_stmt) { unsafe { C.sqlite3_bind_blob(raw, index, blob.data, blob.len, voidptr(-1)) } })!
}
// SQLite may replace its native column storage during later column/step calls.
// Transfer one owned snapshot so an accepted later mutable call cannot silently
// change a previous column result or invalidate its storage.
pub fn (mut statement Statement['a]) column_blob['a](index int) !ColumnSnapshot[[]u8] {
	pointer := unsafe { C.sqlite3_column_blob(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read blob at index ${index}: ${err}') }
	if unsafe { pointer == nil } {
		return ColumnSnapshot[[]u8]{value: []u8{}}
	}
	len := unsafe { C.sqlite3_column_bytes(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read length of blob at index ${index}: ${err}') }
	mut bytes := []u8{len: len}
	unsafe { vmemcpy(bytes.data, pointer, len) }
	return ColumnSnapshot[[]u8]{value: bytes}
}
pub fn (statement &Statement['a]) bind_double['a](index int, value f64) ! {
	statement.bind_index_with(index, fn [index, value] (raw &C.sqlite3_stmt) { unsafe { C.sqlite3_bind_double(raw, index, value) } })!
}
pub fn (statement &Statement['a]) column_double['a](index int) !f64 {
	result := unsafe { C.sqlite3_column_double(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read double at index ${index}: ${err}') }
	return result
}
pub fn (statement &Statement['a]) bind_int['a](index int, value int) ! {
	statement.bind_index_with(index, fn [index, value] (raw &C.sqlite3_stmt) { unsafe { C.sqlite3_bind_int(raw, index, value) } })!
}
pub fn (statement &Statement['a]) column_int['a](index int) !int {
	result := unsafe { C.sqlite3_column_int(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read int at index ${index}: ${err}') }
	return result
}
pub fn (statement &Statement['a]) bind_int64['a](index int, value i64) ! {
	statement.bind_index_with(index, fn [index, value] (raw &C.sqlite3_stmt) { unsafe { C.sqlite3_bind_int64(raw, index, value) } })!
}
pub fn (statement &Statement['a]) column_int64['a](index int) !i64 {
	result := unsafe { C.sqlite3_column_int64(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read i64 at index ${index}: ${err}') }
	return result
}
pub fn (statement &Statement['a]) bind_null['a](index int) ! {
	statement.bind_index_with(index, fn [index] (raw &C.sqlite3_stmt) { unsafe { C.sqlite3_bind_null(raw, index) } })!
}
pub fn (statement &Statement['a]) bind_text['a](index int, text &string) ! {
	statement.bind_index_with(index, fn [index, text] (raw &C.sqlite3_stmt) { unsafe { C.sqlite3_bind_text(raw, index, text.str, text.len, voidptr(-1)) } })!
}
// Return independently owned text for the same column-lifetime reason as blobs.
pub fn (mut statement Statement['a]) column_text['a](index int) !ColumnSnapshot[string] {
	pointer := unsafe { C.sqlite3_column_text(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read text from column ${index}: ${err}') }
	if unsafe { pointer == nil } {
		return ColumnSnapshot[string]{value: ''}
	}
	len := unsafe { C.sqlite3_column_bytes(statement.current_statement(), index) }
	statement.connection.get().last_error() or { return error('Failed to read text length at ${index}: ${err}') }
	if !utf8.validate(pointer, len) { return error('invalid utf-8 sequence') }
	text := unsafe { pointer.vstring_literal_with_len(len).clone() }
	return ColumnSnapshot[string]{value: text}
}

// Bind and Column are missing sibling traits, represented by typed callbacks.
pub fn (statement &Statement['a]) bind['a,T](value &T, index int, binder fn (&T, &Statement['a], int) !int) !int {
	$if debug { assert index > 0 }
	return binder(value, statement, index)
}
pub struct ColumnResult[T] {
pub:
	value T
	next_index int
}
pub fn (mut statement Statement['a]) column['a,T](decoder fn (mut Statement['a], int) !ColumnResult[T]) !T {
	result := decoder(mut statement, 0)!
	return result.value
}
pub fn (mut statement Statement['a]) column_type['a](index int) !SqlType {
	result := unsafe { C.sqlite3_column_type(statement.current_statement(), index) }
	statement.connection.get().last_error()!
	return match result { 1 { .integer } 2 { .float } 3 { .text } 4 { .blob } 5 { .null } else { return error('Column type returned was incorrect') } }
}
pub fn (mut statement Statement['a]) with_bindings['a,T](value &T, binder fn (&T, &Statement['a], int) !int) !&Statement['a] {
	statement.bind(value, 1, binder)!
	return &statement
}
pub fn (mut statement Statement['a]) step['a]() !StepResult {
	for {
		match unsafe { C.sqlite3_step(statement.current_statement()) } {
			100 { return .row }
			101 { if statement.current_index >= statement.raw_statements.len - 1 { return .done }; statement.current_index++ }
			21 { return error('Statement step returned SQLITE_MISUSE') }
			else { statement.connection.get().last_error()!; panic('Step returned error code and last error failed to catch it') }
		}
	}
	return .done
}
fn (mut statement Statement['a]) exec_logic['a]() ! { for statement.step()! == .row {} }
pub fn (mut statement Statement['a]) exec['a]() ! { defer { statement.reset() }; statement.exec_logic()! }
fn (mut statement Statement['a]) map_logic['a,T](callback fn (mut Statement['a]) !T) ![]T {
	mut result := []T{}
	for statement.step()! == .row { result << callback(mut statement)! }
	return result
}
pub fn (mut statement Statement['a]) map['a,T](callback fn (mut Statement['a]) !T) ![]T { defer { statement.reset() }; return statement.map_logic(callback) }
pub fn (mut statement Statement['a]) rows['a,T](decoder fn (mut Statement['a], int) !ColumnResult[T]) ![]T {
	defer { statement.reset() }
	mut result := []T{}
	for statement.step()! == .row { result << statement.column(decoder)! }
	return result
}
fn (mut statement Statement['a]) single_logic['a,T](callback fn (mut Statement['a]) !T) !T {
	if statement.step()! != .row { return error('single called with query that returns no rows.') }
	result := callback(mut statement)!
	if statement.step()! != .done { return error('single called with a query that returns more than one row.') }
	return result
}
pub fn (mut statement Statement['a]) single['a,T](callback fn (mut Statement['a]) !T) !T { defer { statement.reset() }; return statement.single_logic(callback) }
pub fn (mut statement Statement['a]) row['a,T](decoder fn (mut Statement['a], int) !ColumnResult[T]) !T {
	defer { statement.reset() }
	if statement.step()! != .row { return error('single called with query that returns no rows.') }
	result := statement.column(decoder)!
	if statement.step()! != .done { return error('single called with a query that returns more than one row.') }
	return result
}
pub struct Maybe[T] { value ?T }
pub fn into_option[T](value Maybe[T]) ?T { return value.value }
pub fn (value &Maybe[T]) is_none[T]() bool { return value.value == none }
fn (mut statement Statement['a]) maybe_logic['a,T](callback fn (mut Statement['a]) !T) !Maybe[T] {
	first := statement.step() or { return error('Failed on step call: ${err}') }
	if first != .row { return Maybe[T]{} }
	result := callback(mut statement) or { return error('Failed to parse row result: ${err}') }
	last := statement.step() or { return error('Second step call: ${err}') }
	if last != .done { return error('maybe called with a query that returns more than one row.') }
	return Maybe[T]{value: result}
}
pub fn (mut statement Statement['a]) maybe['a,T](callback fn (mut Statement['a]) !T) !Maybe[T] { defer { statement.reset() }; return statement.maybe_logic(callback) }
pub fn (mut statement Statement['a]) maybe_row['a,T](decoder fn (mut Statement['a], int) !ColumnResult[T]) !Maybe[T] {
	defer { statement.reset() }
	first := statement.step() or { return error('Failed on step call: ${err}') }
	if first != .row { return Maybe[T]{} }
	result := statement.column(decoder) or { return error('Failed to parse row result: ${err}') }
	last := statement.step() or { return error('Second step call: ${err}') }
	if last != .done { return error('maybe called with a query that returns more than one row.') }
	return Maybe[T]{value: result}
}
pub fn (mut statement Statement['a]) drop['a]() {
	for raw in statement.raw_statements { unsafe { C.sqlite3_finalize(raw) } }
	unsafe { statement.raw_statements.free() }
	statement.connection.drop()
}
