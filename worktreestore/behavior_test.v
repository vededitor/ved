module worktreestore

import sync.arc

#include <unistd.h>
#include <fcntl.h>

fn C.open(&char, int, ...) int
fn C.close(int) int

struct CallRecord implements Owned {
	kind       NativeCall
	text       string
	other      string
	id         u64
	project_id u64
	overwrite  bool
	visible    bool
	scanning   bool
	count      int
}

struct TreeRecord implements Owned {
	kind     TreeCallKind
	path     string
	old_path []string
	scan_id  u64
}

struct EventRecord implements Copy {
	kind      EventKind
	id        u64
	entity_id u64
}

struct TestState implements Owned {
mut:
	drop_store_during_create bool
	lowercase_overrides      map[string]string
	next_resource            u64 = 1000
	created                  map[u64]int
	released                 map[u64]int
	payload_drops            map[u64]int
	names                    map[u64]string
	calls                    []CallRecord
	tree_calls               []TreeRecord
	events                   []EventRecord
	errors                   []string
	handlers                 []RequestKind
	tree_drops               map[u64]int
	api_drops                int
	collab                   bool
	fail                     ?NativeCall
	rename_missing_once      bool
	rename_attempts          int
	excluded                 bool
	root_missing             bool
	rpc_id                   u64    = 81
	rpc_canonical            string = '/remote/repo'
	rpc_scan                 u64    = 7
	rpc_entries              []Entry
}

struct TestLedger {
mut:
	state TestState
}

struct TestQueues {
mut:
	jobs        []Job
	held_stores []WorktreeStore
}

__global ledger = &TestLedger{}
__global queue = &TestQueues{}

struct NativePayload implements Owned, Drop {
	id u64
mut:
	text string
}

@[markused]
fn (mut value NativePayload) drop() {
	ledger.state.payload_drops[value.id]++
	value.text = ''
}

struct ProbeResource implements Owned, Drop {
	value u64
	fd    int
mut:
	payload arc.Arc[NativePayload]
}

fn (value &ProbeResource) id() u64 { return value.value }

fn (value &ProbeResource) release() {
	ledger.state.released[value.value]++
	assert ledger.state.released[value.value] == 1
	assert C.close(value.fd) == 0
}

@[markused]
fn (mut value ProbeResource) drop() { value.payload.drop() }

fn probe_resource(name string) Resource {
	ledger.state.next_resource++
	id := ledger.state.next_resource
	ledger.state.created[id]++
	ledger.state.names[id] = name.clone()
	fd := C.open(c'/dev/null', 0)
	assert fd >= 0
	return resource(ProbeResource{ value: id, fd: fd, payload: arc.new(NativePayload{ id: id, text: name.clone() }) })
}

struct ProbeError implements IError, Owned, Drop {
	number int
mut:
	capture Resource
}

fn (value &ProbeError) msg() string {
	return if value.number == 2 { 'path missing' } else { 'native failure' }
}

fn (value &ProbeError) code() int { return value.number }

@[markused]
fn (mut value ProbeError) drop() { value.capture.drop() }

struct ProbeApi implements Owned, Drop {
mut:
	capture Resource
}

@[markused]
fn (mut value ProbeApi) drop() {
	ledger.state.api_drops++
	value.capture.drop()
}

fn (_ &ProbeApi) unicode_lowercase(text &string) string {
	if value := ledger.state.lowercase_overrides[*text] { return value.clone() }
	return text.to_lower()
}

fn (_ &ProbeApi) local_path_style() PathStyle { return .unix }

fn (_ &ProbeApi) is_via_collab(client &Resource) bool {
	assert client.id() > 0
	return ledger.state.collab
}

fn (_ &ProbeApi) is_not_found(failure &IError) bool { return failure.code() == 2 }

fn (_ &ProbeApi) log_error(message &string) { ledger.state.errors << message.clone() }

fn (_ &ProbeApi) spawn(job Job) { queue.jobs << job }

fn (_ &ProbeApi) register_handler(kind RequestKind) { ledger.state.handlers << kind }

fn (_ &ProbeApi) emit(event StoreEvent) {
	mut id := event.worktree_id
	if event.worktrees.len > 0 {
		mut snapshot := event.worktrees[0].snapshot()
		id = snapshot.borrow().id
		snapshot.drop()
	}
	ledger.state.events << EventRecord{ kind: event.kind, id: id, entity_id: event.entity_id }
	drop_owned(event)
}

fn clean_path(input &string, style PathStyle) string {
	normalized := if style == .windows { input.replace('\\', '/') } else { input.clone() }
	mut parts := []string{}
	for part in normalized.split('/') {
		if part == '' || part == '.' { continue }
		if part == '..' {
			if parts.len > 0 {
				dropped := parts.pop()
				drop_owned(dropped)
			}
		} else {
			parts << part.clone()
		}
	}
	prefix := if normalized.starts_with('/') { '/' } else { '' }
	return prefix + parts.join('/')
}

fn parent_path(input &string) ?string {
	if *input == '/' || input.len == 0 { return none }
	if pos := input.last_index('/') { return if pos == 0 { '/' } else { input[..pos] } }
	return ''
}

