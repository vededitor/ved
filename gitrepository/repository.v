// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

import sync.arc
import strconv

struct HelpData {
mut:
	output Text
}
struct HelpCache implements Drop {
	data shared HelpData
}
@[markused]
fn (mut cache HelpCache) drop() { lock cache.data { cache.data.output = Text{} } }

pub struct RealGitRepository {
pub:
	git_dir string
	common_dir string
	working_directory_path Text
	system_git_binary_path Text
	any_git_binary_path string
	host Host
	trusted arc.Atomic[bool]
	help_output arc.Arc[HelpCache]
}

pub fn RealGitRepository.new(dotgit &string, bundled Text, system Text, host Host) !RealGitRepository {
	available := if system.present { system.value.clone() } else if bundled.present { bundled.value.clone() } else { return error('no git binary available') }
	parent := path_parent(dotgit, native_path_style())
	if parent == '' && dotgit.starts_with('/') { return error('.git has no parent') }
	metadata := host.metadata(dotgit, true) or { Metadata{} }
	has_working_directory := metadata.is_file || path_file_name(dotgit, native_path_style()) == '.git'
	working_directory := if has_working_directory { some_text(normalize_git_metadata_path(parent.clone())!) } else { Text{} }
	git_dir := if metadata.is_file { read_worktree_git_dir(&host, dotgit, &parent)! } else { normalize_git_metadata_path(dotgit.clone())! }
	commondir_path := join_path(&git_dir, 'commondir')
	common_metadata := host.metadata(&commondir_path, true) or { Metadata{} }
	common_dir := if common_metadata.is_file { read_common_git_dir(&host, &commondir_path, &git_dir)! } else { git_dir.clone() }
	shared data := HelpData{}
	return RealGitRepository{git_dir: git_dir, common_dir: common_dir, working_directory_path: working_directory,
		system_git_binary_path: system, any_git_binary_path: available, host: host,
		trusted: arc.new_atomic(false), help_output: arc.new(HelpCache{data: data})}
}

// Function-scoped trim views keep the borrow and its owner together through
// fallible normalization; no borrowed slice escapes either helper.
fn read_worktree_git_dir(host &Host, dotgit &string, parent &string) !string {
	content := host.read_text(dotgit) or { return error('reading .git worktree file: ${err.msg()}') }
	if !content.present || !content.value.starts_with('gitdir: ') { return error("expected .git file to start with 'gitdir: '") }
	path_text := content.value[8..].trim(rust_whitespace)
	return normalize_git_metadata_path(join_path(parent, path_text.clone()))
}

fn read_common_git_dir(host &Host, commondir_path &string, git_dir &string) !string {
	content := host.read_text(commondir_path) or { return error('reading commondir file: ${err.msg()}') }
	if !content.present { return error('reading commondir file: file not found') }
	path_text := content.value.trim(rust_whitespace)
	return normalize_git_metadata_path(join_path(git_dir, path_text.clone()))
}

// repository.rs adapted L934-L935
// Returns the absolute path to the repository. For worktrees, this will be the path to the
// worktree's gitdir within the main repository (typically `.git/worktrees/<name>`).
// end repository.rs adapted L934-L935
pub fn (repo &RealGitRepository) path() string { return repo.git_dir.clone() }
pub fn (repo &RealGitRepository) main_repository_path() string { return repo.common_dir.clone() }
pub fn (repo &RealGitRepository) working_directory() !string {
	if !repo.working_directory_path.present { return error('bare repositories do not have a working directory') }
	return repo.working_directory_path.value.clone()
}
pub fn (repo &RealGitRepository) command_directory() string {
	if repo.working_directory_path.present { return repo.working_directory_path.value.clone() }
	return repo.git_dir.clone()
}
pub fn (repo &RealGitRepository) git_binary_in_worktree() !GitBinary {
	return GitBinary.new(repo.any_git_binary_path.clone(), repo.working_directory()!, repo.path(), repo.host.clone(), repo.is_trusted())
}
pub fn (repo &RealGitRepository) git_binary() GitBinary {
	return GitBinary.new(repo.any_git_binary_path.clone(), repo.command_directory(), repo.path(), repo.host.clone(), repo.is_trusted())
}
pub fn (repo &RealGitRepository) set_trusted(trusted bool) { repo.trusted.store(trusted) }
pub fn (repo &RealGitRepository) is_trusted() bool { return repo.trusted.load() }
pub fn (repo &RealGitRepository) git_binary_path() Text { return some_text(repo.any_git_binary_path.clone()) }
pub fn repository_debug() string { return 'dyn GitRepository<...>'.to_owned() }

pub fn (repo &RealGitRepository) edit_ref(edit RefEdit) ! {
	git := repo.git_binary()
	defer { drop_owned(git) }
	args := edit.into_args()
	git.run(&args)!
}

