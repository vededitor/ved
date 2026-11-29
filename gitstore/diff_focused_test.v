// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn diff_test_context() GitContext {
	return GitContext{
		next_id: 1000
		buffers: {
			u64(10): BufferSnapshot{
				id:                10
				text:              'worktree'
				version:           {
					u64(1): u64(4)
				}
				language:          'Rust'
				language_registry: 8
				file:              BufferFile{ path: 'src/file.rs', full_path: '/repo/src/file.rs', file_name: 'file.rs', worktree_id: 1 }
			}
			u64(11): BufferSnapshot{ id: 11, text: 'index-old', read_only: true }
			u64(12): BufferSnapshot{ id: 12, text: 'head-old', read_only: true }
		}
		diff:    DiffHost{
			diffs: {
				u64(20): NativeBufferDiff{ id: 20, buffer_id: 10, base_buffer_id: 11, snapshot_id: 30 }
				u64(21): NativeBufferDiff{ id: 21, buffer_id: 10, base_buffer_id: 12, snapshot_id: 31, secondary_diff: 20 }
				u64(22): NativeBufferDiff{ id: 22, buffer_id: 11, base_buffer_id: 12, snapshot_id: 32 }
			}
		}
	}
}

fn diff_test_reply[T](value T) HostReply {
	return HostReply{ payload: json2.encode(value, escape_unicode: true, time_as_unix: true) }
}

fn test_index_file_preserves_historic_private_metadata_and_readonly_buffer() {
	mut cx := diff_test_context()
	file := BufferFile{ path: 'private.rs', full_path: '/repo/private.rs', file_name: 'private.rs', worktree_id: 9, is_private: true }
	index_file := IndexTextFile.new(&file)
	assert index_file.as_local() == none
	assert index_file.disk_state().is_historic
	assert !index_file.disk_state().was_deleted
	assert index_file.path() == 'private.rs'
	assert index_file.full_path() == '/repo/private.rs'
	assert index_file.file_name() == 'private.rs'
	assert index_file.worktree_id() == 9
	assert index_file.is_private()
	proto := index_file.to_proto()
	assert proto.is_historic && proto.is_private && !proto.is_deleted
	assert proto.entry_id == none && proto.mtime == none
	mut state := BufferGitState.new()
	state.index_text = 'cached index'
	id := state.get_or_create_index_text_buffer(index_file.clone(), mut cx)
	assert state.get_or_create_index_text_buffer(index_file.clone(), mut cx) == id
	assert cx.buffers[id].read_only
	assert cx.buffers[id].text == 'cached index'
	assert (cx.buffers[id].file_snapshot() or { panic('missing historic file') }).is_private
	assert (&state).index_text or { '' } == 'cached index'
}

fn test_pending_index_patch_uses_utf8_i0_offsets_and_inclusive_footprints() {
	mut cx := diff_test_context()
	cx.buffers[11] = BufferSnapshot{ id: 11, text: 'aébcdef', read_only: true }
	mut state := BufferGitState.new()
	state.index_text_buffer_id = 11
	state.insert_pending_index_edits([
		IndexEdit{ range: ByteRange{ start: 6, end: 7 }, replacement: 'E' },
		IndexEdit{ range: ByteRange{ start: 1, end: 3 }, replacement: 'Ω' },
	])
	assert state.pending_index_text(&cx) or { '' } == 'aΩbcdEf'
	assert state.pending_index_text(&cx) or { '' } == 'aΩbcdEf'
	// Touching the end of an optimistic edit removes it as in the Rust source.
	state.remove_overlapping_pending_index_edits([ByteRange{ start: 3, end: 4 }])
	assert state.pending_index_text(&cx) or { '' } == 'aébcdEf'
	state.insert_pending_index_edits(none)
	assert state.pending_index_text(&cx) == none
	// A subsequent partial action resurrects the patch against the same I0.
	state.insert_pending_index_edits([IndexEdit{ range: ByteRange{ start: 3, end: 4 }, replacement: 'B' }])
	assert state.pending_index_text(&cx) or { '' } == 'aéBcdef'
	assert cx.buffers[11].text == 'aébcdef'
}

