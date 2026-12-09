// vtest vflags: -ownership -gc none
module promptstorecore

import sync.arc

struct TestDatabaseState {
mut:
	initialized bool
	rows []MetadataRow
	bodies map[string]string
	legacy_bodies map[string]string
	legacy_metadata []PromptMetadataV1
	legacy_rows []LegacyMetadataRow
	has_legacy_bodies bool
	has_legacy_metadata bool
	fail_commit bool
	fail_metadata bool
	commit_count int
}

struct MemoryDatabase implements IClone {
	state arc.Arc[TestDatabaseState]
}

fn (database &MemoryDatabase) initialize_v2() ! {
	mut state := unsafe { &TestDatabaseState(database.state.get()) }
	state.initialized = true
}

fn (database &MemoryDatabase) legacy_snapshot() !LegacySnapshot {
	state := database.state.get()
	mut metadata := state.legacy_rows.clone()
	for legacy in state.legacy_metadata {
		metadata << LegacyMetadataRow{id: legacy.id, metadata: legacy.clone()}
	}
	return LegacySnapshot{has_bodies: state.has_legacy_bodies, has_metadata: state.has_legacy_metadata,
		bodies: state.legacy_bodies.clone(), metadata: metadata, current_metadata: state.rows.clone()}
}

fn (database &MemoryDatabase) commit_upgrade(records []UpgradeRecord) ! {
	mut state := unsafe { &TestDatabaseState(database.state.get()) }
	if state.fail_commit { return error('transaction commit failed') }
	for record in records {
		for i := state.rows.len - 1; i >= 0; i-- {
			if state.rows[i].id == record.id { state.rows.delete(i) }
		}
		state.rows << MetadataRow{id: record.id, metadata: record.metadata.clone()}
		state.bodies[record.id.key()] = record.body.clone()
	}
	state.commit_count++
}

fn (database &MemoryDatabase) metadata_rows() ![]MetadataRow {
	if database.state.get().fail_metadata { return error('metadata read failed') }
	return database.state.get().rows.clone()
}

fn (database &MemoryDatabase) load_body(id PromptId) !BodyLookup {
	state := database.state.get()
	key := id.key()
	if key !in state.bodies { return BodyLookup{} }
	return BodyLookup{found: true, body: state.bodies[key].clone()}
}

struct MemoryHost {
	database MemoryDatabase
mut:
	created []string
	opened []string
	options []OpenOptions
}

fn (mut host MemoryHost) create_dir_all(path &string) ! { host.created << path.clone() }
fn (mut host MemoryHost) open(path string, options OpenOptions) !PromptDatabase {
	host.opened << path
	host.options << options
	return host.database.clone()
}

fn make_host(state TestDatabaseState) MemoryHost {
	return MemoryHost{database: MemoryDatabase{state: arc.new(state)}}
}

fn fixture_id(value u8) UserPromptId {
	mut bytes := [16]u8{}
	bytes[15] = value
	return user_id_from_uuid(bytes)
}

fn fixture_metadata(value u8, title ?string, saved i64) MetadataRow {
	id := user_prompt_id(fixture_id(value))
	return MetadataRow{id: id, metadata: PromptMetadata{id: id, title: title, saved_at: Timestamp{seconds: saved}}}
}

fn test_copy_ids_uuid_and_builtin_names() {
	id := fixture_id(1)
	assert id.str() == '00000000-0000-0000-0000-000000000001'
	prompt := user_prompt_id(id)
	assert prompt.as_user() or { panic('user expected') } == id
	assert prompt.as_built_in() == none
	copy := prompt
	assert copy == prompt
	builtin := builtin_prompt_id(.commit_message)
	assert builtin.as_user() == none
	assert builtin.str() == 'Commit message'
	assert builtin.as_built_in() or { panic('builtin expected') } == .commit_message
	fresh := new_user_prompt_id()
	assert fresh.bytes[6] & 0xf0 == 0x40
	assert fresh.bytes[8] & 0xc0 == 0x80
	assert new_prompt_id().kind == .user
	assert legacy_id_from_user(id).uuid == id
}

