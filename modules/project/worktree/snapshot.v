// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

pub fn new_snapshot(id u64, root_name string, abs_path string, path_style gitstore.PathStyle) Snapshot {
	return Snapshot{
		worktree_id:     id
		root_label:      root_name
		root_path:       abs_path
		style:           path_style
		root_char_bag:   char_bag_for_path(CharBag{}, root_name.clone())
		current_scan_id: 1
	}
}

pub fn (snapshot &Snapshot) id() u64 { return snapshot.worktree_id }

pub fn (snapshot &Snapshot) abs_path() string { return snapshot.root_path.clone() }

pub fn (snapshot &Snapshot) root_repo_common_dir() ?string { return snapshot.common_dir }

pub fn (snapshot &Snapshot) root_repo_is_linked_worktree() bool { return snapshot.linked_worktree }

pub fn (snapshot &Snapshot) root_repo_work_directory() ?string {
	return snapshot.repo_work_directory
}

pub fn (snapshot &Snapshot) root_repo_source_common_dir() ?string {
	return snapshot.source_common_dir
}

pub fn (snapshot &Snapshot) root_name() string { return snapshot.root_label.clone() }

pub fn (snapshot &Snapshot) root_name_str() string { return snapshot.root_label.clone() }

pub fn (snapshot &Snapshot) scan_id() u64 { return snapshot.current_scan_id }

pub fn (snapshot &Snapshot) path_style() gitstore.PathStyle { return snapshot.style }

pub fn (snapshot &Snapshot) sorted_entries() []Entry {
	mut result := []Entry{cap: snapshot.entries_by_path.len}
	for _, entry in snapshot.entries_by_path { result << entry.clone() }
	result.sort_with_compare(fn (a &Entry, b &Entry) int { return compare_paths(a.path, b.path) })
	return result
}

pub fn (snapshot &Snapshot) summary() EntrySummary {
	mut summary := default_entry_summary()
	for entry in snapshot.sorted_entries() { summary.add_summary(entry.summary()) }
	return summary
}

pub fn (snapshot &Snapshot) build_initial_update(project_id u64, worktree_id u64) UpdateWorktree {
	mut entries := []ProtoEntry{cap: snapshot.entries_by_path.len}
	for entry in snapshot.sorted_entries() { entries << entry_to_proto(entry) }
	entries.sort(a.id < b.id)
	return UpdateWorktree{
		project_id:                   project_id
		worktree_id:                  worktree_id
		abs_path:                     snapshot.root_path
		root_name:                    snapshot.root_label
		root_repo_common_dir:         snapshot.common_dir
		root_repo_is_linked_worktree: snapshot.linked_worktree
		updated_entries:              entries
		scan_id:                      snapshot.current_scan_id
		is_last_update:               snapshot.completed_scan_id == snapshot.current_scan_id
	}
}

pub fn (snapshot &Snapshot) work_directory_abs_path(directory WorkDirectory) string {
	return if directory.above_project {
		directory.absolute_path.clone()
	} else {
		snapshot.absolutize(directory.relative_path)
	}
}

pub fn (snapshot &Snapshot) absolutize(path string) string {
	mut result := snapshot.root_path.clone()
	if path.len > 0 {
		for component in path.split('/') {
			if !result.ends_with(snapshot.style.primary_separator()) {
				result += snapshot.style.primary_separator()
			}
			result += component
		}
	}
	return result
}

pub fn (snapshot &Snapshot) contains_entry(id ProjectEntryId) bool {
	return id.value in snapshot.entries_by_id
}

pub fn (mut snapshot Snapshot) insert_entry(proto ProtoEntry, included PathMatcher) !Entry {
	entry := entry_from_proto(snapshot.root_char_bag.clone(), included, proto)!
	if old := snapshot.entries_by_id[entry.id.value] { snapshot.entries_by_path.delete(old.path) }
	snapshot.entries_by_id[entry.id.value] = PathEntry{ id: entry.id, path: entry.path, scan_id: 0 }
	snapshot.entries_by_path[entry.path] = entry.clone()
	return entry
}

pub fn (mut snapshot Snapshot) delete_entry(id ProjectEntryId) ?string {
	removed := snapshot.entries_by_id[id.value] or { return none }
	snapshot.entries_by_id.delete(id.value)
	for entry in snapshot.sorted_entries() {
		if path_starts_with(entry.path, removed.path) {
			snapshot.entries_by_path.delete(entry.path)
			snapshot.entries_by_id.delete(entry.id.value)
		}
	}
	return removed.path.clone()
}

pub fn (mut snapshot Snapshot) update_abs_path(abs_path string, root_name string) {
	snapshot.root_path = abs_path
	if snapshot.root_label != root_name {
		snapshot.root_char_bag = char_bag_for_path(CharBag{}, root_name.clone())
		snapshot.root_label = root_name
	}
}

