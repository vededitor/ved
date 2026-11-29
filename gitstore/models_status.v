// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import encoding.hex

// Exact support behavior from pinned git/src/git.rs. Short SHA-1 input is
// zero-padded on the right; SHA-256 requires its complete 64 hexadecimal bytes.
pub fn oid_from_str(value string) !string {
	if !((value.len >= 1 && value.len <= 40) || value.len == 64) {
		return error('invalid git oid hex length: expected 1..=40 for SHA-1 or 64 for SHA-256, got ${value.len}')
	}
	for i, byte in value.bytes() {
		if !((byte >= `0` && byte <= `9`) || (byte >= `a` && byte <= `f`) || (byte >= `A` && byte <= `F`)) {
			return error('invalid hex digit at byte ${i} for git oid')
		}
	}
	return value.to_lower() + '0'.repeat(if value.len <= 40 { 40 - value.len } else { 0 })
}

pub fn oid_from_bytes(value []u8) !string {
	if value.len != 20 && value.len != 32 {
		return error('invalid git oid byte length: expected 20 for SHA-1 or 32 for SHA-256, got ${value.len}')
	}
	return hex.encode(value)
}

pub fn oid_bytes(value string) []u8 {
	canonical := oid_from_str(value) or { panic(err) }
	return hex.decode(canonical) or { panic(err) }
}

pub fn FileStatus.worktree(code StatusCode) FileStatus {
	return FileStatus{ kind: .tracked, worktree_status: code }
}

pub fn FileStatus.index(code StatusCode) FileStatus {
	return FileStatus{ kind: .tracked, index_status: code }
}

pub fn (status FileStatus) staging() StageStatus {
	if status.kind != .tracked || status.index_status == .unmodified { return .unstaged }
	return if status.worktree_status == .unmodified { .staged } else { .partially_staged }
}

pub fn (status FileStatus) is_staged() bool {
	return status.kind == .tracked && status.index_status != .unmodified
}

pub fn (status FileStatus) is_conflicted() bool { return status.kind == .unmerged }

pub fn (status FileStatus) is_ignored() bool { return status.kind == .ignored }

pub fn (status FileStatus) is_untracked() bool { return status.kind == .untracked }

pub fn (status FileStatus) is_created() bool {
	return status.kind == .untracked || (status.kind == .tracked && (status.index_status == .added || status.worktree_status == .added))
}

pub fn (status FileStatus) is_modified() bool {
	return status.kind == .tracked && (status.index_status == .modified || status.worktree_status == .modified)
}

pub fn (status FileStatus) is_deleted() bool {
	return status.kind == .tracked && ((status.index_status == .deleted && status.worktree_status != .added) || status.worktree_status == .deleted)
}

pub fn (status FileStatus) has_changes() bool {
	return status.is_modified() || status.is_created() || status.is_deleted() || status.is_untracked() || status.is_conflicted()
}

pub fn (status StatusCode) to_summary() TrackedSummary {
	return match status {
		.modified, .type_changed { TrackedSummary{ modified: 1 } }
		.added { TrackedSummary{ added: 1 } }
		.deleted { TrackedSummary{ deleted: 1 } }
		.renamed, .copied, .unmodified { TrackedSummary{} }
	}
}

pub fn (status FileStatus) summary() GitSummary {
	return match status.kind {
		.ignored { GitSummary{} }
		.untracked { GitSummary{ untracked: 1, count: 1 } }
		.unmerged { GitSummary{ conflict: 1, count: 1 } }
		.tracked {
			GitSummary{ index: status.index_status.to_summary(), worktree: status.worktree_status.to_summary(), count: 1 }
		}
	}
}

pub fn (mut total GitSummary) add(other GitSummary) {
	total.index.added += other.index.added
	total.index.modified += other.index.modified
	total.index.deleted += other.index.deleted
	total.worktree.added += other.worktree.added
	total.worktree.modified += other.worktree.modified
	total.worktree.deleted += other.worktree.deleted
	total.conflict += other.conflict
	total.untracked += other.untracked
	total.count += other.count
}

// The suffix after the inline tests is production code too (Rust L14060).
pub fn status_from_proto(simple_status int, status ?ProtoGitFileStatus) !FileStatus {
	mut variant := ?ProtoFileStatusVariant(none)
	if item := status { variant = item.variant }
	if item := variant {
		return match item.kind {
			.untracked { FileStatus{ kind: .untracked } }
			.ignored { FileStatus{ kind: .ignored } }
			.unmerged {
				FileStatus{ kind: .unmerged, first_head: unmerged_status_from_proto(item.first_head)!, second_head: unmerged_status_from_proto(item.second_head)! }
			}
			.tracked {
				FileStatus{ kind: .tracked, index_status: tracked_status_from_proto(item.index_status)!, worktree_status: tracked_status_from_proto(item.worktree_status)! }
			}
		}
	}
	if simple_status < 0 || simple_status > 8 {
		return error('Invalid git status code: ${simple_status}')
	}
	return match simple_status {
		0 { FileStatus.worktree(.added) }
		1 { FileStatus.worktree(.modified) }
		2 { FileStatus{ kind: .unmerged, first_head: .updated, second_head: .updated } }
		3 { FileStatus.worktree(.deleted) }
		else { return error('Invalid code for simple status: ${simple_status}') }
	}
}