fn test_diff_bases_keep_arc_identity_separate_from_equal_contents() {
	mut cx := diff_test_context()
	buffer := cx.buffer(10) or { panic('missing buffer') }
	mut state := BufferGitState.new()
	state.diff_bases_changed(buffer.clone(), DiffBasesChange{ kind: .set_both, head: 'a\r\nb\rc' }, mut cx)
	assert state.index_matches_head()
	assert (&state).head_text or { '' } == 'a\nb\nc'
	assert (&state).index_text or { '' } == 'a\nb\nc'
	assert (&state).head_text or { '' } == 'a\nb\nc'
	state.diff_bases_changed(buffer.clone(), DiffBasesChange{ kind: .set_each, head: 'same', index: 'same' }, mut cx)
	assert !state.index_matches_head()
	state.diff_bases_changed(buffer.clone(), DiffBasesChange{ kind: .set_both }, mut cx)
	assert state.index_matches_head()
	assert state.head_changed && state.index_changed
	assert state.recalculation_generation == 3
	assert cx.effects.filter(it.kind == 'task.cancel').len == 2
}

fn test_revision_groups_isolate_newlines_and_preserve_retry_positions() ! {
	mut cx := GitContext{}
	id := load_revision_groups(4, [['HEAD:one', ':one'], ['HEAD:bad\nname', ':bad\nname'], [':three']], mut cx)
	combined := cx.requests.last().clone()
	assert json2.decode[[]string](combined.payload)! == ['HEAD:one', ':one', ':three']
	cx.complete(combined.id, HostReply{ failure: 'unreadable entry' })
	assert finish_revision_groups(id, mut cx)!.value == none
	assert json2.decode[[]string](cx.requests.last().payload)! == ['HEAD:one', ':one']
	cx.complete(cx.requests.last().id, diff_test_reply(RevisionTexts{
		values: [
			OptionalBytes{ present: true, value: 'head'.bytes() },
			OptionalBytes{},
		]
	}))
	assert finish_revision_groups(id, mut cx)!.value == none
	assert json2.decode[[]string](cx.requests.last().payload)! == []string{}
	cx.complete(cx.requests.last().id, diff_test_reply(RevisionTexts{}))
	assert finish_revision_groups(id, mut cx)!.value == none
	assert json2.decode[[]string](cx.requests.last().payload)! == [':three']
	cx.complete(cx.requests.last().id, diff_test_reply(RevisionTexts{ values: [OptionalBytes{ present: true, value: 'three'.bytes() }] }))
	assert finish_revision_groups(id, mut cx)!.value == none
	assert json2.decode[[]string](cx.requests.last().payload)! == ['HEAD:bad\nname', ':bad\nname']
	cx.complete(cx.requests.last().id, HostReply{ failure: 'newline path rejected' })
	result := finish_revision_groups(id, mut cx)!.value or { return error('batch still pending') }
	assert result.groups.len == 3
	assert result.groups[0].values[0].value == 'head'.bytes()
	assert result.groups[0].values.len == 2
	assert result.groups[1].failure or { '' } == 'newline path rejected'
	assert result.groups[2].values[0].value == 'three'.bytes()
	assert cx.requests.len == 5
}

fn test_single_revision_failure_is_not_retried_and_staged_failure_is_missing() ! {
	mut cx := GitContext{}
	id := load_revision_groups(2, [[':file']], mut cx)
	cx.complete(cx.requests.last().id, HostReply{ failure: 'index unreadable' })
	result := finish_revision_groups(id, mut cx)!.value or { return error('batch pending') }
	assert cx.requests.len == 1
	staged := DiffBaseLoad{ buffer_id: 10, repo_path: 'file', kind: .staged, completion_id: 100 }
	ready := staged.finish(result.groups[0].clone(), mut cx)!.value or { return error('load pending') }
	assert ready.failure == none && ready.index_text == none
	assert cx.effects.last().kind == 'log.warn'
	committed := DiffBaseLoad{ kind: .committed, completion_id: 101 }
	failed := committed.finish(result.groups[0].clone(), mut cx)!.value or { return error('load pending') }
	assert failed.failure or { '' } == 'index unreadable'
}

