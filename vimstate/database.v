// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

pub const database_name = 'VimDb'
pub const migration_marks = 'CREATE TABLE vim_marks (workspace_id INTEGER, mark_name TEXT, path BLOB, value TEXT); CREATE UNIQUE INDEX idx_vim_marks ON vim_marks (workspace_id, mark_name, path);'
pub const migration_global_paths = 'CREATE TABLE vim_global_marks_paths (workspace_id INTEGER, mark_name TEXT, path BLOB); CREATE UNIQUE INDEX idx_vim_global_marks_paths ON vim_global_marks_paths(workspace_id, mark_name);'
pub const set_marks_sql = 'INSERT OR REPLACE INTO vim_marks (workspace_id, mark_name, path, value) VALUES (?, ?, ?, ?)'
pub const get_marks_sql = 'SELECT path, mark_name, value FROM vim_marks WHERE workspace_id = ?'
pub const delete_mark_sql = 'DELETE FROM vim_marks WHERE workspace_id = ? AND mark_name = ? AND path = ?'
pub const set_global_path_sql = 'INSERT OR REPLACE INTO vim_global_marks_paths (workspace_id, mark_name, path) VALUES (?, ?, ?)'
pub const get_global_paths_sql = 'SELECT mark_name, path FROM vim_global_marks_paths WHERE workspace_id = ?'
pub const delete_global_path_sql = 'DELETE FROM vim_global_marks_paths WHERE workspace_id = ? AND mark_name = ?'

pub fn register_database(host &Host) {
	host.register_database(DatabaseDomain{
		name:         database_name
		dependencies: ['WorkspaceDb']
		migrations:   [
			migration_marks,
			migration_global_paths,
		]
	})
}

fn sql_integer(value i64) SqlValue { return SqlValue{ kind: .integer, integer: value } }

fn sql_text(value string) SqlValue { return SqlValue{ kind: .text, text: value } }

fn sql_path(value arc.Arc[vimstate.PathValue]) SqlValue {
	return SqlValue{ kind: .path, paths: [value] }
}

pub fn (db &VimDb) set_marks(workspace_id i64, path arc.Arc[vimstate.PathValue], marks PointTable, host &Host) ! {
	defer {
		drop_owned(path)
		drop_owned(marks)
	}
	message := 'Setting path ${path.get().raw} for ${marks.entries.len} marks'
	host.log_debug(&message)
	lease := host.sql_write(db.connection.get())!
	defer { drop_owned(lease) }
	query := host.sql_prepare(&lease, &set_marks_sql)!
	defer { drop_owned(query) }
	for i in 0 .. marks.entries.len {
		entry := marks.entries[i].clone()
		defer { drop_owned(entry) }
		mut pairs := []PointPair{}
		for point in entry.points { pairs << PointPair{ row: point.row, column: point.column } }
		serialized := host.encode_pairs(&pairs)!
		bindings := [sql_integer(workspace_id), sql_text(entry.name.clone()), sql_path(path.clone()),
			sql_text(serialized)]
		host.sql_execute(&query, &bindings) or {
			drop_owned(bindings)
			return err
		}
		drop_owned(bindings)
	}
}

pub fn (db &VimDb) get_marks(workspace_id i64, host &Host) ![]SerializedMark {
	rows := host.sql_select_marks(db.connection.get(), &get_marks_sql, workspace_id)!
	defer { drop_owned(rows) }
	mut result := []SerializedMark{}
	for i in 0 .. rows.len {
		row := &rows[i]
		pairs := host.decode_pairs(&row.value) or {
			message := err.msg()
			host.log_error(&message)
			continue
		}
		mut points := []Point{}
		for pair in pairs { points << Point{ row: pair.row, column: pair.column } }
		result << SerializedMark{ path: row.path.clone(), name: row.name.clone(), points: points }
	}
	return result
}

pub fn (db &VimDb) delete_mark(workspace_id i64, path arc.Arc[vimstate.PathValue], name string, host &Host) ! {
	defer { drop_owned(path) }
	lease := host.sql_write(db.connection.get())!
	defer { drop_owned(lease) }
	query := host.sql_prepare(&lease, &delete_mark_sql)!
	defer { drop_owned(query) }
	bindings := [sql_integer(workspace_id), sql_text(name), sql_path(path.clone())]
	defer { drop_owned(bindings) }
	host.sql_execute(&query, &bindings)!
}

pub fn (db &VimDb) set_global_mark_path(workspace_id i64, name string, path arc.Arc[vimstate.PathValue], host &Host) ! {
	defer { drop_owned(path) }
	message := 'Setting global mark path ${path.get().raw} for ${name}'
	host.log_debug(&message)
	lease := host.sql_write(db.connection.get())!
	defer { drop_owned(lease) }
	query := host.sql_prepare(&lease, &set_global_path_sql)!
	defer { drop_owned(query) }
	bindings := [sql_integer(workspace_id), sql_text(name), sql_path(path.clone())]
	defer { drop_owned(bindings) }
	host.sql_execute(&query, &bindings)!
}

pub fn (db &VimDb) get_global_marks_paths(workspace_id i64, host &Host) ![]NamePath {
	return host.sql_select_paths(db.connection.get(), &get_global_paths_sql, workspace_id)
}

pub fn (db &VimDb) delete_global_marks_path(workspace_id i64, name string, host &Host) ! {
	lease := host.sql_write(db.connection.get())!
	defer { drop_owned(lease) }
	query := host.sql_prepare(&lease, &delete_global_path_sql)!
	defer { drop_owned(query) }
	bindings := [sql_integer(workspace_id), sql_text(name)]
	defer { drop_owned(bindings) }
	host.sql_execute(&query, &bindings)!
}

pub fn (job DatabaseJob) run(host &Host) ! {
	defer { drop_owned(job) }
	db := VimDb{ connection: job.connection.clone() }
	defer { drop_owned(db) }
	match job.kind {
		.set_marks {
			assert job.path.len == 1
			db.set_marks(job.workspace_id, job.path[0].clone(), job.marks.clone(), host)!
		}
		.delete_mark {
			assert job.path.len == 1
			db.delete_mark(job.workspace_id, job.path[0].clone(), job.name.clone(), host)!
		}
		.set_global_path {
			assert job.path.len == 1
			db.set_global_mark_path(job.workspace_id, job.name.clone(), job.path[0].clone(), host)!
		}
		.delete_global_path {
			db.delete_global_marks_path(job.workspace_id, job.name.clone(), host)!
		}
	}
}
