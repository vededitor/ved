// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

// This is the source's protobuf field selection. Only transport encoding and
// decoding of the chosen message are native; Rust-local choices stay here.
pub fn repository_rpc_payload(method string, request &RepositoryRequest, repository_id u64, project_id u64) RpcPayload {
	mut wire := RpcPayload{
		project_id:              project_id
		repository_id:           repository_id
		buffer_id:               request.buffer_id
		path:                    request.path.clone()
		paths:                   request.paths.clone()
		revision:                request.revision.clone()
		askpass_id:              request.askpass_id or { 0 }
		message:                 request.message
		index:                   request.index
		text:                    request.text
		force:                   request.force
		rebase:                  request.rebase
		is_push:                 request.is_push
		is_dir:                  request.is_dir
		is_remote:               request.is_remote
		include_remote_name:     request.include_remote_name
		ignore_shallow_boundary: request.ignore_shallow_boundary
	}
	match method {
		'rpc.GitCheckoutFiles' { wire.commit = request.commit or { '' } }
		'rpc.GitReset' {
			wire.commit = request.revision.clone()
			wire.reset_mode = if request.reset_mode == .mixed { 1 } else { 0 }
		}
		'rpc.GitShow', 'rpc.LoadCommitDiff' { wire.commit = request.revision.clone() }
		'rpc.Stash' { wire.staged = if request.staged { ?bool(true) } else { ?bool(none) } }
		'rpc.RunGitHook' { wire.hook = 0 }
		'rpc.Commit' {
			wire.name = request.author_name
			wire.email = request.author_email
			wire.commit_options = request.commit_options
		}
		'rpc.Fetch' {
			wire.remote = if request.fetch_options == .remote {
				?string(request.remote.clone())
			} else {
				?string(none)
			}
			wire.unshallow = request.fetch_options == .unshallow
		}
		'rpc.Push' {
			wire.branch_name = request.branch.clone()
			wire.remote_branch_name = request.remote_branch.clone()
			wire.remote_name = request.remote.clone()
			wire.push_options = match request.push_options {
				.none { ?int(none) }
				.set_upstream { ?int(0) }
				.force { ?int(1) }
			}
		}
		'rpc.Pull' {
			wire.branch_name = request.optional_branch
			wire.remote_name = request.remote.clone()
		}
		'rpc.GitCreateRemote', 'rpc.GitRemoveRemote' {
			wire.remote_name = request.name.clone()
			wire.remote_url = request.url.clone()
		}
		'rpc.GetRemotes' { wire.branch_name = request.optional_branch }
		'rpc.GitCreateWorktree' {
			wire.name = if request.detach { '' } else { request.branch.clone() }
			wire.directory = request.path.clone()
			wire.optional_commit = if request.use_existing_branch {
				?string(none)
			} else {
				request.commit
			}
			wire.use_existing_branch = !request.detach && request.use_existing_branch
		}
		'rpc.GitWorktreeCreatedAt' { wire.worktree_path = request.path.clone() }
		'rpc.GitEditRef' {
			action := request.data['ref_action']
			wire.action = RpcRefAction{
				ref_name: request.name.clone()
				kind:     if action == 'create_to_commit' {
					.create_to_commit
				} else if action == 'update_to_commit' {
					.update_to_commit
				} else {
					.delete
				}
				sha:      if action == 'create_to_commit' {
					request.revision.clone()
				} else {
					request.commit or { '' }
				}
			}
		}
		'rpc.GitRestoreArchiveCheckpoint' {
			wire.staged_commit_sha = request.staged_sha.clone()
			wire.unstaged_commit_sha = request.unstaged_sha.clone()
		}
		'rpc.GitRenameWorktree' {
			wire.old_path = request.path.clone()
			wire.new_path = request.new_name.clone()
		}
		'rpc.GetTreeDiff' {
			wire.is_merge = request.diff_kind in ['merge_base', 'merge_base_with_worktree']
			wire.base = request.base.clone()
			wire.head = if request.diff_kind == 'merge_base_with_worktree' {
				'HEAD'
			} else {
				request.head.clone()
			}
			wire.includes_worktree = request.diff_kind == 'merge_base_with_worktree'
		}
		'rpc.GitDiff' {
			wire.diff_mode = match request.diff_kind {
				'head_to_worktree' { 1 }
				'merge_base' { 2 }
				else { 0 }
			}
			wire.merge_base_ref = if request.diff_kind == 'merge_base' {
				?string(request.base.clone())
			} else {
				?string(none)
			}
		}
		'rpc.GitCreateBranch' {
			wire.branch_name = request.branch.clone()
			wire.base_branch = request.commit
		}
		'rpc.GitChangeBranch', 'rpc.GitDeleteBranch' { wire.branch_name = request.branch.clone() }
		'rpc.GitRenameBranch' {
			wire.branch = request.branch.clone()
			wire.new_name = request.new_name.clone()
		}
		'rpc.GetBlobContent' { wire.oid = request.revision.clone() }
		'rpc.GetInitialGraphData' {
			wire.log_source = log_source_to_proto(&request.log_source)
			wire.log_order = log_order_to_proto(request.log_order)
		}
		'rpc.SearchCommits' {
			wire.log_source = log_source_to_proto(&request.log_source)
			wire.query = request.query.clone()
			wire.case_sensitive = request.case_sensitive
		}
		'rpc.GetCommitData' { wire.shas = request.paths.clone() }
		else {}
	}
	return wire
}

