// SPDX-License-Identifier: GPL-3.0-or-later
module diffmultibuffer

import modules.project.lsplogstore as native

// RelPath's comparison ranks '/' before every other byte, including NUL.
// Plain string order would not preserve its component-wise ordering.
pub fn compare_path(left &string, right &string) int {
	limit := if left.len < right.len { left.len } else { right.len }
	for i in 0 .. limit {
		a := (*left)[i]
		b := (*right)[i]
		if a == b { continue }
		ra := if a == `/` { u16(0) } else { u16(a) + 1 }
		rb := if b == `/` { u16(0) } else { u16(b) + 1 }
		return if ra < rb { -1 } else { 1 }
	}
	return if left.len < right.len {
		-1
	} else if left.len > right.len {
		1
	} else {
		0
	}
}

fn valid_relative(path &string) bool {
	if path.len == 0 { return true }
	if path.starts_with('/') { return false }
	for component in path.split('/') { if component in ['', '.', '..'] { return false } }
	return true
}

/// Computes a stable [`PathKey`] for a buffer in the project diff.
///
/// The key is an intrinsic function of the file's own repo path and status; it
/// never depends on which other buffers happen to be present in the
/// multibuffer. This is required because the multibuffer uses the path key both
/// to order excerpts and to identify which excerpts belong to a given buffer, so
/// a key that shifted as files were added or removed would break that identity.
///
/// Status grouping is encoded in the `sort_prefix`, and the within-group order
/// is encoded in the (possibly synthetic) path so that `PathKey`'s natural
/// ordering reproduces the git panel's order. The path here is only ever used
/// for sorting and multibuffer identity; the path shown in the UI comes from the
/// buffer's own `File`.
pub fn project_diff_path_key(repo &native.Entity, repo_path &string, status FileStatus, mut host Host) PathKey {
	settings := host.settings()
	conflict := settings.group_by == .status && host.had_conflict(repo, repo_path)
	return path_key_for(settings, conflict, repo_path, status)
}

pub fn path_key_for(settings Settings, had_conflict bool, repo_path &string, status FileStatus) PathKey {
	prefix := if settings.group_by != .status {
		tracked_sort_prefix
	} else if had_conflict {
		conflict_sort_prefix
	} else if status.is_created() {
		new_sort_prefix
	} else {
		tracked_sort_prefix
	}
	return PathKey{ sort_prefix: prefix, path: project_diff_sort_path(repo_path, settings.tree_view, settings.sort_by) }
}

pub fn project_diff_sort_path(repo_path &string, tree_view bool, sort_by SortBy) string {
	if tree_view { return tree_sort_path(repo_path) }
	return if sort_by == .path { repo_path.clone() } else { name_sort_path(repo_path) }
}

/// Builds a synthetic path that sorts by file name first, falling back to the
/// full path to keep the key unique per file.
pub fn name_sort_path(repo_path &string) string {
	if repo_path.len == 0 { return repo_path.clone() }
	components := repo_path.split('/')
	file_name := components.last()
	synthetic := '${file_name}/${*repo_path}'
	return if valid_relative(&synthetic) { synthetic } else { repo_path.clone() }
}

/// Builds a synthetic path whose natural component-wise ordering reproduces a
/// folder-first tree order. Each directory component is prefixed with a NUL
/// byte, which can never appear in a real path component and sorts before every
/// printable character, so at each level directories sort before files.
pub fn tree_sort_path(repo_path &string) string {
	components := repo_path.split('/')
	if components.len <= 1 { return repo_path.clone() }
	last := components.len - 1
	mut synthetic := ''
	for index, component in components {
		if index > 0 { synthetic += '/' }
		if index < last { synthetic += '\x00' }
		synthetic += component
	}
	return if valid_relative(&synthetic) { synthetic } else { repo_path.clone() }
}
