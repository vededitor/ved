// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn (store &GitStore) get_unstaged_diff(buffer_id u64, cx &GitContext) ?u64 {
	state := store.buffer_git_state(buffer_id) or { return none }
	return state.unstaged_diff(cx)
}

pub fn (store &GitStore) get_uncommitted_diff(buffer_id u64, cx &GitContext) ?u64 {
	state := store.buffer_git_state(buffer_id) or { return none }
	return state.uncommitted_diff(cx)
}

fn cached_open_diff(mut store GitStore, kind DiffKind, buffer_id u64, mut cx GitContext) !Pending[OpenedDiff] {
	mut state := store.buffer_git_state(buffer_id) or { return Pending[OpenedDiff]{} }
	mut handle := ?OpenedDiff(none)
	match kind.kind {
		.unstaged {
			if diff := state.unstaged_diff(cx) {
				handle = OpenedDiff{ diff_id: diff }
				if !state.index_text_buffer_language_enabled {
					state.index_text_buffer_language_enabled = true
					if buffer := cx.buffer(buffer_id) { state.recalculate_diffs(buffer, mut cx) }
				}
			}
		}
		.staged { handle = state.staged_diff_and_index_text_buffer(cx) }
		.uncommitted {
			if diff := state.uncommitted_diff(cx) { handle = OpenedDiff{ diff_id: diff } }
		}
		.since_oid {
			if diff := state.oid_diff(kind.oid, cx) { handle = OpenedDiff{ diff_id: diff } }
		}
	}
	store.diffs[buffer_id] = state.clone()
	if value := handle {
		if failure := (&state).recalculation_failure { return error(failure) }
		if state.wait_for_recalculation() != none {
			id := cx.allocate_id()
			store.diff_operations[id] = DiffOperation{ id: id, kind: 'open', phase: 'wait_recalculation', buffer_id: buffer_id, diff_kind: kind.clone(), diff_id: value.diff_id, result: value }
			return Pending[OpenedDiff]{ request_id: id }
		}
		return Pending[OpenedDiff]{ value: value }
	}
	return Pending[OpenedDiff]{}
}

pub fn (mut store GitStore) open_unstaged_diff(buffer_id u64, mut cx GitContext) !Pending[OpenedDiff] {
	return store.begin_open_diff(DiffKind{ kind: .unstaged }, buffer_id, none, mut cx)
}

pub fn (mut store GitStore) open_staged_diff(buffer_id u64, mut cx GitContext) !Pending[OpenedDiff] {
	return store.begin_open_diff(DiffKind{ kind: .staged }, buffer_id, none, mut cx)
}

pub fn (mut store GitStore) open_uncommitted_diff(buffer_id u64, mut cx GitContext) !Pending[OpenedDiff] {
	return store.begin_open_diff(DiffKind{ kind: .uncommitted }, buffer_id, none, mut cx)
}

pub fn (mut store GitStore) open_diff_since(oid ?string, buffer_id u64, repository_id u64, mut cx GitContext) !Pending[OpenedDiff] {
	return store.begin_open_diff(DiffKind{ kind: .since_oid, oid: oid }, buffer_id, repository_id, mut cx)
}

