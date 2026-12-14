// SPDX-License-Identifier: GPL-3.0-or-later
module agentdb

import modules.llm.languagemodelcore as modelcore
import sync.arc

/// In production, saves take real time (serialization, zstd, disk I/O) while
/// the user keeps typing, so new save requests routinely arrive mid-write.
/// The test executor completes writes instantly, so tests use this gate to
/// hold a write in flight and interleave more save requests with it.
// These source comments describe the cfg(test) write gate, supplied by the test scheduler.
pub struct ThreadsDatabase {
pub:
	executor   arc.Arc[NativeExecutor]   @[required]
	connection arc.Arc[NativeConnection] @[required]
}

pub enum WorkKind {
	connect
	list
	load
	save
	delete_one
	delete_all
}

pub struct DatabaseWork implements Owned {
pub:
	kind WorkKind
mut:
	connections  []arc.Arc[NativeConnection]
	executors    []arc.Arc[NativeExecutor]
	id           string
	threads      []DbThread
	folder_paths PathList
}

pub struct WorkResult {
pub:
	databases []arc.Arc[ThreadsDatabase]
	metadata  []DbThreadMetadata
	loaded    []DbThread
}

pub fn connect(mut host Host) arc.Arc[NativeTask] {
	mut existing := host.global_database_tasks()
	if existing.len > 0 { return existing.pop() }
	mut executor := host.background_executor()
	defer { executor.drop() }
	task := host.spawn_database_work(&executor, DatabaseWork{ kind: .connect, executors: [executor.clone()] })
	host.set_global_database_task(task.clone())
	return task
}

fn execute_sql(connection &arc.Arc[NativeConnection], query_text &string, mut host Host) ! {
	mut prepared := host.prepare(connection, query_text)!
	defer { prepared.drop() }
	host.execute(&prepared, [])!
}

fn create_threads_table(connection &arc.Arc[NativeConnection], mut host Host) ! {
	mut prepared := host.prepare(connection, &create_table_sql)!
	defer { prepared.drop() }
	host.execute(&prepared, []) or { return error('Failed to create threads table: ${err}') }
}

pub fn new_database(executor arc.Arc[NativeExecutor], mut host Host) !ThreadsDatabase {
	mut connection := open_connection(mut host)!
	defer { connection.drop() }
	create_threads_table(&connection, mut host)!
	execute_sql(&connection, &add_parent_sql, mut host) or {}
	execute_sql(&connection, &add_folders_sql, mut host) or {}
	mut added_created := true
	execute_sql(&connection, &add_created_sql, mut host) or { added_created = false }
	if added_created { execute_sql(&connection, &backfill_created_sql, mut host)! }
	// The columns added above are stored after the `data` blob, so reading
	// them from the table walks every thread's overflow pages. This index
	// covers `LIST_THREADS_QUERY`, so listing threads never touches the blobs.
	execute_sql(&connection, &create_index_sql, mut host) or { host.warn('Failed to create threads list index: ${err}') }
	return ThreadsDatabase{ executor: executor, connection: connection.clone() }
}

fn open_connection(mut host Host) !arc.Arc[NativeConnection] {
	if host.stateless() {
		name := 'THREAD_FALLBACK_DB'
		return host.open_memory(&name)!
	}
	if test_name := host.test_support_name() {
		// rust stores the name of the test on the current thread.
		// We use this to automatically create a database that will
		// be shared within the test (for the test_retrieve_old_thread)
		// but not with concurrent tests.
		name := 'THREAD_FALLBACK_${test_name}'
		return host.open_memory(&name)!
	}
	data_dir := host.data_directory()
	child := 'threads'
	directory := host.join_path(&data_dir, &child)
	host.create_directory_all(&directory)!
	filename := 'threads.db'
	path := host.join_path(&directory, &filename)
	return host.open_file(&path)!
}

pub fn (db &ThreadsDatabase) list_threads(mut host Host) arc.Arc[NativeTask] {
	return host.spawn_database_work(&db.executor, DatabaseWork{ kind: .list, connections: [db.connection.clone()] })
}

pub fn (db &ThreadsDatabase) load_thread(id string, mut host Host) arc.Arc[NativeTask] {
	return host.spawn_database_work(&db.executor, DatabaseWork{ kind: .load, connections: [db.connection.clone()], id: id })
}

