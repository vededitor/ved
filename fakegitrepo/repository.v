// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync.arc

pub fn (repo &FakeGitRepository) load_commit_template() Task {
	return repo.with_state_async(false, Request{ kind: .load_commit_template })
}

pub fn (repo &FakeGitRepository) load_blob_content(oid Oid) Task {
	return repo.with_state_async(false, Request{ kind: .load_blob_content, oid: oid })
}

pub fn (repo &FakeGitRepository) set_index_text(path string, content Bytes, _env map[string]string, _is_executable bool) Task {
	return repo.with_state_async(true, Request{ kind: .set_index_text, name: path, content: content })
}

pub fn (repo &FakeGitRepository) remote_urls() Task {
	return repo.with_state_async(false, Request{ kind: .remote_urls })
}

pub fn (repo &FakeGitRepository) revparse_batch(revisions []string) Task {
	return repo.with_state_async(false, Request{ kind: .revparse_batch, paths: revisions })
}

pub fn (repo &FakeGitRepository) load_revisions(revisions []string) Task {
	return repo.with_state_async(false, Request{ kind: .load_revisions, paths: revisions })
}

pub fn (repo &FakeGitRepository) show(commit string) Task {
	return repo.with_state_async(false, Request{ kind: .show, name: commit })
}

pub fn (repo &FakeGitRepository) reset(commit string, mode ResetMode, _env map[string]string) Task {
	return repo.with_state_async(true, Request{ kind: .reset, name: commit, reset_mode: mode })
}

pub fn (repo &FakeGitRepository) checkout_files(commit Text, paths []string, _env map[string]string) Task {
	return repo.with_state_async(true, Request{ kind: .checkout_files, optional_text: commit, paths: paths })
}

pub fn (repo &FakeGitRepository) stash_entries() Task {
	return repo.with_state_async(false, Request{ kind: .stash_entries })
}

pub fn (repo &FakeGitRepository) branches() Task {
	return repo.with_state_async(false, Request{ kind: .branches })
}

pub fn (repo &FakeGitRepository) change_branch(name string) Task {
	return repo.with_state_async(true, Request{ kind: .change_branch, name: name })
}

pub fn (repo &FakeGitRepository) create_branch(name string, _base_branch Text) Task {
	return repo.with_state_async(true, Request{ kind: .create_branch, name: name })
}

pub fn (repo &FakeGitRepository) rename_branch(branch string, new_name string) Task {
	return repo.with_state_async(true, Request{ kind: .rename_branch, name: branch, text: new_name })
}

pub fn (repo &FakeGitRepository) delete_branch(_is_remote bool, name string, force bool) Task {
	return repo.with_state_async(true, Request{ kind: .delete_branch, name: name, force: force })
}

pub fn (repo &FakeGitRepository) blame(path string, _content string, _line_ending string) Task {
	return repo.with_state_async(false, Request{ kind: .blame, name: path })
}

pub fn (repo &FakeGitRepository) blame_at_revision(path string, revision Oid) Task {
	return repo.with_state_async(false, Request{ kind: .blame_at_revision, name: path, oid: revision })
}

pub fn (repo &FakeGitRepository) unstage_paths(paths []string, _env map[string]string) Task {
	return repo.with_state_async(true, Request{ kind: .unstage_paths, paths: paths })
}

pub fn (repo &FakeGitRepository) commit(_message string, _name_and_email []string, options CommitOptions, _askpass []arc.Arc[NativeLease], _env map[string]string) Task {
	return repo.with_state_async(true, Request{ kind: .commit, commit_options: options })
}

pub fn (repo &FakeGitRepository) fetch(options FetchOptions, _askpass []arc.Arc[NativeLease], _env map[string]string) Task {
	return repo.with_state_async(true, Request{ kind: .fetch, fetch_options: options })
}

pub fn (repo &FakeGitRepository) get_all_remotes() Task {
	return repo.with_state_async(false, Request{ kind: .get_all_remotes })
}

pub fn (repo &FakeGitRepository) default_branch(include_remote_name bool) Task {
	return repo.with_state_async(false, Request{ kind: .default_branch, flag: include_remote_name })
}

pub fn (repo &FakeGitRepository) create_remote(name string, url string) Task {
	return repo.with_state_async(true, Request{ kind: .create_remote, name: name, text: url })
}

pub fn (repo &FakeGitRepository) remove_remote(name string) Task {
	return repo.with_state_async(true, Request{ kind: .remove_remote, name: name })
}

pub fn (repo &FakeGitRepository) load_commit(_commit string, _ignore_shallow_boundary bool) Task {
	return repo.task(Request{ kind: .load_commit }, false)
}

pub fn (repo &FakeGitRepository) merge_message() Task {
	return repo.task(Request{ kind: .merge_message }, false)
}

pub fn (repo &FakeGitRepository) worktrees() Task {
	return repo.task(Request{ kind: .worktrees }, true)
}

pub fn (repo &FakeGitRepository) worktree_created_at(path string) Task {
	return repo.task(Request{ kind: .worktree_created_at, name: path }, false)
}

pub fn (repo &FakeGitRepository) create_worktree(target CreateWorktreeTarget, path string) Task {
	return repo.task(Request{ kind: .create_worktree, target: target, name: path }, true)
}