fn test_fail_open_metadata_and_option_title_sort() {
	builtin := builtin_prompt_id(.commit_message)
	rows := [fixture_metadata(1, 'Same', 10), fixture_metadata(2, none, 1), fixture_metadata(3, 'Same', 20),
		MetadataRow{id: builtin, metadata: PromptMetadata{id: builtin, title: 'Changed'}},
		MetadataRow{readable: false, decode_error: 'old branch'}]
	cache := metadata_cache_from_db(rows)
	assert cache.metadata.len == 4
	assert cache.metadata[0].title == none
	assert cache.metadata[1].id == builtin
	assert cache.metadata[2].id == user_prompt_id(fixture_id(3))
	assert cache.metadata[3].id == user_prompt_id(fixture_id(1))
	assert cache.warnings.len == 1
	assert cache.warnings[0].contains('old branch')
	default_cache := metadata_cache_from_db([]MetadataRow{})
	assert default_cache.metadata.len == 1
	assert default_cache.metadata[0].id == builtin
	assert default_cache.metadata[0].saved_at == Timestamp{}
}

fn test_upgrade_only_newer_records_with_bodies_and_atomic_commit() {
	one := fixture_id(1)
	two := fixture_id(2)
	three := fixture_id(3)
	four := fixture_id(4)
	mut host := make_host(TestDatabaseState{
		has_legacy_bodies: true, has_legacy_metadata: true
		rows: [fixture_metadata(1, 'old', 5), fixture_metadata(2, 'newer', 9), fixture_metadata(4, 'equal', 7)]
		bodies: {user_prompt_id(two).key(): 'keep'}
		legacy_bodies: {one.str(): 'legacy\r\nbody\r', two.str(): 'stale', four.str(): 'same'}
		legacy_metadata: [PromptMetadataV1{id: legacy_id_from_user(one), title: 'new', default_prompt: true, saved_at: Timestamp{seconds: 7}},
			PromptMetadataV1{id: legacy_id_from_user(two), title: 'older', saved_at: Timestamp{seconds: 8}},
			PromptMetadataV1{id: legacy_id_from_user(three), title: 'missing body', saved_at: Timestamp{seconds: 10}},
			PromptMetadataV1{id: legacy_id_from_user(four), title: 'equal', saved_at: Timestamp{seconds: 7}}]
	})
	store := new('db'.to_owned(), mut host)!
	assert host.database.state.get().initialized
	assert host.database.state.get().commit_count == 1
	assert host.created == ['db'] && host.opened == ['db']
	assert host.options[0].map_size == 1073741824
	assert host.options[0].max_dbs == 4
	assert store.load(user_prompt_id(one))! == 'legacy\nbody\n'
	assert store.load(user_prompt_id(two))! == 'keep'
	assert user_prompt_id(three).key() !in host.database.state.get().bodies
	assert user_prompt_id(four).key() !in host.database.state.get().bodies
}

fn test_builtin_fallback_customized_body_and_missing_user() {
	mut host := make_host(TestDatabaseState{})
	store := new('db'.to_owned(), mut host)!
	id := builtin_prompt_id(.commit_message)
	expected := BuiltInPrompt.commit_message.default_content()
	assert store.load(id)! == normalize_line_endings(&expected)
	assert store.all_prompt_metadata().len == 1
	store.load(user_prompt_id(fixture_id(99))) or { assert err.msg() == 'prompt not found'; return }
	assert false
}

fn test_upgrade_errors_are_logged_without_losing_current_store() {
	one := fixture_id(1)
	mut host := make_host(TestDatabaseState{
		has_legacy_bodies: true, has_legacy_metadata: true, fail_commit: true
		rows: [fixture_metadata(1, 'current', 1)]
		bodies: {user_prompt_id(one).key(): 'current'}
		legacy_bodies: {one.str(): 'replacement'}
		legacy_metadata: [PromptMetadataV1{id: legacy_id_from_user(one), saved_at: Timestamp{seconds: 5}}]
	})
	store := new('db'.to_owned(), mut host)!
	assert store.upgrade_warning == 'transaction commit failed'
	assert store.load(user_prompt_id(one))! == 'current'
	assert host.database.state.get().commit_count == 0
}

