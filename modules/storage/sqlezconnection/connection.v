// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/sqlez/src/connection.rs at 1ee5d079.
module sqlezconnection

#flag linux -l:libsqlite3.so.0

$if !linux {
	#flag -lsqlite3
}

#include "@VMODROOT/modules/storage/sqlezconnection/sqlite_abi.h"

@[typedef]
struct C.sqlite3 {}

@[typedef]
struct C.sqlite3_stmt {}

@[typedef]
struct C.sqlite3_backup {}

fn C.sqlite3_open_v2(&char, &&C.sqlite3, int, &char) int
fn C.sqlite3_close(&C.sqlite3) int
fn C.sqlite3_extended_result_codes(&C.sqlite3, int) int
fn C.sqlite3_busy_timeout(&C.sqlite3, int) int
fn C.sqlite3_errcode(&C.sqlite3) int
fn C.sqlite3_errmsg(&C.sqlite3) &char
fn C.sqlite3_error_offset(&C.sqlite3) int
fn C.sqlite3_prepare_v2(&C.sqlite3, &char, int, &&C.sqlite3_stmt, &&char) int
fn C.sqlite3_finalize(&C.sqlite3_stmt) int
fn C.sqlite3_backup_init(&C.sqlite3, &char, &C.sqlite3, &char) &C.sqlite3_backup
fn C.sqlite3_backup_step(&C.sqlite3_backup, int) int
fn C.sqlite3_backup_finish(&C.sqlite3_backup) int
fn C.sqlite3_exec(&C.sqlite3, &char, voidptr, voidptr, voidptr) int
fn C.sqlite3_step(&C.sqlite3_stmt) int
fn C.sqlite3_column_int64(&C.sqlite3_stmt, int) i64

pub struct Connection implements Owned, Drop {
mut:
	raw           &C.sqlite3 = unsafe { nil }
	write         bool       = true
	is_persistent bool
}

pub fn open_with_flags(uri &string, persistent bool, flags int) !Connection {
	if uri.contains('\x00') { return error('nul byte found in provided data') }
	mut connection := Connection{ is_persistent: persistent }
	unsafe {
		C.sqlite3_open_v2(uri.str, &connection.raw, flags, nil)
		// Turn on extended error codes
		C.sqlite3_extended_result_codes(connection.raw, 1)
		// Wait for the database lock to be released instead of failing
		// immediately with SQLITE_BUSY. Some databases (e.g. the agent
		// threads database) are shared between Zed instances, so transient
		// lock contention is expected; failing fast turns it into a
		// storm of dropped saves and retry churn.
		if connection.raw != nil { C.sqlite3_busy_timeout(connection.raw, 5000) }
	}
	connection.last_error()!
	return connection
}

pub fn open(uri &string, persistent bool) !Connection {
	return open_with_flags(uri, persistent, 0x00000004 | 0x00008000 | 0x00000002)
}

pub fn open_file(uri &string) Connection {
	return open(uri, true) or { open_memory(uri) }
}

pub fn open_memory(uri ?&string) Connection {
	if name := uri {
		path := 'file:${*name}?mode=memory&cache=shared'
		return open_with_flags(&path, false, 0x00000004 | 0x00008000 | 0x00000002 | 0x00000040) or { panic('Could not create fallback in memory db: ${err}') }
	}
	memory := ':memory:'
	return open(&memory, false) or { panic('Could not create fallback in memory db: ${err}') }
}

pub fn (connection &Connection) persistent() bool { return connection.is_persistent }

pub fn (connection &Connection) can_write() bool { return connection.write }

pub fn (source &Connection) backup_main(destination &Connection) ! {
	backup := unsafe { C.sqlite3_backup_init(destination.raw, c'main', source.raw, c'main') }
	if unsafe { backup == nil } {
		destination.last_error()!
		return error('SQLite backup could not be initialized')
	}
	unsafe {
		C.sqlite3_backup_step(backup, -1)
		C.sqlite3_backup_finish(backup)
	}
	destination.last_error()!
}

pub struct SyntaxError implements IClone {
pub:
	message string
	offset  int
}

pub struct AlterTable implements IClone {
pub:
	table  string
	column string
}