pub fn (mut snapshot Snapshot) apply_remote_update(update UpdateWorktree, included PathMatcher) {
	if root_name := valid_rel_path(update.root_name) {
		snapshot.update_abs_path(update.abs_path, root_name)
	} else {
		snapshot.logs << err.msg()
	}
	// Resolve every removal against the previous snapshot before applying inserts.
	mut removed_paths := []string{}
	mut removed_ids := update.removed_entries.clone()
	mut entries := []Entry{}
	for id in update.removed_entries {
		if entry := snapshot.entry_for_id(project_entry_id_from_proto(id)) {
			removed_paths << entry.path.clone()
		}
	}
	for proto in update.updated_entries {
		entry := entry_from_proto(snapshot.root_char_bag.clone(), included, proto) or {
			snapshot.logs << err.msg()
			continue
		}
		if old := snapshot.entries_by_id[entry.id.value] { removed_paths << old.path.clone() }
		if old := snapshot.entries_by_path[entry.path] {
			if old.id != entry.id { removed_ids << old.id.value }
		}
		entries << entry
	}
	for path in removed_paths { snapshot.entries_by_path.delete(path) }
	for id in removed_ids { snapshot.entries_by_id.delete(id) }
	for entry in entries {
		snapshot.entries_by_id[entry.id.value] = PathEntry{ id: entry.id, path: entry.path, scan_id: 0 }
		snapshot.entries_by_path[entry.path] = entry.clone()
	}
	if common := update.root_repo_common_dir {
		snapshot.common_dir = common
		snapshot.linked_worktree = update.root_repo_is_linked_worktree
	} else if update.is_last_update {
		snapshot.common_dir = none
		snapshot.linked_worktree = false
	}
	snapshot.current_scan_id = update.scan_id
	if update.is_last_update { snapshot.completed_scan_id = update.scan_id }
}

pub fn (snapshot &Snapshot) entry_count() int { return snapshot.summary().count }

pub fn (snapshot &Snapshot) visible_entry_count() int {
	return snapshot.summary().non_ignored_count
}

pub fn (snapshot &Snapshot) dir_count() int {
	summary := snapshot.summary()
	return summary.count - summary.file_count
}

pub fn (snapshot &Snapshot) visible_dir_count() int {
	summary := snapshot.summary()
	return summary.non_ignored_count - summary.non_ignored_file_count
}

pub fn (snapshot &Snapshot) file_count() int { return snapshot.summary().file_count }

pub fn (snapshot &Snapshot) visible_file_count() int {
	return snapshot.summary().non_ignored_file_count
}

pub fn (snapshot &Snapshot) deferred_scan_dir_count() int {
	return snapshot.summary().deferred_scan_dir_count
}

pub fn (snapshot &Snapshot) traverse_from_offset(files bool, dirs bool, ignored bool, offset int) Traversal {
	mut traversal := new_traversal(snapshot.clone(), files, dirs, ignored, '')
	mut count := 0
	for traversal.index < traversal.ordered.len {
		if traversal.accepts(traversal.ordered[traversal.index]) {
			if count == offset { break }
			count++
		}
		traversal.index++
	}
	return traversal
}

pub fn (snapshot &Snapshot) traverse_from_path(files bool, dirs bool, ignored bool, path string) Traversal {
	return new_traversal(snapshot.clone(), files, dirs, ignored, path)
}

pub fn (snapshot &Snapshot) files(ignored bool, start int) Traversal {
	return snapshot.traverse_from_offset(true, false, ignored, start)
}

pub fn (snapshot &Snapshot) directories(ignored bool, start int) Traversal {
	return snapshot.traverse_from_offset(false, true, ignored, start)
}

pub fn (snapshot &Snapshot) entries(ignored bool, start int) Traversal {
	return snapshot.traverse_from_offset(true, true, ignored, start)
}

pub fn (snapshot &Snapshot) paths() []string {
	return snapshot.sorted_entries().filter(it.path.len > 0).map(it.path.clone())
}

pub fn (snapshot &Snapshot) child_entries(parent string) ChildEntriesIter {
	return snapshot.child_entries_with_options(parent, ChildEntriesOptions{ include_files: true, include_dirs: true, include_ignored: true })
}

pub fn (snapshot &Snapshot) child_entries_with_options(parent string, options ChildEntriesOptions) ChildEntriesIter {
	// Rust constructs a raw cursor with Bias::Right here, rather than using
	// Traversal::new's initial filtering. Subsequent sibling advances apply
	// the options without descending through a filtered directory.
	mut traversal := Traversal{
		source:          snapshot.clone()
		ordered:         snapshot.sorted_entries()
		include_files:   options.include_files
		include_dirs:    options.include_dirs
		include_ignored: options.include_ignored
	}
	for traversal.index < traversal.ordered.len && compare_paths(traversal.ordered[traversal.index].path.clone(), parent.clone()) <= 0 {
		traversal.index++
	}
	return ChildEntriesIter{ parent_path: parent, traversal: traversal }
}

