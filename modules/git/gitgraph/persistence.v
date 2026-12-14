// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

pub const log_source_all = 0
pub const log_source_branch = 1
pub const log_source_sha = 2
pub const log_source_path = 3
pub const log_order_date = 0
pub const log_order_topo = 1
pub const log_order_author_date = 2
pub const log_order_reverse = 3

pub struct SerializedGitGraphState implements IClone {
pub mut:
	log_source_type       ?int
	log_source_value      ?string
	log_order             ?int
	selected_sha          ?string
	search_query          ?string
	search_case_sensitive ?bool
	hidden_columns        ?int
}

pub struct SerializedGraphRecord implements IClone {
pub mut:
	repo_working_path string
	state             SerializedGitGraphState
}

pub struct DeserializeTask implements IClone {
pub mut:
	id        u64
	git_store StrongLease
	workspace WeakEntity
	record    SerializedGraphRecord
	done      bool
	error     ?string
	result    ?GitGraph
}

pub struct ProjectSnapshot {
pub:
	id           u64
	git_store_id u64
}

// Rust: git_graph.rs:5102 Domain NAME/MIGRATIONS, all four SQL macro bodies.
pub fn git_graph_database_name() string { return 'GitGraphsDb' }

pub fn git_graph_database_migrations() []string {
	return [
		'CREATE TABLE git_graphs (\n    workspace_id INTEGER,\n    item_id INTEGER UNIQUE,\n    is_open INTEGER DEFAULT FALSE,\n\n    PRIMARY KEY(workspace_id, item_id),\n    FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)\n    ON DELETE CASCADE\n) STRICT;',
		'ALTER TABLE git_graphs ADD COLUMN repo_working_path TEXT;',
		'ALTER TABLE git_graphs ADD COLUMN log_source_type TEXT;\nALTER TABLE git_graphs ADD COLUMN log_source_value TEXT;\nALTER TABLE git_graphs ADD COLUMN log_order TEXT;\nALTER TABLE git_graphs ADD COLUMN selected_sha TEXT;\nALTER TABLE git_graphs ADD COLUMN search_query TEXT;\nALTER TABLE git_graphs ADD COLUMN search_case_sensitive INTEGER;',
		'ALTER TABLE git_graphs ADD COLUMN hidden_columns INTEGER;',
	]
}

// Rust: git_graph.rs:5133 db::static_connection!(GitGraphsDb, [WorkspaceDb]).
pub fn register_git_graph_database(mut cx Host) {
	cx.request(NativeRequest{ operation: .register_database, text: git_graph_database_name(), strings: git_graph_database_migrations(), callback: 'static_connection;dependency=WorkspaceDb' })
}

// Rust: git_graph.rs:5145 serialize_log_source_type
pub fn serialize_log_source_type(source gitstore.LogSource) int {
	return match source.kind {
		.all { log_source_all }
		.branch { log_source_branch }
		.sha { log_source_sha }
		.path { log_source_path }
	}
}

// Rust: git_graph.rs:5154 serialize_log_source_value
pub fn serialize_log_source_value(source gitstore.LogSource) ?string {
	if source.kind == .all { return none }
	return source.value.clone()
}

// Rust: git_graph.rs:5163 serialize_log_order
pub fn serialize_log_order(order gitstore.LogOrder) int {
	return match order {
		.date_order { log_order_date }
		.topo_order { log_order_topo }
		.author_date_order { log_order_author_date }
		.reverse_chronological { log_order_reverse }
	}
}

// Rust: git_graph.rs:5172 deserialize_log_source
pub fn deserialize_log_source(state SerializedGitGraphState) gitstore.LogSource {
	kind := state.log_source_type or { return gitstore.LogSource{} }
	if kind == log_source_all { return gitstore.LogSource{} }
	value := state.log_source_value or { return gitstore.LogSource{} }
	match kind {
		log_source_branch { return gitstore.LogSource{ kind: .branch, value: value.clone() } }
		log_source_sha {
			oid := gitstore.oid_from_str(value) or { return gitstore.LogSource{} }
			return gitstore.LogSource{ kind: .sha, value: oid }
		}
		log_source_path {
			path := gitstore.repo_path_from_proto(value) or { return gitstore.LogSource{} }
			return gitstore.LogSource{ kind: .path, value: path }
		}
		else { return gitstore.LogSource{} }
	}
}

