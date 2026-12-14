// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Small support definitions from git_store/pending_op.rs at the same pinned
// revision keep stage-all filtering and sum-tree summary semantics exact.
pub fn (ops &PendingOps) staged() bool {
	if ops.ops.len == 0 { return false }
	last := ops.ops.last()
	return last.git_status == .staged && last.job_status == .finished
}

pub fn (ops &PendingOps) staging() bool {
	if ops.ops.len == 0 { return false }
	last := ops.ops.last()
	return last.git_status == .staged && last.job_status != .finished
}

pub fn (ops &PendingOps) last_op_errored() bool {
	return ops.ops.len > 0 && ops.ops.last().job_status == .error
}

pub fn (op &PendingOp) running() bool { return op.job_status == .running }

pub fn (op &PendingOp) finished() bool { return op.job_status in [.finished, .skipped] }

pub fn (op &PendingOp) error() bool { return op.job_status == .error }
