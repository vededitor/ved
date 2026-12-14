// SPDX-License-Identifier: GPL-3.0-or-later
module gitpendingop

pub enum GitStatus {
	staged
	unstaged
	// Restored to HEAD, dropping staged and unstaged changes.
	reverted
	// Working tree restored from the index; staged changes are kept.
	reverted_unstaged
	unchanged
}

pub enum JobStatus {
	running
	finished
	skipped
	failed
}

// RepoPath's owned path representation; the sum-tree integration consumes
// PathSummary and key values returned below.
pub struct PendingOps implements IClone {
pub mut:
	repo_path string
	ops []PendingOp
}

pub type PendingOpId = u16

pub struct PendingOp {
pub mut:
	id PendingOpId
	git_status GitStatus
	job_status JobStatus
}

pub struct PendingOpsSummary {
pub mut:
	staged_count usize
	staging_count usize
}

pub struct PathSummary {
pub:
	max_path string
	item_summary PendingOpsSummary
}

pub fn (ops &PendingOps) summary() PathSummary {
	return PathSummary{
		max_path: ops.repo_path.clone()
		item_summary: PendingOpsSummary{
			staged_count: if ops.staged() { usize(1) } else { usize(0) }
			staging_count: if ops.staging() { usize(1) } else { usize(0) }
		}
	}
}

pub fn zero_summary() PendingOpsSummary {
	return PendingOpsSummary{}
}

pub fn (mut summary PendingOpsSummary) add_summary(other &PendingOpsSummary) {
	summary.staged_count += other.staged_count
	summary.staging_count += other.staging_count
}

pub fn (ops &PendingOps) key() string {
	return ops.repo_path.clone()
}

pub fn (id PendingOpId) add(rhs u16) PendingOpId {
	return PendingOpId(u16(id) + rhs)
}

pub fn from_u16(id u16) PendingOpId {
	return PendingOpId(id)
}

pub fn new(path &string) PendingOps {
	return PendingOps{repo_path: path.clone()}
}

pub fn (ops &PendingOps) max_id() PendingOpId {
	if ops.ops.len == 0 { return PendingOpId(0) }
	return ops.ops.last().id
}

// The index returned by this lookup is used under the caller's exclusive
// mutable borrow, avoiding a reference escaping the owning array.
pub fn (ops &PendingOps) op_index(id PendingOpId) ?int {
	for i, op in ops.ops {
		if op.id == id { return i }
	}
	return none
}

pub fn (mut ops PendingOps) op_by_id_mut(id PendingOpId, update fn (mut PendingOp)) bool {
	index := ops.op_index(id) or { return false }
	update(mut ops.ops[index])
	return true
}

// File is staged if the last job is finished and has status Staged.
pub fn (ops &PendingOps) staged() bool {
	if ops.ops.len == 0 { return false }
	last := ops.ops.last()
	return last.git_status == .staged && last.job_status == .finished
}

// File is staged if the last job is not finished and has status Staged.
pub fn (ops &PendingOps) staging() bool {
	if ops.ops.len == 0 { return false }
	last := ops.ops.last()
	return last.git_status == .staged && last.job_status != .finished
}

// Checks whether the last operation in the pending operations resulted in an error.
pub fn (ops &PendingOps) last_op_errored() bool {
	return ops.ops.len > 0 && ops.ops.last().is_error()
}

pub fn (op PendingOp) running() bool {
	return op.job_status == .running
}

pub fn (op PendingOp) finished() bool {
	return op.job_status == .finished || op.job_status == .skipped
}

pub fn (op PendingOp) is_error() bool {
	return op.job_status == .failed
}