// Rust: git_graph.rs:5196 deserialize_log_order
pub fn deserialize_log_order(state SerializedGitGraphState) gitstore.LogOrder {
	kind := state.log_order or { return .date_order }
	return match kind {
		log_order_date { .date_order }
		log_order_topo { .topo_order }
		log_order_author_date { .author_date_order }
		log_order_reverse { .reverse_chronological }
		else { .date_order }
	}
}

// Rust: git_graph.rs:5206 hidden_column_bits
// The refs flag uses bit 5 for compatibility with previously persisted masks.
pub fn hidden_column_bits(source gitstore.LogSource) []int {
	return if source.kind == .path { [0, 1, 2, 3] } else { [5, 0, 1, 2, 3, 4] }
}

// Rust: git_graph.rs:5215 serialize_hidden_columns
pub fn serialize_hidden_columns(hidden []bool, column_bits []int) int {
	mut bits := 0
	for ix in 0 .. imin(hidden.len, column_bits.len) {
		if hidden[ix] { bits |= 1 << column_bits[ix] }
	}
	return bits
}

// Rust: git_graph.rs:5227 deserialize_hidden_columns
// Unknown bits are ignored and newly introduced columns default to visible.
pub fn deserialize_hidden_columns(bits int, column_bits []int) []bool {
	mut result := []bool{}
	for bit in column_bits { result << (bits & (1 << bit) != 0) }
	return result
}

// Rust: git_graph.rs:5248 query! SQL body and save_git_graph.
pub fn save_git_graph_sql() string {
	return 'INSERT OR REPLACE INTO git_graphs(\n    item_id, workspace_id, repo_working_path,\n    log_source_type, log_source_value, log_order,\n    selected_sha, search_query, search_case_sensitive,\n    hidden_columns\n)\nVALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
}

pub fn save_git_graph(item_id u64, workspace_id u64, record SerializedGraphRecord, mut cx Host) u64 {
	mut leases := []StrongLease{}
	if lease := cx.retain(cx.database_id) { leases << lease }
	return cx.request(NativeRequest{ operation: .database_save, object_id: cx.database_id, item_id: item_id, workspace_id: workspace_id, db_record: record.clone(), text: save_git_graph_sql(), leases: leases })
}

// Rust: git_graph.rs:5271 query! SQL body and get_git_graph.
pub fn get_git_graph_sql() string {
	return 'SELECT\n    repo_working_path,\n    log_source_type,\n    log_source_value,\n    log_order,\n    selected_sha,\n    search_query,\n    search_case_sensitive,\n    hidden_columns\nFROM git_graphs\nWHERE item_id = ? AND workspace_id = ?'
}

pub struct GraphQueryResult implements IClone {
pub:
	record ?SerializedGraphRecord
}

pub fn get_git_graph(item_id u64, workspace_id u64, mut cx Host) !GraphQueryResult {
	cx.request(NativeRequest{ operation: .database_get, object_id: cx.database_id, item_id: item_id, workspace_id: workspace_id, text: get_git_graph_sql() })
	key := '${workspace_id}:${item_id}'
	if failure := cx.database_failures[key] { return error(failure) }
	if row := cx.database_rows[key] { return GraphQueryResult{ record: row.clone() } }
	if !(cx.database_loaded_keys[key] or { false }) {
		return error('GitGraphsDb reader has not supplied this query result')
	}
	return GraphQueryResult{}
}

// Rust: git_graph.rs:4898 SerializableItem::serialized_item_kind
pub fn serialized_item_kind() string { return 'GitGraph' }

// Rust: git_graph.rs:4902 SerializableItem::cleanup
pub fn cleanup(workspace_id u64, alive_items []u64, mut cx Host) u64 {
	mut leases := []StrongLease{}
	if lease := cx.retain(cx.database_id) { leases << lease }
	return cx.request(NativeRequest{ operation: .delete_unloaded, object_id: cx.database_id, workspace_id: workspace_id, alive_items: alive_items.clone(), text: 'git_graphs', leases: leases })
}

