module dbquery

struct FixtureStatement {
	fail bool
	rows int
}
fn (mut s FixtureStatement) run(args []Value) ![]Row {
	if s.fail { return error('execution failed') }
	mut rows := []Row{}
	for _ in 0 .. s.rows { rows << Row{values: [Value(i64(args.len))]} }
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
	calls int
}
fn (mut q FixtureQueue) submit(job WriteJob) !QueryResult {
	q.calls++
	mut conn := FixtureConnection{rows: 1}
	return job.run(mut conn)
}
fn test_all_shapes_bound_and_unbound() {
	for shape in [Shape.unit, .many, .optional, .single] {
		for n in 0 .. 3 {
			mut args := []Value{}
			for i in 0 .. n { args << Value(i64(i)) }
			mut conn := FixtureConnection{rows: 1}
			q := new_query('example', 'SELECT ?', args, shape)
			expected := q.operation()
			result := q.run(mut conn) or { panic(err) }
			assert conn.operation == expected
			assert result.rows.len == if shape == .unit { 0 } else { 1 }
		}
	}
}
fn test_prepare_and_execution_error_contexts_and_missing_row() {
	mut conn := FixtureConnection{prepare_fail: true}
	new_query('load', 'SELECT 1', [], .single).run(mut conn) or { assert err.msg() == 'prepare failed' }
	conn.prepare_fail = false
	new_query('load', 'SELECT 1', [], .single).run(mut conn) or { assert err.msg().contains('expected single row result but found none') }
	conn.run_fail = true
	new_query('list', 'SELECT ?', [Value(i64(1))], .many).run(mut conn) or { assert err.msg() == 'Error in list, exec_bound failed to execute or parse for: SELECT ?: execution failed' }
}
fn test_async_job_runs_once_through_write_queue() {
	mut queue := FixtureQueue{}
	result := new_query('load', 'SELECT ?', [Value('owned'.to_owned())], .single).write(mut queue) or { panic(err) }
	assert result.rows.len == 1
	assert queue.calls == 1
}