pub fn (db &ThreadsDatabase) save_thread(id string, saved DbThread, folder_paths PathList, mut host Host) arc.Arc[NativeTask] {
	return host.spawn_database_work(&db.executor, DatabaseWork{ kind: .save, connections: [db.connection.clone()], id: id, threads: [saved], folder_paths: folder_paths })
}

pub fn (db &ThreadsDatabase) delete_thread(id string, mut host Host) arc.Arc[NativeTask] {
	return host.spawn_database_work(&db.executor, DatabaseWork{ kind: .delete_one, connections: [db.connection.clone()], id: id })
}

pub fn (db &ThreadsDatabase) delete_threads(mut host Host) arc.Arc[NativeTask] {
	return host.spawn_database_work(&db.executor, DatabaseWork{ kind: .delete_all, connections: [db.connection.clone()] })
}

// Called exactly once by the imported background scheduler. Moving this work
// item transfers every connection, executor, thread and path capture.
pub fn run_database_work(input DatabaseWork, mut host Host) !WorkResult {
	mut work := input
	if work.kind == .connect {
		executor := work.executors.pop()
		db := new_database(executor, mut host)!
		return WorkResult{ databases: [arc.new(db)] }
	}
	mut connection := work.connections.pop()
	defer { connection.drop() }
	match work.kind {
		.connect {}
		.list { return WorkResult{ metadata: list_threads_sync(&connection, mut host)! } }
		.load { return WorkResult{ loaded: load_thread_sync(&connection, &work.id, mut host)! } }
		.save {
			saved := work.threads.pop()
			save_thread_sync(&connection, work.id, saved, &work.folder_paths, mut host)!
		}
		.delete_one {
			paths := delete_thread_rows(&connection, &work.id, mut host)!
			for index in 0 .. paths.len {
				remove_sandboxed_terminal_temp_dir(&paths[index], mut host)
			}
		}
		.delete_all {
			paths := delete_all_rows(&connection, mut host)!
			for index in 0 .. paths.len {
				remove_sandboxed_terminal_temp_dir(&paths[index], mut host)
			}
		}
	}
	return WorkResult{}
}

pub fn save_thread_sync(connection &arc.Arc[NativeConnection], id string, saved DbThread, folder_paths &PathList, mut host Host) ! {
	title := saved.title.str()
	updated_at := host.datetime_to_rfc3339(saved.updated_at)
	parent_id := if context := saved.subagent_context {
		SqlValue(context.parent_thread_id.clone())
	} else {
		SqlValue(SqlNull{})
	}
	serialized := host.serialize_paths(folder_paths)
	folder_value := if folder_paths.paths.len == 0 {
		SqlValue(SqlNull{})
	} else {
		SqlValue(serialized.paths)
	}
	order_value := if folder_paths.paths.len == 0 {
		SqlValue(SqlNull{})
	} else {
		SqlValue(serialized.order)
	}
	json := host.encode_db_thread(&saved, &db_thread_version)!
	compressed := host.compress(json, 3)!
	mut guard := host.lock_connection(connection)!
	defer { guard.drop() }
	mut insert := host.prepare(connection, &insert_thread_sql)!
	defer { insert.drop() }
	// Use the thread's updated_at as created_at for new threads.
	// This ensures the creation time reflects when the thread was conceptually
	// created, not when it was saved to the database.
	created_at := updated_at.clone()
	host.execute(&insert, [SqlValue(id), parent_id, folder_value, order_value, SqlValue(title),
		SqlValue(updated_at), SqlValue('zstd'.to_owned()), SqlValue(compressed), SqlValue(created_at)])!
}

fn list_threads_sync(connection &arc.Arc[NativeConnection], mut host Host) ![]DbThreadMetadata {
	mut guard := host.lock_connection(connection)!
	defer { guard.drop() }
	mut query_statement := host.prepare(connection, &list_threads_query)!
	defer { query_statement.drop() }
	rows := host.query_metadata(&query_statement)!
	mut threads := []DbThreadMetadata{}
	for index in 0 .. rows.len {
		row := &rows[index]
		folders := if paths := row.folder_paths {
			order := if stored_order := row.folder_paths_order {
				stored_order.clone()
			} else {
				''.to_owned()
			}
			host.deserialize_paths(paths.clone(), order)
		} else {
			PathList{}
		}
		created := if value := row.created_at {
			?DateTime(host.datetime_from_rfc3339(&value)!)
		} else {
			?DateTime(none)
		}
		updated := host.datetime_from_rfc3339(&row.updated_at)!
		threads << DbThreadMetadata{ id: row.id.clone(), parent_session_id: if parent := row.parent_id {
			parent.clone()
		} else {
			none
		}, title: modelcore.shared_string(row.summary.clone()), updated_at: updated, created_at: created, folder_paths: folders }
	}
	return threads
}

