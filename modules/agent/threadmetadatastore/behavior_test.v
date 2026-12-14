// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

__global releases = [512]int{}
__global id_sequence = 1

fn record_release(_ NativeKind, id u64) { releases[int(id)]++ }

fn handle(id u64, kind NativeKind) NativeHandle { return native_handle(id, kind, record_release) }

fn fixture_id(n int) ThreadId {
	return ThreadId{ bytes: [16]u8{init: if index == 15 { u8(n) } else { u8(0) }} }
}

fn next_id() ThreadId {
	value := fixture_id(id_sequence)
	id_sequence++
	return value
}

fn fixture_task(id_value u64) SharedTask { return shared_task(handle(id_value, .operation_task)) }

fn fixture_row(n int, title_value string, folders []string) ThreadMetadata {
	paths := path_list(folders)
	return ThreadMetadata{ thread_id: fixture_id(n), title: some_text(title_value), updated_at: Timestamp{ seconds: i64(n) }, worktree_paths: worktree_paths_from_folder_paths(&paths) }
}

fn new_test_store(entity &NativeHandle, offset u64) ThreadMetadataStore {
	return new_store(handle(offset + 1, .database), entity, handle(offset + 2, .operation_task), fixture_task(offset + 3))
}

fn take_one(mut migration MigrationTask) MigrationRequest {
	mut requests := take_migration_requests(mut migration)
	assert requests.len == 1
	return requests.pop()
}

fn complete_request(mut migration MigrationTask, request &MigrationRequest, sql_reply SqlReply) {
	advance_migration(mut migration, MigrationReply{ token: request.token, kind: request.kind, status: .ready, sql: sql_reply }, &SiblingAdapters{}) or { panic(err) }
}

fn encoded_row(metadata &ThreadMetadata) SqlRow {
	statement := metadata_save_statement(metadata, &SiblingAdapters{}) or { panic(err) }
	return SqlRow{ values: statement.bindings.clone() }
}

fn accept_all(_ &ThreadMetadata) bool { return true }

fn add_new_folder(mut paths WorktreePaths) {
	main := '/repo'
	folder := '/new'
	add_worktree_path(mut paths, &main, &folder)
}

fn fixture_remote(host string) RemoteConnection {
	return RemoteConnection{ kind: .ssh, host: host, serialized: '{"Ssh":{}}' }
}

fn encode_remote(value &RemoteConnection) !string { return value.serialized.clone() }

fn decode_remote(value string) !RemoteConnection {
	if value != '{"Ssh":{}}' { return error('bad fixture remote JSON') }
	return fixture_remote('host')
}

fn test_uuid_binding_columns_and_metadata_roundtrip() {
	database := handle(1, .database)
	parsed := thread_id_from_string('00112233-4455-6677-8899-AABBCCDDEEFF') or { panic(err) }
	assert thread_id_to_key_string(parsed) == '00112233-4455-6677-8899-aabbccddeeff'
	copy := parsed
	assert copy == parsed
	mut statement := SqlStatement{}
	assert thread_id_bind(parsed, mut statement, 1) or { panic(err) } == 2
	parsed_column, next := thread_id_column(&SqlRow{ values: statement.bindings.clone() }, 0) or { panic(err) }
	assert parsed_column == parsed && next == 1
	mut metadata := fixture_row(9, default_thread_title, ['/z'.to_owned(), '/a'.to_owned()])
	metadata.created_at = timestamp_parse('2024-05-12T02:03:04.123456789+02:00') or { panic(err) }
	metadata.title_override = some_text('')
	metadata.agent_id = some_text(zed_agent_id)
	task_value := db_save(&database, metadata.clone(), &SiblingAdapters{}) or { panic(err) }
	plan := db_task_plan(&task_value)
	assert plan.statements[0].bindings.len == 15
	assert plan.statements[0].bindings[1].kind == .null
	assert plan.statements[0].bindings[2].kind == .null
	assert plan.statements[0].bindings[5].text == '2024-05-12T00:03:04.123456789+00:00'
	loaded, after := metadata_column(&SqlRow{ values: plan.statements[0].bindings.clone() }, 0, &SiblingAdapters{}) or { panic(err) }
	assert after == 15 && is_draft(&loaded)
	assert !has_text(&loaded.title) && !has_text(&loaded.title_override)
	assert optional_text_copy(&loaded.agent_id) == zed_agent_id
	assert ordered_paths(&loaded.worktree_paths.folders) == ['/z', '/a']
	assert schema_migrations().len == 12
}