// Rust: git_graph.rs:4917 SerializableItem::deserialize
pub fn deserialize(project_id u64, workspace WeakEntity, workspace_id u64, item_id u64, mut cx Host) DeserializeTask {
	maybe_record := get_git_graph(item_id, workspace_id, mut cx) or { return DeserializeTask{ done: true, error: 'No git graph to deserialize' } }
	record := maybe_record.record or { return DeserializeTask{ done: true, error: 'No git graph to deserialize' } }
	project := cx.projects[project_id] or { return DeserializeTask{ done: true, error: 'Project entity is unavailable' } }
	git_store := cx.retain(project.git_store_id) or { return DeserializeTask{ done: true, error: 'GitStore entity is unavailable' } }
	mut dependencies := []StrongLease{}
	// wait_for_initial_scan's future owns its project dependency across the await.
	if lease := cx.retain(project_id) { dependencies << lease }
	id := cx.request(NativeRequest{ operation: .wait_initial_scan, project_id: project_id, leases: dependencies, callback: 'advance_deserialize' })
	return DeserializeTask{ id: id, git_store: git_store, workspace: workspace, record: record.clone() }
}

pub fn (mut task DeserializeTask) advance_deserialize(mut cx Host) {
	if task.done { return }
	for reply in cx.take_replies(task.id) {
		if !reply.completed { continue }
		if failure := reply.error {
			task.error = failure.clone()
			task.done = true
		} else if !reply.window_alive {
			task.error = 'Window was released while restoring GitGraph'
			task.done = true
		} else {
			ids := (cx.store_repositories[task.git_store.object_id] or { []u64{} }).clone()
			mut repo_id := ?u64(none)
			for id in ids {
				if repo := cx.repositories[id] {
					if repo.work_directory_abs_path == task.record.repo_working_path {
						repo_id = id
						break
					}
				}
			}
			if id := repo_id {
				source := deserialize_log_source(task.record.state)
				mut graph := new_git_graph(id, task.git_store.object_id, task.workspace, source, mut cx) or {
					task.error = err.msg()
					task.done = true
					cx.finish_request(task.id, false)
					cx.release(task.git_store)
					return
				}
				graph.log_order = deserialize_log_order(task.record.state)
				if sha := task.record.state.selected_sha { graph.select_commit_by_sha(sha, mut cx) }
				if bits := task.record.state.hidden_columns {
					mask := deserialize_hidden_columns(bits, hidden_column_bits(graph.log_source.clone()))
					// Never restore an all-hidden mask, including corrupt saved data.
					if mask.any(!it) { graph.column_visibility = mask.clone() }
				}
				graph.search_state.case_sensitive = task.record.state.search_case_sensitive or { false }
				if query := task.record.state.search_query {
					if query != '' {
						graph.search_state.text = query.clone()
						cx.request(NativeRequest{ operation: .set_editor_text, object_id: graph.search_state.editor, text: query.clone() })
						graph.search(query, mut cx)
					}
				}
				task.result = graph.clone()
			} else {
				task.error = 'Repository not found for path: ${task.record.repo_working_path}'
			}
			task.done = true
		}
		cx.finish_request(task.id, false)
		cx.release(task.git_store)
		break
	}
}

pub fn (mut task DeserializeTask) cancel_deserialize(mut cx Host) {
	if !task.done {
		cx.finish_request(task.id, true)
		cx.release(task.git_store)
		task.done = true
		task.error = 'GitGraph restoration canceled'
	}
}

// Rust: git_graph.rs:5022 SerializableItem::serialize
pub fn (graph &GitGraph) serialize(workspace WorkspaceSnapshot, item_id u64, closing bool, mut cx Host) ?u64 {
	workspace_id := workspace.database_id or { return none }
	repo := graph.get_repository(cx) or { return none }
	mut selected_sha := ?string(none)
	if index := graph.selected_entry_idx {
		if index >= 0 && index < graph.graph_data.commits.len {
			selected_sha = graph.graph_data.commits[index].data.sha.clone()
		}
	}
	query := graph.search_state.text.clone()
	state := SerializedGitGraphState{
		log_source_type:       serialize_log_source_type(graph.log_source)
		log_source_value:      serialize_log_source_value(graph.log_source)
		log_order:             serialize_log_order(graph.log_order)
		selected_sha:          selected_sha
		search_query:          if query == '' {
			none
		} else {
			?string(query)
		}
		search_case_sensitive: graph.search_state.case_sensitive
		hidden_columns:        serialize_hidden_columns(graph.column_visibility, hidden_column_bits(graph.log_source.clone()))
	}
	return save_git_graph(item_id, workspace_id, SerializedGraphRecord{ repo_working_path: repo.work_directory_abs_path.clone(), state: state }, mut cx)
}

// Rust: git_graph.rs:5077 SerializableItem::should_serialize
pub fn (graph &GitGraph) should_serialize(event ItemEvent) bool {
	return event in [.update_tab, .edit]
}