fn test_committed_load_decodes_once_and_preserves_equal_base_identity() ! {
	mut cx := GitContext{}
	load := DiffBaseLoad{ buffer_id: 10, repo_path: 'file', kind: .committed, completion_id: 500 }
	assert load.revisions() == ['HEAD:file', ':file']
	bytes := [u8(0xff), 0xfe, 65, 0]
	input := RevisionGroupResult{
		values: [
			OptionalBytes{ present: true, value: bytes.clone() },
			OptionalBytes{ present: true, value: bytes.clone() },
		]
	}
	assert load.finish(input.clone(), mut cx)!.value == none
	request := cx.requests.last().clone()
	assert request.kind == 'file_content.decode_git_text'
	cx.complete(request.id, diff_test_reply(NativeDecodedGitText{ bytes: bytes.clone(), text: 'A' }))
	result := load.finish(input.clone(), mut cx)!.value or { return error('load pending') }
	change := result.change or { return error('no base change') }
	assert change.kind == .set_both
	assert change.head or { '' } == 'A'
	assert cx.requests.len == 1
	assert cx.reply(500) != none
}

fn test_commit_decode_binary_fallback_retains_added_deleted_presence() ! {
	mut cx := GitContext{}
	input := NativeCommitDiff{
		is_shallow_boundary: true
		files:               [
			NativeCommitFile{ path: 'added.bin', new_content: [u8(0)], is_binary: true },
			NativeCommitFile{ path: 'deleted.bin', old_content: [u8(0)], is_binary: true },
			NativeCommitFile{ path: 'modified', old_content: [u8(1)], new_content: [u8(2)] },
		]
	}
	job := decode_commit_diff(input, mut cx)!
	assert job.value == none
	request := cx.requests.last().clone()
	cx.complete(request.id, diff_test_reply(NativeDecodedGitText{ bytes: [u8(1)], failure: 'invalid text encoding' }))
	assert finish_decode_commit_diff(job.request_id, mut cx)!.value == none
	assert cx.requests.len == 2
	cx.complete(cx.requests.last().id, diff_test_reply(NativeDecodedGitText{ bytes: [u8(2)], text: 'new text' }))
	result := finish_decode_commit_diff(job.request_id, mut cx)!.value or { return error('decode pending') }
	assert result.is_shallow_boundary
	assert result.files[0].status() == .added
	assert result.files[1].status() == .deleted
	assert result.files[2].status() == .modified
	assert result.files.all(it.is_binary)
	assert result.files[0].old_text == none
	assert result.files[0].new_text or { 'missing' } == ''
	assert result.files[2].old_text or { 'missing' } == ''
	assert result.files[2].new_text or { 'missing' } == ''
}

fn test_native_text_decoder_rejects_mismatched_input_and_binary_text() {
	if _ := decode_git_text([u8(1)], NativeDecodedGitText{ bytes: [u8(2)], text: 'wrong input' }) {
		assert false
	} else {
		assert err.msg().contains('does not match')
	}
	if _ := decode_git_text([u8(0)], NativeDecodedGitText{ bytes: [u8(0)], is_binary: true }) {
		assert false
	} else {
		assert err.msg() == 'Binary files are not supported'
	}
}

fn test_conflict_parse_replacement_keeps_waiters_and_discards_stale_reply() ! {
	mut cx := diff_test_context()
	cx.diff.conflicts[40] = NativeConflictSet{ id: 40, buffer_id: 10, has_conflict: true, snapshot_payload: 'old' }
	mut state := BufferGitState{ conflict_set: 40 }
	buffer := cx.buffer(10) or { return error('no buffer') }
	first_waiter := state.reparse_conflict_markers(buffer.clone(), mut cx)
	first_request := (&state).conflict_request or { return error('no request') }
	second_waiter := state.reparse_conflict_markers(buffer.clone(), mut cx)
	second_request := (&state).conflict_request or { return error('no request') }
	assert first_request != second_request
	cx.complete(first_request, diff_test_reply(NativeConflictUpdate{ snapshot_payload: 'stale' }))
	assert !state.advance_conflict_parse(mut cx)!
	assert cx.diff.conflicts[40].snapshot_payload == 'old'
	cx.complete(second_request, diff_test_reply(NativeConflictUpdate{ snapshot_payload: 'fresh', changed_range: ByteRange{ start: 2, end: 4 } }))
	assert state.advance_conflict_parse(mut cx)!
	assert cx.diff.conflicts[40].snapshot_payload == 'fresh'
	assert cx.reply(first_waiter) != none && cx.reply(second_waiter) != none
	assert state.conflict_waiters.len == 0
	assert state.conflict_request == none
}

