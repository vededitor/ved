// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import strconv
import encoding.utf8

fn (repo &FakeGitRepository) execute_state(request &Request) !Reply {
	repo.host().git_state_access(&repo.paths.dot_git_path, request.write)!
	mut guard := repo.fs.states.lock()
	defer { guard.drop() }
	mut registry := unsafe { guard.get() }
	if repo.paths.dot_git_path !in registry.states {
		return error('no git state at ${repo.paths.dot_git_path}')
	}
	mut state := unsafe { &registry.states[repo.paths.dot_git_path] }
	defer { if request.write { repo.host().git_state_changed(&repo.paths.dot_git_path) } }
	return execute_request(mut state, request)
}

fn execute_request(mut state FakeGitRepositoryState, request &Request) !Reply {
	match request.kind {
		.edit_ref {
			edit := &request.ref_edit
			match edit.kind {
				.create {
					if edit.ref_name in state.refs {
						return error('reference ${edit.ref_name} already exists')
					}
					state.refs[edit.ref_name] = edit.commit.clone()
				}
				.update { state.refs[edit.ref_name] = edit.commit.clone() }
				.delete { state.refs.delete(edit.ref_name) }
			}
		}
		.load_commit_template { return Reply{ commit_template: state.commit_template.clone() } }
		.load_blob_content {
			oid := request.oid.str()
			return Reply{
				bytes: if oid in state.oids {
					some_bytes(state.oids[oid].clone())
				} else {
					Bytes{}
				}
			}
		}
		.set_index_text {
			if state.simulated_index_write_error_message.present {
				return error(state.simulated_index_write_error_message.value.clone())
			}
			if request.content.present {
				state.index_contents[request.name] = request.content.value.clone()
			} else {
				state.index_contents.delete(request.name)
			}
		}
		.remote_urls { return Reply{ strings: state.remotes.clone() } }
		.diff_tree { return tree_diff(state, request) }
		.revparse_batch {
			mut values := []Text{}
			for revision in request.paths {
				values << if revision in state.refs {
					some_text(state.refs[revision].clone())
				} else {
					Text{}
				}
			}
			return Reply{ texts: values }
		}
		.load_revisions { return load_revision_values(mut state, &request.paths)! }
		.show {
			mut sha := request.name.clone()
			if request.name in state.refs {
				sha = state.refs[request.name].clone()
			} else {
				_ := parse_oid(&request.name) or {
					drop_owned(err)
					return error('unable to resolve revision: ${request.name}')
				}
			}
			return Reply{ commit_details: CommitDetails{ sha: sha, message: 'initial commit' } }
		}
		.reset { return reset_state(mut state, &request.name, request.reset_mode)! }
		.checkout_files { return prepare_checkout(mut state, request)! }
		.status { return calculate_status(state, request) }
		.stash_entries { return Reply{ stash: state.stash_entries.clone() } }
		.branches { return branch_snapshot(state) }
		.change_branch { state.current_branch_name = some_text(request.name.clone()) }
		.create_branch {
			if slash := request.name.index('/') {
				remote := request.name[..slash]
				if remote !in state.remotes { state.remotes[remote] = '' }
			}
			state.branches[request.name] = true
		}
		.rename_branch {
			if request.name !in state.branches { return error('no such branch: ${request.name}') }
			state.branches.delete(request.name)
			state.branches[request.text] = true
			if state.current_branch_name.present && state.current_branch_name.value == request.name {
				state.current_branch_name = some_text(request.text.clone())
			}
		}
		.delete_branch {
			if !request.force && request.name in state.branches_requiring_force_delete {
				return error("error: The branch '${request.name}' is not fully merged.\nIf you are sure you want to delete it, run 'git branch -D ${request.name}'.")
			}
			if request.name !in state.branches { return error('no such branch: ${request.name}') }
			state.branches.delete(request.name)
			state.branches_requiring_force_delete.delete(request.name)
		}
		.blame {
			if request.name !in state.blames {
				return error('failed to get blame for ${debug_string(&request.name)}')
			}
			return Reply{ blame: state.blames[request.name].clone() }
		}
		.blame_at_revision {
			key := blame_revision_key(&request.name, request.oid)
			if key !in state.blames_at_revision {
				return error('failed to get blame for ${debug_string(&request.name)} at ${request.oid.str()}')
			}
			return Reply{ blame: state.blames_at_revision[key].clone() }
		}
		.stage_paths {
			for path in request.paths {
				if path in request.working {
					state.index_contents[path] = request.working[path].content.clone()
				} else {
					state.index_contents.delete(path)
				}
			}
		}
		.unstage_paths {
			for path in request.paths {
				if path in state.head_contents {
					state.index_contents[path] = state.head_contents[path].clone()
				} else {
					state.index_contents.delete(path)
				}
			}
		}
		.commit {
			if !request.commit_options.allow_empty && !request.commit_options.amend && equal_contents(&state.index_contents, &state.head_contents) {
				return error('nothing to commit (use allow_empty to create an empty commit)')
			}
			state.commit_history << FakeCommitSnapshot{ head_contents: state.head_contents.clone(), index_contents: state.index_contents.clone(), sha: state.refs['HEAD'].clone() }
			state.head_contents = state.index_contents.clone()
			state.refs['HEAD'] = 'fake-commit-${state.commit_history.len}'
		}
		.fetch {
			mut guard := state.fetches.lock()
			mut log := unsafe { guard.get() }
			log.entries << request.fetch_options.clone()
			guard.drop()
		}
		.get_all_remotes {
			mut remotes := []Remote{}
			for name, _ in state.remotes { remotes << Remote{ name: name.clone() } }
			return Reply{ remotes: remotes }
		}
		.diff_stat { return diff_stat_snapshot(state, request) }
		.default_branch {
			if !state.default_branch_ref.present { return Reply{} }
			branch := &state.default_branch_ref.value
			mut name := branch.clone()
			if branch.starts_with('refs/remotes/') {
				name = (*branch)[13..]
				if !request.flag {
					if slash := name.index('/') { name = name[slash + 1..] }
				}
			} else if branch.starts_with('refs/heads/') {
				name = (*branch)[11..]
			}
			return Reply{ text: some_text(name) }
		}
		.create_remote { state.remotes[request.name] = request.text.clone() }
		.remove_remote {
			mut removed := []string{}
			for branch, _ in state.branches {
				if slash := branch.index('/') {
					if branch[..slash] == request.name { removed << branch.clone() }
				}
			}
			for branch in removed { state.branches.delete(branch) }
			state.remotes.delete(request.name)
		}
		.initial_graph_data {
			if state.simulated_graph_error.present {
				return error(state.simulated_graph_error.value.clone())
			}
			return Reply{ graph: state.graph_commits.clone() }
		}
		.search_commits { return search_snapshot(state, &request.search) }
		else { return error('operation ${request.kind} is not a git-state request') }
	}
	return Reply{}
}

