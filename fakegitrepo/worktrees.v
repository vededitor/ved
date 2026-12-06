// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import encoding.utf8

fn (repo &FakeGitRepository) load_text(path &string) !string {
	bytes := repo.host().read_file(path)!
	if !utf8.validate(bytes.data, bytes.len) { return error('file is not valid UTF-8: ${*path}') }
	return bytes.bytestr()
}

fn (repo &FakeGitRepository) write_text(path &string, text &string) ! {
	bytes := text.bytes()
	repo.host().write_file(path, &bytes, false)!
}

pub fn (repo &FakeGitRepository) find_worktree_entry_dir_by_path(path &string) ?string {
	worktrees := join_component(&repo.paths.common_dir_path, 'worktrees')
	entries := repo.host().read_dir(&worktrees) or {
		drop_owned(err)
		return none
	}
	for entry in entries {
		if entry.error.present { break }
		gitdir := join_component(&entry.path, 'gitdir')
		content := repo.load_text(&gitdir) or {
			drop_owned(err)
			continue
		}
		trimmed := content.trim(rust_whitespace)
		worktree := parent_path(&trimmed)
		if worktree == *path { return entry.path.clone() }
	}
	return none
}

fn (repo &FakeGitRepository) common_state() !FakeGitRepositoryState {
	repo.host().git_state_access(&repo.paths.common_dir_path, false)!
	return repo.fs.state_snapshot(&repo.paths.common_dir_path)
}

fn (repo &FakeGitRepository) worktrees_ready() !Reply {
	mut main_path := repo.host().original_repo_path_from_common_dir(&repo.paths.common_dir_path)
	if !main_path.present && repo.paths.repository_dir_path == repo.paths.common_dir_path {
		main_path = some_text(parent_path(&repo.paths.dot_git_path))
	}
	state := repo.common_state()!
	mut all := []Worktree{}
	if main_path.present {
		sha := if 'HEAD' in state.refs { state.refs['HEAD'].clone() } else { '0000000'.to_owned() }
		branch := if state.current_branch_name.present {
			'refs/heads/${state.current_branch_name.value}'
		} else {
			'refs/heads/main'.to_owned()
		}
		all << Worktree{ path: main_path.value.clone(), ref_name: some_text(branch), sha: sha, is_main: true }
	}
	worktrees := join_component(&repo.paths.common_dir_path, 'worktrees')
	entries := repo.host().read_dir(&worktrees) or {
		drop_owned(err)
		return Reply{ worktrees: all }
	}
	for entry in entries {
		if entry.error.present { break }
		head_path := join_component(&entry.path, 'HEAD')
		head := repo.load_text(&head_path) or {
			drop_owned(err)
			continue
		}
		gitdir := join_component(&entry.path, 'gitdir')
		content := repo.load_text(&gitdir) or {
			drop_owned(err)
			continue
		}
		ref_name := if head.starts_with('ref: ') {
			some_text(head[5..].trim(rust_whitespace))
		} else {
			Text{}
		}
		sha := if ref_name.present && ref_name.value in state.refs {
			state.refs[ref_name.value].clone()
		} else {
			head.trim(rust_whitespace)
		}
		trimmed := content.trim(rust_whitespace)
		all << Worktree{ path: parent_path(&trimmed), ref_name: ref_name, sha: sha }
	}
	return Reply{ worktrees: all }
}

fn (repo &FakeGitRepository) worktree_created_at_ready(path &string) !Reply {
	metadata := repo.host().metadata(path)!
	if !metadata.present { return Reply{} }
	dotgit := join_component(path, '.git')
	content := repo.load_text(&dotgit) or {
		drop_owned(err)
		return error('failed to read ${dotgit}')
	}
	if !content.starts_with('gitdir:') { return error('worktree .git file missing gitdir pointer') }
	pointer := content[7..].trim(rust_whitespace)
	gitdir := join_path(path, &pointer)
	directory := repo.host().metadata(&gitdir)!
	if !directory.present { return error('missing worktree git dir ${gitdir}') }
	return Reply{ time: OptionalTime{ present: true, nanoseconds: directory.mtime_nanoseconds } }
}

