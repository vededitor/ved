// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync.arc
import encoding.utf8

struct IgnoreMatchers implements Drop {
mut:
	values []arc.Arc[NativeLease]
}

@[markused]
fn (mut ignores IgnoreMatchers) drop() {
	for ignores.values.len > 0 {
		mut matcher := ignores.values.pop()
		matcher.drop()
	}
	ignores.values = []arc.Arc[NativeLease]{}
}

fn (repo &FakeGitRepository) working_files(with_ignores bool, omit_git bool) map[string]WorkingFile {
	root := parent_path(&repo.paths.dot_git_path)
	mut ignores := IgnoreMatchers{}
	if with_ignores {
		mut directory := root.clone()
		for {
			ignore_path := join_component(&directory, '.gitignore')
			if content := repo.host().read_file(&ignore_path) {
				if utf8.validate(content.data, content.len) {
					text := content.bytestr()
					lines := text.split_into_lines()
					if id := repo.host().build_ignore(&directory, &lines) {
						ignores.values << own_native(&repo.fs.runtime, .ignore_matcher, id)
					} else {
						drop_owned(err)
					}
				}
			} else {
				drop_owned(err)
			}
			if directory.len == 0 || directory == '/' { break }
			directory = parent_path(&directory)
		}
	}
	defer { ignores.drop() }
	return repo.collect_working_files(&root, &ignores.values, omit_git)
}

fn (repo &FakeGitRepository) collect_working_files(root &string, ignores &[]arc.Arc[NativeLease], omit_git bool) map[string]WorkingFile {
	mut result := map[string]WorkingFile{}
	files := repo.host().files()
	for path in files {
		relative := relative_path(&path, root) or { continue }
		if !valid_repo_path(&relative) { continue }
		mut ignored := path_starts_component(&relative, '.git')
		if omit_git && ignored { continue }
		for matcher in ignores {
			match repo.host().match_ignore(matcher.get().id, &path, false) {
				.none {}
				.ignore { ignored = true }
				.whitelist { break }
			}
		}
		content := repo.host().read_file(&path) or {
			drop_owned(err)
			continue
		}
		result[relative] = WorkingFile{ content: content.clone(), ignored: ignored }
	}
	return result.clone()
}

pub fn (repo &FakeGitRepository) status(prefixes &[]string) Task {
	request := Request{ kind: .status, paths: prefixes.clone(), working: repo.working_files(true, false) }
	value := repo.execute_state(&request) or {
		return Task{ request: Request{ kind: .status }, ready_errors: [err] }
	}
	return Task{ request: Request{ kind: .status }, buffer: [value] }
}

fn path_union(state &FakeGitRepositoryState, working &map[string]WorkingFile) map[string]bool {
	mut paths := map[string]bool{}
	for path, _ in state.head_contents { paths[path] = true }
	for path, _ in state.index_contents { paths[path] = true }
	for path, _ in working { paths[path] = true }
	return paths
}

fn calculate_status(state &FakeGitRepositoryState, request &Request) Reply {
	paths := path_union(state, &request.working)
	mut entries := []StatusEntry{}
	for path, _ in paths {
		mut included := false
		for prefix in request.paths {
			if path_starts_with(&path, &prefix) {
				included = true
				break
			}
		}
		if !included { continue }
		head := path in state.head_contents
		index := path in state.index_contents
		fs := path in request.working
		mut status := FileStatus{}
		if path in state.unmerged_paths {
			status = FileStatus{ kind: .unmerged, unmerged: state.unmerged_paths[path] }
		} else if head && index {
			status = FileStatus{
				kind:            .tracked
				index_status:    if state.head_contents[path] == state.index_contents[path] {
					.unmodified
				} else {
					.modified
				}
				worktree_status: if !fs {
					.deleted
				} else if request.working[path].content == state.index_contents[path] {
					.unmodified
				} else {
					.modified
				}
			}
		} else if head {
			status = FileStatus{
				kind:            .tracked
				index_status:    .deleted
				worktree_status: if fs {
					.added
				} else {
					.deleted
				}
			}
		} else if index {
			status = FileStatus{
				kind:            .tracked
				index_status:    .added
				worktree_status: if !fs {
					.deleted
				} else if request.working[path].content == state.index_contents[path] {
					.unmodified
				} else {
					.modified
				}
			}
		} else if fs {
			if request.working[path].ignored { continue }
			status = FileStatus{ kind: .untracked }
		} else {
			panic('unreachable Git status combination')
		}
		if status.kind == .tracked && status.index_status == .unmodified && status.worktree_status == .unmodified {
			continue
		}
		entries << StatusEntry{ path: path.clone(), status: status }
	}
	entries.sort(a.path < b.path)
	return Reply{ status: entries }
}