pub fn (repo &FakeGitRepository) remove_worktree(path string, force bool) Task {
	return repo.task(Request{ kind: .remove_worktree, name: path, force: force }, true)
}

pub fn (repo &FakeGitRepository) rename_worktree(old_path string, new_path string) Task {
	return repo.task(Request{ kind: .rename_worktree, name: old_path, text: new_path }, true)
}

pub fn (repo &FakeGitRepository) checkout_branch_in_worktree(_branch_name string, _path string, _create bool) Task {
	return repo.task(Request{ kind: .checkout_branch_in_worktree }, false)
}

pub fn (repo &FakeGitRepository) stage_paths(paths []string, _env map[string]string) Task {
	return repo.task(Request{ kind: .stage_paths, paths: paths, write: true }, true)
}

pub fn (repo &FakeGitRepository) run_hook(_hook string, _env map[string]string) Task {
	return repo.task(Request{ kind: .run_hook }, false)
}

pub fn (repo &FakeGitRepository) check_for_pushed_commit() Task {
	return repo.task(Request{ kind: .check_for_pushed_commit }, false)
}

pub fn (repo &FakeGitRepository) diff(_diff DiffTreeType) Task {
	return repo.task(Request{ kind: .diff }, false)
}

pub fn (repo &FakeGitRepository) create_archive_checkpoint() Task {
	return repo.task(Request{ kind: .create_archive_checkpoint }, true)
}

pub fn (repo &FakeGitRepository) restore_archive_checkpoint(_staged_sha string, unstaged_sha string) Task {
	return repo.task(Request{ kind: .restore_archive_checkpoint, text: unstaged_sha }, true)
}

pub fn (repo &FakeGitRepository) file_history_changed_files(paths []string, _commit_limit int) Task {
	return repo.task(Request{ kind: .file_history_changed_files, paths: paths }, false)
}

pub fn (repo &FakeGitRepository) repair_worktrees() Task {
	return repo.task(Request{ kind: .repair_worktrees }, false)
}

pub fn (repo &FakeGitRepository) path() string { return repo.paths.repository_dir_path.clone() }

pub fn (repo &FakeGitRepository) main_repository_path() string {
	return repo.paths.common_dir_path.clone()
}

pub fn (repo &FakeGitRepository) set_trusted(trusted bool) { repo.trusted.store(trusted) }

pub fn (repo &FakeGitRepository) is_trusted() bool { return repo.trusted.load() }

pub fn (repo &FakeGitRepository) create_ref(ref_name string, commit string) Task {
	return repo.edit_ref(RefEdit{ kind: .create, ref_name: ref_name, commit: commit })
}

pub fn (repo &FakeGitRepository) update_ref(ref_name string, commit string) Task {
	return repo.edit_ref(RefEdit{ kind: .update, ref_name: ref_name, commit: commit })
}

pub fn (repo &FakeGitRepository) delete_ref(ref_name string) Task {
	return repo.edit_ref(RefEdit{ kind: .delete, ref_name: ref_name })
}

pub fn (repo &FakeGitRepository) edit_ref(edit RefEdit) Task {
	return repo.with_state_async(true, Request{ kind: .edit_ref, ref_edit: edit })
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) stash_paths(_paths []string, _message Text, _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::stash_paths')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) stash_staged(_message Text, _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::stash_staged')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) stash_pop(_index ?int, _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::stash_pop')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) stash_apply(_index ?int, _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::stash_apply')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) stash_drop(_index ?int, _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::stash_drop')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) push(_branch string, _remote_branch string, _remote string, _options Text, _askpass []arc.Arc[NativeLease], _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::push')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) pull(_branch Text, _remote string, _rebase bool, _askpass []arc.Arc[NativeLease], _env map[string]string) Task {
	panic('not implemented: FakeGitRepository::pull')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) get_push_remote(_branch string) Task {
	panic('not implemented: FakeGitRepository::get_push_remote')
}

// The pinned Rust fake intentionally panics for this operation.
pub fn (repo &FakeGitRepository) get_branch_remote(_branch string) Task {
	panic('not implemented: FakeGitRepository::get_branch_remote')
}

pub fn (repo &FakeGitRepository) diff_tree(kind DiffTreeType) Task {
	working := if kind == .merge_base_with_worktree {
		repo.working_files(false, false)
	} else {
		map[string]WorkingFile{}
	}
	return repo.with_state_async(false, Request{ kind: .diff_tree, diff_tree: kind, working: working })
}

pub fn (repo &FakeGitRepository) diff_stat(kind DiffStatType, prefixes &[]string) Task {
	return repo.with_state_async(false, Request{ kind: .diff_stat, diff_stat: kind, paths: prefixes.clone(), working: repo.working_files(false, true) })
}

pub fn (repo &FakeGitRepository) initial_graph_data(_log_source Text, _log_order Text, sender arc.Arc[NativeLease]) Task {
	return Task{ repos: [repo.clone()], request: Request{ kind: .initial_graph_data }, senders: [sender] }
}

pub fn (repo &FakeGitRepository) search_commits(_log_source Text, search SearchCommitArgs, sender arc.Arc[NativeLease]) Task {
	return Task{ repos: [repo.clone()], request: Request{ kind: .search_commits, search: search }, senders: [sender] }
}