pub fn (repo &RealGitRepository) any_git_binary_help_output() string {
	cache := repo.help_output.get()
	mut cached := Text{}
	rlock cache.data { cached = cache.data.output.clone() }
	if cached.present { return cached.value.clone() }
	git := repo.git_binary()
	defer { drop_owned(git) }
	output := git.run(&['help', '-a']) or { ''.to_owned() }
	lock cache.data { cache.data.output = some_text(output.clone()) }
	return output
}

pub fn get_git_committer(host &Host, bundled_application bool) !GitCommitter {
	core := host.core.get()
	mut binary := 'git'.to_owned()
	$if macos {
		if bundled_application {
			bundled := core.api.auxiliary_git(core.id)
			if bundled.present { binary = bundled.value.clone() }
		}
	}
	home := core.api.home_directory(core.id)!
	git := GitBinary.new(binary, home.clone(), join_path(&home, '.git'), host.clone(), true)
	defer { drop_owned(git) }
	mut name := Text{}
	mut email := Text{}
	if value := git.run(&['config', '--global', 'user.name']) { name = some_text(value) }
	if value := git.run(&['config', '--global', 'user.email']) { email = some_text(value) }
	return GitCommitter{name: name, email: email}
}

pub fn (repo &RealGitRepository) output(args &[]string, env &map[string]string, in_worktree bool, executor Executor) !Output {
	git := if in_worktree { repo.git_binary_in_worktree()! } else { repo.git_binary() }
	defer { drop_owned(git) }
	mut command := git.build_command(args)
	for key, value in env { command.env[key.clone()] = value.clone() }
	command.executor = executor
	return repo.host.execute(&command)
}

// repository.rs adapted L1404-L1405
// `commit` reaches here as whatever the user typed, so it can name
// a branch that also names a path in the working tree.
// end repository.rs adapted L1404-L1405
pub fn (repo &RealGitRepository) show(commit string) !CommitDetails {
	git := repo.git_binary()
	defer { drop_owned(git) }
	command := git.build_command(&['show', '--no-patch', '--format=%H%x00%B%x00%at%x00%ae%x00%an%x00', commit.clone(), '--'])
	output := repo.host.execute(&command)!
	text := strict_utf8(&output.stdout)!
	fields := text.split('\x00')
	if fields.len != 6 { return error('unexpected git-show output for ${commit}: ${text}') }
	return CommitDetails{sha: fields[0].clone(), message: fields[1].clone(),
		commit_timestamp: strconv.parse_int(fields[2], 10, 64)!,
		author_email: fields[3].clone(), author_name: fields[4].clone()}
}

pub fn (repo &RealGitRepository) reset(commit string, mode ResetMode, env map[string]string) ! {
	flag := if mode == .mixed { '--mixed' } else { '--soft' }
	output := repo.output(&['reset', flag, commit.clone()], &env, true, .background)!
	ensure_output(&output, 'Failed to reset')!
}

// repository.rs adapted L901-L905
// Restores `paths` in the working tree.
//
// With `a present commit`, both the index and the working tree are reset to the
// commit's version, discarding staged and unstaged changes. With `an absent value`, only
// the working tree is restored from the index, so staged changes are kept.
// end repository.rs adapted L901-L905
pub fn (repo &RealGitRepository) checkout_files(commit Text, paths []RepoPath, env map[string]string) ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	if paths.len == 0 { return }
	mut args := ['checkout']
	if commit.present { args << commit.value.clone() }
	args << '--'
	for path in paths { args << path.as_unix_str() }
	mut command := git.build_command(&args)
	for key, value in env { command.env[key.clone()] = value.clone() }
	output := repo.host.execute(&command)!
	ensure_output(&output, 'Failed to checkout files')!
}

pub fn (repo &RealGitRepository) load_blob_content(oid Oid) ![]u8 {
	git := repo.git_binary()
	defer { drop_owned(git) }
	command := git.build_command(&['cat-file', 'blob', oid.str()])
	output := repo.host.execute(&command)!
	checked_output(&output)!
	return output.stdout.clone()
}

