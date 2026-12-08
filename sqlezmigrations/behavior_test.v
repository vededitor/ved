module sqlezmigrations

import sync.arc

// A deterministic formatter fixture exercises the adapter contract, including
// version-dependent canonicalization. Production requires the sqlformat adapter.
fn fixture_formatter(query_text &string) !string {
	return query_text.trim_space().replace('CREATE  TABLE', 'CREATE TABLE').replace(' (', '(')
}

fn unavailable_formatter(_ &string) !string { return error('formatter unavailable') }

fn read_rows(connection &Connection, query &string) []Row {
	bindings := []string{}
	return connection.query_rows(query, &bindings) or { panic(err) }
}

fn test_migrations_store_once_append_and_execute_multiple_statements() {
	connection := open_memory(fixture_formatter) or { panic(err) }
	mut policy := RejectChanges{}
	domain := 'test'
	first := ['CREATE TABLE data(value TEXT); INSERT INTO data VALUES (\'first\');']
	connection.migrate(&domain, &first, mut policy) or { panic(err) }
	delete := 'DELETE FROM data'
	connection.eager_exec(&delete) or { panic(err) }
	connection.migrate(&domain, &first, mut policy) or { panic(err) }
	query := 'SELECT * FROM data'
	assert read_rows(&connection, &query).len == 0
	second := [first[0].clone(), 'INSERT INTO data VALUES (\'second\'); CREATE TABLE extra(id INTEGER);']
	connection.migrate(&domain, &second, mut policy) or { panic(err) }
	data := read_rows(&connection, &query)
	assert data.len == 1 && data[0].values[0] == 'second'
	count_query := 'SELECT COUNT(*) FROM migrations WHERE domain = \'test\''
	stored := read_rows(&connection, &count_query)
	assert stored[0].values[0] == '2'
}

struct AcceptChange { mut: indexes []int stored []string proposed []string }
fn (mut policy AcceptChange) allow_change(index int, stored &string, proposed &string) bool {
	policy.indexes << index
	policy.stored << stored.clone()
	policy.proposed << proposed.clone()
	return true
}

fn test_normalized_old_text_and_approved_changes_do_not_reapply_or_overwrite() {
	connection := open_memory(fixture_formatter) or { panic(err) }
	mut reject := RejectChanges{}
	domain := 'schema'
	first := ['CREATE TABLE data(id INTEGER)']
	connection.migrate(&domain, &first, mut reject) or { panic(err) }
	reformatted := ['CREATE  TABLE data (id INTEGER)']
	connection.migrate(&domain, &reformatted, mut reject) or { panic(err) }
	changed := ['CREATE TABLE something_else(id INTEGER)']
	mut accept := AcceptChange{}
	connection.migrate(&domain, &changed, mut accept) or { panic(err) }
	assert accept.indexes == [0]
	assert accept.stored == ['CREATE TABLE data(id INTEGER)']
	assert accept.proposed == ['CREATE TABLE something_else(id INTEGER)']
	query := 'SELECT migration FROM migrations'
	stored := read_rows(&connection, &query)
	assert stored[0].values[0] == first[0]
	table := 'SELECT name FROM sqlite_schema WHERE name = \'something_else\''
	assert read_rows(&connection, &table).len == 0
}

fn test_changed_migration_error_and_sql_failure_roll_back_entire_savepoint() {
	connection := open_memory(fixture_formatter) or { panic(err) }
	mut policy := RejectChanges{}
	domain := 'schema'
	first := ['CREATE TABLE original(id INTEGER)']
	connection.migrate(&domain, &first, mut policy) or { panic(err) }
	changed := ['CREATE TABLE replacement(id INTEGER)']
	mut rejected := false
	connection.migrate(&domain, &changed, mut policy) or {
		rejected = true
		assert err.msg().contains('Migration changed for schema at step 0')
		assert err.msg().contains('Stored migration:\nCREATE TABLE original(id INTEGER)')
	}
	assert rejected
	other := 'failed'
	failing := ['CREATE TABLE rollback_me(id INTEGER)', 'invalid SQL']
	mut failed := false
	connection.migrate(&other, &failing, mut policy) or { failed = true }
	assert failed
	query := 'SELECT name FROM sqlite_schema WHERE name = \'rollback_me\''
	assert read_rows(&connection, &query).len == 0
	count := 'SELECT migration FROM migrations WHERE domain = \'failed\''
	assert read_rows(&connection, &count).len == 0
}

fn test_orphan_cleanup_preserves_valid_and_null_foreign_keys() {
	connection := open_memory(fixture_formatter) or { panic(err) }
	mut policy := RejectChanges{}
	domain := 'relationships'
	migrations := ['CREATE TABLE parents(id INTEGER PRIMARY KEY); CREATE TABLE children(parent_id INTEGER REFERENCES parents(id)); INSERT INTO parents VALUES (1); INSERT INTO children VALUES (1), (2), (NULL);']
	connection.migrate(&domain, &migrations, mut policy) or { panic(err) }
	query := 'SELECT COUNT(*) FROM children'
	actual := read_rows(&connection, &query)
	assert actual[0].values[0] == '2'
	check := 'PRAGMA foreign_key_check'
	assert read_rows(&connection, &check).len == 0
}

fn test_formatter_failure_rolls_back_setup_and_nul_is_rejected() {
	connection := open_memory(unavailable_formatter) or { panic(err) }
	mut policy := RejectChanges{}
	domain := 'unformatted'
	migrations := ['CREATE TABLE data(id INTEGER)']
	mut failed := false
	connection.migrate(&domain, &migrations, mut policy) or { failed = true; assert err.msg() == 'formatter unavailable' }
	assert failed
	query := 'SELECT name FROM sqlite_schema WHERE name = \'migrations\''
	assert read_rows(&connection, &query).len == 0
	nul := 'SELECT 1\x00; SELECT 2'
	mut nul_failed := false
	connection.eager_exec(&nul) or { nul_failed = true; assert err.msg().starts_with('Error creating cstr') }
	assert nul_failed
}

fn test_insert_is_prepared_before_loop_even_when_no_migrations_are_requested() {
	connection := open_memory(fixture_formatter) or { panic(err) }
	view := "CREATE VIEW migrations AS SELECT 'domain' AS domain, 0 AS step, 'text' AS migration WHERE 0"
	connection.eager_exec(&view) or { panic(err) }
	mut policy := RejectChanges{}
	domain := 'domain'
	empty := []string{}
	mut failed := false
	connection.migrate(&domain, &empty, mut policy) or {
		failed = true
		assert err.msg().contains('cannot modify migrations because it is a view')
	}
	assert failed
	query := 'SELECT COUNT(*) FROM migrations'
	data := read_rows(&connection, &query)
	assert data[0].values[0] == '0'
}

fn test_native_database_closes_exactly_once_after_rows_outlive_statement() {
	result := detached_rows()
	assert result.rows[0].values[0] == 'owned cell'
	assert result.observer.load() == 1
}

struct DetachedRows { rows []Row observer arc.Atomic[int] }

fn detached_rows() DetachedRows {
	connection := open_memory(fixture_formatter) or { panic(err) }
	query := "SELECT 'owned cell'"
	result := read_rows(&connection, &query)
	observer := connection.close_observer()
	return DetachedRows{rows: result, observer: observer}
}
