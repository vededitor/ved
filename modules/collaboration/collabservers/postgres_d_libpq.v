// SPDX-License-Identifier: GPL-3.0-or-later
module collabservers

import strconv

#pkgconfig libpq
#include <libpq-fe.h>

@[typedef]
struct C.PGconn {}
@[typedef]
struct C.PGresult {}

fn C.PQconnectdb(&char) &C.PGconn
fn C.PQstatus(&C.PGconn) int
fn C.PQerrorMessage(&C.PGconn) &char
fn C.PQfinish(&C.PGconn)
fn C.PQexecParams(&C.PGconn, &char, int, &u32, &&char, &int, &int, int) &C.PGresult
fn C.PQresultStatus(&C.PGresult) int
fn C.PQclear(&C.PGresult)
fn C.PQntuples(&C.PGresult) int
fn C.PQnfields(&C.PGresult) int
fn C.PQgetisnull(&C.PGresult, int, int) int
fn C.PQgetvalue(&C.PGresult, int, int) &char
fn C.PQcmdTuples(&C.PGresult) &char

struct Postgres implements Owned, Drop {
mut:
	conn &C.PGconn = unsafe { nil }
}

fn (mut pg Postgres) drop() {
	if !isnil(pg.conn) {
		C.PQfinish(pg.conn)
		pg.conn = unsafe { nil }
	}
}

pub fn connect_postgres(conninfo &string) !Database {
	if conninfo.contains('\x00') { return error('invalid connection parameters') }
	pg := Postgres{conn: C.PQconnectdb(conninfo.str)}
	if isnil(pg.conn) { return error('could not allocate PostgreSQL connection') }
	if C.PQstatus(pg.conn) != C.CONNECTION_OK {
		return error(unsafe { cstring_to_vstring(C.PQerrorMessage(pg.conn)) })
	}
	return new_database(pg)
}

// libpq consumes the borrowed text buffers synchronously. The caller owns
// the result and clears it after copying or parsing every requested column.
fn (pg &Postgres) run(statement &string, params &[]string, expected int) !&C.PGresult {
	if statement.contains('\x00') { return error('invalid SQL statement') }
	mut values := []&char{cap: params.len}
	for param in params {
		if param.contains('\x00') { return error('NUL in PostgreSQL text parameter') }
		values << &char(param.str)
	}
	result := unsafe { C.PQexecParams(pg.conn, statement.str, values.len, nil, values.data, nil, nil, 0) }
	if isnil(result) || C.PQresultStatus(result) != expected {
		message := unsafe { cstring_to_vstring(C.PQerrorMessage(pg.conn)) }
		if !isnil(result) { C.PQclear(result) }
		return error(if message == '' { 'unexpected query result' } else { message })
	}
	return result
}

fn (mut pg Postgres) query_ids(statement string, params []string) ![]i64 {
	result := pg.run(&statement, &params, C.PGRES_TUPLES_OK)!
	defer { C.PQclear(result) }
	if C.PQnfields(result) != 1 { return error('expected a single ID column') }
	mut ids := []i64{cap: C.PQntuples(result)}
	for i in 0 .. C.PQntuples(result) {
		if C.PQgetisnull(result, i, 0) != 0 { return error('unexpected null ID') }
		value := unsafe { cstring_to_vstring(C.PQgetvalue(result, i, 0)) }
		ids << strconv.parse_int(value, 10, 64)!
	}
	return ids
}

fn (mut pg Postgres) execute(statement string, params []string) !i64 {
	result := pg.run(&statement, &params, C.PGRES_COMMAND_OK)!
	defer { C.PQclear(result) }
	count := unsafe { cstring_to_vstring(C.PQcmdTuples(result)) }
	if count == '' { return 0 }
	return strconv.parse_int(count, 10, 64)!
}
