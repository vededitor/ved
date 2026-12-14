// SPDX-License-Identifier: GPL-3.0-or-later
// Full expansion behavior of crates/db/src/query.rs (top1000 rank 832).
module dbquery

// Sqlez bindable values and rows are the only database-specific boundaries.
pub struct Null {}
pub type Value = Null | []u8 | bool | f64 | i64 | string
pub struct Row {
pub:
	values []Value
}
pub enum Shape {
	unit
	many
	optional
	single
}
pub enum Operation {
	exec
	exec_bound
	select
	select_bound
	select_row
	select_row_bound
}
pub struct Query {
pub:
	name string
	statement_text string
	arguments []Value
	shape Shape
}
pub struct QueryResult {
pub:
	rows []Row
}

// Preparing and invoking remain separate: Rust's first `?` propagates prepare
// errors without the execution context added around the returned closure.
pub interface Statement {
mut:
	run(arguments []Value) ![]Row
}
pub interface Connection {
mut:
	prepare(operation Operation, statement_text &string) !Statement
}

// The queue owns the captured query until the write closure is run. Native
// asynchronous scheduling is supplied by Sqlez/UI2; the query logic stays here.
pub struct WriteJob implements Owned {
	query Query
}
pub interface WriteQueue {
mut:
	submit(job WriteJob) !QueryResult
}

pub fn new_query(name string, statement_text string, arguments []Value, shape Shape) Query {
	return Query{name, statement_text, arguments, shape}
}

pub fn (query &Query) operation() Operation {
	bound := query.arguments.len > 0
	return match query.shape {
		.unit { if bound { Operation.exec_bound } else { Operation.exec } }
		.many { if bound { Operation.select_bound } else { Operation.select } }
		.optional, .single { if bound { Operation.select_row_bound } else { Operation.select_row } }
	}
}

fn (query &Query) context_operation() string {
	return match query.shape {
		.unit { if query.arguments.len > 0 { 'exec_bound' } else { 'exec' } }
		.many { if query.arguments.len > 0 { 'exec_bound' } else { 'select_row' } }
		.optional { if query.arguments.len > 0 { 'select_row_bound' } else { 'select_row' } }
		.single { 'select_row_bound' }
	}
}

// This implements every sync macro arm. A one-element argument array represents
// the scalar binding arm; longer arrays retain the Rust tuple binding order.
pub fn (query Query) run(mut connection Connection) !QueryResult {
	op := query.operation()
	context := query.context_operation()
	name := query.name.clone()
	statement_text := query.statement_text.clone()
	shape := query.shape
	mut statement := connection.prepare(op, &statement_text)!
	rows := statement.run(query.arguments) or {
		return error('Error in ${name}, ${context} failed to execute or parse for: ${statement_text}: ${err.msg()}')
	}
	if shape in [.optional, .single] && rows.len > 1 {
		// Mirror Sqlez maybe_row when the adapter supplies raw rows.
		prefix := if op == .select_row_bound { 'Maybe row failed: ' } else { '' }
		return error('Error in ${name}, ${context} failed to execute or parse for: ${statement_text}: ${prefix}maybe called with a query that returns more than one row.')
	}
	if shape == .single && rows.len == 0 {
		return error('Error in ${name}, select_row_bound expected single row result but found none for: ${statement_text}')
	}
	if shape == .unit { return QueryResult{} }
	return QueryResult{rows: rows}
}

// Every async arm uses ThreadSafeConnection::write and awaits its returned job.
// Its typed counterpart transfers arguments into the queue, then runs the same
// prepare/invoke/context logic when that queue supplies its connection.
pub fn (query Query) write(mut queue WriteQueue) !QueryResult {
	return queue.submit(WriteJob{query: query})
}

pub fn (job WriteJob) run(mut connection Connection) !QueryResult {
	return job.query.run(mut connection)
}

pub struct MissingConnection {}
pub fn (mut _ MissingConnection) prepare(_ Operation, _ &string) !Statement {
	return error('Sqlez statement preparation is not connected')
}
pub struct MissingWriteQueue {}
pub fn (mut _ MissingWriteQueue) submit(_ WriteJob) !QueryResult {
	return error('Sqlez asynchronous write queue is not connected')
}
