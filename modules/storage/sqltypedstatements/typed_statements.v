// SPDX-License-Identifier: GPL-3.0-or-later
module sqltypedstatements

import modules.storage.sqlezstatement

// The returned Statement owns native preparation and borrows the Connection.
// Its existing exec/rows/maybe_row methods replace Rust FnMut closures.
// Prepare a statement which has no bindings and returns nothing.
//
// Note: If there are multiple statements that depend upon each other
// (such as those which make schema changes), preparation will fail.
// Use a true migration instead.
pub fn exec['a](connection &'a sqlezstatement.Connection, query &string) !sqlezstatement.Statement['a] {
	return sqlezstatement.prepare(connection, query)
}

pub struct ExecBound['a, B] {
mut:
	statement sqlezstatement.Statement['a]
	binder fn (&B, &sqlezstatement.Statement['a], int) !int @[required]
}

// Prepare a statement which takes a binding, but returns nothing.
// The bindings for a given invocation should be passed to the returned closure
// (call run on the returned owner in V).
//
// Note: If there are multiple statements that depend upon each other
// (such as those which make schema changes), preparation will fail.
// Use a true migration instead.
pub fn exec_bound['a, B](connection &'a sqlezstatement.Connection, query &string, binder fn (&B, &sqlezstatement.Statement['a], int) !int) !ExecBound['a, B] {
	return ExecBound['a, B]{statement: sqlezstatement.prepare(connection, query)!, binder: binder}
}

pub fn (mut prepared ExecBound['a, B]) run['a, B](bindings B) ! {
	prepared.statement.with_bindings(&bindings, prepared.binder)!
	prepared.statement.exec()!
}

pub struct Select['a, C] {
mut:
	statement sqlezstatement.Statement['a]
	decoder fn (mut sqlezstatement.Statement['a], int) !sqlezstatement.ColumnResult[C] @[required]
}

// Prepare a statement which has no bindings and returns a Vec<C>.
//
// Note: If there are multiple statements that depend upon each other
// (such as those which make schema changes), preparation will fail.
// Use a true migration instead.
pub fn select['a, C](connection &'a sqlezstatement.Connection, query &string, decoder fn (mut sqlezstatement.Statement['a], int) !sqlezstatement.ColumnResult[C]) !Select['a, C] {
	return Select['a, C]{statement: sqlezstatement.prepare(connection, query)!, decoder: decoder}
}

pub fn (mut prepared Select['a, C]) run['a, C]() ![]C {
	return prepared.statement.rows(prepared.decoder)
}

pub struct SelectBound['a, B, C] {
mut:
	statement sqlezstatement.Statement['a]
	binder fn (&B, &sqlezstatement.Statement['a], int) !int @[required]
	decoder fn (mut sqlezstatement.Statement['a], int) !sqlezstatement.ColumnResult[C] @[required]
}

// Prepare a statement which takes a binding and returns a Vec<C>.
//
// Note: If there are multiple statements that depend upon each other
// (such as those which make schema changes), preparation will fail.
// Use a true migration instead.
pub fn select_bound['a, B, C](connection &'a sqlezstatement.Connection, query &string, binder fn (&B, &sqlezstatement.Statement['a], int) !int, decoder fn (mut sqlezstatement.Statement['a], int) !sqlezstatement.ColumnResult[C]) !SelectBound['a, B, C] {
	return SelectBound['a, B, C]{statement: sqlezstatement.prepare(connection, query)!, binder: binder, decoder: decoder}
}

pub fn (mut prepared SelectBound['a, B, C]) run['a, B, C](bindings B) ![]C {
	prepared.statement.with_bindings(&bindings, prepared.binder)!
	return prepared.statement.rows(prepared.decoder)
}

// Prepare a statement that selects a single row from the database.
// Will return none if no rows are returned and will error if more than 1 row.
//
// Note: If there are multiple statements that depend upon each other
// (such as those which make schema changes), preparation will fail.
// Use a true migration instead.
pub fn select_row['a, C](connection &'a sqlezstatement.Connection, query &string, decoder fn (mut sqlezstatement.Statement['a], int) !sqlezstatement.ColumnResult[C]) !Select['a, C] {
	return select(connection, query, decoder)
}

pub fn (mut prepared Select['a, C]) run_row['a, C]() !sqlezstatement.Maybe[C] {
	return prepared.statement.maybe_row(prepared.decoder)
}

// Prepare a statement which takes a binding and selects a single row
// from the database. Will return none if no rows are returned and will
// error if more than 1 row is returned.
//
// Note: If there are multiple statements that depend upon each other
// (such as those which make schema changes), preparation will fail.
// Use a true migration instead.
pub fn select_row_bound['a, B, C](connection &'a sqlezstatement.Connection, query &string, binder fn (&B, &sqlezstatement.Statement['a], int) !int, decoder fn (mut sqlezstatement.Statement['a], int) !sqlezstatement.ColumnResult[C]) !SelectBound['a, B, C] {
	return select_bound(connection, query, binder, decoder)
}

pub fn (mut prepared SelectBound['a, B, C]) run_row['a, B, C](bindings B) !sqlezstatement.Maybe[C] {
	prepared.statement.with_bindings(&bindings, prepared.binder) or {
		return error('Bindings failed: ${err.msg()}')
	}
	return prepared.statement.maybe_row(prepared.decoder) or {
		return error('Maybe row failed: ${err.msg()}')
	}
}