fn test_recalculation_aborts_before_consuming_optimistic_patch_on_newer_hunk_action() ! {
	mut cx := diff_test_context()
	mut state := BufferGitState{
		index_text_buffer_id:                     11
		head_changed:                             true
		index_changed:                            true
		recalculating:                            true
		recalculation_generation:                 2
		hunk_staging_operation_count:             3
		hunk_staging_operation_count_as_of_write: 2
		pending_index_edits:                      [IndexEdit{ range: ByteRange{ start: 0, end: 5 }, replacement: 'user' }]
		recalculation:                            DiffRecalculation{ generation: 2, phase: 'apply', buffer: BufferSnapshot{ id: 10 }, previous_write_count: 2, index_buffer: 11, edited_index: NativeEditedBuffer{ snapshot: BufferSnapshot{ id: 11, text: 'too early' } } }
	}
	assert state.advance_recalculation(mut cx)!
	assert cx.buffers[11].text == 'index-old'
	assert state.pending_index_text(&cx) or { '' } == 'user-old'
	assert state.head_changed && state.index_changed
	assert !state.recalculating
	assert cx.effects.all(it.kind != 'buffer.fast_forward')
}

fn test_recalculation_awaits_native_results_before_fast_forward_and_shares_equal_bases() ! {
	mut cx := diff_test_context()
	buffer := cx.buffer(10) or { return error('no buffer') }
	mut state := BufferGitState{
		unstaged_diff_id:                   20
		uncommitted_diff_id:                21
		staged_diff_id:                     22
		staged_index_buffer_id:             11
		index_text_buffer_id:               11
		head_text_buffer_id:                12
		index_text:                         'same'
		head_text:                          'same'
		index_text_identity:                5
		head_text_identity:                 5
		index_changed:                      true
		head_changed:                       true
		language:                           'Rust'
		language_registry:                  8
		index_text_buffer_language_enabled: true
		pending_index_edits:                [IndexEdit{ range: ByteRange{ start: 0, end: 5 }, replacement: 'user' }]
	}
	state.recalculate_diffs(buffer, mut cx)
	mut update_diff_ids := []u64{}
	mut settled := false
	for _ in 0 .. 20 {
		job := (&state).recalculation or { break }
		request := cx.requests.filter(it.id == job.request_id)[0].clone()
		if job.phase != 'settled' {
			assert cx.buffers[11].text == 'index-old'
			assert cx.buffers[12].text == 'head-old'
		}
		match request.kind {
			'buffer.diff' {
				input := json2.decode[BufferTextDiffInput](request.payload)!
				assert input.text == 'same'
				cx.complete(request.id, diff_test_reply(NativeBufferEditPlan{ payload: 'native edits' }))
			}
			'buffer.snapshot_with_edits' {
				cx.complete(request.id, diff_test_reply(NativeEditedBuffer{ token: request.buffer_id + 100, snapshot: BufferSnapshot{ id: request.buffer_id, text: 'same', read_only: true } }))
			}
			'buffer_diff.update_diff' {
				input := json2.decode[NativeDiffUpdateInput](request.payload)!
				assert input.base_text or { '' } == 'same'
				update_diff_ids << input.diff_id
				cx.complete(request.id, diff_test_reply(NativeDiffUpdate{ snapshot_id: input.diff_id + 100, snapshot_payload: 'native diff', base_snapshot: input.base_snapshot.clone(), base_text_exists: true, changed_range: ByteRange{ start: 0, end: 4 } }))
			}
			'executor.yield' { cx.complete(request.id, HostReply{ payload: '{}' }) }
			else { return error('unexpected request ${request.kind}') }
		}
		if state.advance_recalculation(mut cx)! {
			settled = true
			break
		}
	}
	assert settled
	assert update_diff_ids == [u64(20), 22]
	assert cx.buffers[11].text == 'same' && cx.buffers[12].text == 'same'
	assert cx.effects.filter(it.kind == 'buffer.fast_forward').len == 2
	assert !state.index_changed && !state.head_changed && !state.recalculating
	assert state.pending_index_text(&cx) or { '' } == 'same'
	assert cx.diff.diffs[21].snapshot_id == cx.diff.diffs[20].snapshot_id
	updates := cx.effects.filter(it.kind == 'buffer_diff.set_snapshot_with_secondary')
	assert updates.len == 3
	assert json2.decode[ApplyDiffSnapshot](updates[0].payload)!.diff_id == 22
	assert json2.decode[ApplyDiffSnapshot](updates[1].payload)!.diff_id == 20
	last := json2.decode[ApplyDiffSnapshot](updates[2].payload)!
	assert last.diff_id == 21
	assert last.secondary_changed_range == ?ByteRange(ByteRange{ start: 0, end: 4 })
	assert last.update.base_snapshot.id == 12
}

