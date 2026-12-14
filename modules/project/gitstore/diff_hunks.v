// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn native_hunk_query(diff &NativeBufferDiff, buffer &BufferSnapshot, range ByteRange, raw bool, mut cx GitContext) Pending[HunkQuerySample] {
	for sample in cx.diff.hunk_queries {
		if sample.diff_id == diff.id && sample.snapshot_id == diff.snapshot_id && sample.buffer_id == buffer.id && sample.version == buffer.version && sample.range == range && sample.raw == raw {
			return Pending[HunkQuerySample]{ value: sample.clone() }
		}
	}
	input := HunkQuerySample{ diff_id: diff.id, snapshot_id: diff.snapshot_id, buffer_id: buffer.id, version: buffer.version.clone(), range: range, raw: raw }
	payload := json2.encode(input, escape_unicode: true, time_as_unix: true)
	key := 'hunks:' + payload
	if request := cx.diff.pending_queries[key] {
		return Pending[HunkQuerySample]{ request_id: request }
	}
	id := cx.request(HostRequest{ kind: 'buffer_diff.query_hunks_and_base_range', buffer_id: buffer.id, payload: payload })
	cx.diff.pending_queries[key] = id
	return Pending[HunkQuerySample]{ request_id: id }
}

fn native_index_edits(kind string, diff &NativeBufferDiff, secondary u64, buffer &BufferSnapshot, hunks []DiffHunk, file_exists bool, mut cx GitContext) Pending[IndexEditsResult] {
	for sample in cx.diff.index_edits {
		if sample.kind == kind && sample.diff_id == diff.id && sample.snapshot_id == diff.snapshot_id && sample.secondary_diff_id == secondary && sample.buffer_id == buffer.id && sample.version == buffer.version && sample.hunks == hunks && sample.file_exists == file_exists {
			return Pending[IndexEditsResult]{ value: sample.result.clone() }
		}
	}
	input := IndexEditsSample{ kind: kind.clone(), diff_id: diff.id, snapshot_id: diff.snapshot_id, secondary_diff_id: secondary, buffer_id: buffer.id, version: buffer.version.clone(), hunks: hunks.clone(), file_exists: file_exists }
	payload := json2.encode(input, escape_unicode: true, time_as_unix: true)
	key := 'index:' + payload
	if request := cx.diff.pending_queries[key] {
		return Pending[IndexEditsResult]{ request_id: request }
	}
	id := cx.request(HostRequest{ kind: 'buffer_diff.${kind}', buffer_id: buffer.id, payload: payload })
	cx.diff.pending_queries[key] = id
	return Pending[IndexEditsResult]{ request_id: id }
}

fn sorted_unique_hunks(input []DiffHunk) []DiffHunk {
	mut hunks := input.clone()
	hunks.sort(a.buffer_range.start < b.buffer_range.start)
	mut result := []DiffHunk{}
	for hunk in hunks {
		if result.len == 0 || result.last().buffer_range.start != hunk.buffer_range.start {
			result << hunk
		}
	}
	return result
}

pub struct SetPendingHunks implements IClone {
pub mut:
	diff_id u64
	hunks   []PendingHunk
	buffer  BufferSnapshot
}

