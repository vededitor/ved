// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/collab/src/db/queries/servers.rs.
module collabservers

// All statements in a transaction must use the same connection. Parameters
// are bound in numbered order. Query results have one non-null ID column.
pub interface Backend {
mut:
	query_ids(statement string, params []string) ![]i64
	execute(statement string, params []string) !i64
}

pub struct Database implements Owned {
pub mut:
	backend Backend
}

pub struct ResourceIds implements Owned {
pub:
	room_ids []i64
	channel_ids []i64
}

pub fn new_database(backend Backend) Database {
	return Database{backend: backend}
}

fn (mut db Database) rollback() {
	db.backend.execute('ROLLBACK', []) or {}
}

pub fn (mut db Database) create_server(environment &string) !i64 {
	db.backend.execute('BEGIN', [])!
	mut committed := false
	defer { if !committed { db.rollback() } }
	ids := db.backend.query_ids(r'INSERT INTO servers (environment) VALUES ($1) RETURNING id',
		[environment.clone()])!
	if ids.len != 1 { return error('expected one inserted server ID') }
	db.backend.execute('COMMIT', [])!
	committed = true
	return ids[0]
}

// Called inside the caller's transaction, sharing its snapshot of stale IDs.
pub fn (mut db Database) stale_server_ids(environment &string, new_server_id i64) ![]i64 {
	return db.backend.query_ids(r'SELECT id FROM servers WHERE environment = $1 AND id <> $2',
		[environment.clone(), new_server_id.str()])!
}

fn bindings(ids &[]i64) (string, []string) {
	mut slots := []string{cap: ids.len}
	mut params := []string{cap: ids.len}
	for i, id in ids {
		slots << '$' + (i + 1).str()
		params << (*id).str()
	}
	return slots.join(', '), params
}

pub fn (mut db Database) stale_server_resource_ids(environment &string, new_server_id i64) !ResourceIds {
	db.backend.execute('BEGIN', [])!
	mut committed := false
	defer { if !committed { db.rollback() } }
	ids := db.stale_server_ids(environment, new_server_id)!
	mut result := ResourceIds{}
	if ids.len > 0 {
		slots, params := bindings(&ids)
		rooms := db.backend.query_ids('SELECT DISTINCT room_id FROM room_participants
			WHERE answering_connection_server_id IN (${slots})', params.clone())!
		channels := db.backend.query_ids('SELECT DISTINCT channel_id FROM channel_buffer_collaborators
			WHERE connection_server_id IN (${slots})', params)!
		result = ResourceIds{room_ids: rooms, channel_ids: channels}
	}
	db.backend.execute('COMMIT', [])!
	committed = true
	return result
}

pub fn (mut db Database) delete_stale_channel_chat_participants(environment &string, new_server_id i64) ! {
	db.backend.execute('BEGIN', [])!
	mut committed := false
	defer { if !committed { db.rollback() } }
	ids := db.stale_server_ids(environment, new_server_id)!
	if ids.len > 0 {
		slots, params := bindings(&ids)
		db.backend.execute('DELETE FROM channel_chat_participants
			WHERE connection_server_id IN (${slots})', params)!
	}
	db.backend.execute('COMMIT', [])!
	committed = true
}

const delete_entries = r'DELETE FROM worktree_entries WHERE (project_id, worktree_id, id) IN (
	SELECT w.project_id, w.worktree_id, w.id FROM worktree_entries w
	INNER JOIN projects p ON p.id = w.project_id
	WHERE p.host_connection_server_id <> $1 LIMIT 10000)'

// The source limits the inner selection, then removes every status for the
// selected projects. A single project can therefore delete over 10,000 rows.
const delete_statuses = r'DELETE FROM project_repository_statuses WHERE project_id IN (
	SELECT s.project_id FROM project_repository_statuses s
	INNER JOIN projects p ON p.id = s.project_id
	WHERE p.host_connection_server_id <> $1 LIMIT 10000)'

pub fn (mut db Database) clear_old_worktree_entries(server_id i64) ! {
	db.backend.execute('BEGIN', [])!
	mut committed := false
	defer { if !committed { db.rollback() } }
	for statement in [delete_entries, delete_statuses] {
		for {
			affected := db.backend.execute(statement.clone(), [server_id.str()])!
			if affected == 0 { break }
		}
	}
	db.backend.execute('COMMIT', [])!
	committed = true
}

pub fn (mut db Database) delete_stale_servers(environment &string, new_server_id i64) ! {
	db.backend.execute('BEGIN', [])!
	mut committed := false
	defer { if !committed { db.rollback() } }
	db.backend.execute(r'DELETE FROM servers WHERE environment = $1 AND id <> $2',
		[environment.clone(), new_server_id.str()])!
	db.backend.execute('COMMIT', [])!
	committed = true
}