fn load_thread_sync(connection &arc.Arc[NativeConnection], id &string, mut host Host) ![]DbThread {
	mut guard := host.lock_connection(connection)!
	defer { guard.drop() }
	mut query_statement := host.prepare(connection, &load_thread_sql)!
	defer { query_statement.drop() }
	rows := host.query_blobs(&query_statement, [SqlValue(id.clone())])!
	if rows.len == 0 { return []DbThread{} }
	kind := data_type_from_string(&rows[0].data_type)!
	saved := deserialize_thread(kind, rows[0].data.clone(), mut host)!
	return [saved]
}

pub fn deserialize_thread(kind DataType, data []u8, mut host Host) !DbThread {
	mut encoded := CodecBytes{ data: data }
	defer { encoded.drop() }
	if kind == .zstd {
		mut decompressed := CodecBytes{ data: host.decompress(&encoded.data)! }
		defer { decompressed.drop() }
		return thread_from_json(&decompressed.data, mut host)!
	}
	return thread_from_json(&encoded.data, mut host)!
}

fn owned_temp_directory(saved &DbThread) ?string {
	if path := saved.sandboxed_terminal_temp_dir { return path.clone() }
	return none
}

fn sandboxed_terminal_temp_dir(kind DataType, data []u8, mut host Host) ?string {
	saved := deserialize_thread(kind, data, mut host) or {
		host.warn('failed to deserialize thread before deleting it: ${err}')
		return none
	}
	return owned_temp_directory(&saved)
}

fn remove_sandboxed_terminal_temp_dir(path &string, mut host Host) {
	host.remove_directory_all(path) or {
		host.warn('failed to remove sandboxed terminal temp directory ${*path}: ${err}')
		return
	}
}

fn delete_thread_rows(connection &arc.Arc[NativeConnection], id &string, mut host Host) ![]string {
	mut guard := host.lock_connection(connection)!
	defer { guard.drop() }
	mut children_query := host.prepare(connection, &select_children_sql)!
	defer { children_query.drop() }
	// Collect target thread together with all of its transitive
	// subagent threads
	mut ids := [id.clone()]
	mut frontier := [id.clone()]
	for frontier.len > 0 {
		parent := frontier.pop()
		children := host.query_ids(&children_query, parent)!
		for index in 0 .. children.len {
			ids << children[index].clone()
			frontier << children[index].clone()
		}
	}
	mut query_statement := host.prepare(connection, &delete_load_sql)!
	defer { query_statement.drop() }
	mut delete := host.prepare(connection, &delete_thread_sql)!
	defer { delete.drop() }
	mut directories := []string{}
	for index in 0 .. ids.len {
		rows := host.query_blobs(&query_statement, [SqlValue(ids[index].clone())])!
		if rows.len > 0 {
			kind := data_type_from_string(&rows[0].data_type)!
			if directory := sandboxed_terminal_temp_dir(kind, rows[0].data.clone(), mut host) {
				directories << directory
			}
		}
		host.execute(&delete, [SqlValue(ids[index].clone())])!
	}
	return directories
}

fn delete_all_rows(connection &arc.Arc[NativeConnection], mut host Host) ![]string {
	mut guard := host.lock_connection(connection)!
	defer { guard.drop() }
	mut query_statement := host.prepare(connection, &all_blobs_sql)!
	defer { query_statement.drop() }
	rows := host.query_blobs(&query_statement, [])!
	// The imported SQL Column conversion validates every row before iteration.
	mut data_types := []DataType{cap: rows.len}
	for row_index in 0 .. rows.len {
		data_types << data_type_from_string(&rows[row_index].data_type)!
	}

	mut directories := []string{}
	for index in 0 .. rows.len {
		kind := data_types[index]
		if directory := sandboxed_terminal_temp_dir(kind, rows[index].data.clone(), mut host) {
			directories << directory
		}
	}
	mut delete := host.prepare(connection, &delete_all_sql)!
	defer { delete.drop() }
	host.execute(&delete, [])!
	return directories
}
