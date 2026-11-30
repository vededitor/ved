// SPDX-License-Identifier: GPL-3.0-or-later
// Exact SQL from pinned thread_metadata_store.rs; whitespace is preserved.
module threadmetadatastore

pub const database_domain = 'ThreadMetadataDb'

pub fn schema_migrations() []string {
	return [
		'CREATE TABLE IF NOT EXISTS sidebar_threads(\n                session_id TEXT PRIMARY KEY,\n                agent_id TEXT,\n                title TEXT NOT NULL,\n                updated_at TEXT NOT NULL,\n                created_at TEXT,\n                folder_paths TEXT,\n                folder_paths_order TEXT\n            ) STRICT;',
		'ALTER TABLE sidebar_threads ADD COLUMN archived INTEGER DEFAULT 0',
		'ALTER TABLE sidebar_threads ADD COLUMN main_worktree_paths TEXT',
		'ALTER TABLE sidebar_threads ADD COLUMN main_worktree_paths_order TEXT',
		'CREATE TABLE IF NOT EXISTS archived_git_worktrees(\n                id INTEGER PRIMARY KEY,\n                worktree_path TEXT NOT NULL,\n                main_repo_path TEXT NOT NULL,\n                branch_name TEXT,\n                staged_commit_hash TEXT,\n                unstaged_commit_hash TEXT,\n                original_commit_hash TEXT\n            ) STRICT;\n\n            CREATE TABLE IF NOT EXISTS thread_archived_worktrees(\n                session_id TEXT NOT NULL,\n                archived_worktree_id INTEGER NOT NULL REFERENCES archived_git_worktrees(id),\n                PRIMARY KEY (session_id, archived_worktree_id)\n            ) STRICT;',
		'ALTER TABLE sidebar_threads ADD COLUMN remote_connection TEXT',
		'ALTER TABLE sidebar_threads ADD COLUMN thread_id BLOB',
		'UPDATE sidebar_threads SET thread_id = randomblob(16) WHERE thread_id IS NULL;\n\n            CREATE TABLE thread_archived_worktrees_v2(\n                thread_id BLOB NOT NULL,\n                archived_worktree_id INTEGER NOT NULL REFERENCES archived_git_worktrees(id),\n                PRIMARY KEY (thread_id, archived_worktree_id)\n            ) STRICT;\n\n            INSERT INTO thread_archived_worktrees_v2(thread_id, archived_worktree_id)\n            SELECT s.thread_id, t.archived_worktree_id\n            FROM thread_archived_worktrees t\n            JOIN sidebar_threads s ON s.session_id = t.session_id;\n\n            DROP TABLE thread_archived_worktrees;\n            ALTER TABLE thread_archived_worktrees_v2 RENAME TO thread_archived_worktrees;\n\n            CREATE TABLE sidebar_threads_v2(\n                thread_id BLOB PRIMARY KEY,\n                session_id TEXT,\n                agent_id TEXT,\n                title TEXT NOT NULL,\n                updated_at TEXT NOT NULL,\n                created_at TEXT,\n                folder_paths TEXT,\n                folder_paths_order TEXT,\n                archived INTEGER DEFAULT 0,\n                main_worktree_paths TEXT,\n                main_worktree_paths_order TEXT,\n                remote_connection TEXT\n            ) STRICT;\n\n            INSERT INTO sidebar_threads_v2(thread_id, session_id, agent_id, title, updated_at, created_at, folder_paths, folder_paths_order, archived, main_worktree_paths, main_worktree_paths_order, remote_connection)\n            SELECT thread_id, session_id, agent_id, title, updated_at, created_at, folder_paths, folder_paths_order, archived, main_worktree_paths, main_worktree_paths_order, remote_connection\n            FROM sidebar_threads;\n\n            DROP TABLE sidebar_threads;\n            ALTER TABLE sidebar_threads_v2 RENAME TO sidebar_threads;',
		'DELETE FROM thread_archived_worktrees\n            WHERE thread_id IN (\n                SELECT thread_id FROM sidebar_threads WHERE session_id IS NULL\n            );\n\n            DELETE FROM sidebar_threads WHERE session_id IS NULL;\n\n            DELETE FROM archived_git_worktrees\n            WHERE id NOT IN (\n                SELECT archived_worktree_id FROM thread_archived_worktrees\n            );',
		'ALTER TABLE sidebar_threads ADD COLUMN interacted_at TEXT;',
		'ALTER TABLE sidebar_threads ADD COLUMN title_override TEXT;',
		'ALTER TABLE sidebar_threads ADD COLUMN delta_clones TEXT;',
	]
}

