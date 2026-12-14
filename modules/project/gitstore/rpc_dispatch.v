// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn (store &GitStore) repository_for_request(repository_id u64) !Repository {
	return store.repository(repository_id) or { return error('missing repository handle') }
}

fn rpc_buffer(buffer_id u64, cx &GitContext) !BufferSnapshot {
	if buffer_id == 0 { return error('invalid buffer id') }
	return cx.buffer(buffer_id) or { return error('missing buffer') }
}

fn rpc_repo_paths(paths []string) ![]string {
	mut result := []string{}
	for path in paths { result << repo_path_from_proto(path)! }
	return result
}

fn (mut store GitStore) complete_rpc(mut op RpcOperation, payload string) Pending[RpcResponse] {
	op.result = RpcResponse{ payload: payload }
	op.complete = true
	store.rpc_operations[op.id] = op.clone()
	return Pending[RpcResponse]{ request_id: op.id, value: RpcResponse{ payload: payload.clone() } }
}

fn (mut store GitStore) queue_rpc_repository(mut op RpcOperation, kind string, request RepositoryRequest, mut cx GitContext) ! {
	mut repo := store.repository_for_request(op.envelope.payload.repository_id)!
	pending := repo.dispatch_operation(kind, request, mut cx)!
	store.repositories[repo.snapshot_data.id] = repo.clone()
	op.child_id = pending.request_id
	op.native_ready = pending.value
	store.rpc_operations[op.id] = op.clone()
}

