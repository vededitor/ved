// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn repository_native_method(kind string, request &RepositoryRequest, remote bool) string {
	if !remote {
		return match kind {
			'show_internal', 'show_commit' { 'show' }
			'stage_or_unstage_entries' {
				if request.staged { 'stage_paths' } else { 'unstage_paths' }
			}
			'stash_entries' { 'stash_paths' }
			'load_commit_diff' { 'load_commit' }
			'load_commit_template_text' { 'load_commit_template' }
			'check_for_pushed_commits' { 'check_for_pushed_commit' }
			'spawn_set_index_text_job' { 'set_index_text' }
			'edit_ref' {
				if request.commit != none { 'update_ref' } else { 'delete_ref' }
			}
			else { kind.clone() }
		}
	}
	return match kind {
		'checkout_files' { 'GitCheckoutFiles' }
		'reset' { 'GitReset' }
		'show', 'show_internal', 'show_commit' { 'GitShow' }
		'load_commit_diff' { 'LoadCommitDiff' }
		'stage_or_unstage_entries' {
			if request.staged { 'Stage' } else { 'Unstage' }
		}
		'stash_entries', 'stash_staged' { 'Stash' }
		'stash_pop' { 'StashPop' }
		'stash_apply' { 'StashApply' }
		'stash_drop' { 'StashDrop' }
		'run_hook' { 'RunGitHook' }
		'commit' { 'Commit' }
		'fetch' { 'Fetch' }
		'push' { 'Push' }
		'pull' { 'Pull' }
		'spawn_set_index_text_job' { 'SetIndexText' }
		'create_remote' { 'GitCreateRemote' }
		'remove_remote' { 'GitRemoveRemote' }
		'get_remotes', 'remote_urls' { 'GetRemotes' }
		'branches' { 'GitGetBranches' }
		'worktrees' { 'GitGetWorktrees' }
		'create_worktree' { 'GitCreateWorktree' }
		'worktree_created_at' { 'GitWorktreeCreatedAt' }
		'head_sha' { 'GitGetHeadSha' }
		'create_ref', 'edit_ref' { 'GitEditRef' }
		'repair_worktrees' { 'GitRepairWorktrees' }
		'create_archive_checkpoint' { 'GitCreateArchiveCheckpoint' }
		'restore_archive_checkpoint' { 'GitRestoreArchiveCheckpoint' }
		'remove_worktree' { 'GitRemoveWorktree' }
		'rename_worktree' { 'GitRenameWorktree' }
		'default_branch' { 'GetDefaultBranch' }
		'diff_tree' { 'GetTreeDiff' }
		'diff' { 'GitDiff' }
		'create_branch' { 'GitCreateBranch' }
		'change_branch' { 'GitChangeBranch' }
		'delete_branch' { 'GitDeleteBranch' }
		'rename_branch' { 'GitRenameBranch' }
		'check_for_pushed_commits' { 'CheckForPushedCommits' }
		'load_commit_template_text' { 'LoadCommitTemplate' }
		'blame_buffer_at_revision' { 'BlameBufferAtRevision' }
		'load_blob_content' { 'GetBlobContent' }
		'add_path_to_gitignore' { 'GitAddPathToGitignore' }
		'add_path_to_git_info_exclude' { 'GitAddPathToGitInfoExclude' }
		'open_commit_buffer' { 'OpenCommitMessageBuffer' }
		else { kind.clone() }
	}
}

fn (mut repo Repository) begin_native_operation(mut op RepositoryOperation, mut cx GitContext) {
	mut args := op.request.clone()
	state := repository_captured_state(op.state_key, &repo.state, mut cx) or { return }
	remote := state.kind == .remote
	if remote && op.kind in ['commit', 'fetch', 'push', 'pull'] {
		delegate := op.askpass_delegate or {
			repo.finish_repository_operation(op.id, RepositoryResult{}, 'auto-fetch must run on the repository host', false, mut cx)
			return
		}
		RemoteAskPassOperation.new(op.reserved_askpass_id, delegate, mut repo)
		op.askpass_operation = op.reserved_askpass_id
		args.askpass_id = op.reserved_askpass_id
	}
	if remote && op.kind == 'stash_staged' {
		args.paths.clear()
		args.staged = true
	}
	if remote && op.kind == 'diff_tree' && args.diff_kind == 'merge_base_with_worktree' {
		args.head = 'HEAD'
		args.includes_worktree = true
	}
	if remote && op.kind == 'remote_urls' {
		args.optional_branch = none
		args.is_push = false
	}
	if remote && op.kind == 'checkout_files' && args.commit == none {
		args.data['wire_commit'] = ''
	}
	if op.kind == 'create_ref' { args.data['ref_action'] = 'create_to_commit' }
	if op.kind == 'edit_ref' {
		args.data['ref_action'] = if args.commit != none { 'update_to_commit' } else { 'delete' }
	}
	method := repository_native_method(op.kind, &args, remote)
	op.waits = [repo.native_operation_request(&op, if remote {
		'rpc.' + method
	} else {
		'git.' + method
	}, args, mut cx)]
	op.phase = 'native'
	repo.operations[op.id] = op.clone()
}

