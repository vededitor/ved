// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

// repository.rs adapted L2125-L2156
// Use `%gs` (reflog subject), not `%s` (commit subject). See
// https://github.com/zed-industries/zed/issues/55234 for further
// context.
//
// A stash is a regular commit object whose tree records the working
// directory state. The list of stashes is not an array — it's the
// reflog of `refs/stash`, where each reflog entry points at a stash
// commit. From git-stash(1):
//
//     "The latest stash you created is stored in `refs/stash`; older
//      stashes are found in the reflog of this reference and can be
//      named using the usual reflog syntax."
//     -- https://git-scm.com/docs/git-stash (DESCRIPTION)
//
// `git stash store` is documented as: "Store a given stash created via
// `git stash create` ... in the stash ref, updating the stash reflog."
// Crucially, it does not rewrite the underlying commit object — it
// only adds a reflog entry pointing at the existing commit.
//
// From git's pretty-format docs:
//
//     %s    subject
//     %gs   reflog subject
//
//     -- https://git-scm.com/docs/pretty-formats
//
// So `%s` would return the ORIGINAL message forever, regardless of how
// many times the stash gets renamed externally — no amount of cache
// invalidation or fs-watching can fix that, because the data we asked
// git for genuinely never changes. `%gs` reads the reflog message that
// `store -m` actually updates, and matches what `git stash list` shows
// by default.
// end repository.rs adapted L2125-L2156
pub fn (repo &RealGitRepository) stash_entries() !GitStash {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	// A stash rename changes the reflog subject (%gs), not the commit subject (%s).
	command := git.build_command(&['stash', 'list', '--pretty=format:%gd%x00%H%x00%ct%x00%gs'])
	output := repo.host.execute(&command)!
	ensure_output(&output, 'git stash list failed')!
	text := lossy_utf8(&output.stdout)
	core := repo.host.core.get()
	return core.api.parse_stash(core.id, &text)
}

// repository.rs adapted L2214-L2215
// git symbolic-ref returns a non-0 exit code if HEAD points
// to something other than a branch
// end repository.rs adapted L2214-L2215
pub fn (repo &RealGitRepository) branches() !BranchesScanResult {
	git := repo.git_binary()
	defer { drop_owned(git) }
	fields := ['%(HEAD)', '%(objectname)', '%(parent)', '%(refname)', '%(upstream)',
		'%(upstream:track)', '%(committerdate:unix)', '%(authorname)', '%(contents:subject)', '%(symref)'].join('%00')
	command := git.build_command(&['for-each-ref', 'refs/heads/**/*', 'refs/remotes/**/*', '--format', fields.clone()])
	output := repo.host.execute(&command)!
	mut failure := Text{}
	if output.status != 0 {
		message := format_branch_scan_error(&output)
		repo.host.log(message.clone())
		failure = some_text(message.clone())
	}
	input := lossy_utf8(&output.stdout)
	mut branches := parse_branch_input(&input)!
	default_branch := parse_remote_default_branch(&input)
	if branches.len == 0 {
		fallback := git.build_command(&['symbolic-ref', '--quiet', 'HEAD'])
		fallback_output := repo.host.execute(&fallback)!
		// A detached HEAD makes symbolic-ref exit nonzero; an unborn branch does not.
		if fallback_output.status == 0 {
			name := lossy_utf8(&fallback_output.stdout).trim(rust_whitespace)
			branches << Branch{ref_name: name.clone(), is_head: true}
		}
	}
	return BranchesScanResult{branches: branches, error: failure, remote_default_branch: default_branch}
}