fn (mut store GitStore) begin_open_diff(kind DiffKind, buffer_id u64, repository_override ?u64, mut cx GitContext) !Pending[OpenedDiff] {
	cached := cached_open_diff(mut store, kind.clone(), buffer_id, mut cx)!
	if cached.value != none || cached.request_id != 0 { return cached }
	key := kind.key(buffer_id)
	if id := store.loading_diffs[key] { return Pending[OpenedDiff]{ request_id: id } }
	_ = cx.buffer(buffer_id) or { return error('buffer was released') }
	path := if repo := repository_override {
		RepositoryPath{ repository_id: repo }
	} else {
		store.repository_and_path_for_buffer_id(buffer_id, cx) or { return error('failed to find git repository for buffer') }
	}
	id := cx.allocate_id()
	mut op := DiffOperation{ id: id, kind: 'open', phase: 'load', buffer_id: buffer_id, repository_id: path.repository_id, diff_kind: kind.clone() }
	store.loading_diffs[key] = id
	mut repo := store.repository(path.repository_id) or {
		store.loading_diffs.delete(kind.key(buffer_id))
		return error('repository was released')
	}
	symlink := GitStore.buffer_is_symlink(buffer_id, cx)
	if kind.kind == .since_oid {
		if oid := kind.oid {
			pending := repo.load_blob_content(RepositoryRequest{ revision: oid.clone(), commit: oid.clone(), buffer_id: buffer_id }, mut cx) or {
				store.loading_diffs.delete(kind.key(buffer_id))
				store.repositories[path.repository_id] = repo.clone()
				return err
			}
			op.native_request = pending.request_id
			if result := pending.value {
				if result.text == none {
					return store.fail_open_diff(mut op, 'blob content was not returned')
				}
				op.content = normalize_git_line_endings(result.text)
				op.phase = 'oid_create'
			}
		} else {
			op.phase = 'oid_create'
		}
	} else if symlink && kind.kind in [.unstaged, .uncommitted] {
		op.change = DiffBasesChange{
			kind: if kind.kind == .unstaged {
				.set_index
			} else {
				.set_both
			}
		}
		op.phase = 'create'
	} else {
		request := RepositoryRequest{ buffer_id: buffer_id, path: path.repo_path.clone() }
		pending := if kind.kind == .unstaged {
			repo.load_staged_text(request, mut cx) or {
				store.repositories[path.repository_id] = repo.clone()
				return store.fail_open_diff(mut op, err.msg())
			}
		} else {
			repo.load_committed_text(request, mut cx) or {
				store.repositories[path.repository_id] = repo.clone()
				return store.fail_open_diff(mut op, err.msg())
			}
		}
		op.native_request = pending.request_id
		if result := pending.value {
			op.change = if kind.kind == .unstaged {
				DiffBasesChange{ kind: .set_index, index: result.text }
			} else {
				result.diff_bases or {
					store.repositories[path.repository_id] = repo.clone()
					return store.fail_open_diff(mut op, 'committed diff load returned no bases')
				}
			}
			op.phase = 'create'
		}
	}
	store.repositories[path.repository_id] = repo.clone()
	store.diff_operations[id] = op.clone()
	return store.finish_open_diff(id, mut cx)
}