fn test_database_fallback_is_prepare_only_and_delete_sequence_is_preserved() {
	database := handle(2, .database)
	mut fallback := list_thread_metadata_from_connection(&database)
	resolve_db_task(mut fallback, SqlReply{ status: .failed, failure_phase: .prepare, error: 'no such column delta_clones' }) or { panic(err) }
	assert db_task_status(&fallback) == .pending
	assert db_task_plan(&fallback).statements[0].sql == list_without_delta_query
	resolve_db_task(mut fallback, SqlReply{ status: .ready }) or { panic(err) }
	assert (db_task_metadata(&fallback, &SiblingAdapters{}) or { panic(err) }).len == 0
	mut failed := list_thread_metadata_from_connection(&database)
	resolve_db_task(mut failed, SqlReply{ status: .failed, failure_phase: .execute, error: 'corrupt page' }) or { panic(err) }
	assert db_task_status(&failed) == .failed
	assert db_task_plan(&failed).statements[0].sql == list_query
	deletion := db_delete_archived_worktree(&database, 77)
	plan := db_task_plan(&deletion)
	assert plan.statements.len == 2 && plan.write
	assert plan.statements[0].sql == delete_archived_links_query
	assert plan.statements[1].sql == delete_archived_query
	assert plan.statements[0].bindings[0].integer == 77
	mut creation := db_create_archived_worktree(&database, '/w', '/r', OptionalText{}, 's', 'u', 'o')
	resolve_db_task(mut creation, SqlReply{ status: .ready }) or { panic(err) }
	if _ := db_task_integer(&creation) {
		assert false, 'missing RETURNING id must fail'
	}
}

fn test_path_component_equality_order_and_deserialization_recovery() {
	a := path_list(['a-b'.to_owned(), 'a//b/'.to_owned(), './a'.to_owned(), 'a/./b'.to_owned()])
	assert paths_copy(&a) == ['./a', 'a//b/', 'a/./b', 'a-b']
	b := path_list(['a/b'.to_owned(), 'a-b'.to_owned(), './a'.to_owned(), 'a/b'.to_owned()])
	assert path_list_equal(&a, &b)
	assert path_key(&a) == path_key(&b)
	assert ordered_paths(&a) == ['a-b', 'a//b/', './a', 'a/./b']
	large := deserialize_paths(&SerializedPathList{ paths: 'a\nb', order: '18446744073709551615,0' })
	assert ordered_paths(&large) == ['b', 'a']
	broken := deserialize_paths(&SerializedPathList{ paths: 'z\na', order: '1,0' })
	assert ordered_paths(&broken) == ['a', 'z']
	empty := path_list([''.to_owned(), 'x'.to_owned()])
	assert serialize_paths(&empty).paths == 'x'
	corrupt := worktree_paths_from_columns(WorktreePathColumns{ folder_paths: some_text('/x'), main_worktree_paths: some_text('/a\n/b') })
	assert corrupt.folders.paths.len == 0
}

fn test_cache_indexes_titles_and_restore_first_versus_all() {
	entity := handle(10, .store)
	mut store := new_test_store(&entity, 10)
	_ = take_effects(mut store)
	mut metadata := fixture_row(1, 'generated', ['/old'.to_owned(), '/old'.to_owned()])
	metadata.session_id = some_text('old-session')
	save(mut store, metadata)
	set_title_override(mut store, fixture_id(1), 'chosen')
	_ = take_effects(mut store)
	set_title_override(mut store, fixture_id(1), 'chosen')
	assert take_effects(mut store).len == 0
	set_generated_title(mut store, fixture_id(1), 'generated')
	generated := entry(&store, fixture_id(1))
	assert !has_text(&generated[0].title_override)
	replacements := [PathReplacement{ old_path: '/old', new_path: '/new' }]
	update_restored_worktree_paths(mut store, fixture_id(1), &replacements)
	first_restored := entry(&store, fixture_id(1))
	assert paths_copy(&first_restored[0].worktree_paths.folders) == ['/new', '/old']
	complete_worktree_restore(mut store, fixture_id(1), &replacements)
	all_restored := entry(&store, fixture_id(1))
	assert paths_copy(&all_restored[0].worktree_paths.folders) == ['/new', '/new']
	mut updated := entry(&store, fixture_id(1))[0].clone()
	updated.session_id = some_text('new-session')
	save(mut store, updated)
	old_session := 'old-session'
	assert entry_by_session(&store, &old_session).len == 1
	delete(mut store, fixture_id(1))
	assert entry_by_session(&store, &old_session).len == 0
	assert store.threads_by_session[old_session] == fixture_id(1), 'source intentionally leaves the stale old-session alias'
}