// repository.rs adapted L2253-L2253
// When the common directory is not `<checkout>/.git`, `git worktree list` prints the Git directory itself as the main worktree.
// end repository.rs adapted L2253-L2253
pub fn (repo &RealGitRepository) worktrees() ![]Worktree {
	git := repo.git_binary()
	defer { drop_owned(git) }
	main_path := original_repo_path_from_common_dir(&repo.common_dir)
	own_working := if repo.git_dir == repo.common_dir { repo.working_directory_path.clone() } else { Text{} }
	command := git.build_command(&['worktree', 'list', '--porcelain'])
	output := repo.host.execute(&command)!
	ensure_output(&output, 'git worktree list failed')!
	stdout := lossy_utf8(&output.stdout)
	mut trees := parse_worktrees_from_str(&stdout, &main_path)
	if !main_path.present {
		if index := main_worktree_index(&stdout, &trees) {
			if own_working.present {
				trees[index].path = own_working.value.clone()
				trees[index].is_main = true
			} else { trees.delete(index) }
		}
	}
	return trees
}

// repository.rs adapted L859-L871
// Returns the creation time of a linked worktree's git metadata
// directory (`.git/worktrees/<name>/`), resolved via the worktree's
// `.git` file.
//
// The metadata directory is created by `git worktree add` and removed
// by `git worktree remove`, so its creation time identifies a
// particular incarnation of the worktree: if the worktree is removed
// and recreated at the same path, the creation time changes.
//
// Returns `Ok(an absent value)` when the worktree directory does not exist at
// all, and an error when the directory exists but the time cannot be
// determined (e.g. on filesystems without birthtime support); callers
// should fail safe in the error case.
// end repository.rs adapted L859-L871
pub fn (repo &RealGitRepository) worktree_created_at(worktree_path string) !OptionalTime {
	metadata := repo.host.metadata(&worktree_path, true) or { return error('failed to stat ${worktree_path}: ${err.msg()}') }
	if !metadata.exists { return OptionalTime{} }
	git_dir := linked_worktree_git_dir(&repo.host, &worktree_path)!
	git_metadata := repo.host.metadata(&git_dir, true) or { return error('failed to stat ${git_dir}: ${err.msg()}') }
	if !git_metadata.exists || !git_metadata.created.present { return error('creation time unavailable for ${git_dir}') }
	return git_metadata.created
}

pub fn (repo &RealGitRepository) create_worktree(target CreateWorktreeTarget, path string) ! {
	git := repo.git_binary()
	defer { drop_owned(git) }
	mut args := ['worktree', 'add']
	base := if target.base_sha.present { target.base_sha.value.clone() } else { 'HEAD'.to_owned() }
	match target.kind {
		.existing_branch { args << ['--', path.clone(), target.branch.clone()] }
		.new_branch { args << ['-b', target.branch.clone(), '--', path.clone(), base.clone()] }
		.detached { args << ['--detach', '--', path.clone(), base.clone()] }
	}
	parent := path_parent(&path, native_path_style())
	directory := if parent == '' { path.clone() } else { parent.clone() }
	core := repo.host.core.get()
	core.api.create_dir_all(core.id, &directory)!
	command := git.build_command(&args)
	output := repo.host.execute(&command)!
	ensure_output(&output, 'git worktree add failed')!
}

pub fn (repo &RealGitRepository) remove_worktree(path string, force bool) ! {
	git := repo.git_binary()
	defer { drop_owned(git) }
	mut args := ['worktree', 'remove']
	if force { args << '--force' }
	args << ['--', path.clone()]
	git.run(&args)!
}

pub fn (repo &RealGitRepository) rename_worktree(old_path string, new_path string) ! {
	git := repo.git_binary()
	defer { drop_owned(git) }
	git.run(&['worktree', 'move', '--', old_path.clone(), new_path.clone()])!
}

pub fn (repo &RealGitRepository) checkout_branch_in_worktree(branch string, path string, create bool) ! {
	git := GitBinary.new(repo.any_git_binary_path.clone(), path, repo.path(), repo.host.clone(), repo.is_trusted())
	defer { drop_owned(git) }
	if create { git.run(&['checkout', '-b', branch.clone()])! }
	else { git.run(&['checkout', branch.clone()])! }
}