pub fn (mut store GitStore) finish_open_diff(id u64, mut cx GitContext) !Pending[OpenedDiff] {
	mut op := store.diff_operation(id) or { return error('unknown diff open operation') }
	if failure := (&op).failure { return error(failure) }
	if op.finished { return Pending[OpenedDiff]{ request_id: id, value: (&op).result } }
	if !store.alive { return store.fail_open_diff(mut op, 'Git store dropped') }
	for {
		if op.phase == 'load' {
			mut repo := (store.repository(op.repository_id) or { return store.fail_open_diff(mut op, 'repository was released') }).clone()
			pending := repo.finish_operation(op.native_request, mut cx) or {
				store.repositories[op.repository_id] = repo.clone()
				return store.fail_open_diff(mut op, err.msg())
			}
			store.repositories[op.repository_id] = repo.clone()
			result := pending.value or {
				store.diff_operations[id] = op.clone()
				return Pending[OpenedDiff]{ request_id: id }
			}
			if op.diff_kind.kind == .since_oid {
				if result.text == none {
					return store.fail_open_diff(mut op, 'blob content was not returned')
				}
				op.content = normalize_git_line_endings(result.text)
				op.phase = 'oid_create'
			} else {
				op.change = if op.diff_kind.kind == .unstaged {
					DiffBasesChange{ kind: .set_index, index: result.text }
				} else {
					result.diff_bases or { return store.fail_open_diff(mut op, 'committed diff load returned no bases') }
				}
				op.phase = 'create'
			}
		} else if op.phase == 'create' {
			change := (&op).change or { return store.fail_open_diff(mut op, 'diff base change is missing') }
			handle := store.open_diff_internal(op.diff_kind.clone(), DiffBaseLoadResult{ change: change }, op.buffer_id, mut cx) or { return store.fail_open_diff(mut op, err.msg()) }
			op.diff_id = handle.diff_id
			op.result = handle
			op.phase = 'wait_recalculation'
		} else if op.phase == 'oid_create' {
			buffer := cx.buffer(op.buffer_id) or { return store.fail_open_diff(mut op, 'buffer was released') }
			op.buffer = buffer.clone()
			base_id := cx.allocate_id()
			base := BufferSnapshot{ id: base_id, read_only: true }
			cx.buffers[base_id] = base.clone()
			cx.emit(HostEffect{
				kind:      'buffer.local_read_only'
				buffer_id: base_id
				payload:   json2.encode(base.clone(),
					escape_unicode: true
					time_as_unix:   true
				)
			})
			set_diff_buffer_language(base_id, (&buffer).language, (&buffer).language_registry, mut cx)
			op.diff_id = new_buffer_diff(&buffer, base_id, none, op.diff_kind.clone(), mut cx)
			op.native_request = cx.request(HostRequest{
				kind:      'buffer_diff.set_base_text'
				buffer_id: buffer.id
				payload:   json2.encode(NativeDiffUpdateInput{ diff_id: op.diff_id, buffer: buffer, base_snapshot: base, base_text: (&op).content },
					escape_unicode: true
					time_as_unix:   true
				)
			})
			op.phase = 'oid_base'
		} else if op.phase == 'oid_base' {
			reply := cx.take_reply(op.native_request) or {
				store.diff_operations[id] = op.clone()
				return Pending[OpenedDiff]{ request_id: id }
			}
			if failure := (&reply).failure { return store.fail_open_diff(mut op, failure) }
			if reply.cancelled {
				return store.fail_open_diff(mut op, 'OID base text setup canceled')
			}
			applied := json2.decode[NativeBaseTextSetResult](reply.payload) or { return store.fail_open_diff(mut op, err.msg()) }
			cx.buffers[applied.base_buffer.id] = applied.base_buffer.clone()
			if mut diff := cx.diff.native_diff(op.diff_id) {
				diff.snapshot_id = applied.update.snapshot_id
				diff.snapshot_payload = applied.update.snapshot_payload.clone()
				diff.base_text = (&op).content
				diff.base_text_exists = applied.update.base_text_exists
				cx.diff.diffs[op.diff_id] = diff.clone()
			}
			pending := store.open_unstaged_diff(op.buffer_id, mut cx) or { return store.fail_open_diff(mut op, err.msg()) }
			if child := pending.value {
				set_secondary_diff(op.diff_id, child.diff_id, mut cx)
				op.phase = 'oid_cache'
			} else {
				op.child_operation = pending.request_id
				op.phase = 'oid_unstaged'
			}
		} else if op.phase == 'oid_unstaged' {
			child := store.finish_open_diff(op.child_operation, mut cx) or { return store.fail_open_diff(mut op, err.msg()) }
			if value := child.value {
				set_secondary_diff(op.diff_id, value.diff_id, mut cx)
				op.phase = 'oid_cache'
			} else {
				store.diff_operations[id] = op.clone()
				return Pending[OpenedDiff]{ request_id: id }
			}
		} else if op.phase == 'oid_cache' {
			mut state := store.buffer_git_state(op.buffer_id) or { BufferGitState.new() }
			if oid := (&op.diff_kind).oid {
				if text := (&op).content { state.oid_texts[oid] = text.clone() }
			}
			key := (&op.diff_kind).oid or { '<empty>' }
			state.oid_diffs[key] = op.diff_id
			state.oid_keys[key] = OptionalText{ present: op.diff_kind.oid != none, value: key.clone() }
			buffer := cx.buffer(op.buffer_id) or { return store.fail_open_diff(mut op, 'buffer was released') }
			if buffer.version != op.buffer.version { state.recalculate_diffs(buffer, mut cx) }
			store.diffs[op.buffer_id] = state.clone()
			op.result = OpenedDiff{ diff_id: op.diff_id }
			op.phase = 'wait_recalculation'
		} else if op.phase == 'wait_recalculation' {
			if mut state := store.buffer_git_state(op.buffer_id) {
				if failure := (&state).recalculation_failure {
					return store.fail_open_diff(mut op, failure)
				}
				ready := state.advance_recalculation(mut cx) or {
					store.diffs[op.buffer_id] = state.clone()
					return store.fail_open_diff(mut op, err.msg())
				}
				store.diffs[op.buffer_id] = state.clone()
				if !ready {
					store.diff_operations[id] = op.clone()
					return Pending[OpenedDiff]{ request_id: id }
				}
			}
			op.finished = true
			store.loading_diffs.delete(op.diff_kind.key(op.buffer_id))
			store.diff_operations[id] = op.clone()
			return Pending[OpenedDiff]{ request_id: id, value: (&op).result }
		} else {
			return store.fail_open_diff(mut op, 'unknown diff open continuation')
		}
	}
	return Pending[OpenedDiff]{ request_id: id }
}

pub struct NativeBaseTextSetResult implements IClone {
pub mut:
	update      NativeDiffUpdate
	base_buffer BufferSnapshot
}

fn (mut store GitStore) fail_open_diff(mut op DiffOperation, message string) !Pending[OpenedDiff] {
	op.failure = message.clone()
	op.finished = true
	store.loading_diffs.delete(op.diff_kind.key(op.buffer_id))
	store.diff_operations[op.id] = op.clone()
	return error(message)
}

