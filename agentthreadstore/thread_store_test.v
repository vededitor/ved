// vtest vflags: -ownership
module agentthreadstore

struct FakeHost {
mut:
	jobs []ReloadJob
	rows []DbThreadMetadata
	global_store ?ThreadStore
	notifications int
	connections int
	fail_connect bool
	fail_list bool
	fail_save bool
	loaded string
}
fn (mut h FakeHost) connect() ! { h.connections++; if h.fail_connect { return error('connect failed') } }
fn (h &FakeHost) list_threads() ![]DbThreadMetadata {
	if h.fail_list { return error('list failed') }
	mut rows := []DbThreadMetadata{}
	for row in h.rows { rows << row.clone() }
	return rows
}
fn (mut h FakeHost) load_thread(id &string) !LoadedThread { h.loaded = id.clone(); return LoadedThread{value:DbThread{payload:id.clone()}} }
fn (mut h FakeHost) save_thread(id &string, record &DbThread, _ &[]string) ! {
	if h.fail_save { return error('save failed') }
	h.rows.insert(0, DbThreadMetadata{id:id.clone(), title:record.payload.clone()})
}
fn (mut h FakeHost) delete_thread(id &string) ! { for i, row in h.rows { if row.id == *id { h.rows.delete(i); return } } }
fn (mut h FakeHost) delete_threads() ! { h.rows.clear() }
fn (mut h FakeHost) schedule_reload(job ReloadJob) { h.jobs << job }
fn (mut h FakeHost) set_global(store ThreadStore) { h.global_store = store }
fn (h &FakeHost) get_global() ?ThreadStore { if s := h.global_store { return s.clone() }; return none }
fn (mut h FakeHost) notify() { h.notifications++ }
fn (mut h FakeHost) pump() {
	for h.jobs.len > 0 { job := h.jobs.pop_left(); job.run(mut h) }
}

fn test_reload_filters_children_preserves_database_order_and_completes() {
	mut host := FakeHost{rows:[DbThreadMetadata{id:'new',title:'newer'}, DbThreadMetadata{id:'child',parent_session_id:'new'}, DbThreadMetadata{id:'old',title:'older'}]}
	store := new(mut host)
	completion := store.reload_task()
	assert !completion.completed()
	assert store.is_empty()
	host.pump()
	assert completion.completed()
	assert store.entry_ids() == ['new','old']
	old_id := 'old'
	missing_id := 'missing'
	entry := store.thread_from_session_id(&old_id) or { panic('old') }
	assert entry.title == 'older'
	assert store.thread_from_session_id(&missing_id) == none
	assert host.notifications == 1
	clone := store.clone()
	assert clone.entries().len == 2
}

fn test_mutation_and_load_tasks_propagate_failures_and_refresh() {
	mut host := FakeHost{}
	store := new(mut host)
	host.pump()
	save := store.save_thread('record',DbThread{payload:'title'},['/project'])
	save.run(mut host) or { panic(err) }
	assert store.is_empty()
	host.pump()
	assert store.entry_ids() == ['record']
	load := store.load_thread('record')
	result := load.run(mut host) or { panic(err) }
	assert result.value != none
	assert host.loaded == 'record'
	delete := store.delete_thread('record')
	delete.run(mut host) or { panic(err) }
	host.pump()
	assert store.is_empty()
	host.fail_save = true
	failed := store.save_thread('failed',DbThread{},[]string{})
	if _ := failed.run(mut host) { assert false } else { assert err.msg() == 'save failed' }
	assert host.jobs.len == 0
	all := store.delete_threads()
	all.run(mut host) or { panic(err) }
	host.pump()
}

fn test_shared_reload_cancellation_and_nonfatal_reload_failure() {
	mut host := FakeHost{rows:[DbThreadMetadata{id:'first'}]}
	store := new(mut host)
	store.reload(mut host)
	assert host.jobs.len == 2
	host.pump()
	assert host.connections == 1
	assert host.notifications == 1
	held := store.reload_task()
	store.reload(mut host)
	host.fail_list = true
	host.pump()
	assert store.reload_task().completed()
	assert held.completed()
	assert store.entry_ids() == ['first']
	assert host.notifications == 1
}

fn test_global_entity_clones_share_store() {
	mut host := FakeHost{}
	assert try_global(mut host) == none
	init_global(mut host)
	host.pump()
	store := global(mut host)
	other := try_global(mut host) or { panic('global') }
	save := store.save_thread('shared',DbThread{},[]string{})
	save.run(mut host) or { panic(err) }
	host.pump()
	assert other.entry_ids() == ['shared']
}

fn test_metadata_round_trip_preserves_full_dates_and_folder_order() {
	mut host := FakeHost{rows:[DbThreadMetadata{id:'full',title:'owned title'.to_owned(),updated_at:DateTime{seconds:30,nanoseconds:987654321},created_at:DateTime{seconds:10,nanoseconds:123},folder_paths:['/project/b','/project/a']}]}
	store := new(mut host)
	host.pump()
	entries := store.entries()
	assert entries[0].updated_at.seconds == 30
	assert entries[0].updated_at.nanoseconds == 987654321
	assert entries[0].created_at?.seconds == 10
	assert entries[0].folder_paths == ['/project/b','/project/a']
	id := 'full'
	found := store.thread_from_session_id(&id) or { panic('missing metadata') }
	assert found.folder_paths == entries[0].folder_paths
	assert found.created_at?.nanoseconds == 123
	host.rows.clear()
	assert found.title == 'owned title'
	assert entries[0].folder_paths.len == 2
}