pub fn (repo &RealGitRepository) change_branch(name string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	local_ref := 'refs/heads/${name}'
	if _ := git.run(&['show-ref', '--verify', '--quiet', local_ref.clone()]) {
		git.run(&['checkout', name.clone()])!
		return
	}
	remote_ref := 'refs/remotes/${name}'
	if _ := git.run(&['show-ref', '--verify', '--quiet', remote_ref.clone()]) {
		mut resolved_name := name.clone()
		if resolved := git.run(&['symbolic-ref', remote_ref.clone()]) {
			if resolved.starts_with('refs/remotes/') { resolved_name = resolved[13..].clone() }
		}
		separator_index := resolved_name.index('/') or { return error('Unexpected branch format') }
		branch := resolved_name[separator_index + 1..]
		local_branch_ref := 'refs/heads/${branch}'
		if _ := git.run(&['show-ref', '--verify', '--quiet', local_branch_ref.clone()]) {
			git.run(&['branch', '--set-upstream-to', resolved_name.clone(), branch.clone()])!
		} else { git.run(&['branch', '--track', branch.clone(), resolved_name.clone()])! }
		git.run(&['checkout', branch.clone()])!
		return
	}
	return error("Branch '${name}' not found")
}

pub fn (repo &RealGitRepository) create_branch(name string, base_branch Text) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	mut args := ['switch', '-c', name.clone()]
	if base_branch.present { args << base_branch.value.clone() }
	git.run(&args)!
}

pub fn (repo &RealGitRepository) rename_branch(branch string, new_name string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	git.run(&['branch', '-m', branch.clone(), new_name.clone()])!
}

pub fn (repo &RealGitRepository) delete_branch(is_remote bool, name string, force bool) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	git.run(&['branch', delete_branch_flag(is_remote, force), name.clone()])!
}

pub fn (repo &RealGitRepository) blame(path RepoPath, content string, line_ending LineEnding) !Blame {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	core := repo.host.core.get()
	request := BlameRequest{path: path.as_unix_str(), content: content, line_ending: line_ending}
	return core.api.blame(core.id, &git, &request)
}

pub fn (repo &RealGitRepository) blame_at_revision(path RepoPath, revision Oid) !Blame {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	core := repo.host.core.get()
	request := BlameRequest{path: path.as_unix_str(), at_revision: true, revision: revision}
	return core.api.blame(core.id, &git, &request)
}

// repository.rs adapted L1055-L1055
// Run git diff
// end repository.rs adapted L1055-L1055
pub fn (repo &RealGitRepository) diff(diff DiffType) !string {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	args := match diff.kind {
		.head_to_index { ['diff', '--staged'] }
		.head_to_worktree { ['diff'] }
		.merge_base { ['diff', '--merge-base', diff.base_ref.clone(), '--'] }
	}
	command := git.build_command(&args)
	output := repo.host.execute(&command)!
	ensure_output(&output, 'Failed to run git diff')!
	return lossy_utf8(&output.stdout)
}

pub fn (repo &RealGitRepository) diff_stat(kind DiffStatType, prefixes &[]RepoPath) !GitDiffStat {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	mut args := ['diff', '--numstat', '--no-renames']
	match kind { .head_to_index { args << ['--cached', 'HEAD'] } .head_to_worktree { args << 'HEAD' } .index_to_worktree {} }
	if prefixes.len > 0 {
		args << '--'
		for path in prefixes { args << path.as_std_path() }
	}
	output := git.run(&args)!
	core := repo.host.core.get()
	return core.api.parse_numstat(core.id, &output)
}

