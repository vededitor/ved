// SPDX-License-Identifier: GPL-3.0-or-later
module terminalthreadmetadata

import modules.agent.threadmetadatastore as meta

pub const database_name = 'TerminalThreadMetadataDb'
pub const create_table_sql = 'CREATE TABLE IF NOT EXISTS sidebar_terminal_threads(terminal_id TEXT PRIMARY KEY, title TEXT NOT NULL, custom_title TEXT, created_at TEXT NOT NULL, working_directory TEXT, folder_paths TEXT, folder_paths_order TEXT, main_worktree_paths TEXT, main_worktree_paths_order TEXT, remote_connection TEXT) STRICT;'
pub const add_delta_clones_sql = 'ALTER TABLE sidebar_terminal_threads ADD COLUMN delta_clones TEXT;'
pub const list_sql = 'SELECT terminal_id, title, custom_title, created_at, working_directory, folder_paths, folder_paths_order, main_worktree_paths, main_worktree_paths_order, remote_connection, delta_clones FROM sidebar_terminal_threads ORDER BY created_at DESC'
pub const save_sql = 'INSERT INTO sidebar_terminal_threads(terminal_id, title, custom_title, created_at, working_directory, folder_paths, folder_paths_order, main_worktree_paths, main_worktree_paths_order, remote_connection, delta_clones) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11) ON CONFLICT(terminal_id) DO UPDATE SET title = excluded.title, custom_title = excluded.custom_title, created_at = excluded.created_at, working_directory = excluded.working_directory, folder_paths = excluded.folder_paths, folder_paths_order = excluded.folder_paths_order, main_worktree_paths = excluded.main_worktree_paths, main_worktree_paths_order = excluded.main_worktree_paths_order, remote_connection = excluded.remote_connection, delta_clones = excluded.delta_clones'
pub const delete_sql = 'DELETE FROM sidebar_terminal_threads WHERE terminal_id = ?'

pub fn schema_migrations() []string { return [create_table_sql, add_delta_clones_sql] }

pub struct TerminalThreadMetadataDb implements Owned, IClone {
pub:
	connection meta.NativeHandle
}

pub struct DatabaseTask implements Owned {
pub:
	connection meta.NativeHandle
	task_id    u64
	plan       meta.SqlPlan
}

pub interface DatabaseRuntime {
mut:
	execute(connection &meta.NativeHandle, plan &meta.SqlPlan) ![]meta.SqlRow
}

pub fn (task DatabaseTask) run(mut runtime DatabaseRuntime) ![]meta.SqlRow {
	return run_database_task(task, mut runtime)!
}

fn run_database_task(task DatabaseTask, mut runtime DatabaseRuntime) ![]meta.SqlRow {
	return runtime.execute(&task.connection, &task.plan)!
}

pub fn (db &TerminalThreadMetadataDb) list(task_id u64) DatabaseTask {
	return DatabaseTask{ connection: db.connection.clone(), task_id: task_id, plan: meta.SqlPlan{ statements: [meta.SqlStatement{ sql: list_sql }], output: .metadata } }
}

fn sql_optional_text(value ?string) meta.SqlValue {
	if text := value { return meta.sql_text(text.clone()) }
	return meta.SqlValue{}
}

