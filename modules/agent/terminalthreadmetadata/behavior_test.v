module terminalthreadmetadata

import modules.agent.threadmetadatastore as meta

#include "@VMODROOT/modules/agent/terminalthreadmetadata/fixture.h"

fn C.ttm_record_release(u64)
fn C.ttm_release_count(u64) int

fn record_native_release(_ meta.NativeKind, id u64) { C.ttm_record_release(id) }

fn fixture_id(value u8) TerminalId {
	return TerminalId(meta.ThreadId{ bytes: [16]u8{init: value} })
}

fn fixture_metadata(value u8, title string) TerminalThreadMetadata {
	return TerminalThreadMetadata{ terminal_id: fixture_id(value), title: title, worktree_paths: meta.worktree_paths_from_lists(meta.path_list(['/main']), meta.path_list(['/folder'])) or { panic(err) } }
}

fn fixture_task(id u64) meta.SharedTask {
	return meta.shared_task(meta.native_handle(id, .operation_task, no_native_release))
}

fn fixture_store() TerminalThreadMetadataStore {
	return new_store(TerminalThreadMetadataDb{ connection: meta.native_handle(1, .database, no_native_release) }, meta.native_handle(2, .operation_task, no_native_release), fixture_task(3))
}

fn test_title_prefix_preserves_unicode_bytes_and_whitespace() {
	title := '⚡  Run'
	prefix := terminal_title_prefix(&title) or { panic('prefix') }
	assert *prefix == '⚡  '
	assert *terminal_title_without_prefix(&title) == 'Run'
	for value in ['Run', ' ⚡ Run', '⚡Run', '⚡', 'ͅ Title', '四 Title'] {
		assert terminal_title_prefix(&value) == none
	}
	whole := '⚡ '
	assert *(terminal_title_prefix(&whole) or { panic('prefix') }) == whole
}

fn test_custom_titles_normalize_without_losing_prefix_or_spacing() {
	title := '⚡ Run'
	assert compose_terminal_thread_title(&title, 'Custom') == '⚡ Custom'
	assert compose_terminal_thread_title(&title, ' ') == title
	assert normalize_terminal_custom_title(&title, 'Run') == none
	assert normalize_terminal_custom_title(&title, ' ') == none
	assert normalize_terminal_custom_title(&title, '  Custom ') or { '' } == '  Custom '
	mut row := fixture_metadata(1, title)
	assert row.editable_title() == 'Run'
	row.custom_title = 'Edited'
	assert row.display_title() == '⚡ Edited' && row.editable_title() == 'Edited'
}

fn test_save_rename_indices_and_delete() {
	mut store := fixture_store()
	remote := meta.OptionalRemote{}
	folders := meta.path_list(['/folder'])
	mains := meta.path_list(['/main'])
	store.save(fixture_metadata(1, '⚡ Run'))
	assert store.entries().len == 1 && store.notifications == 1
	assert store.entries_for_path(&folders, &remote).len == 1
	assert store.entries_for_main_worktree_path(&mains, &remote).len == 1
	store.rename_terminal(fixture_id(1), 'Run')
	assert store.notifications == 1
	store.rename_terminal(fixture_id(1), 'Custom')
	assert store.notifications == 2
	assert (store.entry(fixture_id(1)) or { panic('row') }).display_title() == '⚡ Custom'
	mut changed := fixture_metadata(1, 'Next')
	changed.worktree_paths = meta.worktree_paths_from_lists(meta.path_list(['/other-main']), meta.path_list(['/other-folder'])) or { panic(err) }
	store.save(changed)
	assert store.entries_for_path(&folders, &remote).len == 0
	assert store.entries_for_main_worktree_path(&mains, &remote).len == 0
	store.delete(fixture_id(1))
	assert store.entries().len == 0
	store.delete(fixture_id(99))
	assert store.notifications == 5
}

