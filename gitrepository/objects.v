// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

pub fn read_commit_blob(process &Process) !LoadedCommitObject {
	info := process.read_line()!
	size_text := info.trim_right('\r\n')
	size := parse_size(&size_text) or { return error('invalid object size output from cat-file ${info}') }
	bytes := process.read_exact(size)!
	process.read_exact(1)!
	core := process.host.core.get()
	binary := is_binary_content(&bytes) || core.api.decode_binary_header(core.id, &bytes)
	return LoadedCommitObject{present: true, content: bytes, is_binary: binary}
}

pub fn load_commit_object(object CommitDiffObject, process &Process) !LoadedCommitObject {
	if !object.present { return LoadedCommitObject{} }
	if object.kind == .gitlink {
		return LoadedCommitObject{present: true, content: 'Subproject commit ${object.oid.str()}\n'.bytes()}
	}
	return read_commit_blob(process)
}

pub fn read_shallow_file(host &Host, path &string) !Text {
	return host.read_text(path) or { return error('reading shallow file: ${err.msg()}') }
}

pub fn is_shallow_boundary_commit(git &GitBinary, path &string, commit &string) !bool {
	contents := read_shallow_file(&git.host, path)!
	if !contents.present { return false }
	oid := git.run(&['rev-parse', '--verify', '${*commit}^{commit}']) or { return error('resolving commit for shallow boundary check: ${err.msg()}') }
	for line in contents.value.split_into_lines() { if line.trim(rust_whitespace) == oid.trim(rust_whitespace) { return true } }
	return false
}

// repository.rs adapted L1500-L1500
// git-show outputs `/`-delimited paths even on Windows.
// end repository.rs adapted L1500-L1500
pub fn (repo &RealGitRepository) load_commit(commit string, ignore_shallow_boundary bool) !CommitDiff {
	git := repo.git_binary()
	defer { drop_owned(git) }
	shallow_path := join_path(&repo.common_dir, 'shallow')
	if !ignore_shallow_boundary && is_shallow_boundary_commit(&git, &shallow_path, &commit)! {
		return CommitDiff{is_shallow_boundary: true}
	}
	mut show := git.build_command(&['show', '--format=', '-z', '--no-renames', '--raw', '--no-abbrev', '--first-parent', commit.clone(), '--'])
	show.stdin = .null_stream
	output := repo.host.execute(&show) or { return error('starting git show process: ${err.msg()}') }
	ensure_output(&output, 'git show failed')!
	text := lossy_utf8(&output.stdout)
	core := repo.host.core.get()
	changes := core.api.parse_raw_diff(core.id, &text)!
	mut command := git.build_command(&['cat-file', '--batch=%(objectsize)'])
	command.stdin = .pipe
	mut process := spawn_process(&repo.host, &command) or { return error('starting git cat-file process: ${err.msg()}') }
	defer { drop_owned(process) }
	mut files := []CommitFile{}
	for change in changes {
		path := RepoPath.new(&change.path) or { repo.host.log(err.msg()); continue }
		objects := [change.new_object, change.old_object]
		mut has_blobs := false
		for object in objects {
			if object.present && object.kind == .blob {
				oid := object.oid.str()
				process.write_line(&oid)!
				has_blobs = true
			}
		}
		if has_blobs { process.flush()! }
		new_object := load_commit_object(change.new_object, &process)!
		old_object := load_commit_object(change.old_object, &process)!
		binary := new_object.is_binary || old_object.is_binary
		files << CommitFile{path: path, is_binary: binary,
			old_content: Bytes{present: old_object.present, value: old_object.content.clone()},
			new_content: Bytes{present: new_object.present, value: new_object.content.clone()}}
	}
	process.close_input()
	return CommitDiff{files: files}
}

// repository.rs adapted L814-L814
// Resolve a list of refs to SHAs.
// end repository.rs adapted L814-L814
// repository.rs adapted L1799-L1799
// In an octopus merge, git cat-file still only outputs the first sha from MERGE_HEAD.
// end repository.rs adapted L1799-L1799
pub fn (repo &RealGitRepository) revparse_batch(revisions []string) ![]Text {
	git := repo.git_binary()
	defer { drop_owned(git) }
	mut command := git.build_command(&['cat-file', '--batch-check=%(objectname)'])
	command.stdin = .pipe
	mut process := spawn_process(&repo.host, &command)!
	defer { drop_owned(process) }
	for revision in revisions { process.write_line(&revision)! }
	process.flush()!
	process.close_input()
	output := process.wait()!
	text := strict_utf8(&output.stdout)!
	mut shas := []Text{}
	for line in text.split_into_lines() {
		if line.ends_with('missing') { shas << Text{} } else { shas << some_text(line.clone()) }
	}
	// cat-file reports only the first SHA for an octopus MERGE_HEAD.
	if shas.len != revisions.len { return error('unexpected number of shas') }
	return shas
}