fn (repo &FakeGitRepository) create_worktree_ready(target &CreateWorktreeTarget, path &string) !Reply {
	create := target.kind == .new_branch
	attached := target.kind != .detached
	repo.host().git_state_access(&repo.paths.dot_git_path, false)!
	state := repo.fs.state_snapshot(&repo.paths.dot_git_path)!
	if attached {
		if create && target.branch_name in state.branches {
			return error("a branch named '${target.branch_name}' already exists")
		}
		if !create && target.branch_name !in state.branches {
			return error("no branch named '${target.branch_name}' exists")
		}
	}
	mut sha := if target.base_sha.present {
		target.base_sha.value.clone()
	} else {
		'fake-sha'.to_owned()
	}
	if target.kind == .existing_branch {
		ref_name := 'refs/heads/${target.branch_name}'
		if ref_name in state.refs {
			sha = state.refs[ref_name].clone()
		} else {
			sha = 'fake-sha'
		}
	}
	repo.host().create_dir(path)!
	mut entry_name := if attached { target.branch_name.clone() } else { file_name(path) }
	if !attached && entry_name.len == 0 { entry_name = 'detached' }
	base := join_component(&repo.paths.common_dir_path, 'worktrees')
	entry := join_path(&base, &entry_name)
	repo.host().create_dir(&entry)!
	head := if attached { 'ref: refs/heads/${target.branch_name}' } else { sha.clone() }
	head_path := join_component(&entry, 'HEAD')
	repo.write_text(&head_path, &head)!
	common_path := join_component(&entry, 'commondir')
	repo.write_text(&common_path, &repo.paths.common_dir_path)!
	dotgit := join_component(path, '.git')
	gitdir := join_component(&entry, 'gitdir')
	repo.write_text(&gitdir, &dotgit)!
	content := 'gitdir: ${entry}'
	repo.write_text(&dotgit, &content)!
	if create {
		repo.host().git_state_access(&repo.paths.dot_git_path, true)!
		mut guard := repo.fs.states.lock()
		mut registry := unsafe { guard.get() }
		if repo.paths.dot_git_path !in registry.states {
			guard.drop()
			return error('no git state at ${repo.paths.dot_git_path}')
		}
		mut value := unsafe { &registry.states[repo.paths.dot_git_path] }
		value.refs['refs/heads/${target.branch_name}'] = sha.clone()
		value.branches[target.branch_name] = true
		guard.drop()
		repo.host().git_state_changed(&repo.paths.dot_git_path)
	}
	return Reply{}
}

fn (repo &FakeGitRepository) remove_worktree_ready(path &string, force bool) !Reply {
	if !force {
		state := repo.common_state()!
		if *path in state.worktrees_requiring_force_delete {
			return error("fatal: '${*path}' contains modified or untracked files, use --force to delete it")
		}
	}
	dotgit := join_component(path, '.git')
	mut entry := ''.to_owned()
	if content := repo.load_text(&dotgit) {
		if !content.starts_with('gitdir:') { return error('invalid .git file in worktree') }
		entry = content[7..].trim(rust_whitespace)
	} else {
		drop_owned(err)
		entry = repo.find_worktree_entry_dir_by_path(path) or { return error('no worktree found at path: ${*path}') }
	}
	repo.host().remove_dir(path, RemoveOptions{ recursive: true, ignore_if_not_exists: true })!
	repo.host().remove_dir(&entry, RemoveOptions{ recursive: true })!
	repo.host().git_state_access(&repo.paths.common_dir_path, true)!
	mut guard := repo.fs.states.lock()
	mut registry := unsafe { guard.get() }
	if repo.paths.common_dir_path !in registry.states {
		guard.drop()
		return error('no git state at ${repo.paths.common_dir_path}')
	}
	registry.states[repo.paths.common_dir_path].worktrees_requiring_force_delete.delete(*path)
	guard.drop()
	repo.host().git_state_changed(&repo.paths.common_dir_path)
	return Reply{}
}