// repository.rs adapted L940-L942
// Updates the index to match the worktree at the given paths.
//
// If any of the paths have been deleted from the worktree, they will be removed from the index if found there.
// end repository.rs adapted L940-L942
pub fn (repo &RealGitRepository) stage_paths(paths []RepoPath, env map[string]string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	if paths.len == 0 { return }
	mut args := ['update-index', '--add', '--remove', '--']
	for path in paths { args << path.as_unix_str() }
	mut command := git.build_command(&args)
	for key, value in env { command.env[key.clone()] = value.clone() }
	output := repo.host.execute(&command)!
	ensure_output(&output, 'Failed to stage paths')!
}

// repository.rs adapted L948-L950
// Updates the index to match HEAD at the given paths.
//
// If any of the paths were previously staged but do not exist in HEAD, they will be removed from the index.
// end repository.rs adapted L948-L950
pub fn (repo &RealGitRepository) unstage_paths(paths []RepoPath, env map[string]string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	if paths.len == 0 { return }
	mut args := ['reset', '--quiet', '--']
	for path in paths { args << path.as_std_path() }
	mut command := git.build_command(&args)
	for key, value in env { command.env[key.clone()] = value.clone() }
	output := repo.host.execute(&command)!
	ensure_output(&output, 'Failed to unstage')!
}

pub fn (repo &RealGitRepository) stash_paths(paths []RepoPath, message Text, env map[string]string) ! {
	mut args := ['stash', 'push', '--quiet', '--include-untracked']
	if message.present { args << ['--message', message.value.clone()] }
	args << '--'
	for path in paths { args << path.as_unix_str() }
	output := repo.output(&args, &env, true, .background)!
	ensure_output(&output, 'Failed to stash')!
}

// repository.rs adapted L2709-L2710
// `--staged` cannot be expressed as a pathspec: a partially staged
// file would otherwise have its unstaged hunks stashed too.
// end repository.rs adapted L2709-L2710
pub fn (repo &RealGitRepository) stash_staged(message Text, env map[string]string) ! {
	// A pathspec would also stash unstaged hunks in partially staged files.
	mut args := ['stash', 'push', '--quiet', '--staged']
	if message.present { args << ['--message', message.value.clone()] }
	output := repo.output(&args, &env, true, .background)!
	ensure_output(&output, 'Failed to stash staged changes (requires git 2.35 or newer)')!
}

fn (repo &RealGitRepository) stash_action(action string, index OptionalIndex, env &map[string]string, failure string) ! {
	mut args := ['stash', action.clone()]
	if index.present { args << 'stash@{${index.value}}' }
	output := repo.output(&args, env, true, .background)!
	ensure_output(&output, failure)!
}

pub fn (repo &RealGitRepository) stash_pop(index OptionalIndex, env map[string]string) ! { repo.stash_action('pop', index, &env, 'Failed to stash pop')! }
pub fn (repo &RealGitRepository) stash_apply(index OptionalIndex, env map[string]string) ! { repo.stash_action('apply', index, &env, 'Failed to apply stash')! }
pub fn (repo &RealGitRepository) stash_drop(index OptionalIndex, env map[string]string) ! { repo.stash_action('drop', index, &env, 'Failed to stash drop')! }

// repository.rs adapted L2811-L2812
// Note: Do not spawn this command on the background thread, it might pop open the credential helper
// which we want to block on.
// end repository.rs adapted L2811-L2812
pub fn (repo &RealGitRepository) commit(message string, author Author, options CommitOptions, askpass AskPassDelegate, env map[string]string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	mut args := [message.clone(), '--cleanup=strip']
	if options.amend { args << '--amend' }
	if options.signoff { args << '--signoff' }
	if options.allow_empty { args << '--allow-empty' }
	if options.no_verify { args << '--no-verify' }
	if author.present { args << ['--author', '${author.name} <${author.email}>'] }
	config := CommandConfig{extra_args: args}
	git.run_remote_command(with_askpass(askpass), &env, &['commit', '--quiet', '-m'], &config)!
}

