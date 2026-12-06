// vtest vflags: -ownership
module sqlezconnection

fn test_memory_sql_and_backup() {
	source := open_memory(none)
	assert source.can_write() && !source.persistent()
	create := 'CREATE TABLE data(value INTEGER); INSERT INTO data VALUES(42);'
	source.exec(&create) or { panic(err) }
	destination := open_memory(none)
	source.backup_main(&destination) or { panic(err) }
	query := 'SELECT value FROM data'
	assert destination.select_i64(&query) or { panic(err) } == 42
}

fn test_shared_memory_and_failed_file_fallback() {
	name := 'zed_v_connection_shared_test'.to_owned()
	first := open_memory(&name)
	create := 'CREATE TABLE shared(value INTEGER); INSERT INTO shared VALUES(7)'
	first.exec(&create) or { panic(err) }
	second := open_memory(&name)
	assert name == 'zed_v_connection_shared_test'
	query := 'SELECT value FROM shared'
	assert second.select_i64(&query) or { panic(err) } == 7
	bad := '/nonexistent/zed_v/missing.sqlite'
	fallback := open_file(&bad)
	assert !fallback.persistent()
}

fn test_syntax_check_does_not_change_database() {
	connection := open_memory(none)
	good := 'ALTER TABLE test ADD x TEXT'
	bad := 'ALTER TABLE test AAD x TEXT'
	assert connection.sql_has_syntax_error(&good) == none
	assert connection.sql_has_syntax_error(&bad) != none
	missing := 'SELECT * FROM test'
	assert connection.sql_has_syntax_error(&missing) != none
	multiple := 'SELECT 1; SELECT FROM'
	issue := connection.sql_has_syntax_error(&multiple) or { panic('expected error') }
	assert issue.offset >= 9
}

fn test_alter_table_parser() {
	query_text := 'ALTER TABLE Foo RENAME COLUMN old TO new'
	parsed := parse_alter_table(&query_text) or { panic('alter') }
	assert parsed.table == 'foo' && parsed.column == 'old'
	drop := 'alter table foo drop column old'
	assert (parse_alter_table(&drop) or { panic('drop') }).column == 'old'
}

fn check_write(connection &Connection) bool { return connection.can_write() }

fn test_write_scope_and_invalid_nul() {
	mut connection := open_memory(none)
	assert connection.with_write[bool](check_write)
	assert !connection.can_write()
	bad := 'a\x00b'
	if _ := open(&bad, false) {
		assert false
	}
}

fn test_alter_table_unicode_whitespace() {
	query_text := 'alter table\u2003Foo rename column\u00a0old to new'
	parsed := parse_alter_table(&query_text) or { panic('alter') }
	assert parsed.table == 'foo'
	// Rust combines a byte-derived offset with chars().skip(), so Unicode
	// before the column shifts that scanner by its extra UTF-8 bytes.
	assert parsed.column == 'ld'
}