fn joined(left &string, right &string, style PathStyle) string {
	text := '${*left}/${*right}'
	return clean_path(&text, style)
}

fn (_ &ProbeApi) invoke(call &Call) !Reply {
	ledger.state.calls << CallRecord{ kind: call.kind, text: call.text.clone(), other: call.other_text.clone(), id: call.id, project_id: call.project_id, overwrite: call.overwrite, visible: call.visible, scanning: call.scanning, count: call.metadata.len }
	if failed := ledger.state.fail {
		if failed == call.kind { return ProbeError{ number: 5, capture: probe_resource('error') } }
	}
	match call.kind {
		.sanitize_path { return Reply{ text: [clean_path(&call.text, call.style)] } }
		.join_path { return Reply{ text: [joined(&call.text, &call.other_text, call.style)] } }
		.parent_path {
			return if parent := parent_path(&call.text) {
				Reply{ text: [parent.clone()] }
			} else {
				Reply{}
			}
		}
		.file_name { return Reply{ text: [call.text.all_after_last('/')] } }
		.validate_relative_path {
			normalized := call.text.replace('\\', '/')
			if normalized.starts_with('/') || '..' in normalized.split('/') { return Reply{} }
			return Reply{ text: [normalized] }
		}
		.strip_prefix {
			left := clean_path(&call.text, call.style)
			right := clean_path(&call.other_text, call.style)
			if left == right { return Reply{ text: [''] } }
			prefix := if right.ends_with('/') { right.clone() } else { right + '/' }
			if left.starts_with(prefix) { return Reply{ text: [left[prefix.len..]] } }
			return Reply{}
		}
		.root_repository_group {
			return Reply{
				text: if call.texts.len > 0 {
					call.texts.clone()
				} else if call.linked {
					[call.other_text.all_before_last('/')]
				} else {
					[call.text.clone()]
				}
			}
		}
		.allocate_worktree_id { return Reply{ id: 41 } }
		.rename {
			ledger.state.rename_attempts++
			if ledger.state.rename_missing_once && ledger.state.rename_attempts == 1 {
				return ProbeError{ number: 2, capture: probe_resource('rename_error') }
			}
		}
		.new_local_worktree {
			assert call.counters.len == 1
			first := call.counters[0].next()
			snapshot := Snapshot{
				id:                call.id
				entity_id:         call.id + 100
				visible:           call.visible
				abs_path:          call.text.clone()
				root_name:         call.text.all_after_last('/')
				entries:           [Entry{ id: first, path: '' }]
				root_entry_id:     first
				visible_entries:   1
				completed_scan_id: if call.scanning {
					u64(0)
				} else {
					u64(1)
				}
			}
			tree := probe_tree_with_backing(snapshot, call.resources[0].clone())
			if ledger.state.drop_store_during_create {
				for queue.held_stores.len > 0 {
					mut owner := queue.held_stores.pop()
					owner.drop()
				}
			}
			return Reply{ worktrees: [tree] }
		}
		.new_remote_worktree {
			metadata := &call.metadata[0]
			snapshot := Snapshot{ id: metadata.id, entity_id: metadata.id + 100, visible: metadata.visible, abs_path: metadata.abs_path.clone(), root_name: metadata.root_name.clone(), common_dir: metadata.root_repo_common_dir.clone(), linked_worktree: metadata.root_repo_is_linked_worktree, remote: true, path_style: call.style }
			return Reply{ worktrees: [probe_tree_with_backing(snapshot, call.resources[0].clone())] }
		}
		.rpc_add {
			return Reply{ metadata: [WorktreeMetadata{ id: ledger.state.rpc_id, abs_path: ledger.state.rpc_canonical.clone() }] }
		}
		.rpc_copy, .rpc_rename {
			return Reply{ protocol: [ProtocolReply{ entries: ledger.state.rpc_entries.clone(), worktree_scan_id: ledger.state.rpc_scan }] }
		}
		else {}
	}
	return Reply{}
}

struct TreeState implements Owned {
mut:
	snapshot  Snapshot
	listeners []TreeListener
	releases  []ReleaseListener
	sinks     []UpdateSink
}

struct ProbeTree implements Owned, Drop {
mut:
	state   SharedCell[TreeState]
	capture Resource
	backing Resource
}

fn probe_tree_with_backing(snapshot Snapshot, backing Resource) Worktree {
	return worktree(ProbeTree{ state: shared_cell(TreeState{ snapshot: snapshot }), capture: probe_resource('tree'), backing: backing })
}

fn probe_tree(snapshot Snapshot) Worktree {
	return probe_tree_with_backing(snapshot, probe_resource('tree_backing'))
}

fn (value &ProbeTree) contains_entry(id u64) bool {
	mut guard := read_recover(&value.state)
	mut found := false
	for i in 0 .. guard.get().snapshot.entries.len {
		if guard.get().snapshot.entries[i].id == id {
			found = true
			break
		}
	}
	guard.drop()
	return found
}