pub fn (repo &RealGitRepository) create_ref(name string, commit string) ! { repo.edit_ref(RefEdit{kind: .create, ref_name: name, commit: commit})! }
pub fn (repo &RealGitRepository) update_ref(name string, commit string) ! { repo.edit_ref(RefEdit{kind: .update, ref_name: name, commit: commit})! }
pub fn (repo &RealGitRepository) delete_ref(name string) ! { repo.edit_ref(RefEdit{kind: .delete, ref_name: name})! }
pub fn (repo &RealGitRepository) repair_worktrees() ! { git := repo.git_binary(); defer { drop_owned(git) }; git.run(&['worktree', 'repair'])! }

fn (repo &RealGitRepository) system_git(operation string) !GitBinary {
	if !repo.system_git_binary_path.present { return error("git not found on \$PATH, can't ${operation}") }
	return GitBinary.new(repo.system_git_binary_path.value.clone(), repo.command_directory(), repo.path(), repo.host.clone(), repo.is_trusted())
}

// repository.rs adapted L1015-L1016
// This method takes an AsyncApp to ensure it's invoked on the main thread,
// otherwise git-credentials-manager won't work.
// end repository.rs adapted L1015-L1016
// repository.rs adapted L2886-L2887
// Note: Do not spawn this command on the background thread, it might pop open the credential helper
// which we want to block on.
// end repository.rs adapted L2886-L2887
pub fn (repo &RealGitRepository) push(branch string, remote_branch string, remote string, options ?PushOptions, askpass AskPassDelegate, env map[string]string) !RemoteCommandOutput {
	git := repo.system_git('push')!
	defer { drop_owned(git) }
	mut args := []string{}
	if option := options { args << if option == .set_upstream { '--set-upstream' } else { '--force-with-lease' } }
	args << [remote.clone(), '${branch}:${remote_branch}']
	config := CommandConfig{extra_args: args, stdin: .null_stream}
	return git.run_remote_command(with_askpass(askpass), &env, &['push'], &config)
}

// repository.rs adapted L1027-L1028
// This method takes an AsyncApp to ensure it's invoked on the main thread,
// otherwise git-credentials-manager won't work.
// end repository.rs adapted L1027-L1028
// repository.rs adapted L2928-L2929
// Note: Do not spawn this command on the background thread, it might pop open the credential helper
// which we want to block on.
// end repository.rs adapted L2928-L2929
pub fn (repo &RealGitRepository) pull(branch Text, remote string, rebase bool, askpass AskPassDelegate, env map[string]string) !RemoteCommandOutput {
	git := repo.system_git('pull')!
	defer { drop_owned(git) }
	mut args := []string{}
	if rebase { args << '--rebase' }
	args << remote.clone()
	if branch.present { args << branch.value.clone() }
	config := CommandConfig{extra_args: args}
	return git.run_remote_command(with_askpass(askpass), &env, &['pull'], &config)
}

// repository.rs adapted L1037-L1038
// This method takes an AsyncApp to ensure it's invoked on the main thread,
// otherwise git-credentials-manager won't work.
// end repository.rs adapted L1037-L1038
// repository.rs adapted L2968-L2969
// Note: Do not spawn this command on the background thread, it might pop open the credential helper
// which we want to block on.
// end repository.rs adapted L2968-L2969
pub fn (repo &RealGitRepository) fetch(options FetchOptions, askpass AskPassChoice, env map[string]string) !RemoteCommandOutput {
	git := repo.system_git('fetch')!
	defer { drop_owned(git) }
	config := CommandConfig{}
	return git.run_remote_command(askpass, &env, &['fetch', options.str()], &config)
}

pub fn (repo &RealGitRepository) get_push_remote(branch string) !OptionalRemote {
	git := repo.git_binary()
	defer { drop_owned(git) }
	command := git.build_command(&['rev-parse', '--abbrev-ref', '${branch}@{push}'])
	output := repo.host.execute(&command)!
	if output.status != 0 { return OptionalRemote{} }
	name := lossy_utf8(&output.stdout).all_before('/').trim(rust_whitespace)
	return OptionalRemote{present: true, value: Remote{name: name.clone()}}
}