fn test_worker_coalesces_each_drain_and_continues_after_failure() {
	entity := handle(20, .store)
	mut store := new_test_store(&entity, 20)
	queue_title_owner := shared_text('last'.to_owned())
	save(mut store, fixture_row(1, 'first', []string{}))
	delete(mut store, fixture_id(1))
	mut last_row := fixture_row(1, '', []string{})
	last_row.title = optional_shared_text(queue_title_owner.clone())
	save(mut store, last_row)
	first := worker_requests(mut store, &SiblingAdapters{})
	assert first.len == 1 && first[0].statements[0].sql == save_query
	assert first[0].statements[0].bindings[3].text == 'last'
	assert text_owner_count(&queue_title_owner) == 2, 'drained operations release their metadata after SQL binding'
	delete(mut store, fixture_id(1))
	assert text_owner_count(&queue_title_owner) == 1, 'deleting the cache releases its final title snapshot'
	still := worker_requests(mut store, &SiblingAdapters{})
	assert still[0].statements[0].sql == save_query
	complete_worker_operation(mut store, SqlReply{ status: .failed, failure_phase: .execute, error: 'disk busy' }) or { panic(err) }
	next := worker_requests(mut store, &SiblingAdapters{})
	assert next[0].statements[0].sql == delete_query
	complete_worker_operation(mut store, SqlReply{ status: .ready }) or { panic(err) }
	assert worker_requests(mut store, &SiblingAdapters{}).len == 0
	close_operation_channel(mut store)
	save(mut store, fixture_row(2, 'still cached', []string{}))
	assert entry(&store, fixture_id(2)).len == 1 && store.pending_thread_ops.len == 0
	assert take_effects(mut store).filter(it.kind == .log_error).len == 2
}

fn test_archived_paths_filtering_and_mutation_reindexing() {
	entity := handle(30, .store)
	mut store := new_test_store(&entity, 30)
	paths := path_list(['/old'.to_owned()])
	save(mut store, fixture_row(1, 'one', ['/old'.to_owned()]))
	save(mut store, fixture_row(2, 'two', ['/old'.to_owned()]))
	archive(mut store, fixture_id(2), []ArchiveOperation{}) or { panic(err) }
	_ = take_effects(mut store)
	change_worktree_paths(mut store, &paths, &OptionalRemote{}, add_new_folder)
	assert entry(&store, fixture_id(1))[0].worktree_paths.folders.paths.len == 2
	assert entry(&store, fixture_id(2))[0].worktree_paths.folders.paths.len == 1
	assert take_effects(mut store).filter(it.kind == .notify).len == 1
	old := '/old'
	assert path_is_referenced_by_unarchived_threads_matching(&store, none, &old, &OptionalRemote{}, accept_all)
	assert !path_is_referenced_by_unarchived_threads_matching(&store, fixture_id(1), &old, &OptionalRemote{}, accept_all)
	assert unarchived_draft_ids_matching(&store, accept_all) == [fixture_id(1)]
}