pub const list_ids_query = 'SELECT thread_id FROM sidebar_threads ORDER BY updated_at DESC'
pub const list_query = 'SELECT thread_id, session_id, agent_id, title, updated_at, created_at, interacted_at, folder_paths, folder_paths_order, archived, main_worktree_paths, main_worktree_paths_order, remote_connection, title_override, delta_clones FROM sidebar_threads ORDER BY updated_at DESC'
pub const list_without_delta_query = 'SELECT thread_id, session_id, agent_id, title, updated_at, created_at, interacted_at, folder_paths, folder_paths_order, archived, main_worktree_paths, main_worktree_paths_order, remote_connection, title_override, NULL FROM sidebar_threads ORDER BY updated_at DESC'
pub const save_query = 'INSERT INTO sidebar_threads(thread_id, session_id, agent_id, title, updated_at, created_at, interacted_at, folder_paths, folder_paths_order, archived, main_worktree_paths, main_worktree_paths_order, remote_connection, title_override, delta_clones) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15) ON CONFLICT(thread_id) DO UPDATE SET session_id = excluded.session_id, agent_id = excluded.agent_id, title = excluded.title, updated_at = excluded.updated_at, created_at = excluded.created_at, interacted_at = excluded.interacted_at, folder_paths = excluded.folder_paths, folder_paths_order = excluded.folder_paths_order, archived = excluded.archived, main_worktree_paths = excluded.main_worktree_paths, main_worktree_paths_order = excluded.main_worktree_paths_order, remote_connection = excluded.remote_connection, title_override = excluded.title_override, delta_clones = excluded.delta_clones'
pub const delete_query = 'DELETE FROM sidebar_threads WHERE thread_id = ?'
pub const create_archived_query = 'INSERT INTO archived_git_worktrees(worktree_path, main_repo_path, branch_name, staged_commit_hash, unstaged_commit_hash, original_commit_hash) VALUES (?1, ?2, ?3, ?4, ?5, ?6) RETURNING id'
pub const link_archived_query = 'INSERT INTO thread_archived_worktrees(thread_id, archived_worktree_id) VALUES (?1, ?2)'
pub const get_archived_query = 'SELECT a.id, a.worktree_path, a.main_repo_path, a.branch_name, a.staged_commit_hash, a.unstaged_commit_hash, a.original_commit_hash FROM archived_git_worktrees a JOIN thread_archived_worktrees t ON a.id = t.archived_worktree_id WHERE t.thread_id = ?1'
pub const delete_archived_links_query = 'DELETE FROM thread_archived_worktrees WHERE archived_worktree_id = ?'
pub const delete_archived_query = 'DELETE FROM archived_git_worktrees WHERE id = ?'
pub const unlink_archived_query = 'DELETE FROM thread_archived_worktrees WHERE thread_id = ?'
pub const is_archived_referenced_query = 'SELECT COUNT(*) FROM thread_archived_worktrees WHERE archived_worktree_id = ?1'
pub const all_archived_branches_query = 'SELECT t.thread_id, a.worktree_path, a.branch_name FROM thread_archived_worktrees t JOIN archived_git_worktrees a ON a.id = t.archived_worktree_id WHERE a.branch_name IS NOT NULL ORDER BY a.id ASC'