// Remote values use the same wire models emitted by GitStore's RPC handlers.
// In particular malformed tree paths/Oids are logged and filtered, while a
// malformed commit-diff path fails the entire operation, matching the source.
fn repository_remote_result(kind string, reply HostReply, mut cx GitContext) !RepositoryResult {
	if reply.cancelled { return error('operation canceled') }
	if failure := reply.failure { return error(failure) }
	payload := reply.payload.clone()
	match kind {
		'fetch', 'push', 'pull' {
			return RepositoryResult{ remote_output: json2.decode[RemoteCommandOutput](payload)! }
		}
		'show', 'show_commit', 'show_internal' {
			value := json2.decode[ProtoCommitDetails](payload)!
			return RepositoryResult{ commit_details: proto_to_commit_details(&value) }
		}
		'get_remotes', 'remote_urls' {
			response := json2.decode[RpcRemotesResponse](payload)!
			mut remotes := []Remote{}
			mut urls := map[string]string{}
			for remote in response.remotes {
				remotes << Remote{ name: remote.name.clone() }
				if url := remote.url { urls[remote.name] = url.clone() }
			}
			return RepositoryResult{ remotes: remotes, remote_urls: urls }
		}
		'branches' {
			response := json2.decode[RpcBranchesResponse](payload)!
			scan := BranchesScanResult{ branches: response.branches.map(proto_to_branch(&it)), error: response.error, remote_default_branch: none }
			return RepositoryResult{ branch_scan: scan.clone(), branches: scan.branches.clone() }
		}
		'worktrees' {
			response := json2.decode[RpcWorktreesResponse](payload)!
			return RepositoryResult{ worktrees: response.worktrees.map(proto_to_worktree(&it)) }
		}
		'worktree_created_at' {
			response := json2.decode[RpcCreatedAtResponse](payload)!
			return RepositoryResult{
				payload: if time := response.created_at {
					json2.encode(time, escape_unicode: true, time_as_unix: true)
				} else {
					''
				}
			}
		}
		'head_sha' {
			return RepositoryResult{ text: (json2.decode[RpcHeadResponse](payload)!).sha }
		}
		'default_branch' {
			return RepositoryResult{ text: (json2.decode[RpcDefaultBranchResponse](payload)!).branch }
		}
		'create_archive_checkpoint' {
			return RepositoryResult{
				payload: json2.encode(json2.decode[RpcCheckpoint](payload)!,
					escape_unicode: true
					time_as_unix:   true
				)
			}
		}
		'load_commit_diff' {
			response := json2.decode[RpcCommitDiffResponse](payload)!
			mut files := []CommitFile{}
			for file in response.files {
				files << CommitFile{ path: repo_path_from_proto(file.path)!, old_text: file.old_text, new_text: file.new_text, is_binary: file.is_binary }
			}
			return RepositoryResult{ commit_diff: CommitDiff{ files: files, is_shallow_boundary: response.is_shallow_boundary } }
		}
		'open_commit_buffer' {
			return RepositoryResult{ id: (json2.decode[RpcBufferResponse](payload)!).buffer_id }
		}
		'check_for_pushed_commits' {
			return RepositoryResult{ paths: (json2.decode[RpcPushedResponse](payload)!).pushed_to }
		}
		'diff' { return RepositoryResult{ text: (json2.decode[RpcDiffResponse](payload)!).diff } }
		'diff_tree' {
			response := json2.decode[RpcTreeDiffResponse](payload)!
			mut entries := []NativeTreeDiffEntry{}
			for entry in response.entries {
				status := match entry.status {
					1 { CommitFileStatus.modified }
					2 { CommitFileStatus.deleted }
					else { CommitFileStatus.added }
				}
				mut old := ?string(none)
				if status != .added {
					raw := entry.oid or {
						cx.emit(HostEffect{ kind: 'log.error', message: 'missing oid' })
						continue
					}
					old = oid_from_str(raw) or {
						cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
						continue
					}
				}
				path := repo_path_from_proto(entry.path) or {
					cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
					continue
				}
				entries << NativeTreeDiffEntry{ path: path, status: status, old: old }
			}
			return RepositoryResult{
				payload: json2.encode(NativeTreeDiff{ entries: entries },
					escape_unicode: true
					time_as_unix:   true
				)
			}
		}
		'load_blob_content' {
			return RepositoryResult{ text: (json2.decode[RpcBlobResponse](payload)!).content }
		}
		'load_commit_template_text' {
			return RepositoryResult{ text: (json2.decode[RpcTemplateResponse](payload)!).template }
		}
		'blame_buffer_at_revision' {
			response := json2.decode[RpcBlameAtRevisionResponse](payload)!
			return RepositoryResult{ text: response.content.clone(), blame: blame_from_proto(response.entries.clone(), response.messages.clone(), response.tag_names.clone()) }
		}
		else { return RepositoryResult{} }
	}
}
