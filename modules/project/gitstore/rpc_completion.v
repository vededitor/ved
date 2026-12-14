// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn (store &GitStore) rpc_operation(id u64) ?RpcOperation {
	if op := store.rpc_operations[id] { return op.clone() }
	return none
}

pub fn (mut store GitStore) finish_rpc(id u64, mut cx GitContext) !Pending[RpcResponse] {
	mut op := store.rpc_operation(id) or { return error('unknown RPC operation') }
	if !op.complete {
		store.advance_rpc(mut op, mut cx) or {
			if op.kind == 'git_clone' {
				return store.complete_rpc(mut op, json2.encode(RpcSuccessResponse{}))
			}
			op.failure = err.msg()
			op.complete = true
			store.rpc_operations[id] = op.clone()
			return err
		}
	}
	op = store.rpc_operation(id) or { return error('RPC operation was released') }
	if failure := (&op).failure { return error(failure) }
	return Pending[RpcResponse]{ request_id: id, value: op.result }
}

fn (mut store GitStore) poll_rpc_repository(mut op RpcOperation, mut cx GitContext) !Pending[RepositoryResult] {
	if ready := (&op).native_ready {
		op.native_ready = none
		return Pending[RepositoryResult]{ request_id: op.child_id, value: ready.clone() }
	}
	mut repo := store.repository_for_request(op.envelope.payload.repository_id)!
	pending := repo.finish_operation(op.child_id, mut cx) or {
		store.repositories[repo.snapshot_data.id] = repo.clone()
		return err
	}
	store.repositories[repo.snapshot_data.id] = repo.clone()
	return pending
}

fn (mut store GitStore) advance_rpc(mut op RpcOperation, mut cx GitContext) ! {
	p := op.envelope.payload.clone()
	match op.phase {
		'wait_version' {
			reply := cx.take_reply(op.request_id) or { return }
			if reply.cancelled { return error('buffer version wait cancelled') }
			if failure := reply.failure { return error(failure) }
			pending := store.blame_buffer(p.buffer_id, p.version, mut cx)!
			op.child_id = pending.request_id
			op.phase = 'core'
			store.rpc_operations[op.id] = op.clone()
		}
		'core' {
			pending := store.finish_core_operation(op.child_id, mut cx)!
			result := pending.value or { return }
			response := match op.kind {
				'git_clone' { json2.encode(RpcSuccessResponse{ success: true }) }
				'get_file_permalink', 'get_permalink_to_line' {
					json2.encode(RpcPermalinkResponse{ permalink: result.text.clone() })
				}
				'blame_buffer' { json2.encode(serialize_blame_buffer_response(result.blame)) }
				else { '{}' }
			}
			store.complete_rpc(mut op, response)
		}
		'diff' {
			opened := if ready := (&op).opened {
				ready
			} else {
				pending := store.finish_open_diff(op.child_id, mut cx)!
				pending.value or { return }
			}
			peer := op.envelope.original_sender_id or { op.envelope.sender_id }
			mut shared := if previous := (&store).shared_diffs[peer] {
				previous.clone()
			} else {
				map[u64]SharedDiffs{}
			}
			mut held := shared[p.buffer_id]
			if op.kind == 'open_unstaged_diff' {
				held.unstaged = opened.diff_id
			} else {
				held.uncommitted = opened.diff_id
			}
			shared[p.buffer_id] = held
			store.shared_diffs[peer] = shared
			if op.kind == 'open_unstaged_diff' {
				diff := cx.diff.native_diff(opened.diff_id) or { return error('diff was released') }
				store.complete_rpc(mut op, json2.encode(RpcUnstagedResponse{ staged_text: diff.base_text }))
			} else {
				state := store.buffer_git_state(p.buffer_id) or { return error('missing diff state') }
				matching := state.index_matches_head()
				store.complete_rpc(mut op, json2.encode(RpcUncommittedResponse{
					mode:           if matching {
						0
					} else {
						1
					}
					committed_text: state.head_text
					staged_text:    if matching {
						none
					} else {
						state.index_text
					}
				}))
			}
		}
		'commit_data' {
			for request in op.waits { if cx.reply(request) == none { return } }
			for request in op.waits {
				// A Rust Shared receiver may appear more than once in join_all.
				// Read its immutable result without consuming another subscriber.
				reply := cx.reply(request) or { continue }
				if reply.cancelled || reply.failure != none { continue }
				data := json2.decode[CommitData](reply.payload) or { continue }
				op.commits << commit_data_to_proto(&data)
			}
			store.complete_rpc(mut op, json2.encode(RpcCommitDataResponse{ commits: op.commits.clone() }))
		}
		'askpass' {
			mut repo := store.repository_for_request(p.repository_id)!
			pending := finish_remote_password(op.request_id, p.askpass_id, mut repo, mut cx) or {
				store.repositories[p.repository_id] = repo.clone()
				return err
			}
			store.repositories[p.repository_id] = repo.clone()
			password := pending.value or { return }
			// TODO(security): source RPC sends plaintext. The native crypto
			// adapter decrypts the encrypted handle only for this response.
			op.request_id = cx.request(HostRequest{ kind: 'askpass.decrypt', repository_id: p.repository_id, payload: password.id.str() })
			op.phase = 'askpass_decrypt'
			store.rpc_operations[op.id] = op.clone()
		}
		'askpass_decrypt' {
			reply := cx.take_reply(op.request_id) or { return }
			if reply.cancelled { return error('askpass cancelled') }
			if failure := reply.failure { return error(failure) }
			response := json2.decode[RpcPasswordResponse](reply.payload)!
			store.complete_rpc(mut op, json2.encode(response))
		}
		'repository', 'remotes_urls' {
			pending := store.poll_rpc_repository(mut op, mut cx)!
			result := pending.value or { return }
			if op.kind == 'get_remotes' && op.phase == 'repository' {
				op.saved = result.clone()
				op.phase = 'remotes_urls'
				store.queue_rpc_repository(mut op, 'remote_urls', RepositoryRequest{}, mut cx)!
				return
			}
			response := store.rpc_repository_response(&op, result, mut cx)!
			store.complete_rpc(mut op, response)
		}
		else { return error('unknown RPC continuation ' + op.phase) }
	}
}