fn test_open_uncommitted_builds_real_secondary_and_standalone_enables_its_language() ! {
	mut cx := diff_test_context()
	mut store := GitStore{ id: 3, alive: true, project_id: 7 }
	opened := store.open_diff_internal(DiffKind{ kind: .uncommitted }, DiffBaseLoadResult{ change: DiffBasesChange{ kind: .set_both, head: 'base' } }, 10, mut cx)!
	state := store.diffs[10].clone()
	secondary := state.unstaged_diff(&cx) or { return error('missing unstaged secondary') }
	assert cx.diff.diffs[opened.diff_id].secondary_diff == ?u64(secondary)
	assert !state.index_text_buffer_language_enabled
	assert state.index_text_buffer(&cx) != none
	assert state.head_text_buffer_id != none
	assert cx.diff.diffs[opened.diff_id].operations != none
	first := store.open_unstaged_diff(10, mut cx)!
	assert first.value == none
	assert store.diffs[10].index_text_buffer_language_enabled
	assert store.diffs[10].recalculation_generation == 2
}

fn test_staging_preflight_does_not_mutate_and_empty_raw_hunks_clear_footprints() ! {
	mut cx := diff_test_context()
	mut store := GitStore{
		diffs: {
			u64(10): BufferGitState{ unstaged_diff_id: 20, index_text_buffer_id: 11, pending_index_edits: [IndexEdit{ range: ByteRange{ start: 0, end: 5 }, replacement: 'old optimistic' }] }
		}
	}
	range := ByteRange{ start: 0, end: 4 }
	pending := store.stage_hunks(10, 20, [range], mut cx)!
	assert pending.value == none && pending.request_id != 0
	assert store.diffs[10].hunk_staging_operation_count == 0
	assert store.diffs[10].pending_index_text(&cx) or { '' } == 'old optimistic-old'
	buffer := cx.buffer(10) or { return error('missing buffer') }
	cx.diff.hunk_queries << HunkQuerySample{ diff_id: 20, snapshot_id: 30, buffer_id: 10, version: buffer.version.clone(), range: range, raw: true, base_range: ByteRange{ start: 0, end: 5 } }
	assert store.stage_hunks(10, 20, [range], mut cx)!.value or { false }
	assert store.diffs[10].pending_index_text(&cx) or { '' } == 'index-old'
	assert store.diffs[10].hunk_staging_operation_count == 1
	assert cx.effects.last().kind == 'buffer_diff.set_pending_hunks'
}

fn test_failed_index_write_clears_pending_state_and_reports_the_error() {
	mut cx := diff_test_context()
	cx.diff.diffs[20] = NativeBufferDiff{ id: 20, alive: true, pending_hunks: [PendingHunk{}] }
	mut store := GitStore{
		diffs: {
			u64(10): BufferGitState{ unstaged_diff_id: 20, index_text_buffer_id: 11, pending_index_edits: [IndexEdit{ replacement: 'pending' }] }
		}
	}
	store.complete_index_write(10, 4, none, mut cx)
	assert store.diffs[10].hunk_staging_operation_count_as_of_write == 4
	store.complete_index_write(10, 5, 'index locked', mut cx)
	assert store.diffs[10].pending_index_text(&cx) or { '' } == 'index-old'
	assert cx.diff.diffs[20].pending_hunks.len == 0
	assert store.events.last().kind == .index_write_error
	assert store.events.last().message == 'index locked'
}