fn (value &ProbeTree) snapshot() Snapshot {
	mut guard := read_recover(&value.state)
	mut values := [guard.get().snapshot.clone()]
	guard.drop()
	return values.pop()
}

fn (value &ProbeTree) subscribe(listener TreeListener) {
	mut guard := write_recover(&value.state)
	mut state := unsafe { guard.get() }
	state.listeners << listener
	guard.drop()
}

fn (value &ProbeTree) observe_release(listener ReleaseListener) {
	mut guard := write_recover(&value.state)
	mut state := unsafe { guard.get() }
	state.releases << listener
	guard.drop()
}

fn (value &ProbeTree) observe_updates(sink UpdateSink) {
	mut guard := write_recover(&value.state)
	mut state := unsafe { guard.get() }
	state.sinks = [sink]
	guard.drop()
}

fn (value &ProbeTree) invoke(call &TreeCall) !TreeReply {
	ledger.state.tree_calls << TreeRecord{ kind: call.kind, path: call.path.clone(), old_path: call.old_path.clone(), scan_id: call.scan_id }
	mut guard := write_recover(&value.state)
	mut state := unsafe { guard.get() }
	mut entries := []Entry{}
	mut responses := []ProtocolReply{}
	match call.kind {
		.wait_snapshot { state.snapshot.completed_scan_id = call.scan_id }
		.stop_observing { state.sinks = []UpdateSink{} }
		.refresh_entry {
			if !ledger.state.excluded { entries << Entry{ id: 999, path: call.path.clone() } }
		}
		.update_abs_path_refresh {
			state.snapshot.abs_path = call.path.clone()
			if ledger.state.root_missing {
				state.snapshot.root_entry_id = none
				state.snapshot.entries = []Entry{}
			}
		}
		.insert_entry {
			entries = call.entries.clone()
			state.snapshot.scan_id = call.scan_id
		}
		.handle_create, .handle_delete, .handle_trash, .handle_restore, .handle_expand,
		.handle_expand_all {
			assert call.protocol.len == 1
			responses << ProtocolReply{ id: call.protocol[0].entry_id, worktree_scan_id: state.snapshot.scan_id, payload: [probe_resource('protocol_reply')] }
		}
		else {}
	}
	guard.drop()
	return TreeReply{ entries: entries, protocol: responses }
}

@[markused]
fn (mut value ProbeTree) drop() {
	mut guard := write_recover(&value.state)
	mut state := unsafe { guard.get() }
	id := state.snapshot.id
	mut releases := []ReleaseListener{}
	for state.releases.len > 0 { releases << state.releases.pop() }
	guard.drop()
	for releases.len > 0 {
		listener := releases.pop()
		listener.released()
		drop_owned(listener)
	}
	ledger.state.tree_drops[id]++
	value.state.drop()
	value.capture.drop()
	value.backing.drop()
}

fn sample_snapshot(id u64, visible bool) Snapshot {
	return Snapshot{
		id:                id
		entity_id:         id + 100
		visible:           visible
		abs_path:          '/work/${id}'
		root_name:         '${id}'
		entries:           [
			Entry{ id: id * 10, path: '' },
			Entry{ id: id * 10 + 1, path: 'file.txt' },
		]
		root_entry_id:     id * 10
		completed_scan_id: 1
		scan_id:           3
		visible_entries:   2
	}
}

fn fresh_api() Api {
	assert queue.jobs.len == 0 && queue.held_stores.len == 0
	ledger.state = TestState{}
	return api(ProbeApi{ capture: probe_resource('api') })
}

fn local_store(native &Api, retain bool) WorktreeStore {
	return local(retain, probe_resource('fs'), default_counter(), native.clone())
}

fn remote_store(native &Api) WorktreeStore {
	return remote(false, probe_resource('upstream'), 7, .unix, default_counter(), native.clone())
}

fn run_one() bool {
	if queue.jobs.len == 0 { return false }
	queue.jobs.reverse_in_place()
	mut job := queue.jobs.pop()
	queue.jobs.reverse_in_place()
	if job.run() { job.drop() } else { queue.jobs << job }
	return true
}

fn drain_jobs() {
	mut count := 0
	for queue.jobs.len > 0 {
		assert count < 100
		run_one()
		count++
	}
	queue.jobs = []Job{}
}

fn finish_api(mut native Api) {
	drain_jobs()
	native.drop()
	assert ledger.state.api_drops == 1
	assert ledger.state.created == ledger.state.released
	assert ledger.state.created == ledger.state.payload_drops
}

fn count_calls(kind NativeCall) int {
	mut result := 0
	for i in 0 .. ledger.state.calls.len { if ledger.state.calls[i].kind == kind { result++ } }
	return result
}

fn count_events(kind EventKind) int {
	mut result := 0
	for e in ledger.state.events { if e.kind == kind { result++ } }
	return result
}

fn task_value(task &Task) Output {
	mut poll := task.poll() or { panic(err) }
	assert !poll.pending
	result := poll.output.clone()
	drop_owned(poll)
	return result
}

fn task_error(task &Task) string {
	task.poll() or {
		message := err.msg().clone()
		drop_owned(err)
		return message
	}
	panic('expected task error')
}