fn tree_diff(state &FakeGitRepositoryState, request &Request) !Reply {
	mut paths := map[string]bool{}
	for path, _ in state.merge_base_contents { paths[path] = true }
	for path, _ in state.head_contents { paths[path] = true }
	for path, _ in state.index_contents { paths[path] = true }
	mut entries := map[string]TreeDiffStatus{}
	for path, _ in paths {
		old := path in state.merge_base_contents
		new := if request.diff_tree == .merge_base_with_worktree {
			path in request.working
		} else {
			path in state.head_contents
		}
		if old && new {
			oid := state.merge_base_contents[path]
			key := oid.str()
			if key !in state.oids { return error('merge-base blob is missing') }
			unchanged := if request.diff_tree == .merge_base_with_worktree {
				state.oids[key] == request.working[path].content
			} else {
				state.oids[key] == state.head_contents[path]
			}
			if unchanged { continue }
			entries[path] = TreeDiffStatus{ kind: .modified, old: oid }
		} else if old {
			entries[path] = TreeDiffStatus{ kind: .deleted, old: state.merge_base_contents[path] }
		} else if new {
			entries[path] = TreeDiffStatus{ kind: .added }
		}
	}
	return Reply{ tree_diff: entries }
}

pub fn count_lines(bytes &[]u8) u32 {
	if bytes.len == 0 { return 0 }
	mut count := u32(0)
	for c in *bytes { if c == `\n` { count++ } }
	if bytes[bytes.len - 1] != `\n` { count++ }
	return count
}

pub fn matches_prefixes(path &string, prefixes &[]string) bool {
	if prefixes.len == 0 { return true }
	for prefix in *prefixes { if prefix == '.' || path_starts_with(path, &prefix) { return true } }
	return false
}

fn diff_stat_snapshot(state &FakeGitRepositoryState, request &Request) Reply {
	mut paths := map[string]bool{}
	if request.diff_stat == .head_to_index {
		for path, _ in state.head_contents { paths[path] = true }
		for path, _ in state.index_contents { paths[path] = true }
	} else if request.diff_stat == .head_to_worktree {
		for path, _ in state.head_contents { paths[path] = true }
		for path, _ in request.working { if path in state.index_contents { paths[path] = true } }
	} else {
		for path, _ in state.index_contents { paths[path] = true }
	}
	mut entries := []DiffStatEntry{}
	for path, _ in paths {
		if !matches_prefixes(&path, &request.paths) { continue }
		old := if request.diff_stat == .index_to_worktree {
			if path in state.index_contents {
				some_bytes(state.index_contents[path].clone())
			} else {
				Bytes{}
			}
		} else {
			if path in state.head_contents {
				some_bytes(state.head_contents[path].clone())
			} else {
				Bytes{}
			}
		}
		new := if request.diff_stat == .head_to_index {
			if path in state.index_contents {
				some_bytes(state.index_contents[path].clone())
			} else {
				Bytes{}
			}
		} else {
			if path in request.working {
				some_bytes(request.working[path].content.clone())
			} else {
				Bytes{}
			}
		}
		if old.present && new.present && old.value == new.value { continue }
		if !old.present && !new.present { continue }
		entries << DiffStatEntry{
			path:    path.clone()
			added:   if new.present {
				count_lines(&new.value)
			} else {
				0
			}
			deleted: if old.present { count_lines(&old.value) } else { 0 }
		}
	}
	entries.sort(a.path < b.path)
	return Reply{ diff_stats: entries }
}
