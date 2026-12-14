// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os
import strings

const project_git_interval_ms = 1500
const project_git_timeout_ms = 10_000
const project_git_max_output = 16 * 1024 * 1024

pub enum ProjectGitStatus {
	clean
	ignored
	created
	modified
	deleted
	conflict
}

struct ProjectGitScan implements Owned, Drop {
mut:
	process    &os.Process = unsafe { nil }
	repository string
	output     strings.Builder
	entries    map[string]ProjectGitStatus
	started    i64
	next_scan  i64
	removed_ignore bool
}

@[markused]
fn (mut scan ProjectGitScan) drop() {
	scan.close_process()
	unsafe {
		scan.output.free()
		scan.repository.free()
		scan.entries.free()
	}
}

fn (mut scan ProjectGitScan) close_process() {
	if isnil(scan.process) { return }
	mut process := scan.process
	if process.is_alive() {
		process.signal_kill()
		process.wait()
	}
	unsafe {
		process.free()
		free(process)
		scan.process = nil
	}
}

fn project_git_repository(directory &string) string {
	mut path := directory.clone()
	for path.len > 0 {
		git_dir := os.join_path(path, '.git')
		defer { unsafe { git_dir.free() } }
		if os.exists(git_dir) { return path }
		parent := os.dir(path.clone())
		if parent == path { break }
		path = parent
	}
	return ''.to_owned()
}

fn (mut scan ProjectGitScan) start(directory &string, now i64) bool {
	scan.next_scan = now + project_git_interval_ms
	scan.repository = project_git_repository(directory)
	if scan.repository.len == 0 {
		if scan.entries.len == 0 { return false }
		scan.removed_ignore = true
		scan.entries = map[string]ProjectGitStatus{}
		return true
	}
	mut process := os.new_process('/usr/bin/env'.to_owned())
	process.set_args(['git', '--no-optional-locks', '-c', 'core.fsmonitor=false', '-C',
		directory.clone(), 'status', '--porcelain=v1', '-z', '--untracked-files=all',
		'--ignored=matching', '--find-renames', '--ignore-submodules=dirty', '--', '.'])
	process.set_redirect_stdio()
	process.run()
	scan.process = process
	scan.output.clear()
	scan.started = now
	return false
}

// Start or drain one child without waiting for Git or a large pipe read.
pub fn (mut tree ProjectTree) poll_git_status(now i64, visible bool) bool {
	if tree.root.len == 0 { return false }
	if isnil(tree.git_scan.process) {
		if !visible || now < tree.git_scan.next_scan { return false }
		return tree.git_scan.start(&tree.root, now)
	}
	if now - tree.git_scan.started >= project_git_timeout_ms {
		tree.git_scan.close_process()
		tree.git_scan.output.clear()
		return false
	}
	mut process := tree.git_scan.process
	for _ in 0 .. 16 {
		chunk := process.pipe_read(.stdout) or { break }
		defer { unsafe { chunk.free() } }
		if tree.git_scan.output.len + chunk.len > project_git_max_output {
			tree.git_scan.close_process()
			tree.git_scan.output.clear()
			return false
		}
		tree.git_scan.output.write_string(chunk)
	}
	// Drain diagnostics as well, so a full stderr pipe cannot hold up Git.
	diagnostic := process.stderr_read()
	unsafe { diagnostic.free() }
	if process.is_alive() || process.is_pending(.stdout) { return false }
	success := process.code == 0
	tree.git_scan.close_process()
	if !success {
		tree.git_scan.output.clear()
		if tree.git_scan.entries.len == 0 { return false }
		tree.git_scan.removed_ignore = false
		tree.git_scan.entries = map[string]ProjectGitStatus{}
		return true
	}
	output := tree.git_scan.output.str()
	defer { drop_owned(output) }
	entries := project_git_entries(&output, &tree.git_scan.repository, &tree.root)
	tree.git_scan.removed_ignore = false
	for path, status in tree.git_scan.entries {
		if status == .ignored && entries[path] != .ignored {
			tree.git_scan.removed_ignore = true
			break
		}
	}
	tree.git_scan.entries = entries
	return true
}

// An ignored directory can stand for many files in Git's status output.
pub fn (tree &ProjectTree) git_ignore_removed() bool {
	return tree.git_scan.removed_ignore
}

fn project_git_record(index u8, worktree u8) ProjectGitStatus {
	if index == `U` || worktree == `U` || (index == worktree && index in [`A`, `D`]) {
		return .conflict
	}
	if index == `D` || worktree == `D` { return .deleted }
	if index in [`M`, `T`] || worktree in [`M`, `T`] { return .modified }
	if index in [`A`, `?`] || worktree == `A` { return .created }
	return if index == `!` { .ignored } else { .clean }
}

fn project_git_entries(output &string, repository &string, project &string) map[string]ProjectGitStatus {
	mut entries := map[string]ProjectGitStatus{}
	mut start := 0
	mut rename_source := false
	for end in 0 .. output.len {
		if (*output)[end] != 0 { continue }
		record := &(*output)[start..end]
		start = end + 1
		if rename_source {
			rename_source = false
			continue
		}
		if record.len < 4 { continue }
		index := (*record)[0]
		worktree := (*record)[1]
		// Porcelain v1 -z puts a rename destination before its old name.
		rename_source = index in [`R`, `C`] || worktree in [`R`, `C`]
		status := project_git_record(index, worktree)
		if status == .clean { continue }
		path_end := if (*record)[record.len - 1] == `/` { record.len - 1 } else { record.len }
		relative := &(*record)[3..path_end]
		path := os.join_path(*repository, *relative)
		defer { drop_owned(path) }
		if path.len <= project.len || !path.starts_with(*project)
			|| (!project.ends_with('/') && path[project.len] != `/`) { continue }
		if int(status) > int(entries[path]) { entries[path] = status }
		if status == .ignored { continue }
		for separator := path.len - 1; separator > project.len; separator-- {
			if path[separator] != `/` { continue }
			parent := &path[..separator]
			if int(status) > int(entries[*parent]) { entries[*parent] = status }
		}
	}
	return entries
}

pub fn (tree &ProjectTree) git_status(path &string) ProjectGitStatus {
	status := tree.git_scan.entries[*path]
	if status != .clean || tree.git_scan.entries.len == 0 { return status }
	for separator := path.len - 1; separator > tree.root.len; separator-- {
		if (*path)[separator] != `/` { continue }
		parent := &(*path)[..separator]
		if tree.git_scan.entries[*parent] == .ignored { return .ignored }
	}
	return .clean
}

fn git_ignores_project_file(path &string) bool {
	// Start in the file's directory so Git discovers the closest worktree,
	// including repositories nested inside the open project folder.
	mut process := os.new_process('/usr/bin/env'.to_owned())
	defer { process.close() }
	process.set_args(['git', '-c', 'core.fsmonitor=false', '-C', os.dir(*path), 'check-ignore', '-q', '--',
		'./${os.file_name(*path)}'])
	process.set_redirect_stdio()
	process.wait()
	return process.code == 0
}
