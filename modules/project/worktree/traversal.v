// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub fn (progress &TraversalProgress) count(files bool, dirs bool, ignored bool) int {
	if files && dirs {
		return if ignored { progress.total_count } else { progress.non_ignored_count }
	}
	if files { return if ignored { progress.file_count } else { progress.non_ignored_file_count } }
	if dirs {
		return if ignored {
			progress.total_count - progress.file_count
		} else {
			progress.non_ignored_count - progress.non_ignored_file_count
		}
	}
	return 0
}

pub fn traversal_progress_zero() TraversalProgress { return default_traversal_progress() }

pub fn default_traversal_progress() TraversalProgress { return TraversalProgress{} }

pub fn (mut progress TraversalProgress) add_summary(summary EntrySummary) {
	progress.max_path = summary.max_path
	progress.total_count += summary.count
	progress.non_ignored_count += summary.non_ignored_count
	progress.file_count += summary.file_count
	progress.non_ignored_file_count += summary.non_ignored_file_count
}

pub fn (mut progress TraversalProgress) add_path_summary(summary PathSummary) {
	progress.max_path = summary.max_path
}

pub fn new_traversal(snapshot Snapshot, files bool, dirs bool, ignored bool, path string) Traversal {
	mut traversal := Traversal{
		source:          snapshot.clone()
		ordered:         snapshot.sorted_entries()
		include_files:   files
		include_dirs:    dirs
		include_ignored: ignored
	}
	for traversal.index < traversal.ordered.len {
		entry := traversal.ordered[traversal.index].clone()
		if compare_paths(entry.path, path) >= 0 && traversal.accepts(entry.clone()) { break }
		traversal.index++
	}
	return traversal
}

fn (traversal &Traversal) accepts(entry Entry) bool {
	return (traversal.include_files || !entry.is_file()) && (traversal.include_dirs || !entry.is_dir())
		&& (traversal.include_ignored || !entry.is_ignored || entry.is_always_included)
}

pub fn (mut traversal Traversal) advance() bool { return traversal.advance_by(1) }

pub fn (mut traversal Traversal) advance_by(count int) bool {
	mut remaining := count
	if remaining <= 0 { return traversal.index < traversal.ordered.len }
	for traversal.index < traversal.ordered.len {
		traversal.index++
		if traversal.index < traversal.ordered.len && traversal.accepts(traversal.ordered[traversal.index]) {
			remaining--
			if remaining == 0 { return true }
		}
	}
	return false
}

pub fn (mut traversal Traversal) advance_to_sibling() bool {
	for traversal.index < traversal.ordered.len {
		path := traversal.ordered[traversal.index].path.clone()
		for traversal.index < traversal.ordered.len && path_starts_with(traversal.ordered[traversal.index].path, path) {
			traversal.index++
		}
		if traversal.index < traversal.ordered.len && traversal.accepts(traversal.ordered[traversal.index]) {
			return true
		}
	}
	return false
}

pub fn (mut traversal Traversal) back_to_parent() bool {
	entry := traversal.entry() or { return false }
	parent := path_parent(entry.path) or { return false }
	for index, candidate in traversal.ordered {
		if compare_paths(candidate.path, parent) >= 0 {
			traversal.index = index
			return true
		}
	}
	traversal.index = traversal.ordered.len
	return false
}

pub fn (traversal &Traversal) entry() ?Entry {
	if traversal.index < traversal.ordered.len { return traversal.ordered[traversal.index].clone() }
	return none
}

pub fn (traversal &Traversal) snapshot() Snapshot { return traversal.source.clone() }

pub fn (traversal &Traversal) start_offset() int {
	mut count := 0
	for i in 0 .. traversal.index { if traversal.accepts(traversal.ordered[i]) { count++ } }
	return count
}

pub fn (traversal &Traversal) end_offset() int {
	return traversal.start_offset() + if entry := traversal.entry() {
		if traversal.accepts(entry.clone()) { 1 } else { 0 }
	} else {
		0
	}
}

pub fn (mut traversal Traversal) next() ?Entry {
	entry := traversal.entry() or { return none }
	traversal.advance()
	return entry
}

pub fn (target &PathTarget) cmp_path(other string) int {
	if target.successor { return if path_starts_with(other, target.path) { 1 } else { 0 } }
	return compare_paths(target.path, other)
}

pub fn (target &PathTarget) cmp(progress PathProgress) int {
	return target.cmp_path(progress.max_path)
}

pub fn (target &PathTarget) cmp_traversal(progress TraversalProgress) int {
	return target.cmp_path(progress.max_path)
}

pub fn (target &PathTarget) cmp_git_progress(progress TraversalProgress) int {
	return target.cmp_path(progress.max_path)
}

pub fn traversal_target_path(path string) TraversalTarget {
	return TraversalTarget{ path_target: PathTarget{ path: path } }
}

pub fn traversal_target_successor(path string) TraversalTarget {
	return TraversalTarget{ path_target: PathTarget{ path: path, successor: true } }
}

pub fn (target &TraversalTarget) cmp_progress(progress TraversalProgress) int {
	if !target.is_count { return target.path_target.cmp_path(progress.max_path) }
	count := progress.count(target.include_files, target.include_dirs, target.include_ignored)
	return if target.count < count {
		-1
	} else if target.count > count {
		1
	} else {
		0
	}
}

pub fn (target &TraversalTarget) cmp(progress TraversalProgress) int {
	return target.cmp_progress(progress)
}

pub fn (target &TraversalTarget) cmp_path_summary(progress TraversalProgress) int {
	return target.cmp_progress(progress)
}

pub fn (mut iter ChildEntriesIter) next() ?Entry {
	if entry := iter.traversal.entry() {
		if path_starts_with(entry.path, iter.parent_path) {
			iter.traversal.advance_to_sibling()
			return entry
		}
	}
	return none
}
