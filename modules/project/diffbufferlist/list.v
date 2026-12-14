// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/project/src/git_store/diff_buffer_list.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module diffbufferlist
import sync.arc
struct ReloadJob {
mut:
    committed_task NativeTask
    worktree_task NativeTask
    committed ?TreeDiff
    worktree ?TreeDiff
}
pub struct DiffBufferList {
mut:
    base DiffBase
    repository ?arc.Arc[Repository]
    git_store arc.Weak[GitStore]
    committed_tree_diff ?TreeDiff
    tree_diff ?TreeDiff
    statuses ?[]StatusEntry
    reload []ReloadJob
    last_error ?string
    subscription NativeTask
    worker NativeTask
    update_needed bool
pub mut:
    events []BranchDiffEvent
}
pub fn new(source DiffBase, store arc.Arc[GitStore], repo ?arc.Arc[Repository], host &Host) DiffBufferList {
    selected := if value := repo { ?arc.Arc[Repository](value.clone()) } else { host.active_repository(store.get()) }
    return DiffBufferList{base: source, repository: selected, git_store: store.downgrade(), subscription: host.subscribe(store.get()), worker: host.watch_worker(), update_needed: true}
}
pub fn (list &'a DiffBufferList) diff_base['a]() &'a DiffBase { return &list.base }
pub fn (mut list DiffBufferList) on_git_event(event GitStoreEvent) {
    mut should_update := false
    match event.kind {
        .active_repository_changed { should_update = list.repository == none && event.repository_id != none }
        .statuses_changed, .head_changed, .branch_list_changed {
            if repo := list.repo() { if id := event.repository_id { should_update = repo.get().id == id } }
        }
        else {}
    }
    if should_update {
        // Merge-base lists refresh after the tree diff reloads; other
        // bases have no tree diff, so notify consumers immediately.
        if !list.base.is_merge_base() { list.events << .file_list_changed }
        list.update_needed = true
    }
}
pub fn (mut list DiffBufferList) set_repo(repo ?arc.Arc[Repository]) {
    current_id := if current := list.repo() { ?u64(current.get().id) } else { none }
    if next := repo {
        if current_id == ?u64(next.get().id) { return }
        list.repository = next.clone()
    } else {
        if current_id == none { return }
        list.repository = none
    }
    list.clear_diff()
    list.events << .file_list_changed
    list.update_needed = true
}
fn (mut list DiffBufferList) clear_diff() {
    list.committed_tree_diff = none
    list.tree_diff = none
    list.statuses = none
    list.reload.clear()
    list.last_error = none
}
pub fn (mut list DiffBufferList) set_diff_base(base DiffBase) {
    if list.base == base { list.update_needed = true; return }
    list.clear_diff()
    list.base = base
    list.events << .diff_base_changed
    list.update_needed = true
}
pub fn (mut list DiffBufferList) handle_status_updates(host &Host) {
    if !list.update_needed { return }
    list.update_needed = false
    if list.repository == none {
        if store := list.git_store.upgrade() { list.repository = host.active_repository(store.get()) }
    }
    list.spawn_reload_tree_diff(host)
}
pub fn (list &DiffBufferList) status_for_buffer_id(buffer_id u64, host &Host) ?FileStatus {
    store := list.git_store.upgrade() or { return none }
    found := host.repository_and_path(store.get(), buffer_id) or { return none }
    repo := list.repo() or { return none }
    if repo.get().id != found.repo.get().id { return none }
    return list.status_for_path(&found.path, host)
}
pub fn (list &DiffBufferList) status_for_path(path &string, host &Host) ?FileStatus {
    if repo := list.repo() {
        snapshot := host.snapshot(repo.get())
        for entry in snapshot.statuses {
            if entry.repo_path == *path && status_overrides_tree(entry.status, list.tree_entry(path, false)) { return entry.status }
        }
    }
    if tree := list.tree_diff { if status := tree.entries[*path] { return diff_status_to_file_status(&status) } }
    return none
}
fn (list &DiffBufferList) tree_entry(path &string, worktree bool) ?TreeDiffStatus {
    if worktree {
        if tree := list.tree_diff { return tree.entries[*path] or { return none } }
    } else {
        if tree := list.committed_tree_diff { return tree.entries[*path] or { return none } }
    }
    return none
}
pub fn (list &DiffBufferList) statuses_by_path() ?[]StatusEntry { if values := list.statuses { return values.clone() }; return none }
pub fn (list &DiffBufferList) base_oid_for_path(path &string) ?BaseOid {
    mut found := list.tree_entry(path, true)
    if found == none { found = list.tree_entry(path, false) }
    entry := found or { return none }
    return BaseOid{value: if entry.kind == .added { ?Oid(none) } else { entry.old }}
}
pub fn (mut list DiffBufferList) spawn_reload_tree_diff(host &Host) {
    if !list.base.is_merge_base() { return }
    list.reload_tree_diff(host)
    host.notify()
}
pub fn (mut list DiffBufferList) reload_tree_diff(host &Host) {
    if !list.base.is_merge_base() { return }
    repo := list.repo() or {
        list.committed_tree_diff = none
        list.tree_diff = none
        list.statuses = none
        return
    }
    list.reload.clear()
    list.reload << ReloadJob{committed_task: host.begin_tree_diff(repo.get(), &list.base.base_ref, false), worktree_task: host.begin_tree_diff(repo.get(), &list.base.base_ref, true)}
}
// Readiness callbacks drive the source try_join. Replacement drops the old pair,
// so cancelled or stale task replies cannot overwrite a newer repository/base.
pub fn (mut list DiffBufferList) poll_reload(host &Host) !bool {
    if list.reload.len > 0 {
        mut job := list.reload.pop()
        if job.committed == none {
            reply := host.poll_tree_diff(&job.committed_task) or { list.reload_failed(err.msg()); drop_owned(job); return err }
            if reply.ready { job.committed_task.finish(); job.committed = reply.diff or { list.reload_failed('missing committed tree diff'); drop_owned(job); return error('missing committed tree diff') } }
        }
        if job.worktree == none {
            reply := host.poll_tree_diff(&job.worktree_task) or { list.reload_failed(err.msg()); drop_owned(job); return err }
            if reply.ready { job.worktree_task.finish(); job.worktree = reply.diff or { list.reload_failed('missing worktree tree diff'); drop_owned(job); return error('missing worktree tree diff') } }
        }
        if job.committed != none && job.worktree != none {
            committed := job.committed_copy()
            worktree := job.worktree_copy()
            drop_owned(job)
                if repo := list.repo() {
                    snapshot := host.snapshot(repo.get())
                    list.statuses = build_statuses(&snapshot, &committed, &worktree)
                } else { list.statuses = none }
                list.committed_tree_diff = committed.clone()
                list.tree_diff = worktree.clone()
                list.last_error = none
                list.events << .file_list_changed
                list.reload.clear()
                host.notify()
                return true
        }
        list.reload << job
    }
    return false
}
fn (mut list DiffBufferList) reload_failed(message string) {
    // Reloads retry on every status change. Announcing the same
    // failure each time would refresh every consumer, including
    // editor gutters when this is the display diff.
    if list.last_error != ?string(message) { list.last_error = message.clone(); list.events << .file_list_changed }
    list.reload.clear()
}
/// The error from the last failed tree diff reload, such as a base ref
/// that no longer exists.
pub fn (list &DiffBufferList) tree_diff_error() ?string { if value := list.last_error { return value.clone() }; return none }
/// Whether a merge-base list is still waiting for its first tree diff, so
/// `load_buffers` can't list any files yet.
pub fn (list &DiffBufferList) is_awaiting_tree_diff() bool { return list.base.is_merge_base() && list.repository != none && list.tree_diff == none && list.last_error == none }
pub fn (list &DiffBufferList) is_tree_base_loading() bool { return list.reload.len > 0 }
pub fn (list &DiffBufferList) repo() ?arc.Arc[Repository] { if repo := list.repository { return repo.clone() }; return none }

