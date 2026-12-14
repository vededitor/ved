// Port of crates/project/src/telemetry_snapshot.rs (rank 1361).
module projecttelemetrysnapshot

pub struct TelemetrySnapshot {
pub:
	worktree_snapshots []TelemetryWorktreeSnapshot
}

pub struct TelemetryWorktreeSnapshot {
pub:
	worktree_path string
	git_state ?GitState
}

pub struct GitState {
pub:
	remote_url ?string
	head_sha ?string
	current_branch ?string
	diff ?string
}

pub struct WorktreeInfo {
pub:
	path string
}

pub struct RepositoryInfo {
pub:
	id u64
	local bool
	current_branch ?string
}

// Sibling Project, Worktree and GitStore adapter. This module constructs
// snapshots only; it never transmits telemetry. The host schedules jobs.
pub interface SnapshotHost {
mut:
	visible_worktrees(project_id u64) []u64
	worktree_snapshot(worktree_id u64) WorktreeInfo
	repository_for_path(project_id u64, path &string) ?RepositoryInfo
	remote_url(repository_id u64, remote_name &string) ?string
	head_sha(repository_id u64) ?string
	diff_head_to_worktree(repository_id u64) !string
	begin_snapshot_job(repository_id u64) bool
	finish_snapshot_job(repository_id u64) bool
}

pub fn new(project_id u64, mut host SnapshotHost) TelemetrySnapshot {
	worktrees := host.visible_worktrees(project_id)
	mut snapshots := []TelemetryWorktreeSnapshot{cap: worktrees.len}
	for worktree in worktrees {
		snapshots << new_worktree_snapshot(worktree, project_id, mut host)
	}
	return TelemetrySnapshot{worktree_snapshots: snapshots}
}

fn git_snapshot(repo &RepositoryInfo, mut host SnapshotHost) ?GitState {
	if !host.begin_snapshot_job(repo.id) { return none }
	mut remote_url := ?string(none)
	mut head_sha := ?string(none)
	mut diff := ?string(none)
	if repo.local {
		remote_url = host.remote_url(repo.id, 'origin')
		head_sha = host.head_sha(repo.id)
		if value := host.diff_head_to_worktree(repo.id) { diff = value }
	}
	branch := if value := repo.current_branch { ?string(value.clone()) } else { none }
	if !host.finish_snapshot_job(repo.id) { return none }
	return GitState{remote_url: remote_url, head_sha: head_sha, current_branch: branch, diff: diff}
}

pub fn new_worktree_snapshot(worktree_id u64, project_id u64, mut host SnapshotHost) TelemetryWorktreeSnapshot {
	// Get worktree path and snapshot.
	worktree_info := host.worktree_snapshot(worktree_id)
	mut state := ?GitState(none)
	if repo := host.repository_for_path(project_id, &worktree_info.path) {
		state = git_snapshot(&repo, mut host)
	}
	return TelemetryWorktreeSnapshot{worktree_path: worktree_info.path.clone(), git_state: state}
}