fn test_conversation_preserves_archive_fields_and_promotes_draft() {
	entity := handle(40, .store)
	mut store := new_test_store(&entity, 40)
	mut original := fixture_row(1, 'before', ['/archived'.to_owned()])
	original.archived = true
	original.title_override = some_text('custom')
	original.interacted_at = none
	save(mut store, original)
	_ = take_effects(mut store)
	view := ConversationSnapshot{ thread_id: fixture_id(1), root_present: true, session_id: some_text('promoted'), title: some_text('after'), now: Timestamp{ seconds: 99 }, worktree_paths: WorktreePaths{} }
	handle_conversation_event(mut store, &view)
	updated := entry(&store, fixture_id(1))[0].clone()
	assert updated.archived && updated.worktree_paths.folders.paths == ['/archived']
	assert updated.interacted_at == none && (updated.created_at or { panic('created_at missing') }) == Timestamp{ seconds: 99 }
	assert display_title(&updated) == 'custom'
	assert take_effects(mut store).filter(it.kind == .delete_draft_prompt).len == 1
	collab := ConversationSnapshot{ thread_id: fixture_id(2), root_present: true, via_collab: true }
	handle_conversation_event(mut store, &collab)
	assert entry(&store, fixture_id(2)).len == 0
	new_view := ConversationSnapshot{ thread_id: fixture_id(3), root_present: true, is_draft: true, now: Timestamp{ seconds: 100 } }
	handle_conversation_event(mut store, &new_view)
	draft := entry(&store, fixture_id(3))
	assert draft[0].archived && is_draft(&draft[0])
}

fn test_reload_pending_failure_and_retained_previous_completion() {
	entity := handle(50, .store)
	mut store := new_test_store(&entity, 50)
	mut retained := reload_task(&store)
	old_task := retained.pop()
	new_task := reload(mut store, fixture_task(54))
	assert task_status(&old_task) == .pending && task_status(&new_task) == .pending
	complete_reload(mut store, 54, SqlReply{ status: .ready, rows: [encoded_row(&fixture_row(2, 'new', []string{}))] }, &SiblingAdapters{}) or { panic(err) }
	assert is_loaded(&store) && entry(&store, fixture_id(2)).len == 1
	complete_reload(mut store, 53, SqlReply{ status: .ready, rows: [encoded_row(&fixture_row(1, 'old', []string{}))] }, &SiblingAdapters{}) or { panic(err) }
	assert entry(&store, fixture_id(1)).len == 1 && entry(&store, fixture_id(2)).len == 0
	assert task_status(&old_task) == .ready
	failed_task := reload(mut store, fixture_task(55))
	complete_reload(mut store, 55, SqlReply{ status: .failed, error: 'bad DB' }, &SiblingAdapters{}) or { panic(err) }
	assert task_status(&failed_task) == .ready && is_loaded(&store)
	assert entry(&store, fixture_id(1)).len == 1
	schedule_reload(mut store, fixture_task(56))
	schedule_reload(mut store, fixture_task(57))
	assert releases[56] == 1
	assert 56 !in reload_requests(&store)
}

fn test_arc_lifetimes_archive_cancellation_and_subscription_release() {
	entity := handle(60, .store)
	weak := downgrade(&entity)
	mut store := new_test_store(&entity, 60)
	owner := shared_text('owned title'.to_owned())
	mut metadata := fixture_row(1, '', []string{})
	metadata.title = optional_shared_text(owner.clone())
	assert text_owner_count(&owner) == 2
	save(mut store, metadata)
	assert text_owner_count(&owner) == 3, 'cache and queued operation each retain a title owner'
	observe_conversation(mut store, 4, handle(64, .subscription))
	release_conversation(mut store, 4)
	assert releases[64] == 1
	archive(mut store, fixture_id(1), [ArchiveOperation{ task: handle(65, .archive_task), cancel_sender: handle(66, .cancel_sender) }]) or { panic(err) }
	assert text_owner_count(&owner) == 4, 'archive adds one queued snapshot'
	assert releases[65] == 0 && releases[66] == 0
	unarchive(mut store, fixture_id(1))
	assert text_owner_count(&owner) == 5, 'unarchive adds one queued snapshot'
	assert releases[65] == 1 && releases[66] == 1, 'archive releases ${releases[65]} / ${releases[66]}'
	drop_owned(store)
	assert text_owner_count(&owner) == 1
	assert releases[61] == 1 && releases[62] == 1 && releases[63] == 1
	drop_owned(entity)
	assert !weak_alive(&weak) && releases[60] == 1
	mut registry := GlobalRegistry{}
	init_global(mut registry, handle(70, .store))
	init_global(mut registry, handle(71, .store))
	assert releases[70] == 1
	registry.has_native_store_type_global = true
	init_global(mut registry, handle(72, .store))
	assert releases[72] == 1 && releases[71] == 0
	drop_owned(registry)
	assert releases[71] == 1
}

