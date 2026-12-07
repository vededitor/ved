// vtest vflags: -ownership
module diffbufferlist
import sync.arc
struct MockHost {
    repository arc.Arc[Repository]
    ready arc.Atomic[u32]
    failed arc.Atomic[bool]
    started arc.Atomic[int]
    completed arc.Atomic[int]
    cancelled arc.Atomic[int]
    last_mode arc.Atomic[int]
    conflicts arc.Atomic[int]
}
fn mock() MockHost {
    return MockHost{repository: arc.new(Repository{id: 1}), ready: arc.new_atomic(u32(0)), failed: arc.new_atomic(false), started: arc.new_atomic(0), completed: arc.new_atomic(0), cancelled: arc.new_atomic(0), last_mode: arc.new_atomic(-1), conflicts: arc.new_atomic(0)}
}
fn (host &MockHost) task(id u64) NativeTask {
    completed := host.completed.clone()
    cancelled := host.cancelled.clone()
    return NativeTask{id: id, release: fn [completed, cancelled] (_ u64, done bool) { if done { completed.add(1) } else { cancelled.add(1) } }}
}
fn (host &MockHost) active_repository(store &GitStore) ?arc.Arc[Repository] { return host.repository.clone() }
fn (host &MockHost) subscribe(store &GitStore) NativeTask { return host.task(6) }
fn (host &MockHost) watch_worker() NativeTask { return host.task(7) }
fn (host &MockHost) snapshot(repo &Repository) RepositorySnapshot {
    return RepositorySnapshot{statuses: [StatusEntry{repo_path: 'a', status: FileStatus{index_status: .modified}}, StatusEntry{repo_path: 'deleted', status: FileStatus{kind: .untracked}}, StatusEntry{repo_path: 'conflict', status: FileStatus{kind: .conflicted}}, StatusEntry{repo_path: 'unchanged'}]}
}
fn (host &MockHost) repository_and_path(store &GitStore, buffer_id u64) ?RepoAndPath { return RepoAndPath{repo: host.repository.clone(), path: 'a'} }
fn (host &MockHost) project_path(repo &Repository, path &string) ?string { return '/work/${path}' }
fn (host &MockHost) begin_tree_diff(repo &Repository, base &string, with_worktree bool) NativeTask { host.started.add(1); return host.task(if with_worktree { u64(2) } else { u64(1) }) }
fn (host &MockHost) poll_tree_diff(task &NativeTask) !TreeReply {
    if host.failed.load() { return error('missing ref') }
    bit := if task.id == 1 { u32(1) } else { u32(2) }
    if host.ready.load() & bit == 0 { return TreeReply{} }
    return TreeReply{ready: true, diff: TreeDiff{entries: {'a': TreeDiffStatus{kind: .modified}, 'deleted': TreeDiffStatus{kind: .deleted}, 'new': TreeDiffStatus{kind: .added}}}}
}
fn (host &MockHost) begin_open(store &GitStore, path &string) NativeTask { host.started.add(1); return host.task(3) }
fn (host &MockHost) begin_diff(store &GitStore, repo &Repository, buffer &Buffer, mode DiffMode, old ?Oid) NativeTask { host.last_mode.store(int(mode)); return host.task(4) }
fn (host &MockHost) begin_conflict(store &GitStore, buffer &Buffer) NativeTask { host.conflicts.add(1); return host.task(5) }
fn (host &MockHost) poll_load(task &NativeTask) !LoadReply {
    if host.failed.load() { return error('load failed') }
    return match task.id {
        3 { LoadReply{ready: true, buffer: arc.new(Buffer{id: 10})} }
        4 { LoadReply{ready: true, diff: arc.new(BufferDiff{id: 20}), index_buffer: arc.new(Buffer{id: 11})} }
        5 { LoadReply{ready: true, conflict: arc.new(ConflictSet{id: 30})} }
        else { return error('unexpected task') }
    }
}
fn (host &MockHost) notify() {}

