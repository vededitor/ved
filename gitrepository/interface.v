// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

// Every source GitRepository trait operation is available to dynamic consumers.
// V has no default interface bodies; implementations may call the default_*
// helpers below for the six Rust trait defaults. All RealGitRepository methods
// implement this same contract. Native await results are returned synchronously.
pub interface GitRepository {
	load_index_text(path RepoPath) Bytes
	load_committed_text(path RepoPath) Bytes
	load_blob_content(oid Oid) ![]u8
	set_index_text(path RepoPath, content Bytes, env map[string]string, is_executable bool) !
	remote_url(name &string) Text
	remote_urls() map[string]string
	revparse_batch(revisions []string) ![]Text
	load_revisions(revisions []string) ![]Bytes
	head_sha() Text
	merge_message() Text
	status(prefixes &[]RepoPath) !GitStatus
	diff_tree(request DiffTreeType) !TreeDiff
	stash_entries() !GitStash
	check_access() !
	branches() !BranchesScanResult
	change_branch(name string) !
	create_branch(name string, base_branch Text) !
	rename_branch(branch string, new_name string) !
	delete_branch(is_remote bool, name string, force bool) !
	worktrees() ![]Worktree
	worktree_created_at(worktree_path string) !OptionalTime
	create_worktree(target CreateWorktreeTarget, path string) !
	checkout_branch_in_worktree(branch string, path string, create bool) !
	remove_worktree(path string, force bool) !
	rename_worktree(old_path string, new_path string) !
	reset(commit string, mode ResetMode, env map[string]string) !
	checkout_files(commit Text, paths []RepoPath, env map[string]string) !
	show(commit string) !CommitDetails
	load_commit(commit string, ignore_shallow_boundary bool) !CommitDiff
	blame(path RepoPath, content string, line_ending LineEnding) !Blame
	blame_at_revision(path RepoPath, revision Oid) !Blame
	path() string
	main_repository_path() string
	stage_paths(paths []RepoPath, env map[string]string) !
	unstage_paths(paths []RepoPath, env map[string]string) !
	run_hook(hook string, env map[string]string) !
	commit(message string, author Author, options CommitOptions, askpass AskPassDelegate, env map[string]string) !
	stash_paths(paths []RepoPath, message Text, env map[string]string) !
	stash_staged(message Text, env map[string]string) !
	stash_pop(index OptionalIndex, env map[string]string) !
	stash_apply(index OptionalIndex, env map[string]string) !
	stash_drop(index OptionalIndex, env map[string]string) !
	push(branch string, remote_branch string, remote string, options ?PushOptions, askpass AskPassDelegate, env map[string]string) !RemoteCommandOutput
	pull(branch Text, remote string, rebase bool, askpass AskPassDelegate, env map[string]string) !RemoteCommandOutput
	fetch(options FetchOptions, askpass AskPassChoice, env map[string]string) !RemoteCommandOutput
	get_push_remote(branch string) !OptionalRemote
	get_branch_remote(branch string) !OptionalRemote
	get_all_remotes() ![]Remote
	remove_remote(name string) !
	create_remote(name string, url string) !
	check_for_pushed_commit() ![]string
	diff(diff DiffType) !string
	diff_stat(kind DiffStatType, prefixes &[]RepoPath) !GitDiffStat
	create_archive_checkpoint() !Checkpoint
	restore_archive_checkpoint(staged string, unstaged string) !
	load_commit_template() !GitCommitTemplate
	default_branch(include_remote bool) !Text
	initial_graph_data(source LogSource, order LogOrder, sender GraphSender) !
	search_commits(source LogSource, search SearchCommitArgs, sender OidSender) !
	file_history_changed_files(paths []RepoPath, limit int) ![]FileHistoryChangedFileSets
	commit_data_reader() !CommitDataReader
	create_ref(name string, commit string) !
	update_ref(name string, commit string) !
	delete_ref(name string) !
	repair_worktrees() !
	set_trusted(trusted bool)
	is_trusted() bool
	git_binary_path() Text
}

pub fn default_load_index_text(repo &GitRepository, path RepoPath) Bytes {
 results := repo.load_revisions([':${path.as_unix_str()}']) or { return Bytes{} }
 if results.len == 0 { return Bytes{} }
 return results[results.len - 1].clone()
}

pub fn default_load_committed_text(repo &GitRepository, path RepoPath) Bytes {
 results := repo.load_revisions(['HEAD:${path.as_unix_str()}']) or { return Bytes{} }
 if results.len == 0 { return Bytes{} }
 return results[results.len - 1].clone()
}

pub fn default_remote_url(repo &GitRepository, name &string) Text {
 urls := repo.remote_urls()
 if *name !in urls { return Text{} }
 return some_text(urls[*name].clone())
}

pub fn default_head_sha(repo &GitRepository) Text {
 shas := repo.revparse_batch(['HEAD']) or { return Text{} }
 if shas.len == 0 { return Text{} }
 return shas[0].clone()
}