fn test_legacy_migration_rescues_five_per_batch_and_keeps_pathless_archived() {
	mut legacy := []LegacyThreadEntry{}
	for i in 0 .. 7 {
		legacy << LegacyThreadEntry{ session_id: some_text('session-${i}'), title: some_text(default_thread_title), updated_at: Timestamp{ seconds: i }, folder_paths: path_list(['/project'.to_owned()]) }
	}
	legacy << LegacyThreadEntry{ session_id: some_text('pathless') }
	mut already := fixture_row(90, 'existing', []string{})
	already.session_id = some_text('session-6')
	planned := plan_legacy_migration(&[already], &legacy, next_id)
	assert planned.len == 7
	assert planned.filter(!it.archived).len == 5
	assert planned[0].archived && planned.last().archived
	assert !has_text(&planned[1].title)
	assert optional_text_copy(&planned[1].agent_id) == zed_agent_id
}

fn test_remote_migration_local_precedence_first_remote_and_folder_before_main() {
	folder := path_list(['/linked'.to_owned()])
	main := path_list(['/main'.to_owned()])
	mut remote_metadata := fixture_row(1, 'one', []string{})
	remote_metadata.worktree_paths = worktree_paths_from_lists(main.clone(), folder.clone()) or { panic(err) }
	workspaces := [
		RecentWorkspace{ paths: folder.clone(), remote: some_remote(fixture_remote('first')) },
		RecentWorkspace{ paths: folder.clone(), remote: some_remote(fixture_remote('second')) },
		RecentWorkspace{ paths: main.clone(), remote: some_remote(fixture_remote('main')) },
	]
	updated := plan_remote_connection_migration(&[remote_metadata.clone()], &workspaces)
	assert updated.len == 1 && updated[0].remote_connection.values[0].host == 'first'
	mut with_local := workspaces.clone()
	with_local << RecentWorkspace{ paths: folder.clone(), is_local: true }
	fallback := plan_remote_connection_migration(&[remote_metadata.clone()], &with_local)
	assert fallback[0].remote_connection.values[0].host == 'main'
	mut existing_remote := remote_metadata.clone()
	existing_remote.remote_connection = some_remote(fixture_remote('existing'))
	assert plan_remote_connection_migration(&[existing_remote], &workspaces).len == 0
}

fn test_migration_waits_for_initial_reload_and_does_not_mark_failed_writes() {
	database := handle(100, .database)
	entity := handle(101, .store)
	mut migration := migrate_thread_metadata(&database, &entity, handle(102, .native_thread_store))
	wait := take_one(mut migration)
	assert wait.kind == .wait_native_reload
	assert take_migration_requests(mut migration).len == 0
	complete_request(mut migration, &wait, SqlReply{})
	list := take_one(mut migration)
	assert list.kind == .database && list.plan.statements[0].sql == list_query
	complete_request(mut migration, &list, SqlReply{ status: .ready })
	legacy := take_one(mut migration)
	advance_migration(mut migration, MigrationReply{ token: legacy.token, kind: legacy.kind, status: .ready, legacy_entries: [LegacyThreadEntry{ session_id: some_text('native'), folder_paths: path_list(['/project'.to_owned()]) }] }, &SiblingAdapters{}) or { panic(err) }
	write := take_one(mut migration)
	assert write.plan.statements[0].sql == save_query
	complete_request(mut migration, &write, SqlReply{ status: .failed, error: 'write failure' })
	assert migration_status(&migration) == .failed
	assert take_migration_requests(mut migration).len == 0
	mut ids := migrate_thread_ids(&database, &entity, []NativeHandle{})
	key := take_one(mut ids)
	complete_request(mut ids, &key, SqlReply{})
	query := take_one(mut ids)
	complete_request(mut ids, &query, SqlReply{ status: .ready })
	mut final := take_migration_requests(mut ids)
	assert final.len == 2 && final[0].kind == .reload_store && final[0].detached
	marker := final.pop()
	assert marker.kind == .write_key && marker.key == thread_id_migration_key
	complete_request(mut ids, &marker, SqlReply{})
	assert migration_status(&ids) == .ready
}

