// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Registration order and handler names follow the pinned RPC initialization.
pub fn GitStore.init() []RpcRegistration {
	return [
		RpcRegistration{ name: 'handle_get_remotes', kind: 'request' },
		RpcRegistration{ name: 'handle_get_branches', kind: 'request' },
		RpcRegistration{ name: 'handle_get_default_branch', kind: 'request' },
		RpcRegistration{ name: 'handle_change_branch', kind: 'request' },
		RpcRegistration{ name: 'handle_create_branch', kind: 'request' },
		RpcRegistration{ name: 'handle_rename_branch', kind: 'request' },
		RpcRegistration{ name: 'handle_create_remote', kind: 'request' },
		RpcRegistration{ name: 'handle_remove_remote', kind: 'request' },
		RpcRegistration{ name: 'handle_delete_branch', kind: 'request' },
		RpcRegistration{ name: 'handle_git_init', kind: 'request' },
		RpcRegistration{ name: 'handle_push', kind: 'request' },
		RpcRegistration{ name: 'handle_pull', kind: 'request' },
		RpcRegistration{ name: 'handle_fetch', kind: 'request' },
		RpcRegistration{ name: 'handle_stage', kind: 'request' },
		RpcRegistration{ name: 'handle_unstage', kind: 'request' },
		RpcRegistration{ name: 'handle_stash', kind: 'request' },
		RpcRegistration{ name: 'handle_stash_pop', kind: 'request' },
		RpcRegistration{ name: 'handle_stash_apply', kind: 'request' },
		RpcRegistration{ name: 'handle_stash_drop', kind: 'request' },
		RpcRegistration{ name: 'handle_commit', kind: 'request' },
		RpcRegistration{ name: 'handle_run_hook', kind: 'request' },
		RpcRegistration{ name: 'handle_reset', kind: 'request' },
		RpcRegistration{ name: 'handle_show', kind: 'request' },
		RpcRegistration{ name: 'handle_create_archive_checkpoint', kind: 'request' },
		RpcRegistration{ name: 'handle_restore_archive_checkpoint', kind: 'request' },
		RpcRegistration{ name: 'handle_load_commit_diff', kind: 'request' },
		RpcRegistration{ name: 'handle_checkout_files', kind: 'request' },
		RpcRegistration{ name: 'handle_add_path_to_gitignore', kind: 'request' },
		RpcRegistration{ name: 'handle_add_path_to_git_info_exclude', kind: 'request' },
		RpcRegistration{ name: 'handle_open_commit_message_buffer', kind: 'request' },
		RpcRegistration{ name: 'handle_set_index_text', kind: 'request' },
		RpcRegistration{ name: 'handle_askpass', kind: 'request' },
		RpcRegistration{ name: 'handle_check_for_pushed_commits', kind: 'request' },
		RpcRegistration{ name: 'handle_git_diff', kind: 'request' },
		RpcRegistration{ name: 'handle_tree_diff', kind: 'request' },
		RpcRegistration{ name: 'handle_get_blob_content', kind: 'request' },
		RpcRegistration{ name: 'handle_load_commit_template', kind: 'request' },
		RpcRegistration{ name: 'handle_open_unstaged_diff', kind: 'request' },
		RpcRegistration{ name: 'handle_open_uncommitted_diff', kind: 'request' },
		RpcRegistration{ name: 'handle_update_diff_bases', kind: 'message' },
		RpcRegistration{ name: 'handle_get_file_permalink', kind: 'request' },
		RpcRegistration{ name: 'handle_get_permalink_to_line', kind: 'request' },
		RpcRegistration{ name: 'handle_blame_buffer', kind: 'request' },
		RpcRegistration{ name: 'handle_blame_buffer_at_revision', kind: 'request' },
		RpcRegistration{ name: 'handle_update_repository', kind: 'message' },
		RpcRegistration{ name: 'handle_remove_repository', kind: 'message' },
		RpcRegistration{ name: 'handle_git_clone', kind: 'request' },
		RpcRegistration{ name: 'handle_get_worktrees', kind: 'request' },
		RpcRegistration{ name: 'handle_create_worktree', kind: 'request' },
		RpcRegistration{ name: 'handle_remove_worktree', kind: 'request' },
		RpcRegistration{ name: 'handle_rename_worktree', kind: 'request' },
		RpcRegistration{ name: 'handle_worktree_created_at', kind: 'request' },
		RpcRegistration{ name: 'handle_get_head_sha', kind: 'request' },
		RpcRegistration{ name: 'handle_edit_ref', kind: 'request' },
		RpcRegistration{ name: 'handle_repair_worktrees', kind: 'request' },
		RpcRegistration{ name: 'handle_get_commit_data', kind: 'request' },
		RpcRegistration{ name: 'handle_get_initial_graph_data', kind: 'stream_request' },
		RpcRegistration{ name: 'handle_search_commits', kind: 'stream_request' },
	]
}