fn tree_ids(trees []Worktree) []u64 {
	mut ids := []u64{}
	for i in 0 .. trees.len {
		mut snapshot := trees[i].snapshot()
		ids << snapshot.borrow().id
		snapshot.drop()
	}
	drop_owned(trees)
	return ids
}

fn test_path_pairs_replace_folder_main_preserve_duplicates_and_filter_delta_clones() {
	raw := ['/z'.clone(), '/a'.clone(), '/z'.clone()]
	paths := path_list(&raw)
	assert paths.ordered_paths() == raw
	assert *paths.paths() == ['/a', '/z', '/z']
	mut value := from_folder_paths(&paths)
	main := '/main'.clone()
	folder := '/a'.clone()
	value.add_path(&main, &folder)
	value.add_path(&main, &folder)
	assert value.ordered_pairs() == [PathPair{ main: '/z', folder: '/z' },
		PathPair{ main: '/main', folder: '/a' }, PathPair{ main: '/z', folder: '/z' }]
	value.set_delta_clone(&folder, [DeltaClone{ path: '/main/.git', checkout_path: '/checkout'.clone() }])
	assert value.delta_clone(&folder) or { panic('clone') }.path == '/main/.git'
	value.remove_main_path(&main)
	assert value.delta_clone(&folder) == none && value.ordered_pairs().len == 2
	z := '/z'.clone()
	value.remove_folder_path(&z)
	assert value.is_empty()
	wrong := from_path_lists(path_list(&['/a']), path_list(&[]string{})) or {
		assert err.msg().contains('1 entries')
		WorktreePaths{}
	}
	assert wrong.is_empty()
}

fn test_path_clone_json_roundtrip_sorted_keys_borrowed_views_and_invalid_json() {
	source := ['/b'.clone(), '/a'.clone()]
	list := path_list(&source)
	original := from_folder_paths(&list).with_delta_clones({
		'/b':       DeltaClone{ path: '/b/.git' }
		'/a':       DeltaClone{ path: '/a/.git', is_linked_worktree: true, checkout_path: '/co'.clone() }
		'/ignored': DeltaClone{ path: '/other' }
	})
	encoded := original.serialized_delta_clones() or { panic('serialized') }
	assert encoded.index('"/a"') or { 99 } < encoded.index('"/b"') or { 0 }
	decoded := from_folder_paths(original.folder_path_list()).with_serialized_delta_clones(&[encoded.clone()])
	assert original.eq(&decoded)
	assert *decoded.main_worktree_path_list().paths() == ['/a', '/b']
	bad := from_folder_paths(original.folder_path_list()).with_serialized_delta_clones(&['{bad'])
	assert bad.delta_clones().len == 0
}

fn test_counter_owners_share_atomic_values_and_app_default_is_one() {
	app := new_app_ids()
	mut first := get_counter(&app)
	mut second := first.clone()
	assert first.next() == 1 && second.next() == 2
	first.drop()
	assert second.next() == 3
	second.drop()
}

fn test_weak_worktrees_snapshot_borrows_and_final_release_events() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut tree := probe_tree(sample_snapshot(1, false))
	store.add(&tree)
	mut snapshot := tree.snapshot()
	mut borrowed := store.entry_for_id(11) or { panic('entry') }
	assert borrowed.borrow().path == 'file.txt'
	tree.drop()
	assert ledger.state.tree_drops[1] == 1
	assert count_events(.released) == 1 && count_events(.removed) == 1
	diagnostics := store.diagnostics()
	assert diagnostics.dead_weak_handles == 1 && diagnostics.live_worktrees == 0
	assert snapshot.borrow().entries.len == 2 && borrowed.borrow().path == 'file.txt'
	snapshot.drop()
	borrowed.drop()
	store.drop()
	finish_api(mut native)
}

fn test_shared_creation_future_deduplicates_paths_and_initial_scan_waits_for_snapshot() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	path := '/work/new'.clone()
	alias := '/work/./new'.clone()
	mut first := store.create_worktree(&path, true)
	mut second := store.create_worktree(&alias, false)
	mut waiter := store.wait_for_initial_scan()
	assert first.poll() or { panic(err) }.pending && second.poll() or { panic(err) }.pending
	assert !waiter.poll() && store.diagnostics().loading_worktrees == 1
	assert queue.jobs.len == 1
	run_one()
	first_value := task_value(&first)
	assert first_value.worktrees.len == 1 && count_calls(.new_local_worktree) == 1
	assert store.diagnostics().loading_worktrees == 0 && !store.initial_scan_completed()
	assert !waiter.poll()
	run_one()
	assert waiter.poll() && store.initial_scan_completed()
	second_value := task_value(&second)
	assert tree_ids(second_value.worktrees.clone()) == [u64(1)]
	drop_owned(first_value)
	drop_owned(second_value)
	first.drop()
	second.drop()
	store.drop()
	assert waiter.poll()
	waiter.drop()
	finish_api(mut native)
}