fn equal_contents(left &map[string][]u8, right &map[string][]u8) bool {
	if left.len != right.len { return false }
	for path, bytes in *left { if path !in right || bytes != right[path] { return false } }
	return true
}

fn debug_string(value &string) string {
	mut bytes := []u8{cap: value.len + 2}
	bytes << `"`
	for c in value.bytes() {
		match c {
			`\n` { bytes << '\\n'.bytes() }
			`\r` { bytes << '\\r'.bytes() }
			`\t` { bytes << '\\t'.bytes() }
			`"` { bytes << '\\"'.bytes() }
			`\\` { bytes << '\\\\'.bytes() }
			else { bytes << c }
		}
	}
	bytes << `"`
	return bytes.bytestr()
}

fn load_revision_values(mut state FakeGitRepositoryState, revisions &[]string) !Reply {
	state.load_revisions_calls << revisions.clone()
	for revision in *revisions {
		if revision.contains('\n') {
			return error('revision spec ${debug_string(&revision)} contains a newline')
		}
	}
	for revision in *revisions {
		if revision in state.simulated_unreadable_revisions {
			return error('simulated failure to read ${revision}')
		}
	}
	mut values := []Bytes{}
	for revision in *revisions {
		colon := revision.index(':') or {
			values << Bytes{}
			continue
		}
		prefix := revision[..colon]
		raw_path := revision[colon + 1..]
		path := parse_repo_path(&raw_path) or {
			drop_owned(err)
			values << Bytes{}
			continue
		}
		mut value := Bytes{}
		if prefix == '' {
			if path in state.index_contents {
				value = some_bytes(state.index_contents[path].clone())
			}
		} else if prefix == 'HEAD' || ('HEAD' in state.refs && state.refs['HEAD'] == prefix) {
			if path in state.head_contents { value = some_bytes(state.head_contents[path].clone()) }
		} else {
			for snapshot in state.commit_history {
				if snapshot.sha == prefix {
					if path in snapshot.head_contents {
						value = some_bytes(snapshot.head_contents[path].clone())
					}
					break
				}
			}
		}
		values << value
	}
	return Reply{ byte_values: values }
}