pub fn (connection &Connection) sql_has_syntax_error(query_text &string) ?SyntaxError {
	if query_text.contains('\x00') { panic('nul byte found in provided data') }
	mut start := 0
	for start < query_text.len {
		remainder := (*query_text)[start..].trim(sql_whitespace)
		if remainder.len == 0 || remainder == ';' { break }
		mut temporary := Connection{}
		mut database := connection.raw
		if alter := parse_alter_table(&remainder) {
			// ALTER TABLE is a weird statement. When preparing the statement the table's
			// existence is checked *before* syntax checking any other part of the statement.
			// Therefore, we need to make sure that the table has been created before calling
			// prepare. As we don't want to trash whatever database this is connected to, we
			// create a new in-memory DB to test.
			temporary = open_memory(none)
			// This should always succeed, if it doesn't then you really should know about it
			create := 'CREATE TABLE ${alter.table}(${alter.column})'
			temporary.exec(&create) or { panic(err) }
			database = temporary.raw
		}
		mut statement := &C.sqlite3_stmt(unsafe { nil })
		mut tail := &char(unsafe { nil })
		unsafe { C.sqlite3_prepare_v2(database, &char(query_text.str + start), -1, &statement, &tail) }
		code := unsafe { C.sqlite3_errcode(database) }
		mut offset := 0
		$if !linux && !freebsd {
			offset = unsafe { C.sqlite3_error_offset(database) }
		}
		message := unsafe { cstring_to_vstring(C.sqlite3_errmsg(database)) }
		unsafe { C.sqlite3_finalize(statement) }
		if code == 1 && offset >= 0 {
			return SyntaxError{ message: message, offset: start + offset }
		}
		next := unsafe { int(uint(tail) - uint(query_text.str)) }
		if next <= start || next > query_text.len { break }
		start = next
	}
	return none
}

pub fn (connection &Connection) last_error() ! {
	code := unsafe { C.sqlite3_errcode(connection.raw) }
	if code == 0 || code == 100 { return }
	pointer := unsafe { C.sqlite3_errmsg(connection.raw) }
	message := if unsafe { pointer == nil } {
		'None'
	} else {
		'Some("${unsafe { cstring_to_vstring(pointer) }}")'
	}
	return error('Sqlite call failed with code ${code} and message: ${message}')
}

pub fn (mut connection Connection) with_write[T](callback fn (&Connection) T) T {
	connection.write = true
	result := callback(&connection)
	connection.write = false
	return result
}

const sql_whitespace = ' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

fn next_word(text &string, offset int) string {
	// The source uses chars().skip(offset), including its byte-derived offset.
	runes := text.runes()
	mut start := if offset < runes.len { offset } else { runes.len }
	for start < runes.len && rune_is_sql_whitespace(runes[start]) { start++ }
	mut end := start
	for end < runes.len && !rune_is_sql_whitespace(runes[end]) { end++ }
	return runes[start..end].string()
}

fn rune_is_sql_whitespace(value rune) bool {
	return value in [rune(9), 10, 11, 12, 13, 32, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f,
		0x3000] || (value >= 0x2000 && value <= 0x200a)
}

pub fn parse_alter_table(query_text &string) ?AlterTable {
	text := query_text.to_lower()
	if !text.starts_with('alter') { return none }
	table_offset := text.index('table') or { return none }
	table := next_word(&text, table_offset + 5)
	if table.len == 0 { return none }
	mut column := '__place_holder_column_for_syntax_checking'
	if offset := text.index('rename column') {
		column = next_word(&text, offset + 13)
	} else if offset := text.index('drop column') {
		column = next_word(&text, offset + 11)
	}
	return AlterTable{ table: table, column: column }
}

pub fn (mut connection Connection) drop() {
	if unsafe { connection.raw != nil } {
		unsafe { C.sqlite3_close(connection.raw) }
		connection.raw = unsafe { nil }
	}
}

// Native-backed adapter for the sibling query-builder's exec operation.
pub fn (connection &Connection) exec(query_text &string) ! {
	if query_text.contains('\x00') { return error('nul byte found in provided data') }
	unsafe { C.sqlite3_exec(connection.raw, query_text.str, nil, nil, nil) }
	connection.last_error()!
}

// A narrow scalar query adapter makes native backup/shared-memory behavior observable.
pub fn (connection &Connection) select_i64(query_text &string) !i64 {
	mut statement := &C.sqlite3_stmt(unsafe { nil })
	mut tail := &char(unsafe { nil })
	unsafe { C.sqlite3_prepare_v2(connection.raw, query_text.str, -1, &statement, &tail) }
	defer { unsafe { C.sqlite3_finalize(statement) } }
	connection.last_error()!
	code := unsafe { C.sqlite3_step(statement) }
	if code != 100 {
		connection.last_error()!
		return error('query returned no row')
	}
	return unsafe { C.sqlite3_column_int64(statement, 0) }
}