fn (mut store GitStore) rpc_repository_response(op &RpcOperation, result RepositoryResult, mut cx GitContext) !string {
	match op.kind {
		'fetch', 'push', 'pull' { return json2.encode(result.remote_output) }
		'get_remotes' {
			mut remotes := []RpcRemote{}
			for remote in op.saved.remotes {
				url := if value := result.remote_urls[remote.name] {
					?string(value.clone())
				} else {
					?string(none)
				}
				remotes << RpcRemote{ name: remote.name.clone(), url: url }
			}
			return json2.encode(RpcRemotesResponse{ remotes: remotes })
		}
		'get_worktrees' {
			return json2.encode(RpcWorktreesResponse{ worktrees: result.worktrees.map(worktree_to_proto(&it)) })
		}
		'worktree_created_at' {
			created := if result.payload == '' || result.payload == 'null' {
				?RpcTimestamp(none)
			} else {
				?RpcTimestamp(json2.decode[RpcTimestamp](result.payload)!)
			}
			return json2.encode(RpcCreatedAtResponse{ created_at: created })
		}
		'get_head_sha' { return json2.encode(RpcHeadResponse{ sha: result.text }) }
		'get_branches' {
			scan := result.branch_scan or { return error('missing branches scan result') }
			return json2.encode(RpcBranchesResponse{ branches: scan.branches.map(branch_to_proto(&it)), error: scan.error })
		}
		'get_default_branch' {
			return json2.encode(RpcDefaultBranchResponse{ branch: result.text })
		}
		'show' {
			data := result.commit_details or { return error('missing commit details') }
			return json2.encode(commit_details_to_proto(&data))
		}
		'create_archive_checkpoint' {
			return json2.encode(json2.decode[RpcCheckpoint](result.payload)!)
		}
		'load_commit_diff' {
			diff := result.commit_diff or { return error('missing commit diff') }
			mut files := []RpcCommitDiffFile{}
			for file in diff.files {
				files << RpcCommitDiffFile{ path: file.path.clone(), old_text: file.old_text, new_text: file.new_text, is_binary: file.is_binary }
			}
			return json2.encode(RpcCommitDiffResponse{ files: files, is_shallow_boundary: diff.is_shallow_boundary })
		}
		'open_commit_message_buffer' {
			peer := op.envelope.original_sender_id or { op.envelope.sender_id }
			id := cx.request(HostRequest{ kind: 'buffer_store.create_buffer_for_peer', buffer_id: result.id, peer_id: peer })
			// The source detaches the sharing future and returns the buffer ID.
			store.core_operations[id] = CoreOperation{ id: id, kind: 'forward', request_id: id, detached: true }
			return json2.encode(RpcBufferResponse{ buffer_id: result.id })
		}
		'check_for_pushed_commits' {
			return json2.encode(RpcPushedResponse{ pushed_to: result.paths.clone() })
		}
		'git_diff' {
			mut diff := result.text or { return error('missing diff text') }
			if diff.len > 1_000_000 {
				characters := diff.runes()
				limit := if characters.len < 1_000_000 { characters.len } else { 1_000_000 }
				diff = characters[..limit].string()
			}
			return json2.encode(RpcDiffResponse{ diff: diff })
		}
		'tree_diff' {
			diff := json2.decode[NativeTreeDiff](result.payload)!
			mut entries := []RpcTreeDiffEntry{}
			for entry in diff.entries {
				entries << RpcTreeDiffEntry{
					path:   entry.path.clone()
					status: match entry.status {
						.added { 0 }
						.modified { 1 }
						.deleted { 2 }
					}
					oid:    if entry.status == .added { none } else { entry.old }
				}
			}
			return json2.encode(RpcTreeDiffResponse{ entries: entries })
		}
		'get_blob_content' {
			return json2.encode(RpcBlobResponse{ content: result.text or { return error('missing blob content') } })
		}
		'load_commit_template' { return json2.encode(RpcTemplateResponse{ template: result.text }) }
		'blame_buffer_at_revision' {
			blame := result.blame or { return error('missing blame') }
			return json2.encode(RpcBlameAtRevisionResponse{ content: result.text or { '' }, entries: blame.entries.map(serialize_blame_entry(it)), messages: serialize_commit_messages(blame.messages), tag_names: serialize_commit_tag_names(blame.tag_names) })
		}
		else { return '{}' }
	}
}