fn test_cancelled_creation_drops_captures_clears_loading_and_wakes_waiter() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	path := '/cancelled'.clone()
	mut task := store.create_worktree(&path, true)
	mut waiter := store.wait_for_initial_scan()
	assert !waiter.poll()
	mut cancelled := queue.jobs.pop()
	cancelled.drop()
	assert task_error(&task) == 'task canceled'
	assert store.diagnostics().loading_worktrees == 0 && waiter.poll()
	assert count_calls(.new_local_worktree) == 0
	task.drop()
	waiter.drop()
	store.drop()
	finish_api(mut native)
}

fn test_shared_creation_error_payload_survives_until_last_future_owner() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	ledger.state.fail = NativeCall.new_local_worktree
	path := '/failed'.clone()
	mut one := store.create_worktree(&path, true)
	mut two := one.clone()
	drain_jobs()
	assert task_error(&one) == 'native failure' && store.initial_scan_completed()
	mut error_id := u64(0)
	for id, name in ledger.state.names { if name == 'error' { error_id = id } }
	assert error_id > 0 && ledger.state.released[error_id] == 0
	one.drop()
	assert ledger.state.released[error_id] == 0
	two.drop()
	assert ledger.state.released[error_id] == 1
	ledger.state.fail = none
	store.drop()
	finish_api(mut native)
}

fn test_weak_creation_observes_store_destruction_and_closes_scan_channel() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	path := '/dropped'.clone()
	mut task := store.create_worktree(&path, true)
	mut waiter := store.wait_for_initial_scan()
	store.drop()
	assert waiter.poll()
	drain_jobs()
	assert task_error(&task) == 'Dropped worktree store'
	assert count_calls(.new_local_worktree) == 0
	task.drop()
	waiter.drop()
	finish_api(mut native)
}

fn test_remote_creation_ssh_home_paths_reuses_ids_and_rejects_collab() {
	mut native := fresh_api()
	mut store := remote_store(&native)
	path := '/~/repo'.clone()
	mut task := store.create_worktree(&path, false)
	drain_jobs()
	result := task_value(&task)
	assert tree_ids(result.worktrees.clone()) == [u64(81)]
	mut saw_home := false
	for i in 0 .. ledger.state.calls.len {
		if ledger.state.calls[i].kind == .rpc_add {
			saw_home = ledger.state.calls[i].text == '~/repo'
		}
	}
	assert saw_home && count_calls(.clear_local_settings) == 1
	other := '/alias'.clone()
	mut reused := store.create_worktree(&other, false)
	drain_jobs()
	reused_value := task_value(&reused)
	assert count_calls(.new_remote_worktree) == 1 && tree_ids(reused_value.worktrees.clone()) == [u64(81)]
	ledger.state.collab = true
	denied_path := '/denied'.clone()
	mut denied := store.create_worktree(&denied_path, true)
	mut same_denied := store.create_worktree(&denied_path, false)
	assert denied.poll() or { panic(err) }.pending
	assert queue.jobs.len == 1 && store.diagnostics().loading_worktrees == 1
	assert !store.initial_scan_completed()
	drain_jobs()
	assert task_error(&denied) == 'cannot create worktrees via collab'
	assert task_error(&same_denied) == 'cannot create worktrees via collab'
	assert store.diagnostics().loading_worktrees == 0 && store.initial_scan_completed()
	assert queue.jobs.len == 0
	same_denied.drop()
	denied.drop()
	drop_owned(reused_value)
	reused.drop()
	drop_owned(result)
	task.drop()
	store.drop()
	finish_api(mut native)
}

fn test_local_copy_case_only_rename_parent_retry_and_excluded_result() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut snapshot := sample_snapshot(1, true)
	snapshot.case_sensitive = false
	mut tree := probe_tree(snapshot)
	store.add(&tree)
	mut copied := store.copy_entry(11, ProjectPath{ worktree_id: 1, path: 'copy.txt' })
	drain_jobs()
	copy_result := task_value(&copied)
	assert copy_result.entries[0].path == 'copy.txt' && count_calls(.copy_recursive) == 1
	drop_owned(copy_result)
	copied.drop()
	ledger.state.rename_missing_once = true
	ledger.state.excluded = true
	mut renamed := store.rename_entry(11, ProjectPath{ worktree_id: 1, path: 'FILE.TXT' })
	drain_jobs()
	renamed_result := task_value(&renamed)
	assert renamed_result.excluded_path == ['/work/1/FILE.TXT']
	assert ledger.state.rename_attempts == 2 && count_calls(.create_dir) == 1
	for i in 0 .. ledger.state.calls.len {
		if ledger.state.calls[i].kind == .rename {
			assert ledger.state.calls[i].overwrite
		}
	}
	mut saw_refresh := false
	for i in 0 .. ledger.state.tree_calls.len {
		if ledger.state.tree_calls[i].kind == .refresh_entry && ledger.state.tree_calls[i].path == 'FILE.TXT' {
			saw_refresh = ledger.state.tree_calls[i].old_path == ['file.txt']
		}
	}
	assert saw_refresh
	drop_owned(renamed_result)
	renamed.drop()
	tree.drop()
	store.drop()
	finish_api(mut native)
}