fn new_buffer_diff(buffer &BufferSnapshot, base_buffer_id u64, project ?u64, kind DiffKind, mut cx GitContext) u64 {
	id := cx.allocate_id()
	mut diff := NativeBufferDiff{ id: id, buffer_id: buffer.id, base_buffer_id: base_buffer_id }
	if project_id := project {
		diff.operations = GitDiffOperations{ project_id: project_id, kind: kind.kind }
	}
	cx.diff.diffs[id] = diff.clone()
	cx.emit(HostEffect{
		kind:      'buffer_diff.new_with_base_text_buffer'
		buffer_id: buffer.id
		payload:   json2.encode(diff,
			escape_unicode: true
			time_as_unix:   true
		)
	})
	return id
}

fn set_secondary_diff(id u64, secondary u64, mut cx GitContext) {
	if mut diff := cx.diff.native_diff(id) {
		diff.secondary_diff = secondary
		cx.diff.diffs[id] = diff.clone()
	}
	cx.emit(HostEffect{
		kind:    'buffer_diff.set_secondary_diff'
		payload: json2.encode([
			id,
			secondary,
		],
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

// This is the source-local constructor/recalculation path shared by all three
// HEAD/index views. Only native Buffer and BufferDiff methods cross adapters.
fn index_text_file_for_buffer(buffer &BufferSnapshot) ?IndexTextFile {
	if file := buffer.file_snapshot() { return IndexTextFile.new(&file) }
	return none
}

pub fn (mut store GitStore) open_diff_internal(kind DiffKind, texts DiffBaseLoadResult, buffer_id u64, mut cx GitContext) !OpenedDiff {
	store.loading_diffs.delete(kind.key(buffer_id))
	if failure := texts.failure { return error(failure) }
	change := texts.change or { return error('diff base change is missing') }
	buffer := cx.buffer(buffer_id) or { return error('buffer was released') }

	mut state := store.buffer_git_state(buffer_id) or { BufferGitState.new() }
	existing_unstaged := state.unstaged_diff(cx)
	mut index_id := ?u64(none)
	mut id := u64(0)
	match kind.kind {
		.unstaged {
			if existing := existing_unstaged {
				id = existing
			} else {
				base := state.get_or_create_index_text_buffer(index_text_file_for_buffer(&buffer), mut cx)
				id = new_buffer_diff(&buffer, base, store.project_id, kind.clone(), mut cx)
			}
		}
		.staged {
			index := state.get_or_create_index_text_buffer(index_text_file_for_buffer(&buffer), mut cx)
			base := state.get_or_create_head_text_buffer(mut cx)
			set_diff_buffer_language(index, (&buffer).language, (&buffer).language_registry, mut cx)
			index_buffer := cx.buffer(index) or { return error('index buffer was released') }
			id = new_buffer_diff(&index_buffer, base, store.project_id, kind.clone(), mut cx)
			index_id = index
		}
		.uncommitted {
			base := state.get_or_create_head_text_buffer(mut cx)
			id = new_buffer_diff(&buffer, base, store.project_id, kind.clone(), mut cx)
		}
		.since_oid { return error('open_diff_internal is not used for OID diffs') }
	}
	state.language = (&buffer).language
	state.language_registry = buffer.language_registry
	match kind.kind {
		.unstaged {
			state.unstaged_diff_id = id
			state.index_text_buffer_language_enabled = true
		}
		.staged {
			state.staged_diff_id = id
			state.staged_index_buffer_id = index_id
			state.index_text_buffer_language_enabled = true
		}
		.uncommitted {
			mut secondary := existing_unstaged or { u64(0) }
			if secondary == 0 {
				base := state.get_or_create_index_text_buffer(index_text_file_for_buffer(&buffer), mut cx)
				secondary = new_buffer_diff(&buffer, base, store.project_id, DiffKind{ kind: .unstaged }, mut cx)
				state.unstaged_diff_id = secondary
			}
			set_secondary_diff(id, secondary, mut cx)
			state.uncommitted_diff_id = id
		}
		.since_oid {}
	}
	state.diff_bases_changed(buffer, change, mut cx)
	if index := state.index_text_buffer(cx) {
		store.buffer_ids_by_index_text_buffer_id[index] = buffer_id
	}
	store.diffs[buffer_id] = state.clone()
	return OpenedDiff{ diff_id: id, index_buffer_id: index_id }
}

pub fn (mut store GitStore) open_conflict_set(buffer_id u64, mut cx GitContext) !Pending[u64] {
	buffer := cx.buffer(buffer_id) or { return error('buffer was released') }
	mut state := store.buffer_git_state(buffer_id) or { BufferGitState.new() }
	mut conflict_id := u64(0)
	if id := (&state).conflict_set {
		if value := cx.diff.conflict_snapshot(id) {
			if value.alive { conflict_id = id }
		}
	}
	if conflict_id == 0 {
		mut has_conflict := false
		if path := store.repository_and_path_for_buffer_id(buffer_id, cx) {
			if repo := store.repository(path.repository_id) {
				has_conflict = repo.snapshot_data.has_conflict(path.repo_path)
			}
		}
		conflict_id = cx.allocate_id()
		cx.diff.conflicts[conflict_id] = NativeConflictSet{ id: conflict_id, buffer_id: buffer_id, has_conflict: has_conflict }
		state.conflict_set = conflict_id
		cx.emit(HostEffect{
			kind:      'conflict_set.new'
			buffer_id: buffer_id
			payload:   json2.encode(cx.diff.conflicts[conflict_id],
				escape_unicode: true
				time_as_unix:   true
			)
		})
		store.subscriptions << cx.emit(HostEffect{ kind: 'conflict_set.subscribe', buffer_id: buffer_id, payload: conflict_id.str() })
	}
	waiter := state.reparse_conflict_markers(buffer, mut cx)
	store.diffs[buffer_id] = state.clone()
	id := cx.allocate_id()
	store.diff_operations[id] = DiffOperation{ id: id, kind: 'conflict', buffer_id: buffer_id, diff_id: conflict_id, native_request: waiter }
	return store.finish_open_conflict_set(id, mut cx)
}

pub fn (mut store GitStore) finish_open_conflict_set(id u64, mut cx GitContext) !Pending[u64] {
	mut op := store.diff_operation(id) or { return error('unknown conflict set operation') }
	if failure := (&op).failure { return error(failure) }
	if !op.finished {
		if mut state := store.buffer_git_state(op.buffer_id) {
			state.advance_conflict_parse(mut cx) or {
				store.diffs[op.buffer_id] = state.clone()
				op.failure = err.msg()
				op.finished = true
				store.diff_operations[id] = op.clone()
				return err
			}
			store.diffs[op.buffer_id] = state.clone()
		} else {
			// Dropping the state closes its oneshot sender; the source ignores that closure.
			op.finished = true
			store.diff_operations[id] = op.clone()
		}
		if reply := cx.take_reply(op.native_request) {
			op.finished = true
			op.failure = reply.failure
			store.diff_operations[id] = op.clone()
			if failure := (&op).failure { return error(failure) }
		}
	}
	if op.finished { return Pending[u64]{ request_id: id, value: op.diff_id } }
	return Pending[u64]{ request_id: id }
}

pub fn (mut store GitStore) recalculate_buffer_diffs(buffer_ids []u64, mut cx GitContext) Pending[bool] {
	id := cx.allocate_id()
	mut group := BufferRecalcGroup{}
	for buffer_id in buffer_ids {
		if mut state := store.buffer_git_state(buffer_id) {
			if buffer := cx.buffer(buffer_id) {
				state.recalculate_diffs(buffer.clone(), mut cx)
				group.buffer_ids << buffer_id
				group.conflict_waiters << state.reparse_conflict_markers(buffer, mut cx)
				store.diffs[buffer_id] = state.clone()
			}
		}
	}
	cx.diff.recalc_groups[id] = group
	return Pending[bool]{ request_id: id }
}

pub fn (mut store GitStore) finish_recalculate_buffer_diffs(id u64, mut cx GitContext) !Pending[bool] {
	group := (cx.diff.recalc_groups[id] or { return error('unknown buffer diff recalculation group') }).clone()
	mut ready := true
	for buffer_id in group.buffer_ids {
		if mut state := store.buffer_git_state(buffer_id) {
			if failure := (&state).recalculation_failure { return error(failure) }
			if failure := (&state).conflict_failure { return error(failure) }
			if !state.advance_recalculation(mut cx) or {
				store.diffs[buffer_id] = state.clone()
				return err
			} {
				ready = false
			}
			if !state.advance_conflict_parse(mut cx) or {
				store.diffs[buffer_id] = state.clone()
				return err
			} {
				ready = false
			}
			store.diffs[buffer_id] = state.clone()
		}
	}
	for index, waiter in group.conflict_waiters {
		if index < group.buffer_ids.len && group.buffer_ids[index] !in store.diffs { continue }
		if cx.reply(waiter) == none { ready = false }
	}
	if ready { return Pending[bool]{ request_id: id, value: true } }
	return Pending[bool]{ request_id: id }
}