pub fn status_to_proto(status FileStatus) ProtoGitFileStatus {
	return ProtoGitFileStatus{
		variant: ProtoFileStatusVariant{
			kind:            match status.kind {
				.untracked { ProtoFileStatusKind.untracked }
				.ignored { .ignored }
				.unmerged { .unmerged }
				.tracked { .tracked }
			}
			first_head:      if status.kind == .unmerged {
				unmerged_status_to_proto(status.first_head)
			} else {
				0
			}
			second_head:     if status.kind == .unmerged {
				unmerged_status_to_proto(status.second_head)
			} else {
				0
			}
			index_status:    if status.kind == .tracked {
				tracked_status_to_proto(status.index_status)
			} else {
				0
			}
			worktree_status: if status.kind == .tracked {
				tracked_status_to_proto(status.worktree_status)
			} else {
				0
			}
		}
	}
}

pub fn unmerged_status_to_proto(code UnmergedStatusCode) int {
	return match code {
		.added { 0 }
		.deleted { 3 }
		.updated { 4 }
	}
}

pub fn tracked_status_to_proto(code StatusCode) int {
	return match code {
		.added { 0 }
		.modified { 1 }
		.deleted { 3 }
		.type_changed { 5 }
		.renamed { 6 }
		.copied { 7 }
		.unmodified { 8 }
	}
}

fn unmerged_status_from_proto(code int) !UnmergedStatusCode {
	if code < 0 || code > 8 { return error('Invalid git status code: ${code}') }
	return match code {
		0 { UnmergedStatusCode.added }
		3 { .deleted }
		4 { .updated }
		else { return error('Invalid code for unmerged status: ${code}') }
	}
}

fn tracked_status_from_proto(code int) !StatusCode {
	if code < 0 || code > 8 { return error('Invalid git status code: ${code}') }
	return match code {
		0 { StatusCode.added }
		1 { .modified }
		3 { .deleted }
		5 { .type_changed }
		6 { .renamed }
		7 { .copied }
		8 { .unmodified }
		else { return error('Invalid code for tracked status: ${code}') }
	}
}

pub fn (entry &StatusEntry) to_proto() ProtoStatusEntry {
	simple := match entry.status.kind {
		.ignored, .untracked { 0 }
		.unmerged { 2 }
		.tracked {
			tracked_status_to_proto(if entry.status.worktree_status != .unmodified {
				entry.status.worktree_status
			} else {
				entry.status.index_status
			})
		}
	}
	return ProtoStatusEntry{
		repo_path:                  entry.repo_path.clone()
		simple_status:              simple
		status:                     status_to_proto(entry.status)
		diff_stat_added:            if s := entry.diff_stat { ?u32(s.added) } else { none }
		diff_stat_deleted:          if s := entry.diff_stat { ?u32(s.deleted) } else { none }
		staged_diff_stat_added:     if s := entry.staged_diff_stat { ?u32(s.added) } else { none }
		staged_diff_stat_deleted:   if s := entry.staged_diff_stat { ?u32(s.deleted) } else { none }
		unstaged_diff_stat_added:   if s := entry.unstaged_diff_stat { ?u32(s.added) } else { none }
		unstaged_diff_stat_deleted: if s := entry.unstaged_diff_stat {
			?u32(s.deleted)
		} else {
			none
		}
	}
}

fn diff_stat_from_proto(added ?u32, deleted ?u32) ?DiffStat {
	if a := added {
		if d := deleted { return DiffStat{ added: a, deleted: d } }
	}
	return none
}

pub fn StatusEntry.from_proto(value ProtoStatusEntry) !StatusEntry {
	path := repo_path_from_proto(value.repo_path) or { return error('invalid repo path: ${err}') }
	return StatusEntry{
		repo_path:          path
		status:             status_from_proto(value.simple_status, value.status)!
		diff_stat:          diff_stat_from_proto(value.diff_stat_added, value.diff_stat_deleted)
		staged_diff_stat:   diff_stat_from_proto(value.staged_diff_stat_added, value.staged_diff_stat_deleted)
		unstaged_diff_stat: diff_stat_from_proto(value.unstaged_diff_stat_added, value.unstaged_diff_stat_deleted)
	}
}

pub fn (entry &StatusEntry) summary() StatusPathSummary {
	return StatusPathSummary{ max_path: entry.repo_path.clone(), item_summary: entry.status.summary() }
}

pub fn (entry &StatusEntry) key() string { return entry.repo_path.clone() }

pub fn repository_id_to_proto(id u64) u64 { return id }

pub fn repository_id_from_proto(id u64) u64 { return id }

// These external git repository helpers retain the exact refs/remotes/ prefix contract.
pub fn (branch &Branch) remote_name() ?string {
	if !branch.ref_name.starts_with('refs/remotes/') { return none }
	return branch.ref_name['refs/remotes/'.len..].split('/')[0].clone()
}

pub fn (upstream &Upstream) remote_name() ?string {
	if !upstream.ref_name.starts_with('refs/remotes/') { return none }
	return upstream.ref_name['refs/remotes/'.len..].split('/')[0].clone()
}