// repository.rs adapted L1824-L1825
// `git` blocks once an unread stderr pipe fills, for example with one ambiguity
// warning per `HEAD` lookup when `refs/tags/HEAD` exists.
// end repository.rs adapted L1824-L1825
pub fn (repo &RealGitRepository) load_revisions(revisions []string) ![]Bytes {
	git := repo.git_binary()
	defer { drop_owned(git) }
	if revisions.len == 0 { return []Bytes{} }
	for revision in revisions {
		if revision.contains('\n') { return error('revision spec ${revision} contains a newline and cannot be passed to git cat-file --batch') }
	}
	mut command := git.build_command(&['cat-file', '--batch'])
	command.stdin = .pipe
	// Discard ambiguity warnings: an undrained stderr pipe can deadlock cat-file.
	command.stderr = .null_stream
	command.kill_on_drop = true
	mut process := spawn_process(&repo.host, &command)!
	defer { drop_owned(process) }
	mut results := []Bytes{}
	for revision in revisions {
		process.write_line(&revision)!
		process.flush()!
		header := process.read_line()!
		parts := header.trim(rust_whitespace).split(' ')
		if parts.len > 0 && parts[parts.len - 1] == 'missing' {
			results << Bytes{}
		} else if parts.len == 3 {
			size := parse_size(&parts[2])!
			content := process.read_exact(size)!
			process.read_exact(1)!
			if parts[1] == 'blob' { results << some_bytes(content) } else { results << Bytes{} }
		} else { return error('invalid cat-file header: ${header}') }
	}
	process.close_input()
	process.wait()!
	return results
}

// repository.rs adapted L1999-L2002
// Files the diff reports as deleted but that exist on disk
// (deleted from the index or from a commit, then recreated).
// `git diff` compares them against the index, so compare their
// disk contents against the merge base ourselves.
// end repository.rs adapted L1999-L2002
pub fn (repo &RealGitRepository) diff_tree(request DiffTreeType) !TreeDiff {
	git := repo.git_binary_in_worktree()!
	defer { drop_owned(git) }
	args := match request.kind {
		.merge_base { ['diff-tree', '-r', '-z', '--abbrev=64', '--no-renames', '--merge-base', request.base.clone(), request.head.clone(), '--'] }
		.merge_base_with_worktree { ['diff', '--raw', '-z', '--abbrev=64', '--no-renames', '--merge-base', request.base.clone(), '--'] }
		.since { ['diff-tree', '-r', '-z', '--abbrev=64', '--no-renames', request.base.clone(), request.head.clone(), '--'] }
	}
	command := git.build_command(&args)
	output := repo.host.execute(&command)!
	ensure_output(&output, 'git diff-tree failed')!
	core := repo.host.core.get()
	stdout := lossy_utf8(&output.stdout)
	mut tree := core.api.parse_tree_diff(core.id, &stdout)!
	if request.kind != .merge_base_with_worktree || !repo.working_directory_path.present { return tree }
	mut has_deleted := false
	for _, entry in tree.entries { if entry.kind == .deleted { has_deleted = true; break } }
	if !has_deleted { return tree }
	status_args := git_status_args(&[]RepoPath{})
	status_command := git.build_command(&status_args)
	status_output := repo.host.execute(&status_command)!
	ensure_output(&status_output, 'git status failed')!
	status_text := lossy_utf8(&status_output.stdout)
	status := core.api.parse_status(core.id, &status_text)!
	mut recreated := map[string]Oid{}
	for path, file in status.entries {
		if file.kind != .untracked && !(file.kind == .tracked && file.index_status == .deleted && file.worktree_status == .added) { continue }
		if path in tree.entries && tree.entries[path].kind == .deleted { recreated[path.clone()] = tree.entries[path].old }
	}
	if recreated.len == 0 { return tree }
	base_command := git.build_command(&['merge-base', request.base.clone(), 'HEAD'])
	base_output := repo.host.execute(&base_command)!
	ensure_output(&base_output, 'git merge-base failed')!
	merge_base := lossy_utf8(&base_output.stdout).trim(rust_whitespace)
	for path, old in recreated {
		full_path := join_path(&repo.working_directory_path.value, path.clone())
		metadata := repo.host.metadata(&full_path, false) or { continue }
		if !metadata.exists { continue }
		base_entry_command := git.build_command(&['ls-tree', merge_base.clone(), '--', path.clone()])
		base_entry := repo.host.execute(&base_entry_command)!
		if base_entry.status != 0 { continue }
		base_text := lossy_utf8(&base_entry.stdout)
		base_fields := split_whitespace(&base_text, false)
		if base_fields.len == 0 { continue }
		mut current_mode := '100644'.to_owned()
		if metadata.is_symlink { current_mode = '120000'.to_owned() }
		else {
			$if !windows { if metadata.mode & 0o111 != 0 { current_mode = '100755'.to_owned() } }
		}
		if current_mode != base_fields[0] { tree.entries[path.clone()] = TreeDiffEntry{kind: .modified, old: old}; continue }
		mut hash_output := Output{}
		if metadata.is_symlink {
			target := core.api.read_link(core.id, &full_path)!
			mut hash_command := git.build_command(&['hash-object', '--stdin'])
			hash_command.stdin = .pipe
			mut child := spawn_process(&repo.host, &hash_command)!
			defer { drop_owned(child) }
			bytes := target.bytes()
			child.write(&bytes)!
			child.flush()!
			child.close_input()
			hash_output = child.wait()!
		} else {
			hash_command := git.build_command(&['hash-object', '--path=${path}', '--', full_path.clone()])
			hash_output = repo.host.execute(&hash_command)!
		}
		if hash_output.status != 0 { continue }
		oid := lossy_utf8(&hash_output.stdout).trim(rust_whitespace)
		if oid == old.str() { tree.entries.delete(path) }
		else { tree.entries[path.clone()] = TreeDiffEntry{kind: .modified, old: old} }
	}
	return tree
}