// Each handler below retains an owning envelope across suspension points. The
// selected source method still performs its job tracking, backend selection,
// buffer updates and error handling; this dispatcher only translates the RPC
// arguments and responses which lived in GitStore in the Rust source.
pub fn (mut store GitStore) handle_rpc(kind string, envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	p := envelope.payload.clone()
	id := cx.allocate_id()
	mut op := RpcOperation{ id: id, kind: kind, envelope: envelope.clone() }
	match kind {
		'update_repository' {
			mut update := p.update or { return error('missing repository update') }
			client := store.upstream_client() or { return error('no upstream client') }
			is_new := update.id !in store.repositories
			if is_new {
				snapshot := RepositorySnapshot.empty(update.id, update.abs_path.clone(), update.repository_dir_abs_path, none, update.common_dir_abs_path, cx.path_style)
				store.repositories[update.id] = Repository.remote(RepositoryOptions{ snapshot: snapshot, store_id: store.id, buffer_store_id: store.buffer_store_id, project_id: update.project_id, client_id: client, object_read_limit: max_concurrent_object_reads }, mut cx)
				store.subscriptions << cx.emit(HostEffect{ kind: 'subscribe.repository', repository_id: update.id })
				store.emit_store_event(GitStoreEvent{ kind: .repository_added }, mut cx)
			}
			mut repo := store.repository(update.id) or { return error('missing repository handle') }
			repo.apply_remote_update(update.clone(), mut cx)!
			store.repositories[update.id] = repo.clone()
			if is_new { store.refresh_diff_base_for_repo(update.id, mut cx) }
			if store.active_repo_id == none { store.set_active_repo_id(update.id, mut cx) }
			if downstream := store.downstream_client() {
				update.project_id = downstream.project_id
				store.send_forwarded_message('rpc.send_update_repository', downstream.client_id, downstream.project_id, update.id, json2.encode(update.clone()), mut cx)
			}
			return store.complete_rpc(mut op, '{}')
		}
		'remove_repository' {
			store.display_diffs.delete(p.repository_id)
			store.repositories.delete(p.repository_id)
			if downstream := store.downstream_client() {
				store.send_forwarded_message('rpc.send_remove_repository', downstream.client_id, downstream.project_id, p.repository_id, json2.encode(RemoveRepositoryMessage{ project_id: downstream.project_id, id: p.repository_id }), mut cx)
			}
			if store.active_repo_id == ?u64(p.repository_id) {
				store.select_fallback_active_repository(mut cx)
			}
			store.emit_store_event(GitStoreEvent{ kind: .repository_removed, repository_id: p.repository_id }, mut cx)
			return store.complete_rpc(mut op, '{}')
		}
		'update_diff_bases' {
			message := p.diff_bases or { return error('missing diff bases') }
			if message.buffer_id == 0 { return error('invalid buffer id') }
			if mut state := store.buffer_git_state(message.buffer_id) {
				if buffer := cx.buffer(message.buffer_id) {
					buffer_id := buffer.id
					state.handle_base_texts_updated(buffer, message, mut cx)
					store.diffs[buffer_id] = state.clone()
				}
			}
			return store.complete_rpc(mut op, '{}')
		}
		'git_init' {
			pending := store.git_init(p.abs_path, p.fallback_branch_name, mut cx)!
			op.child_id = pending.request_id
			op.phase = 'core'
		}
		'git_clone' {
			pending := store.git_clone(p.remote_repo, p.abs_path, mut cx) or { return store.complete_rpc(mut op, json2.encode(RpcSuccessResponse{})) }
			op.child_id = pending.request_id
			op.phase = 'core'
		}
		'open_unstaged_diff', 'open_uncommitted_diff' {
			rpc_buffer(p.buffer_id, cx)!
			pending := if kind == 'open_unstaged_diff' {
				store.open_unstaged_diff(p.buffer_id, mut cx)!
			} else {
				store.open_uncommitted_diff(p.buffer_id, mut cx)!
			}
			op.child_id = pending.request_id
			op.phase = 'diff'
			op.opened = pending.value
		}
		'blame_buffer' {
			rpc_buffer(p.buffer_id, cx)!
			op.request_id = cx.request(HostRequest{ kind: 'buffer.wait_for_version', buffer_id: p.buffer_id, payload: json2.encode(p.version) })
			op.phase = 'wait_version'
		}
		'get_permalink_to_line' {
			if p.buffer_id == 0 { return error('invalid buffer id') }
			selection := p.selection or { return error('no selection to get permalink for defined') }
			rpc_buffer(p.buffer_id, cx)!
			pending := store.get_permalink_to_line(p.buffer_id, LineRange{ start: u32(selection.start), end: u32(selection.end) }, mut cx)!
			op.child_id = pending.request_id
			op.phase = 'core'
		}
		'get_file_permalink' {
			mut path := p.project_path or { return error('GetFilePermalink requires a path') }
			path.path = repo_path_from_proto(path.path) or {
				cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
				return error('invalid file permalink path')
			}
			pending := store.get_file_permalink(path, mut cx)!
			op.child_id = pending.request_id
			op.phase = 'core'
		}
		'get_commit_data' {
			mut repo := store.repository_for_request(p.repository_id)!
			for sha in p.shas {
				oid := oid_from_str(sha) or { continue }
				state := repo.fetch_commit_data(oid, true, mut cx)
				if state.kind == .loaded {
					if data := state.value { op.commits << commit_data_to_proto(&data) }
				} else if request_id := state.request_id {
					op.waits << request_id
				} else {
					cx.emit(HostEffect{ kind: 'debug.error', message: 'This should never happen since we passed true into fetch commit data' })
				}
			}
			store.repositories[p.repository_id] = repo.clone()
			op.phase = 'commit_data'
		}
		'get_initial_graph_data', 'search_commits' {
			stream_id := store.begin_rpc_stream(kind, envelope, mut cx)!
			return store.complete_rpc(mut op, json2.encode(RpcStreamResponse{ stream_id: stream_id }))
		}
		'askpass' {
			mut repo := store.repository_for_request(p.repository_id)!
			pending := request_remote_password(mut repo, p.askpass_id, p.prompt, mut cx)!
			store.repositories[p.repository_id] = repo.clone()
			op.request_id = pending.request_id
			op.phase = 'askpass'
		}
		else {
			// These four source handlers use an Option repository lookup with a
			// different context string. Blob and blame validate first.
			mut args := RepositoryRequest{}
			if kind == 'get_blob_content' { args.revision = oid_from_str(p.oid)! }
			if kind == 'blame_buffer_at_revision' {
				args.path = repo_path_from_proto(p.path)!
				args.revision = oid_from_str(p.revision) or { return error('invalid revision ' + json2.encode(p.revision) + ': ' + err.msg()) }
			}
			if kind in ['tree_diff', 'get_blob_content', 'load_commit_template',
				'blame_buffer_at_revision'] {
				if p.repository_id !in store.repositories { return error('missing repository') }
			} else {
				store.repository_for_request(p.repository_id)!
			}
			mut method := kind.clone()
			match kind {
				'fetch', 'push', 'pull', 'commit' {
					args.askpass_id = make_remote_delegate(p.project_id, p.repository_id, p.askpass_id, store.id, mut cx)
					match kind {
						'fetch' {
							args.fetch_options = if p.unshallow {
								.unshallow
							} else if p.remote != none {
								.remote
							} else {
								.all
							}
							args.remote_options = p.remote
							args.remote = p.remote or { '' }
						}
						'push' {
							args.branch = p.branch_name or { '' }
							args.remote_branch = p.remote_branch_name.clone()
							args.remote = p.remote_name.clone()
							args.push_options = if option := p.push_options {
								if option == 1 { .force } else { .set_upstream }
							} else {
								.none
							}
						}
						'pull' {
							args.optional_branch = p.branch_name
							args.remote = p.remote_name.clone()
							args.rebase = p.rebase
						}
						'commit' {
							args.message = p.message
							args.commit_options = p.commit_options or { CommitOptions{} }
							if p.name != none && p.email != none {
								args.author_name = p.name
								args.author_email = p.email
							}
						}
						else {}
					}
				}
				'stage', 'unstage' {
					method = if kind == 'stage' { 'stage_entries' } else { 'unstage_entries' }
					args.paths = rpc_repo_paths(p.paths)!
				}
				'stash' {
					args.message = p.message
					if p.staged or { false } {
						method = 'stash_staged'
					} else {
						method = 'stash_entries'
						args.paths = rpc_repo_paths(p.paths)!
					}
				}
				'stash_pop', 'stash_apply', 'stash_drop' { args.index = p.index }
				'set_index_text' {
					method = 'spawn_set_index_text_job'
					args.path = repo_path_from_proto(p.path)!
					args.text = p.text
					repo := store.repository_for_request(p.repository_id)!
					if path := repo.repo_path_to_project_path(args.path, cx) {
						for _, buffer in cx.buffers {
							file := buffer.file_snapshot() or { continue }
							if file.worktree_id == path.worktree_id && file.path == path.path {
								args.encoding = buffer.encoding.clone()
								args.has_bom = buffer.has_bom
								break
							}
						}
					}
				}
				'run_hook' {
					if p.hook != 0 { return error('invalid hook') }
					args.name = 'pre-commit'
				}
				'get_remotes' {
					args.optional_branch = p.branch_name
					args.is_push = p.is_push
				}
				'get_worktrees' { method = 'worktrees' }
				'create_worktree' {
					args.path = p.directory.clone()
					args.branch = p.name or { '' }
					args.detach = args.branch == ''
					args.use_existing_branch = !args.detach && p.use_existing_branch
					args.commit = if args.use_existing_branch { none } else { p.optional_commit }
				}
				'remove_worktree' {
					args.path = p.path.clone()
					args.force = p.force
				}
				'rename_worktree' {
					args.path = p.old_path.clone()
					args.new_name = p.new_path.clone()
				}
				'worktree_created_at' { args.path = p.worktree_path.clone() }
				'get_head_sha' { method = 'head_sha' }
				'edit_ref' {
					action := p.action or { return error('GitEditRef missing action') }
					args.name = action.ref_name.clone()
					match action.kind {
						.create_to_commit {
							method = 'create_ref'
							args.revision = action.sha.clone()
						}
						.update_to_commit { args.commit = action.sha.clone() }
						.delete { args.commit = none }
					}
				}
				'repair_worktrees' {}
				'get_branches' { method = 'branches' }
				'get_default_branch' {
					method = 'default_branch'
					args.include_remote_name = p.include_remote_name
				}
				'create_branch' {
					args.branch = p.branch_name or { '' }
					args.commit = p.base_branch
				}
				'change_branch' { args.branch = p.branch_name or { '' } }
				'rename_branch' {
					args.branch = p.branch.clone()
					args.new_name = p.new_name.clone()
				}
				'create_remote' {
					args.name = p.remote_name.clone()
					args.url = p.remote_url.clone()
				}
				'delete_branch' {
					args.branch = p.branch_name or { '' }
					args.is_remote = p.is_remote
					args.force = p.force
				}
				'remove_remote' { args.name = p.remote_name.clone() }
				'show' {
					args.revision = p.commit.clone()
					if _ := oid_from_str(p.commit) { method = 'show_commit' }
				}
				'create_archive_checkpoint' {}
				'restore_archive_checkpoint' {
					args.staged_sha = p.staged_commit_sha.clone()
					args.unstaged_sha = p.unstaged_commit_sha.clone()
				}
				'load_commit_diff' {
					args.revision = p.commit.clone()
					args.ignore_shallow_boundary = p.ignore_shallow_boundary
				}
				'reset' {
					args.revision = p.commit.clone()
					args.reset_mode = if p.reset_mode == 1 { .mixed } else { .soft }
				}
				'checkout_files' {
					args.paths = rpc_repo_paths(p.paths)!
					args.commit = if p.commit == '' { none } else { p.commit.clone() }
				}
				'add_path_to_gitignore', 'add_path_to_git_info_exclude' {
					args.path = repo_path_from_proto(p.path)!
					args.is_dir = p.is_dir
				}
				'open_commit_message_buffer' { method = 'open_commit_buffer' }
				'check_for_pushed_commits' {}
				'git_diff' {
					method = 'diff'
					args.diff_kind = if p.diff_mode == 1 {
						'head_to_worktree'
					} else if p.diff_mode == 2 {
						'merge_base'
					} else {
						'head_to_index'
					}
					if p.diff_mode == 2 {
						args.base = p.merge_base_ref or { return error('merge_base_ref is required for MergeBase diff type') }
					}
				}
				'tree_diff' {
					method = 'diff_tree'
					args.base = p.base.clone()
					args.head = p.head.clone()
					args.diff_kind = if p.includes_worktree {
						'merge_base_with_worktree'
					} else if p.is_merge {
						'merge_base'
					} else {
						'since'
					}
					args.includes_worktree = p.includes_worktree
				}
				'get_blob_content' { method = 'load_blob_content' }
				'load_commit_template' { method = 'load_commit_template_text' }
				'blame_buffer_at_revision' {}
				else { return error('unknown GitStore RPC handler ' + kind) }
			}
			op.phase = 'repository'
			store.queue_rpc_repository(mut op, method, args, mut cx)!
		}
	}
	store.rpc_operations[id] = op.clone()
	return store.finish_rpc(id, mut cx)
}
