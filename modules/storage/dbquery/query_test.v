module dbquery

struct FixtureStatement {
	fail bool
	rows int
}

fn (mut s FixtureStatement) run(args []Value) ![]Row {
	if s.fail { return error('execution failed') }
	mut rows := []Row{}
	for _ in 0 .. s.rows { rows << Row{values: args.clone()} }
	return rows
}

struct FixtureConnection {
mut:
	operation Operation
	prepare_fail bool
	run_fail bool
	rows int
}

fn (mut c FixtureConnection) prepare(op Operation, _ &string) !Statement {
	c.operation = op
	if c.prepare_fail { return error('prepare failed') }
	return FixtureStatement{fail: c.run_fail, rows: c.rows}
}

struct FixtureQueue {
mut:
	connection FixtureConnection
	calls int
}

fn (mut q FixtureQueue) submit(job WriteJob) !QueryResult {
	q.calls++
	return job.run(mut q.connection)
}

fn (mut q FixtureQueue) execute(query Query, queued bool) !QueryResult {
	if queued { return query.write(mut q) }
	return query.run(mut q.connection)
}

struct QueryCase {
	shape Shape
	unbound Operation
	bound Operation
	unbound_label string
	bound_label string
}

fn test_dispatch_and_execution_context_for_all_macro_arms() {
	for spec in [
		QueryCase{.unit, .exec, .exec_bound, 'exec', 'exec_bound'},
		QueryCase{.many, .select, .select_bound, 'select_row', 'exec_bound'},
		QueryCase{.optional, .select_row, .select_row_bound, 'select_row', 'select_row_bound'},
		QueryCase{.single, .select_row, .select_row_bound, 'select_row_bound', 'select_row_bound'},
	] {
		for queued in [false, true] {
			for n in 0 .. 3 {
				mut args := []Value{}
				for i in 0 .. n { args << Value(i64(i)) }
				mut queue := FixtureQueue{}
				queue.connection.rows = 1
				query := new_query('example', 'SQL', args.clone(), spec.shape)
				result := queue.execute(query, queued) or { panic(err) }
				assert queue.calls == if queued { 1 } else { 0 }
				assert queue.connection.operation == if n == 0 { spec.unbound } else { spec.bound }
				assert result.rows.len == if spec.shape == .unit { 0 } else { 1 }
				if spec.shape != .unit {
					assert result.rows[0].values == args
				}
				queue.connection.run_fail = true
				label := if n == 0 { spec.unbound_label } else { spec.bound_label }
				queue.execute(new_query('example', 'SQL', args, spec.shape), queued) or {
					assert err.msg() == 'Error in example, ${label} failed to execute or parse for: SQL: execution failed'
					continue
				}
				assert false
			}
		}
	}
}

fn test_empty_rows_and_prepare_errors() {
	for queued in [false, true] {
		mut queue := FixtureQueue{}
		for shape in [Shape.unit, .many, .optional] {
			result := queue.execute(new_query('load', 'SQL', [], shape), queued) or { panic(err) }
			assert result.rows.len == 0
		}
		for prepare_fail in [false, true] {
			queue.connection.prepare_fail = prepare_fail
			queue.execute(new_query('load', 'SQL', [], .single), queued) or {
				if prepare_fail {
					assert err.msg() == 'prepare failed'
				} else {
					assert err.msg() == 'Error in load, select_row_bound expected single row result but found none for: SQL'
				}
				continue
			}
			assert false
		}
	}
}

fn test_multiple_rows_require_many() {
	for queued in [false, true] {
		mut queue := FixtureQueue{}
		queue.connection.rows = 2
		result := queue.execute(new_query('list', 'SQL', [], .many), queued) or { panic(err) }
		assert result.rows.len == 2
		for shape in [Shape.optional, .single] {
			for bound in [false, true] {
				args := if bound { [Value('owned'.to_owned())] } else { []Value{} }
				label := if bound || shape == .single { 'select_row_bound' } else { 'select_row' }
				prefix := if bound { 'Maybe row failed: ' } else { '' }
				queue.execute(new_query('load', 'SQL', args, shape), queued) or {
					assert err.msg() == 'Error in load, ${label} failed to execute or parse for: SQL: ${prefix}maybe called with a query that returns more than one row.'
					continue
				}
				assert false
			}
		}
	}
}