fn reset_state(mut state FakeGitRepositoryState, commit &string, mode ResetMode) !Reply {
	mut pop_count := 0
	if *commit == 'HEAD~' || *commit == 'HEAD^' {
		pop_count = 1
	} else if commit.starts_with('HEAD~') {
		suffix := (*commit)[5..]
		parsed := strconv.parse_uint(suffix, 10, 64) or {
			drop_owned(err)
			return error('Invalid HEAD~ offset: ${*commit}')
		}
		if parsed > u64(2147483647) {
			return error('Cannot reset ${parsed} commit(s): only ${state.commit_history.len} in history')
		}
		pop_count = int(parsed)
	} else {
		mut index := -1
		for i, snapshot in state.commit_history { if snapshot.sha == *commit { index = i } }
		if index < 0 { return error('Unknown commit ref: ${*commit}') }
		pop_count = state.commit_history.len - index
	}
	if pop_count == 0 || pop_count > state.commit_history.len {
		return error('Cannot reset ${pop_count} commit(s): only ${state.commit_history.len} in history')
	}
	target := state.commit_history.len - pop_count
	snapshot := state.commit_history[target].clone()
	for state.commit_history.len > target {
		removed := state.commit_history.pop()
		drop_owned(removed)
	}
	state.head_contents = snapshot.head_contents.clone()
	if mode == .mixed { state.index_contents = state.head_contents.clone() }
	state.refs['HEAD'] = snapshot.sha.clone()
	return Reply{}
}

fn prepare_checkout(mut state FakeGitRepositoryState, request &Request) !Reply {
	if request.optional_text.present && request.optional_text.value != 'HEAD'
		&& (!('HEAD' in state.refs) || state.refs['HEAD'] != request.optional_text.value) {
		return error('fake git repository can only check out files from HEAD, got ${request.optional_text.value}')
	}
	mut bytes := []Bytes{}
	for path in request.paths {
		if request.optional_text.present {
			if path !in state.head_contents {
				return error("pathspec '${path}' did not match any file(s) known to git")
			}
			bytes << some_bytes(state.head_contents[path].clone())
		} else {
			if path !in state.index_contents {
				return error("pathspec '${path}' did not match any file(s) known to git")
			}
			bytes << some_bytes(state.index_contents[path].clone())
		}
	}
	if request.optional_text.present {
		for i, path in request.paths { state.index_contents[path] = bytes[i].value.clone() }
	}
	return Reply{ byte_values: bytes }
}

fn branch_snapshot(state &FakeGitRepositoryState) Reply {
	mut branches := []Branch{}
	for name, _ in state.branches {
		ref_name := if name.starts_with('refs/') {
			name.clone()
		} else if name.contains('/') {
			'refs/remotes/${name}'
		} else {
			'refs/heads/${name}'
		}
		mut upstream := []Upstream{}
		if name in state.branch_upstreams { upstream << state.branch_upstreams[name].clone() }
		branches << Branch{ is_head: state.current_branch_name.present && state.current_branch_name.value == name, ref_name: ref_name, upstream: upstream }
	}
	branches.sort(a.ref_name < b.ref_name)
	remote_default := if state.default_branch_ref.present && state.default_branch_ref.value.starts_with('refs/remotes/') {
		some_text(state.default_branch_ref.value[13..])
	} else {
		Text{}
	}
	return Reply{ branches: BranchesScanResult{ branches: branches, remote_default_branch: remote_default } }
}

fn search_snapshot(state &FakeGitRepositoryState, search &SearchCommitArgs) Reply {
	query := search.query.trim(rust_whitespace)
	mut hash_query := query.len >= 7 && query.len <= 64
	for c in query.bytes() {
		_ := hex_value(c) or {
			drop_owned(err)
			hash_query = false
			break
		}
	}
	needle := if search.case_sensitive { search.query.clone() } else { utf8.to_lower(search.query) }
	mut values := []Oid{}
	for sha, _ in state.commit_data {
		entry := unsafe { &state.commit_data[sha] }
		if !entry.success { continue }
		matches := if hash_query {
			sha.to_lower().starts_with(query.to_lower())
		} else if search.case_sensitive {
			entry.data.message.contains(needle)
		} else {
			utf8.to_lower(entry.data.message).contains(needle)
		}
		if matches {
			oid := parse_oid(&sha) or {
				drop_owned(err)
				continue
			}
			values << oid
		}
	}
	return Reply{ matching_shas: values }
}