fn test_display_refresh_ignores_stale_completion_and_keeps_native_status_details() {
	mut cx := GitContext{}
	mut store := GitStore{
		display_diffs: {
			u64(4): DisplayDiff{ refresh: 11, buffers: 22 }
		}
	}
	cx.diff.display_buffers[22] = DisplayDiffBuffers{ id: 22, repository_id: 4, base_ref: 'old', status_entries: [StatusEntry{ repo_path: 'file', status: FileStatus{ kind: .untracked }, diff_stat: DiffStat{ added: 3, deleted: 1 } }] }
	store.complete_display_refresh(10, 4, 'stale', none, mut cx)
	assert cx.diff.display_buffers[22].base_ref == 'old'
	assert store.display_diffs[4].refresh == ?u64(11)
	assert cx.diff.display_buffers[22].status_for_path('file') or { FileStatus{} } == FileStatus{ kind: .untracked }
	store.complete_display_refresh(11, 4, 'origin/main', none, mut cx)
	assert cx.diff.display_buffers[22].base_ref == 'origin/main'
	assert store.display_diffs[4].refresh == none
	assert store.events.last().kind == .diff_base_changed
	assert (cx.diff.display_buffers[22].status_entries or { []StatusEntry{} })[0].diff_stat or { DiffStat{} } == DiffStat{ added: 3, deleted: 1 }
}

fn test_diff_operation_capabilities_match_the_three_views() {
	unstaged := GitDiffOperations{ kind: .unstaged }
	staged := GitDiffOperations{ kind: .staged }
	uncommitted := GitDiffOperations{ kind: .uncommitted }
	assert unstaged.supports_staging() && !unstaged.supports_unstaging() && unstaged.supports_restore()
	assert !staged.supports_staging() && staged.supports_unstaging() && !staged.supports_restore()
	assert uncommitted.supports_staging() && uncommitted.supports_unstaging() && uncommitted.supports_restore()
}

fn test_whole_file_worker_bridge_counts_actions_without_losing_partial_patch() ! {
	mut cx := diff_test_context()
	cx.worktrees[1] = WorktreeSnapshot{ id: 1, abs_path: '/repo' }
	mut store := GitStore{
		alive:        true
		repositories: {
			u64(1): Repository{ snapshot_data: RepositorySnapshot.empty(1, '/repo', none, none, none, .posix) }
		}
		diffs:        {
			u64(10): BufferGitState{ unstaged_diff_id: 20, uncommitted_diff_id: 21, staged_diff_id: 22, index_text_buffer_id: 11, pending_index_edits: [IndexEdit{ range: ByteRange{ start: 0, end: 5 }, replacement: 'partial' }] }
		}
	}
	counts := store.prepare_whole_file_index(1, ['src/file.rs'], true, mut cx)
	assert counts[10] == 1
	assert store.diffs[10].hunk_staging_operation_count == 1
	assert cx.effects.filter(it.kind == 'buffer_diff.mark_all_hunks_pending').len == 1
	assert cx.effects.filter(it.kind == 'buffer_diff.suppress_all_hunks_pending').len == 1
	store.finish_whole_file_index(1, ['src/file.rs'], counts.clone(), false, mut cx)
	assert store.diffs[10].hunk_staging_operation_count_as_of_write == 0
	assert store.diffs[10].pending_index_text(&cx) or { '' } == 'partial-old'
	store.finish_whole_file_index(1, ['src/file.rs'], counts.clone(), true, mut cx)
	assert store.diffs[10].hunk_staging_operation_count_as_of_write == 1
	store.set_index_written(1, 'src/file.rs', 4, &cx)!
	assert store.diffs[10].hunk_staging_operation_count_as_of_write == 4
	store.alive = false
	mut rejected := false
	store.set_index_written(1, 'src/file.rs', 5, &cx) or {
		rejected = true
		assert err.msg() == 'Git store dropped'
	}
	assert rejected
}

fn test_operations_callback_resumes_pending_native_hunk_query_once() ! {
	mut cx := diff_test_context()
	mut store := GitStore{
		diffs: {
			u64(10): BufferGitState{ unstaged_diff_id: 20, index_text_buffer_id: 11, pending_index_edits: []IndexEdit{} }
		}
	}
	operations := GitDiffOperations{ kind: .unstaged }
	operations.stage(mut store, 20, 10, [ByteRange{ start: 0, end: 4 }], mut cx)
	assert store.diffs[10].hunk_staging_operation_count == 0
	request := cx.requests.last().clone()
	mut sample := json2.decode[HunkQuerySample](request.payload)!
	sample.hunks = [DiffHunk{ buffer_range: ByteRange{ start: 0, end: 4 }, diff_base_byte_range: ByteRange{ start: 0, end: 5 } }]
	sample.base_range = ByteRange{ start: 0, end: 5 }
	cx.complete(request.id, diff_test_reply(sample))
	store.finish_hunk_operations(mut cx)
	assert store.diffs[10].pending_index_text(&cx) or { '' } == 'work-old'
	assert store.diffs[10].hunk_staging_operation_count == 1
	store.finish_hunk_operations(mut cx)
	assert store.diffs[10].hunk_staging_operation_count == 1
}