pub fn (mut store GitStore) handle_get_remotes(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_remotes', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_branches(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_branches', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_default_branch(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_default_branch', envelope, mut cx)
}

pub fn (mut store GitStore) handle_change_branch(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('change_branch', envelope, mut cx)
}

pub fn (mut store GitStore) handle_create_branch(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('create_branch', envelope, mut cx)
}

pub fn (mut store GitStore) handle_rename_branch(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('rename_branch', envelope, mut cx)
}

pub fn (mut store GitStore) handle_create_remote(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('create_remote', envelope, mut cx)
}

pub fn (mut store GitStore) handle_remove_remote(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('remove_remote', envelope, mut cx)
}

pub fn (mut store GitStore) handle_delete_branch(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('delete_branch', envelope, mut cx)
}

pub fn (mut store GitStore) handle_git_init(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('git_init', envelope, mut cx)
}

pub fn (mut store GitStore) handle_push(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('push', envelope, mut cx)
}

pub fn (mut store GitStore) handle_pull(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('pull', envelope, mut cx)
}

pub fn (mut store GitStore) handle_fetch(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('fetch', envelope, mut cx)
}

pub fn (mut store GitStore) handle_stage(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('stage', envelope, mut cx)
}

pub fn (mut store GitStore) handle_unstage(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('unstage', envelope, mut cx)
}

pub fn (mut store GitStore) handle_stash(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('stash', envelope, mut cx)
}

pub fn (mut store GitStore) handle_stash_pop(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('stash_pop', envelope, mut cx)
}

pub fn (mut store GitStore) handle_stash_apply(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('stash_apply', envelope, mut cx)
}

pub fn (mut store GitStore) handle_stash_drop(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('stash_drop', envelope, mut cx)
}

pub fn (mut store GitStore) handle_commit(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('commit', envelope, mut cx)
}

pub fn (mut store GitStore) handle_run_hook(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('run_hook', envelope, mut cx)
}

pub fn (mut store GitStore) handle_reset(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('reset', envelope, mut cx)
}

pub fn (mut store GitStore) handle_show(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('show', envelope, mut cx)
}

pub fn (mut store GitStore) handle_create_archive_checkpoint(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('create_archive_checkpoint', envelope, mut cx)
}

pub fn (mut store GitStore) handle_restore_archive_checkpoint(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('restore_archive_checkpoint', envelope, mut cx)
}

pub fn (mut store GitStore) handle_load_commit_diff(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('load_commit_diff', envelope, mut cx)
}

pub fn (mut store GitStore) handle_checkout_files(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('checkout_files', envelope, mut cx)
}

pub fn (mut store GitStore) handle_add_path_to_gitignore(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('add_path_to_gitignore', envelope, mut cx)
}

pub fn (mut store GitStore) handle_add_path_to_git_info_exclude(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('add_path_to_git_info_exclude', envelope, mut cx)
}

pub fn (mut store GitStore) handle_open_commit_message_buffer(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('open_commit_message_buffer', envelope, mut cx)
}

pub fn (mut store GitStore) handle_set_index_text(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('set_index_text', envelope, mut cx)
}

pub fn (mut store GitStore) handle_askpass(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('askpass', envelope, mut cx)
}

pub fn (mut store GitStore) handle_check_for_pushed_commits(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('check_for_pushed_commits', envelope, mut cx)
}

pub fn (mut store GitStore) handle_git_diff(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('git_diff', envelope, mut cx)
}

pub fn (mut store GitStore) handle_tree_diff(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('tree_diff', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_blob_content(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_blob_content', envelope, mut cx)
}

pub fn (mut store GitStore) handle_load_commit_template(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('load_commit_template', envelope, mut cx)
}

pub fn (mut store GitStore) handle_open_unstaged_diff(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('open_unstaged_diff', envelope, mut cx)
}

pub fn (mut store GitStore) handle_open_uncommitted_diff(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('open_uncommitted_diff', envelope, mut cx)
}

pub fn (mut store GitStore) handle_update_diff_bases(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('update_diff_bases', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_file_permalink(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_file_permalink', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_permalink_to_line(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_permalink_to_line', envelope, mut cx)
}

pub fn (mut store GitStore) handle_blame_buffer(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('blame_buffer', envelope, mut cx)
}

pub fn (mut store GitStore) handle_blame_buffer_at_revision(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('blame_buffer_at_revision', envelope, mut cx)
}

pub fn (mut store GitStore) handle_update_repository(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('update_repository', envelope, mut cx)
}

pub fn (mut store GitStore) handle_remove_repository(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('remove_repository', envelope, mut cx)
}

pub fn (mut store GitStore) handle_git_clone(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('git_clone', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_worktrees(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_worktrees', envelope, mut cx)
}

pub fn (mut store GitStore) handle_create_worktree(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('create_worktree', envelope, mut cx)
}

pub fn (mut store GitStore) handle_remove_worktree(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('remove_worktree', envelope, mut cx)
}

pub fn (mut store GitStore) handle_rename_worktree(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('rename_worktree', envelope, mut cx)
}

pub fn (mut store GitStore) handle_worktree_created_at(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('worktree_created_at', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_head_sha(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_head_sha', envelope, mut cx)
}

pub fn (mut store GitStore) handle_edit_ref(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('edit_ref', envelope, mut cx)
}

pub fn (mut store GitStore) handle_repair_worktrees(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('repair_worktrees', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_commit_data(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_commit_data', envelope, mut cx)
}

pub fn (mut store GitStore) handle_get_initial_graph_data(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('get_initial_graph_data', envelope, mut cx)
}

pub fn (mut store GitStore) handle_search_commits(envelope RpcEnvelope, mut cx GitContext) !Pending[RpcResponse] {
	return store.handle_rpc('search_commits', envelope, mut cx)
}
