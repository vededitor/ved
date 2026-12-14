// Zed crates/edit_prediction_cli/src/git.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module predictioncligit

import os
import net.urllib

pub struct CommandOutput {
pub:
	success bool
	status string
	stdout string
	stderr string
}
// The host supplies the thread-local shared per-repository mutex, process
// execution with literal args, and managed repository-directory operations.
pub interface GitHost {
mut:
	lock_repo(path &string) !u64
	run_git_process(repo &string, args &[]string) !CommandOutput
	is_dir(path &string) bool
	remove_managed_repo_dir(path &string) !
	create_dir_all(path &string) !
	info(message &string)
}
pub type Unlock = fn (u64)
fn noop(_ u64) {}
pub struct RepoLock implements Drop {
mut:
	id u64
	unlock Unlock = noop
}
pub fn lock_repo(path &string, mut host GitHost, unlock Unlock) !RepoLock {
	return RepoLock{id: host.lock_repo(path)!, unlock: unlock}
}
pub fn (mut guard RepoLock) drop() {
	if guard.id != 0 { guard.unlock(guard.id); guard.id = 0 }
}
pub fn run_git(repo_path &string, args &[]string, mut host GitHost) !string {
	output := host.run_git_process(repo_path, args)!
	if !output.success {
		return error('git ${args.join(" ")} within ${*repo_path} failed with status: ${output.status}\nstderr:\n${output.stderr}\nstdout:\n${output.stdout}')
	}
	return output.stdout.trim_space()
}
pub struct RepoName {
pub:
	owner string
	repo string
}
pub fn parse_repo_url(url &string) !RepoName {
	mut owner := ''
	mut repo := ''
	if url.contains('@') {
		colon := url.index(':') or { return error('expected : in git url') }
		path := (*url)[colon + 1..]
		slash := path.index('/') or { return error('expected / in git url') }
		owner = path[..slash]
		repo = path[slash + 1..]
	} else {
		parsed := urllib.parse(*url)!
		if parsed.path.len == 0 { return error('empty http url') }
		segments := parsed.path.trim_left('/').split('/')
		if segments.len < 1 { return error('expected owner') }
		if segments.len < 2 { return error('expected repo') }
		owner = segments[0].clone()
		repo = segments[1].clone()
	}
	return RepoName{owner: owner, repo: repo.trim_string_right('.git')}
}
pub fn repo_path_for_url(url &string, repos_dir &string) !string {
	name := parse_repo_url(url)!
	// Limit removal and reset to a valid cache subdirectory. The original
	// host path operations must not permit escaping the managed repo root.
	for component in [name.owner.clone(), name.repo.clone()] {
		if component == '' || component in ['.', '..'] || component.contains('/') || component.contains('\\') {
			return error('invalid repository path component')
		}
	}
	return os.join_path(*repos_dir, name.owner, name.repo)
}
pub fn ensure_repo_cloned(repo_url &string, repos_dir &string, mut host GitHost, unlock Unlock) !string {
	repo_path := repo_path_for_url(repo_url, repos_dir)!
	guard := lock_repo(&repo_path, mut host, unlock)!
	// Keep the guard in scope until all repository operations complete.
	// Validate existing repo has correct origin, otherwise remove and re-init.
	mut git_repo_exists := false
	if host.is_dir(&repo_path) {
		remote := ['remote', 'get-url', 'origin']
		if origin := run_git(&repo_path, &remote, mut host) {
			git_repo_exists = origin.trim_space() == *repo_url
		}
		if !git_repo_exists { host.remove_managed_repo_dir(&repo_path) or {} }
	}
	if !git_repo_exists {
		message := 'Cloning ${*repo_url} into ${repo_path}'
		host.info(&message)
		host.create_dir_all(&repo_path)!
		init_args := ['init']
		run_git(&repo_path, &init_args, mut host)!
		remote := ['remote', 'add', 'origin', repo_url.clone()]
		run_git(&repo_path, &remote, mut host) or {}
	}
	// Always fetch to get latest commits
	fetch := ['fetch', '--depth', '1000', 'origin']
	run_git(&repo_path, &fetch, mut host)!
	// Check if we have a valid HEAD, if not checkout FETCH_HEAD
	head := ['rev-parse', 'HEAD']
	run_git(&repo_path, &head, mut host) or {
		// Use reset to set HEAD without needing a branch
		reset := ['reset', '--hard', 'FETCH_HEAD']
		run_git(&repo_path, &reset, mut host)!
	}
	_ = guard.id
	return repo_path
}
pub fn fetch_if_needed(repo_path &string, revision &string, mut host GitHost) !string {
	query := ['rev-parse', '${*revision}^{commit}']
	if sha := run_git(repo_path, &query, mut host) { return sha }
	fetch := ['fetch', '--depth', '1', 'origin', revision.clone()]
	run_git(repo_path, &fetch, mut host) or {
		all := ['fetch', 'origin']
		run_git(repo_path, &all, mut host)!
	}
	return run_git(repo_path, &query, mut host)
}