pub fn (repo &RealGitRepository) get_branch_remote(branch string) !OptionalRemote {
	git := repo.git_binary()
	defer { drop_owned(git) }
	command := git.build_command(&['config', '--get', 'branch.${branch}.remote'])
	output := repo.host.execute(&command)!
	if output.status != 0 { return OptionalRemote{} }
	return OptionalRemote{present: true, value: Remote{name: lossy_utf8(&output.stdout).trim(rust_whitespace)}}
}

pub fn (repo &RealGitRepository) get_all_remotes() ![]Remote {
	git := repo.git_binary()
	defer { drop_owned(git) }
	command := git.build_command(&['remote', '-v'])
	output := repo.host.execute(&command)!
	ensure_output(&output, 'Failed to get all remotes')!
	mut names := map[string]bool{}
	stdout := lossy_utf8(&output.stdout)
	for line in stdout.split_into_lines() {
		parts := split_whitespace(&line, true)
		if parts.len > 0 { names[parts[0].trim(rust_whitespace)] = true }
	}
	mut remotes := []Remote{}
	for name, _ in names { remotes << Remote{name: name.clone()} }
	return remotes
}

pub fn (repo &RealGitRepository) remove_remote(name string) ! { git := repo.git_binary(); defer { drop_owned(git) }; git.run(&['remote', 'remove', name.clone()])! }
pub fn (repo &RealGitRepository) create_remote(name string, url string) ! { git := repo.git_binary(); defer { drop_owned(git) }; git.run(&['remote', 'add', name.clone(), url.clone()])! }

// repository.rs adapted L1052-L1052
// returns a list of remote branches that contain HEAD
// end repository.rs adapted L1052-L1052
// repository.rs adapted L3085-L3087
// This command outputs a list of remote tracking refs, e.g.:
// refs/remotes/origin/HEAD
// refs/remotes/origin/main
// end repository.rs adapted L3085-L3087
pub fn (repo &RealGitRepository) check_for_pushed_commit() ![]string {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	output := git.run(&['for-each-ref', '--format=%(refname)', '--contains', 'HEAD', 'refs/remotes/']) or { return []string{} }
	mut refs := []string{}
	for raw in output.split_into_lines() {
		line := raw.trim(rust_whitespace)
		if line.ends_with('/HEAD') || !line.starts_with('refs/remotes/') { continue }
		refs << line[13..].clone()
	}
	return refs
}

// repository.rs adapted L1064-L1065
// Creates two detached commits capturing the current staged and unstaged
// state without moving any branch. Returns (staged_sha, unstaged_sha).
// end repository.rs adapted L1064-L1065
// repository.rs adapted L3122-L3122
// Capture the staged state: write-tree reads the current index
// end repository.rs adapted L3122-L3122
// repository.rs adapted L3139-L3140
// Capture the full state (staged + unstaged + untracked) using
// a temporary index so we don't disturb the real one.
// end repository.rs adapted L3139-L3140
pub fn (repo &RealGitRepository) create_archive_checkpoint() !Checkpoint {
	mut git := repo.git_binary_in_worktree()!.envs(checkpoint_author_envs())
	defer { drop_owned(git) }
	head := git.run(&['rev-parse', 'HEAD']) or { return error('failed to read HEAD: ${err.msg()}') }
	tree := git.run(&['write-tree']) or { return error('failed to write staged tree: ${err.msg()}') }
	staged := git.run(&['commit-tree', tree.clone(), '-p', head.clone(), '-m', 'WIP staged']) or { return error('failed to create staged commit: ${err.msg()}') }
	parent := staged.clone()
	unstaged := git.with_temp_index[string](fn [parent] (temporary &GitBinary) !string {
		temporary.run(&['add', '--all'])!
		full_tree := temporary.run(&['write-tree'])!
		return temporary.run(&['commit-tree', full_tree.clone(), '-p', parent.clone(), '-m', 'WIP unstaged'])
	}) or { return error('failed to create unstaged commit: ${err.msg()}') }
	return Checkpoint{staged_sha: staged, unstaged_sha: unstaged}
}