fn test_root_rename_updates_snapshot_eagerly_and_handles_missing_root() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut tree := probe_tree(sample_snapshot(1, true))
	store.add(&tree)
	mut task := store.rename_entry(10, ProjectPath{ worktree_id: 1, path: 'renamed' })
	drain_jobs()
	result := task_value(&task)
	assert result.entries[0].id == 10
	drop_owned(result)
	task.drop()
	mut snapshot := tree.snapshot()
	assert snapshot.borrow().abs_path == '/work/renamed'
	snapshot.drop()
	ledger.state.root_missing = true
	mut missing := store.rename_entry(10, ProjectPath{ worktree_id: 1, path: 'excluded' })
	drain_jobs()
	excluded := task_value(&missing)
	assert excluded.excluded_path == ['/work/excluded']
	drop_owned(excluded)
	missing.drop()
	tree.drop()
	store.drop()
	finish_api(mut native)
}

fn test_remote_copy_inserts_scan_response_and_rename_resolves_latest_path() {
	mut native := fresh_api()
	mut store := remote_store(&native)
	mut source := sample_snapshot(1, true)
	source.remote = true
	mut tree := probe_tree(source)
	store.add(&tree)
	ledger.state.rpc_entries = [Entry{ id: 72, path: 'copied' }]
	mut copied := store.copy_entry(11, ProjectPath{ worktree_id: 1, path: 'copied' })
	drain_jobs()
	result := task_value(&copied)
	assert result.entries[0].id == 72
	assert count_calls(.copy_recursive) == 0 && count_calls(.join_path) == 0
	assert ledger.state.tree_calls[ledger.state.tree_calls.len - 1].scan_id == 7
	drop_owned(result)
	copied.drop()
	ledger.state.rpc_entries = []Entry{}
	mut renamed := store.rename_entry(11, ProjectPath{ worktree_id: 1, path: 'new-name' })
	changed := tree.borrow().invoke(&TreeCall{ kind: .update_abs_path_refresh, path: '/changed/root' }) or { panic(err) }
	drop_owned(changed)
	drain_jobs()
	excluded := task_value(&renamed)
	assert excluded.excluded_path == ['/changed/root/new-name']
	drop_owned(excluded)
	renamed.drop()
	tree.drop()
	store.drop()
	finish_api(mut native)
}

fn test_rpc_privacy_checks_protocol_results_and_owned_handler_capture() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut source := sample_snapshot(1, true)
	source.entries = [Entry{ id: 11, path: 'private.txt', is_private: true }]
	mut tree := probe_tree(source)
	store.add(&tree)
	mut missing := store.handle_delete_project_entry(ProtocolRequest{ entry_id: 11 })
	assert task_error(&missing) == 'no downstream client'
	missing.drop()
	mut missing_rename := store.handle_rename_project_entry(ProtocolRequest{ entry_id: 11, new_worktree_id: 1, new_path: 'copy' })
	assert task_error(&missing_rename) == 'no downstream client'
	missing_rename.drop()
	store.shared(99, probe_resource('downstream'))
	drain_jobs()
	mut denied := store.handle_delete_project_entry(ProtocolRequest{ entry_id: 11 })
	assert task_error(&denied) == 'entry is private'
	denied.drop()
	mut denied_rename := store.handle_rename_project_entry(ProtocolRequest{ entry_id: 11, new_worktree_id: 1, new_path: 'copy' })
	assert task_error(&denied_rename) == 'entry is private'
	denied_rename.drop()
	store.shared(remote_server_project_id, probe_resource('remote_server'))
	mut copied := store.handle_copy_project_entry(ProtocolRequest{ entry_id: 11, new_worktree_id: 1, new_path: 'copy' })
	mut restored := store.handle_restore_project_entry(ProtocolRequest{ worktree_id: 1 })
	store.drop()
	tree.drop()
	drain_jobs()
	response := task_value(&copied)
	assert response.protocol[0].worktree_scan_id == 3 && response.protocol[0].entries[0].path == 'copy'
	restored_response := task_value(&restored)
	assert restored_response.protocol[0].payload.len == 1
	drop_owned(response)
	drop_owned(restored_response)
	copied.drop()
	restored.drop()
	finish_api(mut native)
}