fn test_remote_identity_exclusion_and_path_mutation_notifications() {
	mut store := fixture_store()
	mut row := fixture_metadata(1, 'Remote')
	remote := meta.some_remote(meta.RemoteConnection{ kind: .ssh, host: 'host' })
	row.remote_connection = remote.clone()
	store.save(row)
	folder := '/folder'
	assert store.path_is_referenced_by_terminal(none, &folder, &remote)
	assert !store.path_is_referenced_by_terminal(fixture_id(1), &folder, &remote)
	assert !store.path_is_referenced_by_terminal(none, &folder, &meta.OptionalRemote{})
	folders := meta.path_list(['/folder'])
	store.change_worktree_paths(&folders, &remote, fn (mut _ meta.WorktreePaths) {})
	assert store.notifications == 1
	store.change_worktree_paths(&folders, &remote, fn (mut paths meta.WorktreePaths) {
		paths.folders = meta.path_list(['/moved'])
	})
	assert store.notifications == 2
	assert store.entries_for_path(&folders, &remote).len == 0
}

fn test_dedup_keeps_last_operation_per_id_and_worker_is_serial() {
	operations := [upsert_operation(fixture_metadata(1, 'old')),
		upsert_operation(fixture_metadata(2, 'other')), delete_operation(fixture_id(1)),
		upsert_operation(fixture_metadata(2, 'last'))]
	dedup := dedup_db_operations(operations)
	assert dedup.len == 2
	assert dedup[0].terminal_id == fixture_id(2) && dedup[0].rows[0].title == 'last'
	assert dedup[1].kind == .delete
	mut store := fixture_store()
	store.save(fixture_metadata(1, 'first'))
	store.rename_terminal(fixture_id(1), 'latest')
	adapter := meta.SiblingAdapters{}
	request := store.next_db_operation(&adapter) or { panic('operation') }
	assert request.plan.statements[0].bindings[2].text == 'latest'
	assert store.next_db_operation(&adapter) == none
	store.complete_db_operation('native failure')
	assert store.errors == ['native failure']
	assert store.next_db_operation(&adapter) == none
	store.close_operation_channel()
	store.save(fixture_metadata(3, 'closed'))
	assert store.entries().len == 2 && store.errors.len == 2
}

fn test_database_sql_bindings_and_column_roundtrip() {
	db := TerminalThreadMetadataDb{ connection: meta.native_handle(1, .database, no_native_release) }
	mut row := fixture_metadata(1, '⚡ Run')
	row.custom_title = 'Edited'
	row.working_directory = '/working'
	adapter := meta.SiblingAdapters{}
	request := db.save(row.clone(), &adapter) or { panic(err) }
	assert request.plan.write
	statement := &request.plan.statements[0]
	assert statement.sql == save_sql && statement.bindings.len == 11
	assert statement.bindings[0].kind == .text
	assert statement.bindings[2].kind == .text && statement.bindings[2].text == 'Edited'
	assert statement.bindings[5].text == '/folder'
	assert statement.bindings[7].text == '/main'
	assert statement.bindings[9].kind == .null && statement.bindings[10].kind == .null
	decoded, next := metadata_column(&meta.SqlRow{ values: statement.bindings.clone() }, 0, &adapter) or { panic(err) }
	assert next == 11 && decoded.terminal_id == row.terminal_id
	assert decoded.display_title() == '⚡ Edited'
	assert decoded.custom_title or { '<missing>' } == 'Edited'
	assert meta.worktree_paths_equal(&decoded.worktree_paths, &row.worktree_paths)
	assert decoded.working_directory or { '' } == '/working'
	assert db.delete(row.terminal_id).plan.statements[0].bindings[0].text == row.terminal_id.to_key_string()
	assert schema_migrations().len == 2 && list_sql.ends_with('ORDER BY created_at DESC')
}

fn test_empty_paths_null_bindings_blank_custom_and_bad_column_errors() {
	db := TerminalThreadMetadataDb{ connection: meta.native_handle(1, .database, no_native_release) }
	row := TerminalThreadMetadata{ terminal_id: fixture_id(1), title: 'Title', custom_title: ' ' }
	adapter := meta.SiblingAdapters{}
	request := db.save(row, &adapter) or { panic(err) }
	values := request.plan.statements[0].bindings.clone()
	for index in [5, 6, 7, 8, 9, 10] {
		assert values[index].kind == .null
	}
	decoded, _ := metadata_column(&meta.SqlRow{ values: values.clone() }, 0, &adapter) or { panic(err) }
	assert decoded.custom_title == none
	if _, _ := metadata_column(&meta.SqlRow{}, 0, &adapter) {
		assert false
	} else {
		assert err.msg().contains('SQL column')
	}
	bad := 'bad-id'
	if _ := terminal_id_from_key_string(&bad) {
		assert false
	} else {
		assert err.msg() == 'invalid UUID length'
	}
}