fn test_shared_global_future_runs_once_and_preserves_identity() {
	mut app := App{}
	directory := '/prompts/'
	task := init(&directory, mut app)
	first := global(&app)
	second := global(&app)
	assert first.phase() == .pending
	assert arc.ptr_eq(&first.state, &second.state)
	mut host := make_host(TestDatabaseState{})
	task.run(mut host)
	assert first.phase() == .ready
	a := first.result()!
	b := second.result()!
	assert arc.ptr_eq(&a.env, &b.env)
	assert host.opened == ['/prompts/prompts-library-db.0.mdb']
	assert a.all_prompt_metadata() == b.all_prompt_metadata()
}

fn cancelled_future() GlobalPromptStore {
	mut app := App{}
	directory := '/prompts'
	task := init(&directory, mut app)
	assert task.path.len > 0
	return global(&app)
}

fn test_cancelled_job_signals_shared_error() {
	future := cancelled_future()
	assert future.phase() == .failed
	future.result() or { assert err.msg().contains('cancelled'); return }
	assert false
}

fn expired_database() arc.Weak[TestDatabaseState] {
	mut host := make_host(TestDatabaseState{})
	weak := host.database.state.downgrade()
	store := new('db'.to_owned(), mut host) or { panic(err) }
	assert store.all_prompt_metadata().len == 1
	return weak
}

fn test_database_released_after_last_store_and_host() {
	weak := expired_database()
	assert weak.upgrade() == none
}

fn test_upgrade_decodes_only_current_rows_with_matching_legacy_bodies() {
	one := fixture_id(1)
	two := fixture_id(2)
	mut host := make_host(TestDatabaseState{
		has_legacy_bodies: true
		has_legacy_metadata: true
		rows: [MetadataRow{id: user_prompt_id(two), readable: false, decode_error: 'unrelated malformed metadata'}]
		legacy_bodies: {one.str(): 'valid migration'}
		legacy_metadata: [PromptMetadataV1{id: legacy_id_from_user(one), saved_at: Timestamp{seconds: 2}},
			PromptMetadataV1{id: legacy_id_from_user(two), saved_at: Timestamp{seconds: 3}}]
	})
	store := new('db'.to_owned(), mut host)!
	assert store.upgrade_warning == ''
	assert store.load(user_prompt_id(one))! == 'valid migration'
	assert store.metadata_warnings().len == 1
	mut conflicting := make_host(TestDatabaseState{
		has_legacy_bodies: true
		has_legacy_metadata: true
		rows: [MetadataRow{id: user_prompt_id(one), readable: false, decode_error: 'matching malformed metadata'}]
		legacy_bodies: {one.str(): 'must not be committed'}
		legacy_metadata: [PromptMetadataV1{id: legacy_id_from_user(one), saved_at: Timestamp{seconds: 2}}]
	})
	failed_upgrade := new('db'.to_owned(), mut conflicting)!
	assert failed_upgrade.upgrade_warning == 'unable to decode existing v2 metadata during upgrade'
	assert conflicting.database.state.get().commit_count == 0
}

fn test_upgrade_uses_legacy_database_key_instead_of_payload_id() {
	key := fixture_id(1)
	payload_id := fixture_id(2)
	mut host := make_host(TestDatabaseState{
		has_legacy_bodies: true
		has_legacy_metadata: true
		legacy_bodies: {key.str(): 'body by database key'}
		legacy_rows: [LegacyMetadataRow{
			id: legacy_id_from_user(key)
			metadata: PromptMetadataV1{id: legacy_id_from_user(payload_id), title: 'metadata payload', saved_at: Timestamp{seconds: 4}}
		}]
	})
	store := new('db'.to_owned(), mut host)!
	assert store.load(user_prompt_id(key))! == 'body by database key'
	assert user_prompt_id(payload_id).key() !in host.database.state.get().bodies
	assert host.database.state.get().rows[0].metadata.id == user_prompt_id(key)
}