// repository.rs adapted L1068-L1071
// Restores the working directory and index from archive checkpoint SHAs.
// Assumes HEAD is already at the correct commit (original_commit_hash).
// Restores the index to match staged_sha's tree, and the working
// directory to match unstaged_sha's tree.
// end repository.rs adapted L1068-L1071
// repository.rs adapted L3174-L3177
// First, set the index AND working tree to match the unstaged
// tree. --reset -u computes a tree-level diff between the
// current index and unstaged_sha's tree and applies additions,
// modifications, and deletions to the working directory.
// end repository.rs adapted L3174-L3177
// repository.rs adapted L3182-L3184
// Then replace just the index with the staged tree. Without -u
// this doesn't touch the working directory, so the result is:
// working tree = unstaged state, index = staged state.
// end repository.rs adapted L3182-L3184
pub fn (repo &RealGitRepository) restore_archive_checkpoint(staged string, unstaged string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	git.run(&['read-tree', '--reset', '-u', unstaged.clone()]) or { return error('failed to restore working directory from unstaged commit: ${err.msg()}') }
	git.run(&['read-tree', staged.clone()]) or { return error('failed to restore index from staged commit: ${err.msg()}') }
}

pub fn (repo &RealGitRepository) default_branch(include_remote bool) !Text {
	git := repo.git_binary()
	defer { drop_owned(git) }
	output := git.run(&['for-each-ref', '--format=%(refname)\t%(symref)', 'refs/remotes/upstream/HEAD', 'refs/remotes/origin/HEAD', 'refs/heads/']) or { ''.to_owned() }
	mut refs := map[string]string{}
	for line in output.split_into_lines() {
		index := line.index('\t') or { continue }
		refs[line[..index].clone()] = line[index + 1..].clone()
	}
	remote := remote_head_branch(&refs, include_remote)
	if remote.present { return remote }
	if branch := git.run(&['config', 'init.defaultBranch']) {
		if 'refs/heads/${branch}' in refs { return some_text(branch.clone()) }
	}
	if 'refs/heads/main' in refs { return some_text('main'.to_owned()) }
	if 'refs/heads/master' in refs { return some_text('master'.to_owned()) }
	return Text{}
}

// repository.rs adapted L957-L960
// Only used to serve `proto::RunGitHook` requests from older remote clients;
// new code lets `git commit` run hooks itself.
//
// TODO: remove together with `proto::RunGitHook` (see the deprecation note in git.proto).
// end repository.rs adapted L957-L960
// repository.rs adapted L3251-L3251
// Note: Do not spawn these commands on the background thread, as this causes some git hooks to hang.
// end repository.rs adapted L3251-L3251
pub fn (repo &RealGitRepository) run_hook(hook string, env map[string]string) ! {
	mut git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	git.executor = .main
	help := repo.any_git_binary_help_output()
	mut supports_hook := false
	for line in help.split_into_lines() { if line.trim(rust_whitespace).starts_with('hook ') { supports_hook = true; break } }
	if !supports_hook {
		hooks := join_path(&repo.git_dir, 'hooks')
		path := join_path(&hooks, hook.clone())
		metadata := repo.host.metadata(&path, true) or { Metadata{} }
		if metadata.is_file && git.is_trusted {
			command := Command{program: path.clone(), directory: git.working_directory.clone(), env: env.clone(), executor: .main}
			output := repo.host.execute(&command)!
			checked_output(&output)!
		}
		return
	}
	if git.is_trusted {
		git.environment = env.clone()
		git.run(&['hook', 'run', '--ignore-missing', hook.clone()])!
	}
}