fn test_status_precedence_and_sorted_snapshot() {
    snapshot := RepositorySnapshot{statuses: [StatusEntry{repo_path: 'deleted', status: FileStatus{kind: .untracked}}, StatusEntry{repo_path: 'new', status: FileStatus{kind: .untracked}}, StatusEntry{repo_path: 'conflict', status: FileStatus{kind: .conflicted}}]}
    committed := TreeDiff{entries: {'deleted': TreeDiffStatus{kind: .deleted}}}
    tree := TreeDiff{entries: {'deleted': TreeDiffStatus{kind: .deleted}, 'a': TreeDiffStatus{kind: .added}}}
    entries := build_statuses(&snapshot, &committed, &tree)
    assert entries.map(it.repo_path) == ['a', 'conflict', 'deleted', 'new']
    assert entries[2].status.kind == .tracked && entries[2].status.index_status == .deleted
    assert !status_overrides_tree(FileStatus{kind: .untracked}, TreeDiffStatus{kind: .deleted})
    assert status_overrides_tree(FileStatus{kind: .conflicted}, TreeDiffStatus{kind: .deleted})
}
fn test_reload_waits_for_both_results_and_filters_events() {
    host := mock()
    store := arc.new(GitStore{id: 1})
    mut list := new(DiffBase{kind: .merge, base_ref: 'main'}, store.clone(), none, &host)
    assert list.is_awaiting_tree_diff()
    assert list.load_buffers(&host).len == 0
    list.handle_status_updates(&host)
    assert list.is_tree_base_loading() && host.started.load() == 2
    host.ready.store(1)
    assert !(list.poll_reload(&host) or { panic(err) })
    assert list.is_tree_base_loading()
    host.ready.store(3)
    assert list.poll_reload(&host) or { panic(err) }
    assert !list.is_tree_base_loading() && !list.is_awaiting_tree_diff()
    assert host.completed.load() == 2
    assert list.events == [.file_list_changed]
    path := 'deleted'
    status := list.status_for_path(&path, &host) or { panic('missing status') }
    assert status.index_status == .deleted
    new_path := 'new'
    assert (list.base_oid_for_path(&new_path) or { panic('missing outer option') }).value == none
    list.on_git_event(GitStoreEvent{kind: .statuses_changed, repository_id: u64(2)})
    assert !list.update_needed
    list.on_git_event(GitStoreEvent{kind: .statuses_changed, repository_id: u64(1)})
    assert list.update_needed && list.events.len == 1
}
fn test_reload_failure_dedup_and_replacement_cancellation() {
    host := mock()
    store := arc.new(GitStore{id: 1})
    mut list := new(DiffBase{kind: .merge, base_ref: 'missing'}, store.clone(), none, &host)
    list.handle_status_updates(&host)
    list.set_diff_base(DiffBase{kind: .merge, base_ref: 'other'})
    assert host.cancelled.load() == 2
    host.failed.store(true)
    list.handle_status_updates(&host)
    if _ := list.poll_reload(&host) { assert false }
    count := list.events.len
    assert list.tree_diff_error() or { '' } == 'missing ref'
    assert host.cancelled.load() == 4
    list.on_git_event(GitStoreEvent{kind: .head_changed, repository_id: u64(1)})
    list.handle_status_updates(&host)
    if _ := list.poll_reload(&host) { assert false }
    assert list.events.len == count
    assert host.cancelled.load() == 6
}
fn test_staged_load_is_lazy_and_does_not_load_conflicts() {
    host := mock()
    store := arc.new(GitStore{id: 1})
    mut list := new(DiffBase{kind: .staged}, store.clone(), none, &host)
    mut buffers := list.load_buffers(&host)
    assert buffers.len == 1 && host.started.load() == 0
    assert !(buffers[0].load.poll(&host) or { panic(err) }).ready
    assert host.started.load() == 1
    assert !(buffers[0].load.poll(&host) or { panic(err) }).ready
    result := buffers[0].load.poll(&host) or { panic(err) }
    loaded := result.loaded or { panic('missing loaded buffer') }
    assert result.ready
    assert loaded.main_buffer.get().id == 10 && loaded.display_buffer.get().id == 11
    assert loaded.conflict_set == none && host.conflicts.load() == 0
    assert host.last_mode.load() == int(DiffMode.staged)
}
fn test_merge_without_tree_entry_uses_uncommitted_and_conflicts() {
    host := mock()
    store := arc.new(GitStore{id: 1})
    mut load := load_buffer(DiffBase{kind: .merge, base_ref: 'main'}, none, '/work/a'.to_owned(), host.repository.clone(), store.clone())
    assert !(load.poll(&host) or { panic(err) }).ready
    assert !(load.poll(&host) or { panic(err) }).ready
    assert !(load.poll(&host) or { panic(err) }).ready
    result := load.poll(&host) or { panic(err) }
    assert result.ready && host.last_mode.load() == int(DiffMode.uncommitted)
    loaded := result.loaded or { panic('missing result') }
    assert (loaded.conflict_set or { panic('missing conflict') }).get().id == 30
    assert arc.ptr_eq(&loaded.main_buffer, &loaded.display_buffer)
}

fn test_failed_load_cancels_the_popped_request_once() {
    host := mock()
    store := arc.new(GitStore{id: 1})
    mut load := load_buffer(DiffBase{}, none, '/work/a'.to_owned(), host.repository.clone(), store.clone())
    assert !(load.poll(&host) or { panic(err) }).ready
    host.failed.store(true)
    if _ := load.poll(&host) { assert false } else { assert err.msg() == 'load failed' }
    assert host.cancelled.load() == 1 && host.completed.load() == 0
    assert load.stage == .failed && load.request.len == 0
}
