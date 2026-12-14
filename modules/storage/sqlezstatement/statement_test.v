module sqlezstatement

import sync.arc

fn read_int(mut statement Statement) !int { return statement.column_int(0) }
fn read_text(mut statement Statement) !string { return into_column(statement.column_text(0)!) }
fn read_shared_text(mut statement Statement) !arc.Arc[string] { return arc.new(into_column(statement.column_text(0)!)) }
fn fail_row(mut statement Statement) !int { return error('decoder failed') }
fn decode_int(mut statement Statement, index int) !ColumnResult[int] {
	return ColumnResult[int]{value: statement.column_int(index)!, next_index: index + 1}
}
fn bind_integer(value &int, statement &Statement, index int) !int {
	statement.bind_int(index, *value)!
	return index + 1
}

fn retained_statement() Statement {
	connection := open_memory() or { panic(err) }
	query := 'SELECT 42'
	return prepare(&connection, &query) or { panic(err) }
}
fn consume_statement(statement Statement) { assert statement.parameter_count() == 0 }

fn test_statement_retains_native_connection_and_releases_last_lease() {
	mut statement := retained_statement()
	assert statement.connection.strong_count() == 1
	weak := statement.connection.downgrade()
	assert statement.step()! == .row
	assert statement.column_int(0)! == 42
	consume_statement(statement)
	assert weak.upgrade() == none
}

fn test_multi_statement_parameter_gaps_and_reset() {
	connection := open_memory()!
	create_sql := 'CREATE TABLE test(col INTEGER)'
	mut create := prepare(&connection, &create_sql)!
	create.exec()!
	sql := 'INSERT INTO test(col) VALUES (?3); SELECT col FROM test WHERE col = ?1;'
	mut statement := prepare(&connection, &sql)!
	assert statement.parameter_count() == 3
	statement.bind_int(1, 3)!
	statement.bind_int(2, 2)!
	statement.bind_int(3, 3)!
	if _ := statement.bind_int(4, 4) { assert false }
	assert statement.step()! == .row
	assert statement.column_int(0)! == 3
	assert statement.step()! == .done
	statement.reset()
	assert statement.current_index == 0
	assert statement.step()! == .row
	assert statement.column_int(0)! == 3
}

fn test_native_typed_bindings_columns_and_owned_buffers() {
	connection := open_memory()!
	sql := 'SELECT ?1, ?2, ?3, ?4, ?5, ?6'
	mut statement := prepare(&connection, &sql)!
	bytes := [u8(0), 1, 2, 4, 8, 255]
	text := 'hello\x00world'.to_owned()
	statement.bind_blob(1, &bytes)!
	statement.bind_text(2, &text)!
	statement.bind_double(3, 1.25)!
	statement.bind_int(4, -7)!
	statement.bind_int64(5, i64(1) << 40)!
	statement.bind_null(6)!
	assert statement.step()! == .row
	assert statement.column_type(0)! == .blob
	assert statement.column_type(1)! == .text
	assert statement.column_type(2)! == .float
	assert statement.column_type(3)! == .integer
	assert statement.column_type(5)! == .null
	assert into_column(statement.column_blob(0)!) == bytes
	assert into_column(statement.column_text(1)!) == text
	assert statement.column_double(2)! == 1.25
	assert statement.column_int(3)! == -7
	assert statement.column_int64(4)! == i64(1) << 40
	assert into_column(statement.column_blob(5)!).len == 0
	assert into_column(statement.column_text(5)!) == ''
	assert statement.step()! == .done
	assert text == 'hello\x00world'
}

struct ColumnSnapshots { text string bytes []u8 }
fn retained_columns() !ColumnSnapshots {
	connection := open_memory()!
	sql := "SELECT 'first', x'010203', 'second', x'0405' UNION ALL SELECT 'row two', x'06', '', x''"
	mut statement := prepare(&connection, &sql)!
	assert statement.step()! == .row
	text := into_column(statement.column_text(0)!)
	bytes := into_column(statement.column_blob(1)!)
	assert into_column(statement.column_text(2)!) == 'second'
	assert into_column(statement.column_blob(3)!) == [u8(4), 5]
	assert text == 'first'
	assert bytes == [u8(1), 2, 3]
	assert statement.step()! == .row
	assert into_column(statement.column_text(0)!) == 'row two'
	assert into_column(statement.column_blob(1)!) == [u8(6)]
	statement.reset()
	return ColumnSnapshots{text, bytes}
}
fn test_owned_columns_survive_other_columns_step_reset_and_statement_drop() {
	snapshots := retained_columns()!
	assert snapshots.text == 'first'
	assert snapshots.bytes == [u8(1), 2, 3]
}

fn test_map_rows_single_maybe_and_reset_on_callback_error() {
	connection := open_memory()!
	two_sql := 'SELECT 1 UNION ALL SELECT 2'
	mut two := prepare(&connection, &two_sql)!
	assert two.map(read_int)! == [1, 2]
	assert two.rows(decode_int)! == [1, 2]
	if _ := two.single(read_int) { assert false }
	assert two.current_index == 0
	if _ := two.maybe(read_int) { assert false }
	if _ := two.map(fail_row) { assert false }
	assert two.step()! == .row
	assert two.column_int(0)! == 1
	two.reset()
	one_sql := 'SELECT ?1'
	mut one := prepare(&connection, &one_sql)!
	value := 9
	assert one.bind(&value, 1, bind_integer)! == 2
	assert one.single(read_int)! == 9
	assert one.row(decode_int)! == 9
	assert into_option(one.maybe(read_int)!)? == 9
	assert into_option(one.maybe_row(decode_int)!)? == 9
	_ := one.with_bindings(&value, bind_integer)!
	assert one.single(read_int)! == 9
	zero_sql := 'SELECT 1 WHERE 0'
	mut zero := prepare(&connection, &zero_sql)!
	assert zero.maybe(read_int)!.is_none()
	assert zero.maybe_row(decode_int)!.is_none()
	if _ := zero.single(read_int) { assert false }
	text_sql := "SELECT 'owned'"
	mut text_statement := prepare(&connection, &text_sql)!
	text := into_option(text_statement.maybe(read_text)!)?
	assert text == 'owned'
	shared_text := into_option(text_statement.maybe(read_shared_text)!)?
	assert *shared_text.get() == 'owned'
	assert shared_text.strong_count() == 1
}

fn test_prepare_errors_write_guard_and_invalid_utf8() {
	mut connection := open_memory()!
	connection.write_capable = false
	write_sql := 'CREATE TABLE test(col INTEGER)'
	if _ := prepare(&connection, &write_sql) { assert false }
	invalid_sql := 'SELECT FROM'
	if _ := prepare(&connection, &invalid_sql) { assert false }
	nul_sql := 'SELECT\x00 1'
	if _ := prepare(&connection, &nul_sql) { assert false }
	text_sql := "SELECT CAST(x'ff' AS TEXT)"
	mut statement := prepare(&connection, &text_sql)!
	assert statement.step()! == .row
	if _ := statement.column_text(0) { assert false }
	empty_sql := ' ; '
	empty := prepare(&connection, &empty_sql)!
	assert empty.parameter_count() == 0
}
