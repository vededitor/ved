// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module collabservers

import db.sqlite
import os

struct Fixture implements Drop {
mut:
	conn sqlite.DB
}

fn (mut f Fixture) drop() {
	if f.conn.is_open { f.conn.close() or {} }
}

fn (mut f Fixture) query_ids(statement string, params []string) ![]i64 {
	rows := f.conn.exec_param_many(statement, params)!
	mut ids := []i64{}
	for row in rows { ids << row.vals[0].i64() }
	return ids
}

fn (mut f Fixture) execute(statement string, params []string) !i64 {
	f.conn.exec_param_many(statement, params)!
	return f.conn.get_affected_rows_count()
}

fn database_for_test() !Database {
	$if libpq ? {
		conninfo := os.getenv('ZED_TEST_PG')
		if conninfo == '' { return error('expected isolated ZED_TEST_PG connection') }
		return connect_postgres(&conninfo)!
	} $else {
		return new_database(Fixture{conn: sqlite.connect(':memory:')!})
	}
}

fn fixture() !Database {
	mut db := database_for_test()!
	server_id := $if libpq ? { 'INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY' } $else { 'INTEGER PRIMARY KEY' }
	for statement in [
		'CREATE TEMP TABLE servers(id ${server_id}, environment TEXT NOT NULL)',
		'CREATE TEMP TABLE room_participants(room_id INTEGER, answering_connection_server_id INTEGER, calling_connection_server_id INTEGER)',
		'CREATE TEMP TABLE channel_buffer_collaborators(channel_id INTEGER, connection_server_id INTEGER)',
		'CREATE TEMP TABLE channel_chat_participants(connection_server_id INTEGER)',
		'CREATE TEMP TABLE projects(id INTEGER PRIMARY KEY, host_connection_server_id INTEGER)',
		'CREATE TEMP TABLE worktree_entries(project_id INTEGER, worktree_id INTEGER, id INTEGER, PRIMARY KEY(project_id, worktree_id, id))',
		'CREATE TEMP TABLE project_repository_statuses(project_id INTEGER, repository_id INTEGER)',
	] {
		db.backend.execute(statement.clone(), [])!
	}
	return db
}

fn test_environment_isolation_and_distinct_resources() {
	mut db := fixture()!
	env := "prod'eu"
	other := 'staging'
	assert db.create_server(&env)! == 1
	assert db.create_server(&env)! == 2
	assert db.create_server(&other)! == 3
	current := db.create_server(&env)!
	db.backend.execute('INSERT INTO room_participants VALUES (7,1,4),(7,2,4),(8,4,1),(9,3,1),(10,NULL,1)', [])!
	db.backend.execute('INSERT INTO channel_buffer_collaborators VALUES (12,1),(12,1),(13,2),(14,3),(15,4)', [])!
	db.backend.execute('INSERT INTO channel_chat_participants VALUES (1),(2),(3),(4)', [])!
	resources := db.stale_server_resource_ids(&env, current)!
	assert resources.room_ids == [i64(7)]
	assert resources.channel_ids.len == 2 && 12 in resources.channel_ids && 13 in resources.channel_ids
	db.delete_stale_channel_chat_participants(&env, current)!
	assert db.backend.query_ids('SELECT connection_server_id FROM channel_chat_participants ORDER BY 1', [])! == [i64(3), 4]
	db.delete_stale_servers(&env, current)!
	assert db.backend.query_ids('SELECT id FROM servers ORDER BY 1', [])! == [i64(3), 4]
	empty := db.stale_server_resource_ids(&env, current)!
	assert empty.room_ids.len == 0 && empty.channel_ids.len == 0
	db.delete_stale_channel_chat_participants(&env, current)!
	assert db.backend.query_ids('SELECT count(*) FROM channel_chat_participants', [])! == [i64(2)]
}

fn test_batched_cleanup_preserves_current_unhosted_and_unmatched_projects() {
	mut db := fixture()!
	db.backend.execute('INSERT INTO projects VALUES (1,1),(2,2),(3,NULL),(4,9)', [])!
	db.backend.execute('INSERT INTO worktree_entries VALUES (1,1,1),(2,1,1),(3,1,1),(4,1,1),(5,1,1)', [])!
	db.backend.execute('WITH RECURSIVE seq(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM seq WHERE n<10001)
		INSERT INTO worktree_entries SELECT 2,2,n FROM seq', [])!
	db.backend.execute('INSERT INTO project_repository_statuses VALUES (1,1),(2,1),(3,1),(4,1),(5,1)', [])!
	db.backend.execute('INSERT INTO project_repository_statuses SELECT 2,id FROM worktree_entries WHERE worktree_id=2', [])!
	db.clear_old_worktree_entries(1)!
	for table in ['worktree_entries', 'project_repository_statuses'] {
		assert db.backend.query_ids('SELECT project_id FROM ${table} ORDER BY 1', [])! == [i64(1), 3, 5]
	}
	db.clear_old_worktree_entries(1)!
}

fn test_cleanup_rolls_back_worktree_deletes_on_status_error() {
	mut db := fixture()!
	db.backend.execute('INSERT INTO projects VALUES (1,2)', [])!
	db.backend.execute('INSERT INTO worktree_entries VALUES (1,1,1)', [])!
	db.backend.execute('DROP TABLE project_repository_statuses', [])!
	mut failed := false
	db.clear_old_worktree_entries(1) or { failed = true }
	assert failed
	assert db.backend.query_ids('SELECT id FROM worktree_entries', [])! == [i64(1)]
	env := 'still usable'
	assert db.create_server(&env)! == 1
}