pub fn (db &TerminalThreadMetadataDb) save(row TerminalThreadMetadata, adapters &meta.SiblingAdapters) !DatabaseTask {
	serialized := meta.serialize_paths(row.folder_paths())
	main_serialized := meta.serialize_paths(row.main_worktree_paths())
	has_folders := meta.paths_copy(row.folder_paths()).len > 0
	has_mains := meta.paths_copy(row.main_worktree_paths()).len > 0
	mut remote := meta.SqlValue{}
	remotes := meta.remote_snapshot(&row.remote_connection)
	if remotes.len > 0 {
		remote = meta.sql_text(adapters.encode_remote(&remotes[0]) or { return error('serialize terminal thread remote connection: ${err}') })
	}
	delta := meta.serialized_delta_clones(&row.worktree_paths)
	bindings := [meta.sql_text(row.terminal_id.to_key_string()), meta.sql_text(row.title.clone()),
		sql_optional_text(row.custom_title), meta.sql_text(meta.timestamp_rfc3339(row.created_at)),
		sql_optional_text(row.working_directory),
		if has_folders { meta.sql_text(serialized.paths.clone()) } else { meta.SqlValue{} },
		if has_folders { meta.sql_text(serialized.order.clone()) } else { meta.SqlValue{} },
		if has_mains { meta.sql_text(main_serialized.paths.clone()) } else { meta.SqlValue{} },
		if has_mains { meta.sql_text(main_serialized.order.clone()) } else { meta.SqlValue{} },
		remote, meta.sql_optional_text(&delta)]
	return DatabaseTask{ connection: db.connection.clone(), plan: meta.SqlPlan{ write: true, statements: [meta.SqlStatement{ sql: save_sql, bindings: bindings }] } }
}

pub fn (db &TerminalThreadMetadataDb) delete(id TerminalId) DatabaseTask {
	return DatabaseTask{ connection: db.connection.clone(), plan: meta.SqlPlan{ write: true, statements: [meta.SqlStatement{ sql: delete_sql, bindings: [meta.sql_text(id.to_key_string())] }] } }
}

fn column_text(row &meta.SqlRow, index int) !string {
	if index < 0 || index >= row.values.len || row.values[index].kind != .text {
		return error('expected text at SQL column ${index}')
	}
	return row.values[index].text.clone()
}

fn column_optional_text(row &meta.SqlRow, index int) !meta.OptionalText {
	if index < 0 || index >= row.values.len { return error('missing SQL column ${index}') }
	if row.values[index].kind == .null { return meta.OptionalText{} }
	return meta.some_text(column_text(row, index)!)
}

fn optional_owned_text(value &meta.OptionalText) ?string {
	if meta.has_text(value) { return meta.optional_text_copy(value) }
	return none
}

fn non_blank_custom_title(value ?string) ?string {
	text := value or { return none }
	if whitespace_only(&text) { return none }
	return text
}

pub fn metadata_column(row &meta.SqlRow, start int, adapters &meta.SiblingAdapters) !(TerminalThreadMetadata, int) {
	id_text := column_text(row, start)!
	title := column_text(row, start + 1)!
	custom_text := column_optional_text(row, start + 2)!
	custom_title := non_blank_custom_title(optional_owned_text(&custom_text))
	created_at := column_text(row, start + 3)!
	working_text := column_optional_text(row, start + 4)!
	working_directory := optional_owned_text(&working_text)
	folders := column_optional_text(row, start + 5)!
	folder_order := column_optional_text(row, start + 6)!
	mains := column_optional_text(row, start + 7)!
	main_order := column_optional_text(row, start + 8)!
	remote_json := column_optional_text(row, start + 9)!
	delta := column_optional_text(row, start + 10)!
	mut remote := meta.OptionalRemote{}
	if meta.has_text(&remote_json) {
		remote = meta.some_remote(adapters.decode_remote(meta.optional_text_copy(&remote_json)) or { return error('deserialize terminal thread remote connection: ${err}') })
	}
	paths := meta.worktree_paths_from_columns(meta.WorktreePathColumns{ folder_paths: folders, folder_paths_order: folder_order, main_worktree_paths: mains, main_worktree_paths_order: main_order, delta_clones: delta, path_adapters: adapters.path_adapters })
	return TerminalThreadMetadata{ terminal_id: terminal_id_from_key_string(&id_text)!, title: title, custom_title: custom_title, created_at: meta.timestamp_parse(created_at)!, worktree_paths: paths, remote_connection: remote, working_directory: working_directory }, start + 11
}