fn test_visibility_diagnostics_ordering_and_path_grouping() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut one := probe_tree(sample_snapshot(1, true))
	mut two_snapshot := sample_snapshot(2, true)
	two_snapshot.common_dir = ['/source/repo/.git']
	two_snapshot.source_common_dir = ['/origin/repo']
	two_snapshot.work_directory = ['/delta/checkout']
	two_snapshot.linked_worktree = true
	mut two := probe_tree(two_snapshot)
	mut third_snapshot := sample_snapshot(3, false)
	third_snapshot.single_file = true
	mut three := probe_tree(third_snapshot)
	store.add(&one)
	store.add(&two)
	store.add(&three)
	assert tree_ids(store.visible_worktrees()) == [u64(1), 2]
	assert tree_ids(store.visible_worktrees_and_single_files()) == [u64(1), 2, 3]
	diagnostics := store.diagnostics()
	assert diagnostics.total_entries == 6 && diagnostics.visible_entries == 6 && diagnostics.strong_handles == 2 && diagnostics.visible_worktrees == 2
	assert diagnostics.largest_worktree[0].path == '/work/1'
	store.move_worktree(3, 1) or { panic(err) }
	assert tree_ids(store.worktrees()) == [u64(3), 1, 2]
	store.move_worktree(3, 2) or { panic(err) }
	assert tree_ids(store.worktrees()) == [u64(1), 2, 3]
	store.move_worktree(99, 99) or { panic(err) }
	mut failed := false
	store.move_worktree(99, 1) or {
		assert err.msg().contains('99')
		failed = true
	}
	assert failed
	paths := store.paths()
	git_paths := store.git_paths()
	assert paths.ordered_pairs()[1].main == '/origin/repo'
	assert git_paths.ordered_pairs()[1].main == '/source/repo'
	folder := '/work/2'.clone()
	clone := paths.delta_clone(&folder) or { panic('delta clone') }
	assert clone.path == '/source/repo/.git' && clone.checkout_path == ?string('/delta/checkout')
	assert git_paths.delta_clones().len == 0
	absolute := '/work/1/file.txt'.clone()
	project := store.project_path_for_absolute_path(&absolute) or { panic('project path') }
	assert project.path == 'file.txt' && store.absolutize(&project) == ?string(absolute)
	one.drop()
	two.drop()
	three.drop()
	store.drop()
	finish_api(mut native)
}

fn test_share_upgrades_weak_handles_unshare_releases_hidden_and_repeated_remove_is_quiet() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut tree := probe_tree(sample_snapshot(1, false))
	store.add(&tree)
	store.shared(99, probe_resource('shared_client'))
	drain_jobs()
	tree.drop()
	assert ledger.state.tree_drops[1] == 0
	store.unshared()
	assert ledger.state.tree_drops[1] == 1
	assert store.diagnostics().dead_weak_handles == 1
	mut visible := probe_tree(sample_snapshot(2, true))
	store.add(&visible)
	store.shared(99, probe_resource('new_shared_client'))
	drain_jobs()
	before := count_calls(.send_project_update)
	store.remove_worktree(2)
	drain_jobs()
	after := count_calls(.send_project_update)
	assert after == before + 1
	store.remove_worktree(2)
	drain_jobs()
	assert count_calls(.send_project_update) == after
	visible.drop()
	drain_jobs()
	store.drop()
	finish_api(mut native)
}

fn test_metadata_reuses_existing_remote_entities_and_registration_and_allocation() {
	mut native := fresh_api()
	init(&native)
	init_remote(&native)
	assert ledger.state.handlers == [RequestKind.create, .copy, .delete, .trash, .restore, .expand,
		.expand_all, .allocate]
	mut store := remote_store(&native)
	mut old := probe_tree(sample_snapshot(1, true))
	store.add(&old)
	store.set_worktrees_from_proto([
		WorktreeMetadata{ id: 1, visible: false, abs_path: '/ignored' },
		WorktreeMetadata{ id: 2, visible: true, root_name: 'two', abs_path: '/remote/two' },
	], 17) or { panic(err) }
	assert tree_ids(store.worktrees()) == [u64(1), 2]
	metadata := store.worktree_metadata_protos()
	assert metadata[0].abs_path == '/work/1' && metadata[0].visible
	store.disconnected_from_host()
	mut local_id := store.next_worktree_id()
	assert task_value(&local_id).id == 1
	local_id.drop()
	old.drop()
	store.drop()
	finish_api(mut native)
}

fn test_remote_server_allocation_and_event_payloads_follow_owned_native_callbacks() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	store.shared(remote_server_project_id, probe_resource('server_client'))
	assert queue.jobs.len == 0
	mut allocation := store.next_worktree_id()
	drain_jobs()
	assert task_value(&allocation).id == 41
	allocation.drop()
	app := new_app_ids()
	mut next := store.handle_allocate_worktree_id(&app)
	assert task_value(&next).protocol[0].id == 1
	next.drop()
	listener := TreeListener{ store: store.downgrade(), worktree_id: 7 }
	listener.on_event(TreeEvent{ kind: .updated_entries, changes: [probe_resource('changes')] })
	listener.on_event(TreeEvent{ kind: .deleted })
	assert count_events(.updated_entries) == 1 && count_events(.removed) == 0
	mut sink := UpdateSink{ api: native.clone(), client: probe_resource('update_client'), project_id: 99 }
	assert sink.send(probe_resource('update'))
	ledger.state.collab = true
	assert sink.send(probe_resource('collab_update'))
	ledger.state.fail = NativeCall.request_worktree_update
	assert !sink.send(probe_resource('failed_update'))
	assert count_calls(.send_worktree_update) == 1 && count_calls(.request_worktree_update) == 2
	sink.drop()
	drop_owned(listener)
	ledger.state.fail = none
	store.drop()
	finish_api(mut native)
}

