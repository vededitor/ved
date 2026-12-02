// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

// project.rs adapted L6876:C219
// Identifies a project group by a set of paths the workspaces in this group
// end project.rs adapted L6876:C219
// project.rs adapted L6877:C220
// have.
// end project.rs adapted L6877:C220
// project.rs adapted L6878:C221
// Source paragraph separator.
// end project.rs adapted L6878:C221
// project.rs adapted L6879:C222
// Paths are mapped to their main worktree path first so we can group
// end project.rs adapted L6879:C222
// project.rs adapted L6880:C223
// workspaces by main repos.
// end project.rs adapted L6880:C223
// project.rs adapted L6883:C224
// The paths of the main worktrees for this project group.
// end project.rs adapted L6883:C224
// project.rs adapted L6889:C225
// Creates a new `ProjectGroupKey` with the given path list.
// end project.rs adapted L6889:C225
// project.rs adapted L6890:C226
// Source paragraph separator.
// end project.rs adapted L6890:C226
// project.rs adapted L6891:C227
// The path list should point to the git main worktree paths for a project.
// end project.rs adapted L6891:C227
pub fn ProjectGroupKey.new(host []RemoteConnection, paths []string) ProjectGroupKey {
	return ProjectGroupKey{ paths: paths, remote: host }
}

pub fn ProjectGroupKey.from_project(project &Project) ProjectGroupKey {
	paths := project.worktree_paths()
	return ProjectGroupKey{ paths: paths.main_worktree_paths.clone(), remote: project.remote_connection_options() }
}

pub fn ProjectGroupKey.from_worktree_paths(paths &WorktreePaths, host []RemoteConnection) ProjectGroupKey {
	return ProjectGroupKey{ paths: paths.main_worktree_paths.clone(), remote: host }
}

pub fn (key &ProjectGroupKey) path_list() []string { return key.paths.clone() }

pub fn (key &ProjectGroupKey) host() []RemoteConnection { return key.remote.clone() }

pub fn (key &ProjectGroupKey) matches_identity(other &ProjectGroupKey) bool {
	mut left_paths := key.paths.clone()
	mut right_paths := other.paths.clone()
	left_paths.sort()
	right_paths.sort()
	if left_paths != right_paths || key.remote.len != other.remote.len { return false }
	return key.remote.len == 0 || key.remote[0].identity == other.remote[0].identity
}

pub fn path_suffix(path &string, detail int) string {
	mut text := path.clone()
	$if windows {
		text = text.replace('\\', '/')
	}
	mut parts := []string{}
	for part in text.split('/') {
		if part !in ['', '.', '..'] {
			$if windows {
				if part.len == 2 && part[1] == `:` { continue }
			}
			parts << part.clone()
		}
	}
	start := if parts.len > detail + 1 { parts.len - detail - 1 } else { 0 }
	return parts[start..].join('/')
}

// project.rs adapted L6926:C228
// Strip a `.git` extension for display (bare clones like `foo.git`
// end project.rs adapted L6926:C228
// project.rs adapted L6927:C229
// should display as `foo`, matching the titlebar).
// end project.rs adapted L6927:C229
pub fn (key &ProjectGroupKey) display_name(details &map[string]int) string {
	mut names := []string{}
	for path in key.paths {
		detail := (*details)[path] or { 0 }
		// Bare foo.git clones display as foo, matching the window title.
		display := if path.ends_with('.git') { path[..path.len - 4].clone() } else { path.clone() }
		suffix := path_suffix(&display, detail)
		if suffix.len > 0 { names << suffix }
	}
	return if names.len == 0 { 'Empty Workspace' } else { names.join(', ') }
}

pub fn (project &Project) project_group_key() ProjectGroupKey {
	return ProjectGroupKey.from_project(project)
}

// project.rs adapted L6977:C230
// Only consider directories.
// end project.rs adapted L6977:C230
// project.rs adapted L6979:C231
// Only consider files.
// end project.rs adapted L6979:C231
// project.rs adapted L6981:C232
// Consider directories and files.
// end project.rs adapted L6981:C232
pub fn (set &PathMatchCandidateSet) id() u64 { return set.snapshot.id }

pub fn (set &PathMatchCandidateSet) len() int {
	mut count := 0
	for entry in set.snapshot.entries { if set.accepts(&entry) { count++ } }
	return count
}

fn (set &PathMatchCandidateSet) accepts(entry &Entry) bool {
	return (set.include_ignored || !entry.ignored) && match set.candidates_kind {
		.files { !entry.is_dir }
		.directories { entry.is_dir }
		.entries { true }
	}
}

pub fn (set &PathMatchCandidateSet) prefix() string {
	return if set.snapshot.root_is_file || set.include_root_name {
		set.snapshot.root_name.clone()
	} else {
		''
	}
}

pub fn (set &PathMatchCandidateSet) root_is_file() bool { return set.snapshot.root_is_file }

pub fn (set &PathMatchCandidateSet) path_style() PathStyle { return set.snapshot.path_style }

pub fn (set &PathMatchCandidateSet) candidates(start int) PathMatchCandidateSetIter {
	mut entries := []Entry{}
	for entry in set.snapshot.entries { if set.accepts(&entry) { entries << entry.clone() } }
	return PathMatchCandidateSetIter{ entries: entries, position: start }
}

pub fn (mut iterator PathMatchCandidateSetIter) next() ?PathMatchCandidate {
	if iterator.position < 0 || iterator.position >= iterator.entries.len { return none }
	entry := &iterator.entries[iterator.position]
	iterator.position++
	return PathMatchCandidate{ is_dir: entry.is_dir, path: entry.path.clone(), char_bag: entry.char_bag.clone() }
}

pub fn (set &PathMatchCandidateSet) nucleo_id() u64 { return set.id() }

pub fn (set &PathMatchCandidateSet) nucleo_len() int { return set.len() }

pub fn (set &PathMatchCandidateSet) nucleo_prefix() string { return set.prefix() }

pub fn (set &PathMatchCandidateSet) nucleo_root_is_file() bool { return set.root_is_file() }

pub fn (set &PathMatchCandidateSet) nucleo_path_style() PathStyle { return set.path_style() }

pub fn (set &PathMatchCandidateSet) nucleo_candidates(start int) PathMatchCandidateSetNucleoIter {
	iterator := set.candidates(start)
	return PathMatchCandidateSetNucleoIter{ entries: iterator.entries.clone(), position: start }
}

pub fn (mut iterator PathMatchCandidateSetNucleoIter) next() ?PathMatchCandidate {
	if iterator.position < 0 || iterator.position >= iterator.entries.len { return none }
	entry := &iterator.entries[iterator.position]
	iterator.position++
	return PathMatchCandidate{ is_dir: entry.is_dir, path: entry.path.clone(), char_bag: entry.char_bag.clone() }
}
