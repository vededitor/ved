// SPDX-License-Identifier: GPL-3.0-or-later
// Exact SQL from the pinned primary Rust source.
module agentdb

pub const create_table_sql = 'CREATE TABLE IF NOT EXISTS threads (\n    id TEXT PRIMARY KEY,\n    summary TEXT NOT NULL,\n    updated_at TEXT NOT NULL,\n    data_type TEXT NOT NULL,\n    data BLOB NOT NULL\n)\n'
pub const add_parent_sql = 'ALTER TABLE threads ADD COLUMN parent_id TEXT\n'
pub const add_folders_sql = 'ALTER TABLE threads ADD COLUMN folder_paths TEXT;\nALTER TABLE threads ADD COLUMN folder_paths_order TEXT;\n'
pub const add_created_sql = 'ALTER TABLE threads ADD COLUMN created_at TEXT;\n'
pub const backfill_created_sql = 'UPDATE threads SET created_at = updated_at WHERE created_at IS NULL\n'
pub const create_index_sql = 'CREATE INDEX IF NOT EXISTS threads_list_metadata ON threads (\n    updated_at, created_at, id, parent_id, folder_paths, folder_paths_order, summary\n)\n'
pub const insert_thread_sql = 'INSERT INTO threads (id, parent_id, folder_paths, folder_paths_order, summary, updated_at, data_type, data, created_at)\nVALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)\nON CONFLICT(id) DO UPDATE SET\n    parent_id = excluded.parent_id,\n    folder_paths = excluded.folder_paths,\n    folder_paths_order = excluded.folder_paths_order,\n    summary = excluded.summary,\n    updated_at = excluded.updated_at,\n    data_type = excluded.data_type,\n    data = excluded.data\n'
pub const load_thread_sql = 'SELECT data_type, data FROM threads WHERE id = ? LIMIT 1\n'
pub const select_children_sql = 'SELECT id FROM threads WHERE parent_id = ?\n'
pub const delete_load_sql = 'SELECT data_type, data FROM threads WHERE id = ? LIMIT 1\n'
pub const delete_thread_sql = 'DELETE FROM threads WHERE id = ?\n'
pub const all_blobs_sql = 'SELECT data_type, data FROM threads\n'
pub const delete_all_sql = 'DELETE FROM threads\n'
pub const list_threads_query = 'SELECT id, parent_id, folder_paths, folder_paths_order, summary, updated_at, created_at FROM threads ORDER BY updated_at DESC, created_at DESC'
