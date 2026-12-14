// SPDX-License-Identifier: GPL-3.0-or-later
module diffbufferlist
import sync.arc
pub enum DiffBaseKind { head index staged merge }
pub struct DiffBase implements IClone { pub: kind DiffBaseKind base_ref string }
pub fn (base &DiffBase) is_merge_base() bool { return base.kind == .merge }
pub enum StatusCode { unchanged added modified deleted renamed copied type_changed }
pub enum FileKind { tracked untracked conflicted }
pub struct FileStatus implements Copy { pub: kind FileKind index_status StatusCode worktree_status StatusCode }
pub fn (status FileStatus) has_changes() bool { return status.kind != .tracked || status.index_status != .unchanged || status.worktree_status != .unchanged }
pub fn (status FileStatus) has_staged() bool { return status.index_status != .unchanged }
pub fn (status FileStatus) has_unstaged() bool { return status.kind != .tracked || status.worktree_status != .unchanged }
pub struct Oid implements Copy { pub: bytes [20]u8 }
pub enum TreeDiffKind { added modified deleted }
pub struct TreeDiffStatus implements Copy { pub: kind TreeDiffKind old Oid }
pub struct TreeDiff implements IClone { pub: entries map[string]TreeDiffStatus }
pub struct DiffStat implements Copy { pub: added u64 removed u64 }
pub struct StatusEntry implements IClone { pub: repo_path string status FileStatus diff_stat ?DiffStat staged_diff_stat ?DiffStat unstaged_diff_stat ?DiffStat }
pub struct RepositorySnapshot { pub: statuses []StatusEntry }
pub struct Repository implements Drop { pub: id u64 release fn (u64) = fn (_ u64) {} }
pub fn (mut value Repository) drop() { if value.id != 0 { value.release(value.id) } }
pub struct GitStore implements Drop { pub: id u64 release fn (u64) = fn (_ u64) {} }
pub fn (mut value GitStore) drop() { if value.id != 0 { value.release(value.id) } }
pub struct Buffer implements Drop { pub: id u64 release fn (u64) = fn (_ u64) {} }
pub fn (mut value Buffer) drop() { if value.id != 0 { value.release(value.id) } }
pub struct BufferDiff implements Drop { pub: id u64 release fn (u64) = fn (_ u64) {} }
pub fn (mut value BufferDiff) drop() { if value.id != 0 { value.release(value.id) } }
pub struct ConflictSet implements Drop { pub: id u64 release fn (u64) = fn (_ u64) {} }
pub fn (mut value ConflictSet) drop() { if value.id != 0 { value.release(value.id) } }
pub struct NativeTask implements Drop {
pub:
    id u64
    release fn (u64, bool) = fn (_ u64, _ bool) {}
mut:
    completed bool
    released bool
}
pub fn (mut task NativeTask) drop() { if !task.released && task.id != 0 { task.release(task.id, task.completed); task.released = true } }
pub fn (mut task NativeTask) finish() { task.completed = true; task.drop() }
pub struct RepoAndPath { pub: repo arc.Arc[Repository] path string }
pub struct TreeReply { pub: ready bool diff ?TreeDiff }
pub enum DiffMode { uncommitted unstaged staged since_oid }
pub struct LoadReply { pub: ready bool buffer ?arc.Arc[Buffer] diff ?arc.Arc[BufferDiff] index_buffer ?arc.Arc[Buffer] conflict ?arc.Arc[ConflictSet] }
// These are the missing GPUI/repository/buffer-store services. begin_* starts a
// native future, poll_* reports pending or an owned result, and NativeTask.drop
// cancels/releases it. Native entity tokens retain their last-owner destructor.
pub interface Host {
    active_repository(store &GitStore) ?arc.Arc[Repository]
    subscribe(store &GitStore) NativeTask
    watch_worker() NativeTask
    snapshot(repo &Repository) RepositorySnapshot
    repository_and_path(store &GitStore, buffer_id u64) ?RepoAndPath
    project_path(repo &Repository, path &string) ?string
    begin_tree_diff(repo &Repository, base &string, with_worktree bool) NativeTask
    poll_tree_diff(task &NativeTask) !TreeReply
    begin_open(store &GitStore, path &string) NativeTask
    begin_diff(store &GitStore, repo &Repository, buffer &Buffer, mode DiffMode, old ?Oid) NativeTask
    begin_conflict(store &GitStore, buffer &Buffer) NativeTask
    poll_load(task &NativeTask) !LoadReply
    notify()
}
pub enum BranchDiffEvent { file_list_changed diff_base_changed }
pub enum GitEventKind { active_repository_changed statuses_changed head_changed branch_list_changed other }
pub struct GitStoreEvent { pub: kind GitEventKind repository_id ?u64 }
pub struct BaseOid { pub: value ?Oid }
pub struct LoadedDiffBuffer { pub: display_buffer arc.Arc[Buffer] main_buffer arc.Arc[Buffer] diff arc.Arc[BufferDiff] conflict_set ?arc.Arc[ConflictSet] }
pub struct DiffBuffer { pub: repo_path string file_status FileStatus pub mut: load LoadTask }
pub struct LoadPoll { pub: ready bool loaded ?LoadedDiffBuffer }
