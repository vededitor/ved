// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn (mut store GitStore) retain_hunk_action(kind string, buffer_id u64, diff_id u64, ranges []ByteRange, request_id u64, ready bool, mut cx GitContext) {
	if ready { return }
	id := cx.allocate_id()
	store.diff_operations[id] = DiffOperation{ id: id, kind: kind, buffer_id: buffer_id, diff_id: diff_id, ranges: ranges, native_request: request_id }
}

// Complete only a sample for the requested native snapshot. The source reads
// these synchronously; the adapter can obtain them asynchronously and then
// resume the source-local action before any optimistic mutation is made.
pub fn finish_native_diff_query(request_id u64, mut cx GitContext) !bool {
	if cx.diff.completed_queries[request_id] { return true }
	mut request := HostRequest{}
	for candidate in cx.requests {
		if candidate.id == request_id {
			request = candidate.clone()
			break
		}
	}
	if request.id == 0 { return error('native diff query request is missing') }
	reply := cx.reply(request_id) or { return false }
	prefix := if request.kind == 'buffer_diff.query_hunks_and_base_range' {
		'hunks:'
	} else {
		'index:'
	}
	cx.diff.pending_queries.delete(prefix + request.payload)
	if failure := reply.failure { return error(failure) }
	if reply.cancelled { return error('native diff query canceled') }
	if prefix == 'hunks:' {
		input := json2.decode[HunkQuerySample](request.payload)!
		sample := json2.decode[HunkQuerySample](reply.payload)!
		if sample.diff_id != input.diff_id || sample.snapshot_id != input.snapshot_id || sample.buffer_id != input.buffer_id || sample.version != input.version || sample.range != input.range || sample.raw != input.raw {
			return error('native hunk query returned a different snapshot or range')
		}
		cx.diff.hunk_queries << sample.clone()
	} else {
		input := json2.decode[IndexEditsSample](request.payload)!
		sample := json2.decode[IndexEditsSample](reply.payload)!
		if sample.kind != input.kind || sample.diff_id != input.diff_id || sample.snapshot_id != input.snapshot_id || sample.secondary_diff_id != input.secondary_diff_id || sample.buffer_id != input.buffer_id || sample.version != input.version || sample.hunks != input.hunks || sample.file_exists != input.file_exists {
			return error('native index projection returned a different snapshot or selection')
		}
		cx.diff.index_edits << sample.clone()
	}
	cx.diff.completed_queries[request_id] = true
	return true
}

pub fn (mut store GitStore) finish_hunk_operations(mut cx GitContext) {
	for id in store.diff_operations.keys() {
		mut op := store.diff_operation(id) or { continue }
		if op.finished || op.kind !in ['stage_hunks', 'unstage_staged_hunks',
			'unstage_uncommitted_hunks'] {
			continue
		}
		ready := finish_native_diff_query(op.native_request, mut cx) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			op.finished = true
			store.diff_operations[id] = op.clone()
			continue
		}
		if !ready { continue }
		pending := store.resume_hunk_action(&op, mut cx) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			op.finished = true
			store.diff_operations[id] = op.clone()
			continue
		}
		op.finished = pending.value != none
		op.native_request = pending.request_id
		store.diff_operations[id] = op.clone()
	}
}

fn (mut store GitStore) resume_hunk_action(op &DiffOperation, mut cx GitContext) !Pending[bool] {
	match op.kind {
		'stage_hunks' {
			return store.stage_hunks(op.buffer_id, op.diff_id, op.ranges.clone(), mut cx)
		}
		'unstage_staged_hunks' {
			return store.unstage_staged_hunks(op.diff_id, op.ranges.clone(), mut cx)
		}
		else {
			return store.unstage_uncommitted_hunks(op.buffer_id, op.diff_id, op.ranges.clone(), mut cx)
		}
	}
}