fn (repo &FakeGitRepository) rename_worktree_ready(old_path &string, new_path &string) !Reply {
	dotgit := join_component(old_path, '.git')
	content := repo.load_text(&dotgit) or {
		drop_owned(err)
		return error('no worktree found at path: ${*old_path}')
	}
	if !content.starts_with('gitdir:') { return error('invalid .git file in worktree') }
	entry := content[7..].trim(rust_whitespace)
	repo.host().rename(old_path, new_path, RenameOptions{ create_parents: true })!
	new_dotgit := join_component(new_path, '.git')
	gitdir := join_component(&entry, 'gitdir')
	repo.write_text(&gitdir, &new_dotgit)!
	pointer := 'gitdir: ${entry}'
	repo.write_text(&new_dotgit, &pointer)!
	repo.host().git_state_access(&repo.paths.common_dir_path, true)!
	// The sibling FakeFs validates the registration even for an empty mutation.
	state := repo.fs.state_snapshot(&repo.paths.common_dir_path)!
	drop_owned(state)
	repo.host().git_state_changed(&repo.paths.common_dir_path)
	return Reply{}
}

fn (repo &FakeGitRepository) checkout_files_ready(request &Request) !Reply {
	contents := repo.execute_state(request)!
	root := parent_path(&repo.paths.dot_git_path)
	for i, path in request.paths {
		absolute := join_path(&root, &path)
		repo.host().write_file(&absolute, &contents.byte_values[i].value, false)!
	}
	return Reply{}
}

fn (repo &FakeGitRepository) stage_files(paths &[]string) map[string]WorkingFile {
	root := parent_path(&repo.paths.dot_git_path)
	mut working := map[string]WorkingFile{}
	for path in *paths {
		absolute := join_path(&root, &path)
		if content := repo.host().read_file(&absolute) {
			working[path] = WorkingFile{ content: content }
		} else {
			drop_owned(err)
		}
	}
	return working
}

fn (repo &FakeGitRepository) create_archive_checkpoint_ready() !Reply {
	staged := repo.host().random_oid().str()
	unstaged := repo.host().random_oid().str()
	root := parent_path(&repo.paths.repository_dir_path)
	id := repo.host().entry(&root)!
	mut entry := own_native(&repo.fs.runtime, .snapshot, id)
	defer { entry.drop() }
	mut guard := repo.checkpoints.lock()
	mut registry := unsafe { guard.get() }
	registry.entries[staged] = entry.clone()
	registry.entries[unstaged] = entry.clone()
	guard.drop()
	return Reply{ checkpoint: Checkpoint{ staged_sha: staged, unstaged_sha: unstaged } }
}

fn (repo &FakeGitRepository) restore_archive_checkpoint_ready(unstaged &string) !Reply {
	oid := parse_oid(unstaged) or {
		drop_owned(err)
		return error('failed to parse unstaged SHA as Oid')
	}
	key := oid.str()
	mut guard := repo.checkpoints.lock()
	defer { guard.drop() }
	if key !in guard.get().entries { return error('invalid checkpoint: ${key}') }
	root := parent_path(&repo.paths.repository_dir_path)
	repo.host().insert_entry(&root, guard.get().entries[key].get().id)!
	return Reply{}
}

pub struct CommitDataReader implements Owned, Drop {
mut:
	fs           FakeFs @[required]
	dot_git_path string
}

pub fn (repo &FakeGitRepository) commit_data_reader() !CommitDataReader {
	return CommitDataReader{ fs: repo.fs.clone(), dot_git_path: repo.paths.dot_git_path.clone() }
}

pub fn (reader &CommitDataReader) read(oid Oid) !CommitData {
	reader.fs.runtime.get().host().git_state_access(&reader.dot_git_path, false)!
	mut guard := reader.fs.states.lock()
	defer { guard.drop() }
	if reader.dot_git_path !in guard.get().states {
		return error('no git state at ${reader.dot_git_path}')
	}
	state := unsafe { &guard.get().states[reader.dot_git_path] }
	sha := oid.str()
	if sha !in state.commit_data { return error('graph commit data not found for ${sha}') }
	entry := unsafe { &state.commit_data[sha] }
	if !entry.success { return error('simulated commit data read failure for ${sha}') }
	return entry.data.clone()
}

@[markused]
pub fn (mut reader CommitDataReader) drop() {
	reader.fs.drop()
	reader.dot_git_path = ''
}