fn (mut repo Repository) operation_wait_error(op &RepositoryOperation, mut cx GitContext) bool {
	for id in op.waits {
		if reply := cx.reply(id) {
			if reply.failure != none || reply.cancelled {
				for other in op.waits {
					if other != id && cx.reply(other) == none {
						cx.emit(HostEffect{ kind: 'task.cancel', id: other, repository_id: repo.snapshot_data.id })
					}
				}
				repo.finish_repository_operation(op.id, RepositoryResult{}, reply.failure or { 'operation canceled' }, reply.cancelled, mut cx)
				return true
			}
		}
	}
	return false
}

fn (mut repo Repository) advance_repository_operation(id u64, mut cx GitContext) {
	mut op := repo.operation_snapshot(id) or { return }
	if op.complete { return }
	if !repo.alive && !op.limited && op.kind != 'git_binary_path' {
		repo.finish_repository_operation(id, RepositoryResult{}, 'repository was dropped', true, mut cx)
		return
	}
	if op.phase == 'permit' {
		used := cx.object_reads_running[repo.git_store_id] or { 0 }
		limit := cx.object_read_limits[repo.git_store_id] or { repo.object_read_limit }
		if used >= limit { return }
		cx.object_reads_running[repo.git_store_id] = used + 1
		op.phase = 'start'
		repo.operations[id] = op.clone()
	}
	if op.phase == 'queued' { return }
	if op.phase == 'diff_base_result' {
		reply := cx.take_reply(op.waits[0]) or { return }
		if reply.cancelled || reply.failure != none {
			repo.finish_repository_operation(id, RepositoryResult{}, reply.failure or { 'operation canceled' }, reply.cancelled, mut cx)
			return
		}
		loaded := json2.decode[DiffBaseLoadResult](reply.payload) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		repo.finish_repository_operation(id, RepositoryResult{ text: loaded.index_text, diff_bases: loaded.change }, loaded.failure, false, mut cx)
		return
	}
	if op.phase == 'save_wait' {
		// Saves are started together, then awaited in source order. A later
		// failed save cannot overtake the earlier pending save.
		for op.waits.len > 0 {
			wait := op.waits[0]
			reply := cx.take_reply(wait) or {
				repo.operations[id] = op.clone()
				return
			}
			op.waits.delete(0)
			repo_reply_result(reply.clone()) or {
				for other in op.waits {
					cx.emit(HostEffect{ kind: 'task.cancel', id: other, repository_id: repo.snapshot_data.id })
				}
				repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), reply.cancelled, mut cx)
				return
			}
		}
		repo.operations[id] = op.clone()
		label := if op.request.staged { 'git add ' } else { 'git reset ' } + op.request.paths.join(' ')
		repo.enqueue_existing_operation(id, 'stage_or_unstage_entries', GitJobKey{ kind: .write_index, paths: op.request.paths.clone() }, label)
		return
	}
	if op.kind in ['schedule_scan', 'paths_changed', 'compute_snapshot'] {
		repo.advance_snapshot_operation(id, mut cx)
		return
	}
	if op.kind == 'reload_buffer_diff_bases' {
		repo.advance_reload_diff_bases(id, mut cx)
		return
	}
	if op.kind in ['auto_fetch', 'fetch_unshallow'] {
		repo.advance_fetch_continuation(id, mut cx)
		return
	}
	if op.phase == 'start' {
		state := repository_captured_state(op.state_key, &repo.state, mut cx) or { return }
		if !state.ready { return }
		if failure := (&state).failure {
			repo.finish_repository_operation(id, RepositoryResult{}, if op.kind == 'git_binary_path' {
				?string(none)
			} else {
				?string(failure)
			}, false, mut cx)
			return
		}
		match op.kind {
			'store_permalink' {
				op.waits = [repo.store_request('build_permalink', &op, mut cx)]
				op.phase = 'permalink_bridge'
				repo.operations[id] = op.clone()
				return
			}
			'barrier' {
				repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
				return
			}
			'git_binary_path' {
				if state.kind == .remote {
					repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
				} else {
					repo.begin_native_operation(mut op, mut cx)
				}
				return
			}
			'load_diff_bases' {
				loads := repo.diff_base_loads[id] or { []DiffBaseLoad{} }
				repo.diff_base_loads.delete(id)
				if repo.pending_diff_base_job == ?u64(id) { repo.pending_diff_base_job = none }
				op.waits = [load_diff_bases_for_state(repo.snapshot_data.id, &state, loads, mut cx)]
				op.phase = 'diff_bases'
				repo.operations[id] = op.clone()
				return
			}
			'file_history_changed_files' {
				if state.kind == .remote {
					repo.finish_repository_operation(id, RepositoryResult{}, 'file history changed files is only supported locally', false, mut cx)
					return
				}
			}
			'checkout_branch_in_worktree' {
				if state.kind == .remote {
					cx.emit(HostEffect{ kind: 'log.warn', message: 'checkout_branch_in_worktree not supported for remote repositories' })
					repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
					return
				}
			}
			'access' {
				if state.kind == .remote {
					repo.finish_repository_operation(id, RepositoryResult{ flag: true }, none, false, mut cx)
				} else {
					op.waits = [repo.native_operation_request(&op, 'git.check_access', op.request.clone(), mut cx)]
					op.phase = 'access'
					repo.operations[id] = op.clone()
				}
				return
			}
			'stage_or_unstage_entries' {
				op.waits = [repo.store_request('prepare_whole_file_index', &op, mut cx)]
				op.phase = 'stage_prepare'
				repo.operations[id] = op.clone()
				return
			}
			'fetch' {
				if state.kind == .local && op.askpass_delegate == none && !repo.is_trusted() {
					repo.finish_repository_operation(id, RepositoryResult{}, 'auto-fetch requires a trusted repository', false, mut cx)
					return
				}
			}
			'get_remotes' {
				if state.kind == .local && op.request.optional_branch != none {
					op.waits = [repo.native_operation_request(&op, if op.request.is_push {
						'git.get_push_remote'
					} else {
						'git.get_branch_remote'
					}, op.request.clone(), mut cx)]
					op.phase = 'branch_remote'
					repo.operations[id] = op.clone()
					return
				}
			}
			'spawn_set_index_text_job' {
				if state.kind == .local {
					op.waits = [repo.native_operation_request(&op, 'fs.metadata', RepositoryRequest{ path: op.request.data['abs_path'] or { repo.snapshot_data.repo_path_to_abs_path(op.request.path) } }, mut cx)]
					op.phase = 'index_metadata'
					repo.operations[id] = op.clone()
					return
				}
			}
			'remove_worktree' {
				if state.kind == .local && op.request.force {
					op.waits = [repo.native_operation_request(&op, 'fs.remove_dir', RepositoryRequest{
						path:  op.request.path.clone()
						force: true
						data:  {
							'recursive':            'true'
							'ignore_if_not_exists': 'true'
						}
					}, mut cx)]
					op.phase = 'remove_directory'
					repo.operations[id] = op.clone()
					return
				}
			}
			'add_path_to_gitignore', 'add_path_to_git_info_exclude' {
				if state.kind == .local {
					pattern := op.request.path + if op.request.is_dir { '/' } else { '' }
					op.ignore_file = append_pattern_to_ignore_file_for_fs(state.local.fs_id, op.request.name.clone(), pattern, mut cx)
					op.phase = 'ignore_file'
					repo.operations[id] = op.clone()
					return
				}
			}
			'open_local_commit_buffer', 'open_commit_buffer' {
				if !repo.alive {
					repo.finish_repository_operation(id, RepositoryResult{}, 'git store was dropped', false, mut cx)
					return
				}
				if state.kind == .local || op.kind == 'open_local_commit_buffer' {
					if op.request.languages {
						op.waits = [repo.native_operation_request(&op, 'language.for_name', RepositoryRequest{ name: 'Git Commit' }, mut cx)]
						op.phase = 'commit_language'
					} else {
						op.waits = [repo.native_operation_request(&op, 'buffer_store.create_buffer', RepositoryRequest{ buffer_id: repo.buffer_store_id }, mut cx)]
						op.phase = 'commit_buffer'
					}
					repo.operations[id] = op.clone()
					return
				}
			}
			'blame_buffer_at_revision' {
				if state.kind == .local {
					op.waits = [
						repo.native_operation_request(&op, 'git.load_revisions', RepositoryRequest{ paths: [op.request.revision + ':' + op.request.path] }, mut cx),
						repo.native_operation_request(&op, 'git.blame_at_revision', op.request.clone(), mut cx),
					]
					op.phase = 'blame_join'
					repo.operations[id] = op.clone()
					return
				}
			}
			else {}
		}
		if op.kind == 'get_remotes' && state.kind == .local {
			op.waits = [repo.native_operation_request(&op, 'git.get_all_remotes', op.request.clone(), mut cx)]
			op.phase = 'native'
			repo.operations[id] = op.clone()
			return
		}
		repo.begin_native_operation(mut op, mut cx)
		return
	}
	if op.phase == 'diff_bases' {
		value := finish_diff_base_loads(op.waits[0], mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		if value.value != none {
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
		}
		return
	}
	if op.phase == 'ignore_file' {
		mut write := (&op).ignore_file or { return }
		value := write.advance(mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		op.ignore_file = write
		repo.operations[id] = op.clone()
		if value.value != none {
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
		}
		return
	}
	if op.phase == 'decode_blob' || op.phase == 'decode_blame' {
		value := finish_decode_git_text(op.waits[0], mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		if text := value.value {
			mut result := (&op).saved_result or { RepositoryResult{} }
			result.text = text.clone()
			repo.finish_repository_operation(id, result, none, false, mut cx)
		}
		return
	}
	if op.phase == 'commit_diff_decode' {
		value := finish_decode_commit_diff(op.waits[0], mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		if diff := value.value {
			repo.finish_repository_operation(id, RepositoryResult{ commit_diff: diff.clone() }, none, false, mut cx)
		}
		return
	}
	if op.phase == 'remove_ancestors' {
		query := resume_remove_empty_managed_worktree_ancestors(op.waits[0], mut cx.paths)
		if query.ready {
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
		}
		return
	}
	if op.phase == 'blame_join' {
		if repo.operation_wait_error(&op, mut cx) { return }
		for wait in op.waits { if cx.reply(wait) == none { return } }
		content := repo_reply_result(cx.take_reply(op.waits[0]) or { return }) or { return }
		result := repo_reply_result(cx.take_reply(op.waits[1]) or { return }) or { return }
		if !content.flag {
			repo.finish_repository_operation(id, RepositoryResult{}, 'cannot load ' + op.request.path + ' at revision ' + op.request.revision + ': the file is missing or binary', false, mut cx)
			return
		}
		decoded := request_git_text(content.bytes.clone(), mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		if text := decoded.value {
			mut final_result := result.clone()
			final_result.text = text.clone()
			repo.finish_repository_operation(id, final_result, none, false, mut cx)
		} else {
			op.saved_result = result.clone()
			op.waits = [decoded.request_id]
			op.phase = 'decode_blame'
			repo.operations[id] = op.clone()
		}
		return
	}
	if op.waits.len == 0 { return }
	reply := cx.take_reply(op.waits[0]) or { return }
	if op.phase == 'index_metadata' {
		metadata := repo_reply_result(reply) or { RepositoryResult{} }
		op.request.executable = metadata.flag
		if op.request.text != none {
			op.waits = [repo.native_operation_request(&op, 'file_content.encode_text', op.request.clone(), mut cx)]
			op.phase = 'index_encoded'
			repo.operations[id] = op.clone()
		} else {
			repo.begin_native_operation(mut op, mut cx)
		}
		return
	}
	if op.phase == 'access' {
		repo.finish_repository_operation(id, RepositoryResult{ flag: reply.failure == none && !reply.cancelled }, none, false, mut cx)
		return
	}
	if op.phase == 'refresh_stash' && reply.failure != none {
		result := (&op).saved_result or { RepositoryResult{} }
		repo.finish_repository_operation(id, result, none, false, mut cx)
		return
	}
	if reply.failure != none || reply.cancelled {
		failure := repository_operation_failure(&op, reply.failure or { 'operation canceled' }, &repo.state)
		if op.kind == 'stage_or_unstage_entries' && op.phase == 'native' {
			op.failure = failure.clone()
			op.cancelled = reply.cancelled
			op.phase = 'stage_finish'
			op.request.payload = json2.encode(op.stage_counts.clone(),
				escape_unicode: true
				time_as_unix:   true
			)
			op.waits = [repo.store_request('finish_whole_file_index', &op, mut cx)]
			repo.operations[id] = op.clone()
			return
		}
		repo.finish_repository_operation(id, RepositoryResult{}, failure, reply.cancelled, mut cx)
		return
	}
	state := repository_captured_state(op.state_key, &repo.state, mut cx) or { return }
	result := if op.phase == 'native' && state.kind == .remote {
		repository_remote_result(op.kind.clone(), reply, mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
	} else {
		repo_reply_result(reply) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
	}
	match op.phase {
		'permalink_bridge' { repo.finish_repository_operation(id, result, none, false, mut cx) }
		'stage_prepare' {
			op.stage_counts = json2.decode[map[u64]u64](result.payload) or { map[u64]u64{} }
			repo.begin_native_operation(mut op, mut cx)
		}
		'stage_finish' {
			repo.finish_repository_operation(id, RepositoryResult{}, op.failure, op.cancelled, mut cx)
		}
		'branch_remote' {
			if result.remotes.len > 0 {
				repo.finish_repository_operation(id, result, none, false, mut cx)
			} else {
				op.waits = [repo.native_operation_request(&op, 'git.get_all_remotes', op.request.clone(), mut cx)]
				op.phase = 'native'
				repo.operations[id] = op.clone()
			}
		}
		'index_encoded' {
			op.request.encoded_content = result.bytes.clone()
			repo.begin_native_operation(mut op, mut cx)
		}
		'remove_directory' { repo.begin_native_operation(mut op, mut cx) }
		'refresh_branch' {
			repo.apply_branch_list(result.branch_scan or { BranchesScanResult{ branches: result.branches.clone() } }, mut cx)
			if op.downstream_enabled { repo.emit_captured_downstream_snapshot(&op, mut cx) }
			saved := (&op).saved_result or { RepositoryResult{} }
			repo.finish_repository_operation(id, saved, none, false, mut cx)
		}
		'refresh_stash' {
			repo.snapshot_data.stash_entries = result.stash or { GitStash{} }
			repo.emit_repository_event(RepositoryEvent{ kind: .stash_entries_changed }, mut cx)
			if op.downstream_enabled { repo.emit_captured_downstream_snapshot(&op, mut cx) }
			saved := (&op).saved_result or { RepositoryResult{} }
			repo.finish_repository_operation(id, saved, none, false, mut cx)
		}
		'index_written' {
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
		}
		'commit_language' {
			op.request.data['language_id'] = result.id.str()
			op.waits = [repo.native_operation_request(&op, 'buffer_store.create_buffer', op.request.clone(), mut cx)]
			op.phase = 'commit_buffer'
			repo.operations[id] = op.clone()
		}
		'commit_buffer' {
			repo.commit_buffer = result.id
			repo.finish_repository_operation(id, result, none, false, mut cx)
		}
		'wait_remote_buffer' {
			if op.request.languages {
				op.saved_result = result.clone()
				op.waits = [repo.native_operation_request(&op, 'language.for_name', RepositoryRequest{ name: 'Git Commit' }, mut cx)]
				op.phase = 'remote_commit_language'
				repo.operations[id] = op.clone()
			} else {
				repo.commit_buffer = result.id
				repo.finish_repository_operation(id, result, none, false, mut cx)
			}
		}
		'remote_commit_language' {
			saved := (&op).saved_result or { RepositoryResult{} }
			cx.emit(HostEffect{ kind: 'buffer.set_language', buffer_id: saved.id, payload: result.id.str() })
			repo.commit_buffer = saved.id
			repo.finish_repository_operation(id, saved, none, false, mut cx)
		}
		'check_blame_binary' {
			if result.flag {
				repo.finish_repository_operation(id, RepositoryResult{}, 'cannot blame binary file ' + op.request.path + ' at revision ' + op.request.revision, false, mut cx)
			} else {
				repo.finish_repository_operation(id, (&op).saved_result or { RepositoryResult{} }, none, false, mut cx)
			}
		}
		'native' { repo.finish_native_operation(mut op, result, mut cx) }
		else {}
	}
}

fn (mut repo Repository) finish_native_operation(mut op RepositoryOperation, result RepositoryResult, mut cx GitContext) {
	state := repository_captured_state(op.state_key, &repo.state, mut cx) or { return }
	if op.kind in ['fetch', 'push'] && state.kind == .local {
		op.saved_result = result.clone()
		op.waits = [repo.native_operation_request(&op, 'git.branches', RepositoryRequest{}, mut cx)]
		op.phase = 'refresh_branch'
		repo.operations[op.id] = op.clone()
		return
	}
	if op.kind == 'stash_drop' && state.kind == .local {
		op.saved_result = result.clone()
		op.waits = [repo.native_operation_request(&op, 'git.stash_entries', RepositoryRequest{}, mut cx)]
		op.phase = 'refresh_stash'
		repo.operations[op.id] = op.clone()
		return
	}
	if op.kind == 'create_ref' {
		repo.emit_repository_event(RepositoryEvent{ kind: .tags_changed }, mut cx)
	}
	if op.kind == 'stage_or_unstage_entries' {
		op.phase = 'stage_finish'
		op.request.payload = json2.encode(op.stage_counts.clone(),
			escape_unicode: true
			time_as_unix:   true
		)
		op.waits = [repo.store_request('finish_whole_file_index', &op, mut cx)]
		repo.operations[op.id] = op.clone()
		return
	}
	if op.kind == 'spawn_set_index_text_job' && op.request.hunk_staging_operation_count != none {
		op.waits = [repo.store_request('set_index_written', &op, mut cx)]
		op.phase = 'index_written'
		repo.operations[op.id] = op.clone()
		return
	}
	if op.kind == 'load_blob_content' && state.kind == .local {
		decoded := request_git_text(result.bytes.clone(), mut cx) or {
			repo.finish_repository_operation(op.id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		if text := decoded.value {
			repo.finish_repository_operation(op.id, RepositoryResult{ text: text.clone() }, none, false, mut cx)
		} else {
			op.phase = 'decode_blob'
			op.waits = [decoded.request_id]
			repo.operations[op.id] = op.clone()
		}
		return
	}
	if op.kind == 'load_commit_diff' && state.kind == .local {
		native := json2.decode[NativeCommitDiff](result.payload) or {
			repo.finish_repository_operation(op.id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		decoded := decode_commit_diff(native, mut cx) or {
			repo.finish_repository_operation(op.id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		if diff := decoded.value {
			repo.finish_repository_operation(op.id, RepositoryResult{ commit_diff: diff.clone() }, none, false, mut cx)
		} else {
			op.phase = 'commit_diff_decode'
			op.waits = [decoded.request_id]
			repo.operations[op.id] = op.clone()
		}
		return
	}
	if op.kind == 'load_commit_diff' && state.kind == .remote {
		mut diff := result.commit_diff or { CommitDiff{} }
		for mut file in diff.files {
			file.path = repo_path_from_proto(file.path) or {
				repo.finish_repository_operation(op.id, RepositoryResult{}, err.msg(), false, mut cx)
				return
			}
		}
		repo.finish_repository_operation(op.id, RepositoryResult{ commit_diff: diff }, none, false, mut cx)
		return
	}
	if op.kind == 'blame_buffer_at_revision' && state.kind == .remote {
		op.saved_result = result.clone()
		op.phase = 'check_blame_binary'
		op.waits = [repo.native_operation_request(&op, 'file_content.is_binary_content', RepositoryRequest{ text: result.text }, mut cx)]
		repo.operations[op.id] = op.clone()
		return
	}
	if op.kind == 'open_commit_buffer' && state.kind == .remote {
		if result.id == 0 {
			repo.finish_repository_operation(op.id, RepositoryResult{}, 'invalid buffer id', false, mut cx)
			return
		}
		op.waits = [repo.native_operation_request(&op, 'buffer_store.wait_for_remote_buffer', RepositoryRequest{ buffer_id: result.id }, mut cx)]
		op.phase = 'wait_remote_buffer'
		repo.operations[op.id] = op.clone()
		return
	}
	if op.kind == 'remove_worktree' && state.kind == .local {
		setting := (&repo).worktree_directory_setting or { '../worktrees' }
		base := worktrees_directory_for_repo(op.request.data['repository_anchor_path'] or { repo.snapshot_data.linked_worktree_anchor_path() }, setting, repo.snapshot_data.path_style) or {
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			repo.finish_repository_operation(op.id, result, none, false, mut cx)
			return
		}
		query := remove_empty_managed_worktree_ancestors(op.request.path.clone(), base, mut cx.paths)
		if query.ready {
			repo.finish_repository_operation(op.id, result, none, false, mut cx)
		} else {
			op.waits = [query.request_id]
			op.phase = 'remove_ancestors'
			repo.operations[op.id] = op.clone()
		}
		return
	}
	repo.finish_repository_operation(op.id, result, none, false, mut cx)
}

pub struct IgnoreFileOperation implements IClone {
pub mut:
	fs_id      u64
	id         u64
	path       string
	pattern    string
	phase      string
	request_id u64
	complete   bool
}

pub fn append_pattern_to_ignore_file(path string, pattern string, mut cx GitContext) IgnoreFileOperation {
	return append_pattern_to_ignore_file_for_fs(0, path, pattern, mut cx)
}

pub fn append_pattern_to_ignore_file_for_fs(fs_id u64, path string, pattern string, mut cx GitContext) IgnoreFileOperation {
	id := cx.allocate_id()
	request := cx.request(HostRequest{ kind: 'fs.load', fs_id: fs_id, paths: [path.clone()] })
	return IgnoreFileOperation{ fs_id: fs_id, id: id, path: path, pattern: pattern, phase: 'load', request_id: request }
}

pub fn (mut operation IgnoreFileOperation) advance(mut cx GitContext) !Pending[bool] {
	if operation.complete { return Pending[bool]{ request_id: operation.id, value: true } }
	reply := cx.take_reply(operation.request_id) or { return Pending[bool]{ request_id: operation.id } }
	if operation.phase == 'save' {
		repo_reply_result(reply)!
		operation.complete = true
		return Pending[bool]{ request_id: operation.id, value: true }
	}
	mut existing := ''
	if failure := reply.failure {
		if reply.failure_kind != 'not_found' {
			return error('loading ${operation.path}: ${failure}')
		}
	} else {
		existing = (repo_reply_result(reply)!).text or { '' }
	}
	for line in existing.split_into_lines() {
		if line.trim_space() == operation.pattern {
			operation.complete = true
			return Pending[bool]{ request_id: operation.id, value: true }
		}
	}
	text := if existing == '' {
		operation.pattern + '\n'
	} else if existing.ends_with('\n') {
		existing + operation.pattern + '\n'
	} else {
		existing + '\n' + operation.pattern + '\n'
	}
	operation.request_id = cx.request(HostRequest{
		kind:    'fs.save'
		fs_id:   operation.fs_id
		paths:   [operation.path.clone()]
		payload: json2.encode(RepositoryRequest{
			text: text
			data: {
				'line_ending': 'unix'
			}
		},
			escape_unicode: true
			time_as_unix:   true
		)
	})
	operation.phase = 'save'
	return Pending[bool]{ request_id: operation.id }
}

fn repository_operation_failure(op &RepositoryOperation, failure string, state &RepositoryState) string {
	if op.phase == 'remove_directory' {
		return "failed to delete worktree directory '${op.request.path}': " + failure
	}
	if state.kind != .remote || op.phase != 'native' { return failure.clone() }
	prefix := match op.kind {
		'stage_or_unstage_entries' {
			if op.request.staged { 'sending stage request' } else { 'sending unstage request' }
		}
		'stash_pop', 'stash_drop' { 'sending stash pop request' }
		'stash_apply' { 'sending stash apply request' }
		'add_path_to_gitignore' { 'sending add path to .gitignore request' }
		'add_path_to_git_info_exclude' { 'sending add path to .git/info/exclude request' }
		'open_commit_buffer' { 'requesting to open commit buffer' }
		else { '' }
	}
	return if prefix == '' { failure.clone() } else { prefix + ': ' + failure }
}