pub fn (snapshot &Snapshot) root_entry() ?Entry {
	entries := snapshot.sorted_entries()
	if entries.len > 0 { return entries[0].clone() }
	return none
}

pub fn (snapshot &Snapshot) root_dir() ?string {
	if entry := snapshot.root_entry() {
		if entry.is_dir() { return snapshot.root_path.clone() }
	}
	return none
}

// Manifest queries only need the entry kind, so avoid cloning the entry.
pub fn (snapshot &Snapshot) entry_is_dir(path &string) ?bool {
	if *path !in snapshot.entries_by_path { return none }
	return snapshot.entries_by_path[*path].is_dir()
}

pub fn (snapshot &Snapshot) entry_for_path(path string) ?Entry {
	if entry := snapshot.entries_by_path[path] { return entry.clone() }
	return none
}

pub fn (snapshot &Snapshot) entry_for_id(id ProjectEntryId) ?Entry {
	index := snapshot.entries_by_id[id.value] or { return none }
	return snapshot.entry_for_path(index.path)
}

pub fn (snapshot &Snapshot) is_path_ignored(path string) bool {
	for ancestor in path_ancestors(path) {
		if entry := snapshot.entry_for_path(ancestor) { return entry.is_ignored }
	}
	return false
}

pub fn (snapshot &Snapshot) resolve_relative_path(path string, home string) string {
	if path.starts_with('~/') { return snapshot.style.join(home, path[2..]) }
	if path == '~' { return home.clone() }
	if rel := native_rel_path(path.clone(), snapshot.style) {
		if native_path_depth(path.clone(), gitstore.PathStyle.local()) > 1 || snapshot.entry_for_path(rel) != none {
			return snapshot.style.join(snapshot.root_path, path)
		}
	}
	return path.clone()
}

pub fn (snapshot &Snapshot) debug_string() string {
	return 'Snapshot { id: ${snapshot.worktree_id}, root_name: ${snapshot.root_label}, entries_by_path: ${snapshot_debug_paths(snapshot)}, entries_by_id: ${snapshot_debug_ids(snapshot)} }'
}

pub fn (snapshot &LocalSnapshot) deref() Snapshot { return snapshot.snapshot.clone() }

// Mutable dereferencing becomes an explicit replace, preventing a mutable
// reference from escaping the owned context while another snapshot is cloned.
pub fn (mut snapshot LocalSnapshot) deref_mut(value Snapshot) { snapshot.snapshot = value }

pub fn (snapshot &LocalSnapshot) relative_path_for_external_abs_path(path string) ?string {
	mut query := path.clone()
	mut keys := snapshot.external_canonical_to_relative.keys()
	style := snapshot.snapshot.style
	keys.sort_with_compare(fn [style] (a &string, b &string) int {
		return compare_native_paths(*a, *b, style)
	})
	for {
		mut predecessor := ?string(none)
		for key in keys {
			if compare_native_paths(key.clone(), query.clone(), style) <= 0 {
				predecessor = key.clone()
			} else {
				break
			}
		}
		canonical := predecessor or { return none }
		relative := snapshot.external_canonical_to_relative[canonical] or { return none }
		if suffix := native_strip_prefix(path.clone(), canonical.clone(), style) {
			rel_path := native_rel_path(suffix, style) or { return none }
			return path_join(relative, rel_path)
		}
		mut ancestor := query.clone()
		for !native_path_starts_with(canonical.clone(), ancestor.clone(), style) {
			ancestor = native_path_parent(ancestor.clone(), style) or { return none }
		}
		query = ancestor
	}
	return none
}

pub fn (snapshot &LocalSnapshot) local_repo_for_work_directory_path(path string) ?LocalRepositoryEntry {
	for _, entry in snapshot.git_repositories {
		if entry.work_directory.path_key().path == path { return entry.clone() }
	}
	return none
}

pub fn (snapshot &LocalSnapshot) build_update(project_id u64, worktree_id u64, changes []ChangedEntry) UpdateWorktree {
	mut update := snapshot.snapshot.build_initial_update(project_id, worktree_id)
	update.updated_entries.clear()
	for change in changes {
		if change.change == .removed {
			update.removed_entries << change.entry_id.value
		} else if entry := snapshot.snapshot.entry_for_id(change.entry_id) {
			update.updated_entries << entry_to_proto(entry)
		}
	}
	update.removed_entries.sort()
	update.updated_entries.sort(a.id < b.id)
	updated_ids := update.updated_entries.map(it.id)
	update.removed_entries = update.removed_entries.filter(it !in updated_ids)
	return update
}

pub fn (snapshot &LocalSnapshot) ancestor_inodes_for_path(path string) []u64 {
	mut inodes := []u64{}
	ancestors := path_ancestors(path)
	for ancestor in ancestors[1..] {
		if entry := snapshot.snapshot.entry_for_path(ancestor) {
			if entry.inode !in inodes { inodes << entry.inode }
		}
	}
	inodes.sort()
	return inodes
}