fn test_failed_native_tasks_settle_once_and_release_conflict_waiters() ! {
	mut cx := diff_test_context()
	buffer := cx.buffer(10) or { return error('no buffer') }
	mut state := BufferGitState.new()
	state.recalculate_diffs(buffer.clone(), mut cx)
	request := cx.requests.last().clone()
	cx.complete(request.id, HostReply{ failure: 'executor stopped' })
	mut failed := false
	state.advance_recalculation(mut cx) or {
		failed = true
		assert err.msg() == 'executor stopped'
		false
	}
	assert failed
	assert !state.recalculating && state.recalculation == none
	assert (&state).recalculation_failure or { '' } == 'executor stopped'
	assert state.advance_recalculation(mut cx)!
	cx.diff.conflicts[40] = NativeConflictSet{ id: 40, buffer_id: 10, has_conflict: true }
	state.conflict_set = 40
	waiter := state.reparse_conflict_markers(buffer.clone(), mut cx)
	conflict_request := (&state).conflict_request or { return error('no parse request') }
	cx.complete(conflict_request, HostReply{ cancelled: true })
	mut canceled := false
	state.advance_conflict_parse(mut cx) or {
		canceled = true
		false
	}
	assert canceled
	assert state.conflict_request == none && state.conflict_waiters.len == 0
	assert (cx.reply(waiter) or { return error('waiter not completed') }).failure != none
	assert state.advance_conflict_parse(mut cx)!
}

fn test_remote_diff_load_uses_numeric_wire_modes_and_keeps_empty_text_present() ! {
	mut cx := GitContext{ next_id: 100 }
	batch := load_diff_bases(4, true, 5, [
		DiffBaseLoad{ kind: .committed, buffer_id: 10, completion_id: 10 },
		DiffBaseLoad{ kind: .staged, buffer_id: 11, completion_id: 11 },
	], mut cx)
	assert finish_diff_base_loads(batch, mut cx)!.value == none
	request := cx.requests.last().clone()
	assert request.project_id == 5 && request.kind == 'rpc.open_uncommitted_diff'
	cx.complete(request.id, diff_test_reply(RpcUncommittedResponse{ mode: 0, committed_text: '' }))
	assert finish_diff_base_loads(batch, mut cx)!.value == none
	committed := cx.diff.finished_loads[10].clone()
	change := committed.change or { return error('no change') }
	assert change.kind == .set_both && change.head != none
	assert change.head or { 'not empty' } == ''
	second := cx.requests.last().clone()
	assert second.kind == 'rpc.open_unstaged_diff'
	cx.complete(second.id, diff_test_reply(RpcUnstagedResponse{ staged_text: 'index' }))
	assert finish_diff_base_loads(batch, mut cx)!.value or { false }
	assert cx.diff.finished_loads[11].index_text or { '' } == 'index'
}

fn test_native_diff_loads_keep_the_captured_repository_generation() ! {
	mut cx := GitContext{ next_id: 100 }
	mut repository_state := RepositoryState{ kind: .local, local: LocalRepositoryState{ backend_id: 7 }, ready: true }
	batch := load_revision_groups_for_state(4, &repository_state, [['HEAD:a'], [':a']], mut cx)
	assert cx.requests.last().backend_id == 7
	repository_state.local.backend_id = 8
	cx.complete(cx.requests.last().id, HostReply{ failure: 'retry separately' })
	assert finish_revision_groups(batch, mut cx)!.value == none
	assert cx.requests.last().backend_id == 7
	repository_state.kind = .remote
	repository_state.remote = RemoteRepositoryState{ project_id: 2, client_id: 3 }
	remote := load_diff_bases_for_state(4, &repository_state, [DiffBaseLoad{ kind: .staged, buffer_id: 10, completion_id: 20 }], mut cx)
	repository_state.remote = RemoteRepositoryState{ project_id: 9, client_id: 10 }
	assert finish_diff_base_loads(remote, mut cx)!.value == none
	assert cx.requests.last().project_id == 2
	assert cx.requests.last().client_id == 3
}
