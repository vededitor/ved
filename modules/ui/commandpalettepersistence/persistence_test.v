// vtest vflags: -ownership
module commandpalettepersistence

import db.sqlite

fn test_persistence_history_retention_and_queries() {
	path := ':memory:'
	mut db := open(&path) or { panic(err) }
	command := 'editor: backspace'
	assert (db.get_command_usage(&command)!).value == none
	db.write_command_invocation(command.clone(), 'back')!
	db.write_command_invocation(command.clone(), 'backspace')!
	db.write_command_invocation('go to line: toggle', 'line')!
	usage := (db.get_command_usage(&command)!).value or { panic('missing usage') }
	assert usage.command_name == command
	assert usage.invocations == 2
	assert db.list_commands_used()![0].command_name == command
	db.delete_command_history(command.clone())!
	assert (db.get_command_usage(&command)!).value == none
	assert db.list_recent_queries()! == ['line']
	for i in 0 .. 1001 {
		db.write_command_invocation('some-command', i.str())!
	}
	retained_command := 'some-command'
	retained := (db.get_command_usage(&retained_command)!).value or { panic('missing retained usage') }
	assert retained.invocations == 1000
	assert db.list_recent_queries()!.len == 1000
}

fn test_column_rejects_out_of_range_values_and_preserves_index() {
	row := sqlite.Row{vals: ['unused', 'command', '3', '1700000000']}
	usage, next := column(&row, 1)!
	assert next == 4
	assert usage.invocations == 3
	assert usage.last_invoked == 1700000000
	bad_count := sqlite.Row{vals: ['command', '65536', '0']}
	if _, _ := column(&bad_count, 0) { assert false }
	bad_time := sqlite.Row{vals: ['command', '1', '253402300800']}
	if _, _ := column(&bad_time, 0) { assert false }
}