pub fn (mut list DiffBufferList) load_buffers(host &Host) []DiffBuffer {
    mut output := []DiffBuffer{}
    repo := list.repo() or { return output }
    if list.base.is_merge_base() && list.tree_diff == none { return output }
    store := list.git_store.upgrade() or { return output }
    snapshot := host.snapshot(repo.get())
    mut seen := map[string]bool{}
    for entry in snapshot.statuses {
        selected := match list.base.kind {
            .head { true }
            .index { entry.status.has_unstaged() }
            .staged { entry.status.has_staged() }
            .merge { status_overrides_tree(entry.status, list.tree_entry(&entry.repo_path, false)) }
        }
        if !selected || !entry.status.has_changes() { continue }
        seen[entry.repo_path] = true
        path := host.project_path(repo.get(), &entry.repo_path) or { continue }
        branch := list.tree_entry(&entry.repo_path, true)
        output << DiffBuffer{repo_path: entry.repo_path.clone(), file_status: entry.status, load: load_buffer(list.base.clone(), branch, path, repo.clone(), store.clone())}
    }
    if tree := list.worktree_copy() {
        for path, branch in tree.entries {
            if path in seen { continue }
            project_path := host.project_path(repo.get(), &path) or { continue }
            output << DiffBuffer{repo_path: path.clone(), file_status: diff_status_to_file_status(&branch), load: load_buffer(list.base.clone(), branch, project_path, repo.clone(), store.clone())}
        }
    }
    output.sort(a.repo_path < b.repo_path)
    return output
}
pub fn build_statuses(snapshot &RepositorySnapshot, committed &TreeDiff, tree &TreeDiff) []StatusEntry {
    mut entries := map[string]StatusEntry{}
    for path, status in tree.entries { entries[path] = StatusEntry{repo_path: path.clone(), status: diff_status_to_file_status(&status)} }
    for entry in snapshot.statuses {
        previous := committed.entries[entry.repo_path] or { TreeDiffStatus{} }
        found := entry.repo_path in committed.entries
        if status_overrides_tree(entry.status, if found { ?TreeDiffStatus(previous) } else { none }) { entries[entry.repo_path] = entry.clone() }
    }
    mut ordered := []StatusEntry{cap: entries.len}
    for _, entry in entries { ordered << entry.clone() }
    ordered.sort(a.repo_path < b.repo_path)
    return ordered
}
pub fn status_overrides_tree(status FileStatus, committed ?TreeDiffStatus) bool {
    deleted := if entry := committed { entry.kind == .deleted } else { false }
    return status.kind == .conflicted || (status.kind == .untracked && !deleted)
}
pub fn diff_status_to_file_status(status &TreeDiffStatus) FileStatus {
    code := match status.kind { .added { StatusCode.added } .modified { StatusCode.modified } .deleted { StatusCode.deleted } }
    return FileStatus{index_status: code, worktree_status: code}
}

fn (job &ReloadJob) committed_copy() TreeDiff {
    if value := job.committed { return value.clone() }
    panic('committed result disappeared')
}
fn (job &ReloadJob) worktree_copy() TreeDiff {
    if value := job.worktree { return value.clone() }
    panic('worktree result disappeared')
}

fn (list &DiffBufferList) worktree_copy() ?TreeDiff { if value := list.tree_diff { return value.clone() }; return none }