fn test_reload_success_failure_and_global_idempotence() {
	mut store := fixture_store()
	adapter := meta.SiblingAdapters{}
	task := store.reload_task()
	assert meta.task_status(&task) == .pending
	request := store.take_reload_request() or { panic('reload') }
	assert request.task_id == 3
	saved := store.db.save(fixture_metadata(1, 'Loaded'), &adapter) or { panic(err) }
	reply := meta.SqlReply{ status: .ready, rows: [meta.SqlRow{ values: saved.plan.statements[0].bindings.clone() }] }
	store.complete_reload(3, &reply, &adapter)
	assert store.is_loaded() && store.entries().len == 1 && meta.task_status(&task) == .ready
	store.reload(fixture_task(4))
	store.complete_reload(4, &meta.SqlReply{ status: .failed, error: 'offline' }, &adapter)
	assert !store.is_loaded() && store.entries().len == 0
	mut registry := GlobalRegistry{}
	assert try_global(&registry) == none
	init(mut registry, meta.native_handle(1, .store, no_native_release))
	init_global(mut registry, meta.native_handle(2, .store, no_native_release))
	assert global(&registry).id == 1
}

struct NativeTaskRuntime {
mut:
	fail  bool
	calls int
}

fn (mut runtime NativeTaskRuntime) execute(connection &meta.NativeHandle, plan &meta.SqlPlan) ![]meta.SqlRow {
	assert connection.kind == .database && plan.output == .metadata
	runtime.calls++
	if runtime.fail { return error('database unavailable') }
	return []meta.SqlRow{}
}

fn test_database_task_releases_connection_on_success_and_error() {
	owner := meta.native_handle(10, .database, record_native_release)
	weak := meta.downgrade(&owner)
	db := TerminalThreadMetadataDb{ connection: owner.clone() }
	mut runtime := NativeTaskRuntime{}
	request := db.list(1)
	assert meta.native_owner_count(&owner) == 3
	rows := request.run(mut runtime) or { panic(err) }
	assert rows.len == 0 && runtime.calls == 1
	assert meta.native_owner_count(&owner) == 2
	runtime.fail = true
	failed := db.list(2)
	if _ := failed.run(mut runtime) {
		assert false
	} else {
		assert err.msg() == 'database unavailable'
	}
	assert runtime.calls == 2 && meta.native_owner_count(&owner) == 2
	drop_owned(db)
	assert meta.native_owner_count(&owner) == 1
	drop_owned(owner)
	assert !meta.weak_alive(&weak) && C.ttm_release_count(10) == 1
}

fn test_reload_consumes_original_task_and_releases_retained_native_owners() {
	first := meta.native_handle(13, .operation_task, record_native_release)
	second := meta.native_handle(14, .operation_task, record_native_release)
	first_weak := meta.downgrade(&first)
	second_weak := meta.downgrade(&second)
	mut store := new_store(TerminalThreadMetadataDb{ connection: meta.native_handle(11, .database, record_native_release) },
		meta.native_handle(12, .operation_task, record_native_release),
		meta.shared_task(first.clone()))
	assert meta.native_owner_count(&first) == 3
	store.reload(meta.shared_task(second.clone()))
	assert meta.native_owner_count(&first) == 2
	assert meta.native_owner_count(&second) == 3
	adapters := meta.SiblingAdapters{}
	store.complete_reload(13, &meta.SqlReply{ status: .ready }, &adapters)
	assert meta.native_owner_count(&first) == 1
	store.complete_reload(14, &meta.SqlReply{ status: .failed, error: 'offline' }, &adapters)
	assert meta.native_owner_count(&second) == 2
	drop_owned(store)
	assert meta.native_owner_count(&second) == 1
	assert C.ttm_release_count(11) == 1 && C.ttm_release_count(12) == 1
	drop_owned(first)
	drop_owned(second)
	assert !meta.weak_alive(&first_weak) && !meta.weak_alive(&second_weak)
	assert C.ttm_release_count(13) == 1 && C.ttm_release_count(14) == 1
}