pub fn (repo &RealGitRepository) load_commit_template() !GitCommitTemplate {
	working_directory := repo.working_directory()!
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	command := git.build_command(&['config', '--get', 'commit.template'])
	output := repo.host.execute(&command) or { return error('failed to run git config --get commit.template: ${err.msg()}') }
	raw_path := lossy_utf8(&output.stdout).trim(rust_whitespace)
	if output.status != 0 || raw_path == '' { return GitCommitTemplate{} }
	core := repo.host.core.get()
	mut path := raw_path.clone()
	if raw_path.starts_with('~/') {
		home := core.api.home_directory(core.id)!
		tail := raw_path[2..]
		path = join_path(&home, tail.clone())
	} else if !path_absolute(&raw_path) { path = join_path(&working_directory, raw_path.clone()) }
	metadata := repo.host.metadata(&path, true) or { Metadata{} }
	if !metadata.is_file { repo.host.log('failed to read commit template: not a file'); return GitCommitTemplate{} }
	template := repo.host.read_text(&path) or { repo.host.log('failed to read commit template: ${err.msg()}'); return GitCommitTemplate{} }
	if !template.present || template.value.trim(rust_whitespace) == '' { return GitCommitTemplate{} }
	return GitCommitTemplate{present: true, template: template.value.clone()}
}

pub fn (repo &RealGitRepository) set_index_text(path RepoPath, content Bytes, env map[string]string, is_executable bool) ! {
	git := repo.git_binary()
	defer { drop_owned(git) }
	mode := if is_executable { '100755' } else { '100644' }
	name := path.as_unix_str()
	if content.present {
		mut command := git.build_command(&['hash-object', '-w', '--stdin', '--path', name.clone()])
		command.stdin = .pipe
		for key, value in env { command.env[key.clone()] = value.clone() }
		mut child := spawn_process(&repo.host, &command)!
		defer { drop_owned(child) }
		child.write(&content.value)!
		child.flush()!
		child.close_input()
		output := child.wait()!
		checked_output(&output)!
		sha := strict_utf8(&output.stdout)!.trim(rust_whitespace)
		updated := repo.output(&['update-index', '--add', '--cacheinfo', mode, sha.clone(), name.clone()], &env, false, .background)!
		ensure_output(&updated, 'Failed to stage')!
	} else {
		output := repo.output(&['update-index', '--force-remove', '--', name.clone()], &env, false, .background)!
		ensure_output(&output, 'Failed to unstage')!
	}
}

// repository.rs adapted L811-L811
// Returns the URL of all remotes.
// end repository.rs adapted L811-L811
pub fn (repo &RealGitRepository) remote_urls() map[string]string {
	git := repo.git_binary()
	defer { drop_owned(git) }
	stdout := git.run(&['remote', '-v']) or { return map[string]string{} }
	return parse_remote_urls(&stdout)
}

// repository.rs adapted L804-L804
// Returns the URL of the remote with the given name.
// end repository.rs adapted L804-L804
pub fn (repo &RealGitRepository) remote_url(name &string) Text {
	urls := repo.remote_urls()
	if *name !in urls { return Text{} }
	return some_text(urls[*name].clone())
}

pub fn (repo &RealGitRepository) head_sha() Text {
	shas := repo.revparse_batch(['HEAD']) or { return Text{} }
	if shas.len == 0 { return Text{} }
	return shas[0].clone()
}

// repository.rs adapted L779-L781
// Returns the contents of an entry in the repository's index, or an absent value if there is no entry for the given path.
//
// Also returns `an absent value` for symlinks.
// end repository.rs adapted L779-L781
pub fn (repo &RealGitRepository) load_index_text(path RepoPath) Bytes {
	results := repo.load_revisions([':${path.as_unix_str()}']) or { return Bytes{} }
	if results.len == 0 { return Bytes{} }
	return results[results.len - 1].clone()
}

// repository.rs adapted L787-L789
// Returns the contents of an entry in the repository's HEAD, or an absent value if HEAD does not exist or has no entry for the given path.
//
// Also returns `an absent value` for symlinks.
// end repository.rs adapted L787-L789
pub fn (repo &RealGitRepository) load_committed_text(path RepoPath) Bytes {
	results := repo.load_revisions(['HEAD:${path.as_unix_str()}']) or { return Bytes{} }
	if results.len == 0 { return Bytes{} }
	return results[results.len - 1].clone()
}

pub fn (repo &RealGitRepository) merge_message() Text {
	path := join_path(&repo.git_dir, 'MERGE_MSG')
	metadata := repo.host.metadata(&path, true) or { return Text{} }
	if !metadata.is_file { return Text{} }
	return repo.host.read_text(&path) or { Text{} }
}

pub fn (repo &RealGitRepository) status(prefixes &[]RepoPath) !GitStatus {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	args := git_status_args(prefixes)
	command := git.build_command(&args)
	output := repo.host.execute(&command)!
	ensure_output(&output, 'git status failed')!
	text := lossy_utf8(&output.stdout)
	core := repo.host.core.get()
	return core.api.parse_status(core.id, &text)
}

pub fn (repo &RealGitRepository) check_access() ! {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	git.run(&['rev-parse'])!
}

pub fn default_check_access() ! {}
pub fn default_git_binary_path() Text { return Text{} }