fn test_changed_id_migration_writes_marker_then_awaits_reload_and_dependency_errors() {
	database := handle(110, .database)
	entity := handle(111, .store)
	mut ids := migrate_thread_ids(&database, &entity, []NativeHandle{})
	key := take_one(mut ids)
	complete_request(mut ids, &key, SqlReply{})
	list := take_one(mut ids)
	complete_request(mut ids, &list, SqlReply{ status: .ready, rows: [encoded_row(&fixture_row(1, 'title', []string{}))] })
	write := take_one(mut ids)
	complete_request(mut ids, &write, SqlReply{ status: .ready })
	mut final := take_migration_requests(mut ids)
	assert final.len == 2 && !final[0].detached
	marker := final[1].clone()
	reload_request := final[0].clone()
	complete_request(mut ids, &marker, SqlReply{})
	assert migration_status(&ids) == .pending
	complete_request(mut ids, &reload_request, SqlReply{})
	assert migration_status(&ids) == .ready
	mut remote_task := migrate_thread_remote_connections(&database, &entity, []NativeHandle{})
	dependency := take_one(mut remote_task)
	advance_migration(mut remote_task, MigrationReply{ token: dependency.token, kind: dependency.kind, status: .failed, error: 'legacy failed' }, &SiblingAdapters{}) or { panic(err) }
	assert migration_status(&remote_task) == .failed && take_migration_requests(mut remote_task).len == 0
}

fn test_worktree_labels_remote_codec_and_archived_branch_overwrite() {
	mains := path_list(['/a/repo'.to_owned(), '/b/other'.to_owned()])
	folders := path_list(['/work/one'.to_owned(), '/work/two'.to_owned()])
	paths := worktree_paths_from_lists(mains, folders) or { panic(err) }
	labels := worktree_info_from_thread_paths(&paths, &map[string]string{})
	assert optional_text_copy(&labels[0].worktree_name) == 'repo:one'
	assert optional_text_copy(&labels[1].worktree_name) == 'other:two'
	database := handle(120, .database)
	mut metadata := fixture_row(1, 'remote', []string{})
	metadata.remote_connection = some_remote(fixture_remote('host'))
	if _ := db_save(&database, metadata.clone(), &SiblingAdapters{}) {
		assert false, 'missing native remote codec must fail'
	}
	adapters := SiblingAdapters{ decode_remote: decode_remote, encode_remote: encode_remote }
	query := db_save(&database, metadata, &adapters) or { panic(err) }
	loaded, _ := metadata_column(&SqlRow{ values: db_task_plan(&query).statements[0].bindings.clone() }, 0, &adapters) or { panic(err) }
	assert loaded.remote_connection.values[0].host == 'host'
	mut branches := db_get_all_archived_branch_names(&database)
	resolve_db_task(mut branches, SqlReply{
		status: .ready
		rows:   [
			SqlRow{
				values: [sql_blob(fixture_id(1).bytes[..].clone()), sql_text('/repo/./path'),
					sql_text('old')]
			},
			SqlRow{
				values: [sql_blob(fixture_id(1).bytes[..].clone()), sql_text('/repo/path'),
					sql_text('new')]
			},
		]
	}) or { panic(err) }
	result := db_task_branches(&branches) or { panic(err) }
	assert result[thread_id_to_key_string(fixture_id(1))].len == 1
	assert result[thread_id_to_key_string(fixture_id(1))]['/repo/./path'] == 'new'
	delta_folders := path_list(['/repo/path'.to_owned()])
	mut delta_paths := worktree_paths_from_folder_paths(&delta_folders)
	with_delta_clones(mut delta_paths, {
		'/repo/./path': DeltaClone{ path: '/clones/first' }
		'/repo/path':   DeltaClone{ path: '/clones/last' }
	})
	assert delta_paths.delta_clones.len == 1
	assert delta_paths.delta_clones['/repo/./path'].path == '/clones/last'
	serialized_clones := serialized_delta_clones(&delta_paths)
	assert optional_text_copy(&serialized_clones).contains('"checkout_path":null')
	invalid_clones := some_text('{"/repo/path":{}}')
	assert with_serialized_delta_clones(mut delta_paths, &invalid_clones).len == 1
	assert delta_paths.delta_clones.len == 0
}