fn set_pending_hunks(diff_id u64, hunks []PendingHunk, buffer BufferSnapshot, mut cx GitContext) {
	// BufferDiff owns the pending-hunk merge/suppression algorithm. Retain its
	// exact call; do not approximate it with an assignment to cached hunks.
	cx.emit(HostEffect{
		kind:      'buffer_diff.set_pending_hunks'
		buffer_id: buffer.id
		payload:   json2.encode(SetPendingHunks{ diff_id: diff_id, hunks: hunks, buffer: buffer },
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

// Native query inputs must be complete before the optimistic mutation starts.
// A pending result requests missing BufferDiff data without modifying I0.
pub fn (mut store GitStore) stage_hunks(buffer_id u64, unstaged_diff_id u64, ranges []ByteRange, mut cx GitContext) !Pending[bool] {
	if ranges.len == 0 { return Pending[bool]{ value: true } }
	buffer := cx.buffer(buffer_id) or { return error('worktree buffer is missing') }
	file_exists := if file := buffer.file_snapshot() { file.exists } else { false }
	unstaged := cx.diff.native_diff(unstaged_diff_id) or { return error('unstaged diff is missing') }
	mut hunks := []DiffHunk{}
	mut footprints := []ByteRange{}
	for range in ranges {
		query := native_hunk_query(&unstaged, &buffer, range, true, mut cx)
		if sample := query.value {
			hunks << sample.hunks.clone()
			if footprint := sample.base_range {
				footprints << footprint
			} else {
				return error('native raw-hunk sample is missing its index footprint')
			}
		} else {
			return Pending[bool]{ request_id: query.request_id }
		}
	}
	hunks = sorted_unique_hunks(hunks)
	uncommitted_id := store.get_uncommitted_diff(buffer_id, cx)
	mut uncommitted_hunks := []DiffHunk{}
	if id := uncommitted_id {
		uncommitted := cx.diff.native_diff(id) or { return error('uncommitted diff is missing') }
		for range in ranges {
			query := native_hunk_query(&uncommitted, &buffer, range, false, mut cx)
			if sample := query.value {
				uncommitted_hunks << sample.hunks.filter(it.secondary_status != 'no_secondary_hunk')
			} else {
				return Pending[bool]{ request_id: query.request_id }
			}
		}
		uncommitted_hunks = sorted_unique_hunks(uncommitted_hunks)
	}
	mut edits := ?[]IndexEdit(none)
	if file_exists {
		mut replacements := []IndexEdit{}
		for hunk in hunks {
			range := hunk.buffer_range
			if range.start < 0 || range.end < range.start || range.end > buffer.text.len {
				return error('native hunk range is outside its captured buffer')
			}
			replacements << IndexEdit{ range: hunk.diff_base_byte_range, replacement: buffer.text[range.start..range.end].clone() }
		}
		edits = replacements
	}
	unstaged_pending := pending_hunks(hunks, buffer.version.clone(), .suppress, false)
	uncommitted_pending := pending_hunks(uncommitted_hunks, buffer.version.clone(), .set_secondary_status, true)
	mut state := store.buffer_git_state(buffer_id) or { return error('failed to find git state for buffer') }
	state.remove_overlapping_pending_index_edits(footprints)
	state.insert_pending_index_edits(edits)
	store.diffs[buffer_id] = state.clone()
	if id := uncommitted_id { set_pending_hunks(id, uncommitted_pending, buffer.clone(), mut cx) }
	set_pending_hunks(unstaged_diff_id, unstaged_pending, buffer, mut cx)
	store.write_optimistic_index(buffer_id, mut cx)
	return Pending[bool]{ value: true }
}

pub fn (mut store GitStore) unstage_uncommitted_hunks(buffer_id u64, diff_id u64, ranges []ByteRange, mut cx GitContext) !Pending[bool] {
	if ranges.len == 0 { return Pending[bool]{ value: true } }
	buffer := cx.buffer(buffer_id) or { return error('worktree buffer is missing') }
	file_exists := if file := buffer.file_snapshot() { file.exists } else { false }
	diff := cx.diff.native_diff(diff_id) or { return error('uncommitted diff is missing') }
	secondary := diff_alive(diff.secondary_diff, cx) or { return error('diff has no unstaged secondary') }
	mut hunks := []DiffHunk{}
	for range in ranges {
		query := native_hunk_query(&diff, &buffer, range, false, mut cx)
		if sample := query.value {
			hunks << sample.hunks.clone()
		} else {
			return Pending[bool]{ request_id: query.request_id }
		}
	}
	hunks = sorted_unique_hunks(hunks)
	computed := native_index_edits('compute_uncommitted_index_edits', &diff, secondary, &buffer, hunks, file_exists, mut cx)
	result := computed.value or { return Pending[bool]{ request_id: computed.request_id } }
	mut state := store.buffer_git_state(buffer_id) or { return error('failed to find git state for buffer') }
	state.insert_pending_index_edits(result.edits)
	store.diffs[buffer_id] = state.clone()
	set_pending_hunks(diff_id, result.pending.clone(), buffer, mut cx)
	store.write_optimistic_index(buffer_id, mut cx)
	return Pending[bool]{ value: true }
}

pub fn (mut store GitStore) unstage_staged_hunks(diff_id u64, ranges []ByteRange, mut cx GitContext) !Pending[bool] {
	if ranges.len == 0 { return Pending[bool]{ value: true } }
	diff := cx.diff.native_diff(diff_id) or { return error('staged diff is missing') }
	buffer_id := store.buffer_ids_by_index_text_buffer_id[diff.buffer_id] or { return error('failed to find git state for index text buffer') }
	mut state := store.buffer_git_state(buffer_id) or { return error('failed to find git state for buffer') }
	index_id := state.index_text_buffer(cx) or { return error('index text is not loaded') }
	index := cx.buffer(index_id) or { return error('index text is not loaded') }
	mut hunks := []DiffHunk{}
	for range in ranges {
		query := native_hunk_query(&diff, &index, range, false, mut cx)
		if sample := query.value {
			hunks << sample.hunks.clone()
		} else {
			return Pending[bool]{ request_id: query.request_id }
		}
	}
	hunks = sorted_unique_hunks(hunks)
	computed := native_index_edits('unstage_staged_hunks', &diff, 0, &index, hunks.clone(), false, mut cx)
	result := computed.value or { return Pending[bool]{ request_id: computed.request_id } }
	pending := pending_hunks(hunks, index.version.clone(), .suppress, false)
	state.insert_pending_index_edits(result.edits)
	store.diffs[buffer_id] = state.clone()
	set_pending_hunks(diff_id, pending, index, mut cx)
	store.write_optimistic_index(buffer_id, mut cx)
	return Pending[bool]{ value: true }
}

pub fn (mut store GitStore) write_optimistic_index(buffer_id u64, mut cx GitContext) {
	state := store.buffer_git_state(buffer_id) or { return }
	store.write_index_text_for_buffer_id(buffer_id, state.pending_index_text(cx), mut cx)
}

pub fn (mut store GitStore) write_index_text_for_buffer_id(buffer_id u64, text ?string, mut cx GitContext) {
	mut state := store.buffer_git_state(buffer_id) or { return }
	state.hunk_staging_operation_count++
	count := state.hunk_staging_operation_count
	store.diffs[buffer_id] = state.clone()
	path := store.repository_and_path_for_buffer_id(buffer_id, cx) or { return }
	mut repo := (store.repository(path.repository_id) or { return }).clone()
	buffer := cx.buffer(buffer_id) or { BufferSnapshot{} }
	request := RepositoryRequest{ path: path.repo_path.clone(), paths: [path.repo_path.clone()], buffer_id: buffer_id, text: text, encoding: buffer.encoding.clone(), has_bom: buffer.has_bom, hunk_staging_operation_count: count }
	pending := repo.spawn_set_index_text_job(request, mut cx) or {
		store.repositories[path.repository_id] = repo.clone()
		store.complete_index_write(buffer_id, count, err.msg(), mut cx)
		return
	}
	store.repositories[path.repository_id] = repo.clone()
	if pending.value == none {
		id := cx.allocate_id()
		store.diff_operations[id] = DiffOperation{ id: id, kind: 'index_write', buffer_id: buffer_id, repository_id: path.repository_id, native_request: pending.request_id, index_write_count: count }
	}
}

pub fn (mut store GitStore) complete_index_write(buffer_id u64, count u64, failure ?string, mut cx GitContext) {
	if mut state := store.buffer_git_state(buffer_id) {
		if failure != none {
			state.clear_pending_index_edits_and_hunks(mut cx)
		} else {
			state.hunk_staging_operation_count_as_of_write = count
		}
		store.diffs[buffer_id] = state.clone()
	}
	if message := failure {
		store.events << GitStoreEvent{ kind: .index_write_error, message: message.clone() }
		cx.emit(HostEffect{ kind: 'git_store.index_write_error', buffer_id: buffer_id, message: message })
	}
}

pub fn (mut store GitStore) finish_index_writes(mut cx GitContext) {
	for id in store.diff_operations.keys() {
		mut op := store.diff_operation(id) or { continue }
		if op.kind != 'index_write' || op.finished { continue }
		mut repo := (store.repository(op.repository_id) or { continue }).clone()
		pending := repo.finish_operation(op.native_request, mut cx) or {
			store.repositories[op.repository_id] = repo.clone()
			store.complete_index_write(op.buffer_id, op.index_write_count, err.msg(), mut cx)
			op.finished = true
			store.diff_operations[id] = op.clone()
			continue
		}
		store.repositories[op.repository_id] = repo.clone()
		if pending.value != none {
			op.finished = true
			store.diff_operations[id] = op.clone()
		}
	}
}

pub fn (operations &GitDiffOperations) supports_staging() bool {
	return operations.kind in [.unstaged, .uncommitted]
}

pub fn (operations &GitDiffOperations) supports_unstaging() bool {
	return operations.kind in [.staged, .uncommitted]
}

pub fn (operations &GitDiffOperations) supports_restore() bool {
	return operations.kind in [.unstaged, .uncommitted]
}

pub fn (operations &GitDiffOperations) stage(mut store GitStore, diff_id u64, buffer_id ?u64, ranges []ByteRange, mut cx GitContext) {
	if !cx.project_alive {
		cx.emit(HostEffect{ kind: 'log.error', message: 'project was released' })
		return
	}
	if operations.kind == .unstaged || operations.kind == .uncommitted {
		buffer := buffer_id or {
			cx.emit(HostEffect{ kind: 'log.error', message: '${operations.kind} diff has no worktree buffer' })
			return
		}
		mut target := diff_id
		if operations.kind == .uncommitted {
			diff := cx.diff.native_diff(diff_id) or {
				cx.emit(HostEffect{ kind: 'log.error', message: 'diff was released' })
				return
			}
			target = diff_alive(diff.secondary_diff, cx) or {
				cx.emit(HostEffect{ kind: 'log.error', message: 'diff has no unstaged secondary' })
				return
			}
		}
		pending := store.stage_hunks(buffer, target, ranges.clone(), mut cx) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			return
		}
		store.retain_hunk_action('stage_hunks', buffer, target, ranges, pending.request_id, pending.value != none, mut cx)
	}
}

pub fn (operations &GitDiffOperations) unstage(mut store GitStore, diff_id u64, buffer_id ?u64, ranges []ByteRange, mut cx GitContext) {
	if !cx.project_alive {
		cx.emit(HostEffect{ kind: 'log.error', message: 'project was released' })
		return
	}
	if operations.kind == .staged {
		pending := store.unstage_staged_hunks(diff_id, ranges.clone(), mut cx) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			return
		}
		store.retain_hunk_action('unstage_staged_hunks', 0, diff_id, ranges, pending.request_id, pending.value != none, mut cx)
	} else if operations.kind == .uncommitted {
		buffer := buffer_id or {
			cx.emit(HostEffect{ kind: 'log.error', message: 'uncommitted diff has no worktree buffer' })
			return
		}
		pending := store.unstage_uncommitted_hunks(buffer, diff_id, ranges.clone(), mut cx) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			return
		}
		store.retain_hunk_action('unstage_uncommitted_hunks', buffer, diff_id, ranges, pending.request_id, pending.value != none, mut cx)
	}
}