fn test_creation_and_metadata_failures_release_upgraded_owners_and_retired_trees() {
	mut native := fresh_api()
	mut store := remote_store(&native)
	ledger.state.fail = NativeCall.rpc_add
	path := '/remote-error'.clone()
	mut task := store.create_worktree(&path, false)
	drain_jobs()
	assert task_error(&task) == 'native failure'
	task.drop()
	ledger.state.fail = none
	mut old := probe_tree(sample_snapshot(1, true))
	store.add(&old)
	old.drop()
	ledger.state.fail = NativeCall.new_remote_worktree
	mut failed := false
	store.set_worktrees_from_proto([WorktreeMetadata{ id: 2, visible: true, abs_path: '/new' }], 5) or {
		message := err.msg().clone()
		drop_owned(err)
		assert message == 'native failure'
		failed = true
	}
	assert failed && ledger.state.tree_drops[1] == 1
	ledger.state.fail = none
	store.drop()
	finish_api(mut native)
}

fn test_existing_worktree_results_retain_independent_handles_and_scanning_can_be_disabled() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut tree := probe_tree(sample_snapshot(1, false))
	store.add(&tree)
	path := '/work/1/file.txt'.clone()
	mut existing := store.find_or_create_worktree(&path, true)
	result := task_value(&existing)
	assert result.relative_path == 'file.txt' && result.worktrees.len == 1
	assert count_calls(.new_local_worktree) == 0
	tree.drop()
	assert ledger.state.tree_drops[1] == 0
	drop_owned(result)
	existing.drop()
	assert ledger.state.tree_drops[1] == 1
	store.disable_scanner()
	assert store.initial_scan_completed()
	other := '/new-unscanned'.clone()
	mut created := store.find_or_create_worktree(&other, true)
	drain_jobs()
	value := task_value(&created)
	assert value.relative_path == '' && store.initial_scan_completed()
	for i in 0 .. ledger.state.calls.len {
		if ledger.state.calls[i].kind == .new_local_worktree {
			assert !ledger.state.calls[i].scanning
		}
	}
	drop_owned(value)
	created.drop()
	store.drop()
	finish_api(mut native)
}

fn test_store_expiry_during_local_constructor_releases_new_worktree() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut weak := store.downgrade()
	path := '/constructor-expiry'.clone()
	mut task := store.create_worktree(&path, false)
	queue.held_stores << store
	ledger.state.drop_store_during_create = true
	drain_jobs()
	assert task_error(&task) == 'Dropped worktree store'
	assert ledger.state.tree_drops[1] == 1 && count_events(.added) == 0
	alive := if mut value := weak.upgrade() {
		value.drop()
		true
	} else {
		false
	}
	assert !alive
	task.drop()
	weak.drop()
	finish_api(mut native)
}

fn test_case_only_rename_uses_full_unicode_lowercase_expansion_and_context() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	ledger.state.lowercase_overrides['/work/1/İ'] = '/work/1/i̇'
	ledger.state.lowercase_overrides['/work/2/ΟΣ'] = '/work/2/ος'
	mut first_snapshot := sample_snapshot(1, true)
	first_snapshot.case_sensitive = false
	first_snapshot.entries = [Entry{ id: 11, path: 'İ' }]
	mut first := probe_tree(first_snapshot)
	store.add(&first)
	mut task := store.rename_entry(11, ProjectPath{ worktree_id: 1, path: 'i̇' })
	drain_jobs()
	output := task_value(&task)
	drop_owned(output)
	task.drop()
	mut second_snapshot := sample_snapshot(2, true)
	second_snapshot.case_sensitive = false
	second_snapshot.entries = [Entry{ id: 21, path: 'ΟΣ' }]
	mut second := probe_tree(second_snapshot)
	store.add(&second)
	mut another := store.rename_entry(21, ProjectPath{ worktree_id: 2, path: 'ος' })
	drain_jobs()
	second_output := task_value(&another)
	drop_owned(second_output)
	another.drop()
	assert count_calls(.rename) == 2
	for i in 0 .. ledger.state.calls.len {
		if ledger.state.calls[i].kind == .rename {
			assert ledger.state.calls[i].overwrite
		}
	}
	first.drop()
	second.drop()
	store.drop()
	finish_api(mut native)
}

fn test_rename_error_context_retains_native_cause_until_last_task_owner() {
	mut native := fresh_api()
	mut store := local_store(&native, false)
	mut tree := probe_tree(sample_snapshot(1, true))
	store.add(&tree)
	ledger.state.fail = NativeCall.rename
	mut task := store.rename_entry(11, ProjectPath{ worktree_id: 1, path: 'renamed' })
	mut retained := task.clone()
	drain_jobs()
	assert task_error(&task).starts_with('renaming /work/1/file.txt into /work/1/renamed: native failure')
	mut id := u64(0)
	for key, name in ledger.state.names { if name == 'error' { id = key } }
	assert id > 0 && ledger.state.released[id] == 0
	task.drop()
	assert ledger.state.released[id] == 0
	retained.drop()
	assert ledger.state.released[id] == 1
	ledger.state.fail = none
	tree.drop()
	store.drop()
	finish_api(mut native)
}
