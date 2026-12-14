// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// RPC routing calls these translated methods, retaining their local sequencing.
pub fn (mut repo Repository) dispatch_operation(kind string, request RepositoryRequest, mut cx GitContext) !Pending[RepositoryResult] {
	return match kind {
		'checkout_files' { repo.checkout_files(request, mut cx)! }
		'reset' { repo.reset(request, mut cx)! }
		'show' { repo.show(request, mut cx)! }
		'show_commit' { repo.show_commit(request, mut cx)! }
		'show_internal' { repo.show_internal(request, mut cx)! }
		'load_commit_diff' { repo.load_commit_diff(request, mut cx)! }
		'file_history_changed_files' { repo.file_history_changed_files(request, mut cx)! }
		'stage_entries' { repo.stage_entries(request, mut cx)! }
		'unstage_entries' { repo.unstage_entries(request, mut cx)! }
		'stage_all' { repo.stage_all(request, mut cx)! }
		'unstage_all' { repo.unstage_all(request, mut cx)! }
		'stash_all' { repo.stash_all(request, mut cx)! }
		'stash_tracked' { repo.stash_tracked(request, mut cx)! }
		'stash_entries' { repo.stash_entries(request, mut cx)! }
		'stash_staged' { repo.stash_staged(request, mut cx)! }
		'stash_pop' { repo.stash_pop(request, mut cx)! }
		'stash_apply' { repo.stash_apply(request, mut cx)! }
		'stash_drop' { repo.stash_drop(request, mut cx)! }
		'run_hook' { repo.run_hook(request, mut cx)! }
		'commit' { repo.commit(request, mut cx)! }
		'fetch' { repo.fetch(request, mut cx)! }
		'fetch_unshallow' { repo.fetch_unshallow(request, mut cx)! }
		'push' { repo.push(request, mut cx)! }
		'pull' { repo.pull(request, mut cx)! }
		'create_remote' { repo.create_remote(request, mut cx)! }
		'remove_remote' { repo.remove_remote(request, mut cx)! }
		'get_remotes' { repo.get_remotes(request, mut cx)! }
		'remote_urls' { repo.remote_urls(request, mut cx)! }
		'branches' { repo.branches(request, mut cx)! }
		'worktrees' { repo.worktrees(request, mut cx)! }
		'create_worktree' { repo.create_worktree(request, mut cx)! }
		'worktree_created_at' { repo.worktree_created_at(request, mut cx)! }
		'create_worktree_detached' { repo.create_worktree_detached(request, mut cx)! }
		'checkout_branch_in_worktree' { repo.checkout_branch_in_worktree(request, mut cx)! }
		'head_sha' { repo.head_sha(request, mut cx)! }
		'create_ref' { repo.create_ref(request, mut cx)! }
		'create_tag' { repo.create_tag(request, mut cx)! }
		'edit_ref' { repo.edit_ref(request, mut cx)! }
		'update_ref' { repo.update_ref(request, mut cx)! }
		'delete_ref' { repo.delete_ref(request, mut cx)! }
		'repair_worktrees' { repo.repair_worktrees(request, mut cx)! }
		'create_archive_checkpoint' { repo.create_archive_checkpoint(request, mut cx)! }
		'restore_archive_checkpoint' { repo.restore_archive_checkpoint(request, mut cx)! }
		'remove_worktree' { repo.remove_worktree(request, mut cx)! }
		'rename_worktree' { repo.rename_worktree(request, mut cx)! }
		'default_branch' { repo.default_branch(request, mut cx)! }
		'diff_tree' { repo.diff_tree(request, mut cx)! }
		'diff' { repo.diff(request, mut cx)! }
		'create_branch' { repo.create_branch(request, mut cx)! }
		'change_branch' { repo.change_branch(request, mut cx)! }
		'delete_branch' { repo.delete_branch(request, mut cx)! }
		'rename_branch' { repo.rename_branch(request, mut cx)! }
		'check_for_pushed_commits' { repo.check_for_pushed_commits(request, mut cx)! }
		'load_commit_template_text' { repo.load_commit_template_text(request, mut cx)! }
		'blame_buffer_at_revision' { repo.blame_buffer_at_revision(request, mut cx)! }
		'load_blob_content' { repo.load_blob_content(request, mut cx)! }
		'load_staged_text' { repo.load_staged_text(request, mut cx)! }
		'load_committed_text' { repo.load_committed_text(request, mut cx)! }
		'access' { repo.access(request, mut cx)! }
		'git_binary_path' { repo.git_binary_path(request, mut cx)! }
		'open_commit_buffer' { repo.open_commit_buffer(request, mut cx)! }
		'open_local_commit_buffer' { repo.open_local_commit_buffer(request, mut cx)! }
		'spawn_set_index_text_job' { repo.spawn_set_index_text_job(request, mut cx)! }
		'add_path_to_gitignore' { repo.add_path_to_gitignore(request, mut cx)! }
		'add_path_to_git_info_exclude' { repo.add_path_to_git_info_exclude(request, mut cx)! }
		'barrier' { repo.barrier(mut cx) }
		'auto_fetch' { repo.auto_fetch(mut cx)! }
		else { return error('unknown repository operation ' + kind) }
	}
}
