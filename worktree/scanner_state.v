// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub fn (state &BackgroundScannerState) enqueue_scan_dir(abs_path string, entry Entry, fs &FsBridge) ?ScanJob {
	ignore_stack := state.snapshot.ignore_stack_for_abs_path(abs_path.clone(), true, fs)
	mut inodes := state.snapshot.ancestor_inodes_for_path(entry.path.clone())
	if entry.inode in inodes { return none }
	inodes << entry.inode
	return ScanJob{
		abs_path:        abs_path
		path:            entry.path
		ignore_stack:    ignore_stack
		ancestor_inodes: inodes
		is_external:     entry.is_external
	}
}

pub fn (mut state BackgroundScannerState) reuse_entry_id(mut entry Entry) {
	mtime := entry.mtime or { return }
	if id := state.reused_entry_id(entry.path, entry.inode, mtime) { entry.id = id }
}

pub fn (mut state BackgroundScannerState) entry_id_for(mut next_id EntryCounter, path string, metadata Metadata) ProjectEntryId {
	if id := state.reused_entry_id(path, metadata.inode, metadata.mtime) { return id }
	return new_project_entry_id(mut next_id)
}

pub fn (mut state BackgroundScannerState) reused_entry_id(path string, inode u64, mtime i64) ?ProjectEntryId {
	if removed := state.removed_entries.take_by_path(path.clone(), inode) { return removed.id }
	if entry := state.snapshot.snapshot.entry_for_path(path.clone()) {
		if entry.inode == inode { return entry.id }
	}
	if removed := state.removed_entries.take_by_inode(inode) {
		if removed.mtime == ?i64(mtime) || removed.path == path { return removed.id }
		return none
	}
	if entry := state.snapshot.snapshot.entry_for_path(path.clone()) { return entry.id }
	return none
}

pub fn (mut state BackgroundScannerState) insert_entry(entry Entry, fs &FsBridge, watcher Watcher) Entry {
	result := state.snapshot.insert_entry(entry, fs)
	if path_name(result.path) == '.git' { state.insert_git_repository(result.path, fs, watcher) }
	return result
}

fn (mut state BackgroundScannerState) mark_changed(path string) {
	if path !in state.changed_paths {
		state.changed_paths << path.clone()
		state.changed_paths.sort_with_compare(fn (a &string, b &string) int {
			return compare_paths(*a, *b)
		})
	}
}

pub fn (mut state BackgroundScannerState) populate_dir(parent string, entries []Entry, ignore ?IgnoreRule) {
	mut parent_entry := state.snapshot.snapshot.entry_for_path(parent) or {
		state.snapshot.snapshot.logs << 'populating a directory ${parent} that has been removed'
		return
	}
	if parent_entry.kind in [.pending_dir, .unloaded_dir] {
		parent_entry.kind = .dir
	} else if parent_entry.kind != .dir {
		return
	}
	if rule := ignore {
		abs_path := state.snapshot.snapshot.absolutize(parent)
		state.snapshot.ignores_by_parent_abs_path[abs_path] = IgnoreRecord{ rule: rule }
	}
	state.scanned_dirs[parent_entry.id.value] = true
	state.snapshot.snapshot.entries_by_path[parent] = parent_entry
	for entry in entries {
		state.snapshot.snapshot.entries_by_path[entry.path] = entry.clone()
		state.snapshot.snapshot.entries_by_id[entry.id.value] = PathEntry{ id: entry.id, path: entry.path, scan_id: state.snapshot.snapshot.current_scan_id }
	}
	state.mark_changed(parent)
}

pub fn (mut state BackgroundScannerState) remove_path_from_snapshot_and_unwatch(path string, watcher Watcher, preserve bool, fs &FsBridge) {
	removed := state.remove_path_from_snapshot(path.clone(), !preserve)
	state.unwatch_path(watcher, path, removed, preserve, fs)
}

pub fn (mut state BackgroundScannerState) unwatch_path(watcher Watcher, path string, removed []string, preserve bool, fs &FsBridge) {
	mut preserved := []string{}
	if preserve {
		for _, repo in state.snapshot.git_repositories {
			preserved << repo.common_dir_abs_path.clone()
			preserved << repo.repository_dir_abs_path.clone()
		}
	}
	for abs_path in removed {
		if abs_path !in preserved {
			watcher.remove(abs_path, fs) or { state.snapshot.snapshot.logs << err.msg() }
		}
	}
	for canonical, relative in state.snapshot.external_canonical_to_relative.clone() {
		if path_starts_with(relative, path) {
			if canonical !in preserved {
				watcher.remove(canonical.clone(), fs) or { state.snapshot.snapshot.logs << err.msg() }
			}
			state.snapshot.external_canonical_to_relative.delete(canonical)
		}
	}
}

pub fn (mut state BackgroundScannerState) remove_path_from_snapshot(path string, prune_repositories bool) []string {
	mut removed_dirs := []string{}
	mut removed_ids := []u64{}
	for entry in state.snapshot.snapshot.sorted_entries() {
		if !path_starts_with(entry.path, path) { continue }
		state.snapshot.snapshot.entries_by_path.delete(entry.path)
		if entry.is_dir() {
			removed_dirs << state.watched_dir_abs_paths_by_entry_id[entry.id.value] or { state.snapshot.snapshot.absolutize(entry.path) }
			state.watched_dir_abs_paths_by_entry_id.delete(entry.id.value)
		}
		state.removed_entries.insert(entry.clone())
		if path_name(entry.path) == '.gitignore' {
			parent := state.snapshot.snapshot.absolutize(path_parent(entry.path) or { '' })
			if record := state.snapshot.ignores_by_parent_abs_path[parent] {
				mut next := record.clone()
				next.needs_update = true
				state.snapshot.ignores_by_parent_abs_path[parent] = next
			}
		}
		removed_ids << entry.id.value
	}
	for id in removed_ids {
		state.snapshot.snapshot.entries_by_id.delete(id)
		if prune_repositories { state.snapshot.git_repositories.delete(id) }
	}
	return removed_dirs
}

pub fn (mut state BackgroundScannerState) insert_git_repository(dot_git_path string, fs &FsBridge, watcher Watcher) {
	parent := path_parent(dot_git_path.clone()) or { return }
	if '.git' in parent.split('/') { return }
	abs_path := state.snapshot.snapshot.absolutize(dot_git_path)
	state.insert_git_repository_for_path(WorkDirectory{ relative_path: parent }, abs_path, fs, watcher) or { state.snapshot.snapshot.logs << err.msg() }
}

pub fn (mut state BackgroundScannerState) insert_git_repository_for_path(directory WorkDirectory, dot_git string, fs &FsBridge, watcher &Watcher) !LocalRepositoryEntry {
	entry := state.snapshot.snapshot.entry_for_path(directory.path_key().path) or { return error('working directory ${directory.path_key().path} not indexed') }
	work_path := state.snapshot.snapshot.work_directory_abs_path(directory.clone())
	paths := discover_git_paths(dot_git.clone(), fs)
	watcher.add(paths.common_dir.clone(), fs) or { state.snapshot.snapshot.logs << err.msg() }
	watcher.add(paths.git_dir.clone(), fs) or { state.snapshot.snapshot.logs << err.msg() }
	watch_git_dir_subdirectories(paths.common_dir.clone(), fs, watcher.clone())
	if !paths_component_equal(paths.git_dir.clone(), paths.common_dir.clone(), fs.style) {
		watch_git_dir_subdirectories(paths.git_dir.clone(), fs, watcher.clone())
	}
	mut source := ?string(none)
	if directory.path_key().path.len == 0 {
		startup_source := state.snapshot.snapshot.source_common_dir
		state.snapshot.snapshot.source_common_dir = none
		watch_delta_source_inputs(paths.common_dir.clone(), fs, watcher.clone()) or { state.snapshot.snapshot.logs << err.msg() }
		if discovered := discover_delta_source_common_dir(paths.common_dir.clone(), fs) {
			source = discovered.value
		} else {
			state.snapshot.snapshot.logs << err.msg()
			mut known := ?KnownRepositoryPaths(none)
			if existing := state.snapshot.git_repositories[entry.id.value] {
				known = KnownRepositoryPaths{ common_dir: existing.common_dir_abs_path, source_common_dir: existing.source_common_dir_abs_path }
			}
			mut root_known := ?KnownRepositoryPaths(none)
			if common := state.snapshot.snapshot.common_dir {
				root_known = KnownRepositoryPaths{ common_dir: common, source_common_dir: startup_source }
			}
			source = source_common_dir_after_failed_discovery(known, root_known, paths.common_dir.clone())
		}
	}
	git_scan := if existing := state.snapshot.git_repositories[entry.id.value] {
		existing.git_dir_scan_id
	} else {
		u64(0)
	}
	repository := LocalRepositoryEntry{
		work_directory_id:          entry.id
		work_directory:             directory
		work_directory_abs_path:    work_path
		git_dir_scan_id:            git_scan
		dot_git_abs_path:           dot_git
		common_dir_abs_path:        paths.common_dir
		repository_dir_abs_path:    paths.git_dir
		source_common_dir_abs_path: source
	}
	state.snapshot.git_repositories[entry.id.value] = repository.clone()
	return repository
}

pub fn merge_event_roots(changed_paths []string, event_roots []EventRoot) []EventRoot {
	mut result := []EventRoot{}
	mut i := 0
	mut j := 0
	for i < changed_paths.len && j < event_roots.len {
		comparison := compare_paths(changed_paths[i], event_roots[j].path)
		if comparison < 0 {
			result << EventRoot{ path: changed_paths[i] }
			i++
		} else if comparison == 0 {
			result << event_roots[j].clone()
			i++
			j++
		} else {
			result << event_roots[j].clone()
			j++
		}
	}
	for i < changed_paths.len {
		result << EventRoot{ path: changed_paths[i] }
		i++
	}
	for j < event_roots.len {
		result << event_roots[j].clone()
		j++
	}
	return result
}

pub fn build_diff(phase BackgroundScannerPhase, old_snapshot Snapshot, new_snapshot Snapshot, roots []EventRoot) []ChangedEntry {
	mut changes := []ChangedEntry{}
	old_entries := old_snapshot.sorted_entries()
	new_entries := new_snapshot.sorted_entries()
	mut old_index := 0
	mut new_index := 0
	mut loaded_dir := ?string(none)
	for root in roots {
		for old_index < old_entries.len && compare_paths(old_entries[old_index].path, root.path) < 0 {
			old_index++
		}
		for new_index < new_entries.len && compare_paths(new_entries[new_index].path, root.path) < 0 {
			new_index++
		}
		for old_index < old_entries.len || new_index < new_entries.len {
			if old_index < old_entries.len && new_index < new_entries.len {
				old := old_entries[old_index]
				new := new_entries[new_index]
				if compare_paths(old.path, root.path) > 0 && compare_paths(new.path, root.path) > 0
					&& !path_starts_with(old.path, root.path) && !path_starts_with(new.path, root.path) {
					break
				}
				comparison := compare_paths(old.path, new.path)
				if comparison < 0 {
					changes << ChangedEntry{ path: old.path, entry_id: old.id, change: .removed }
					old_index++
					continue
				}
				if comparison == 0 {
					if phase == .events_received_during_initial_scan {
						if old.id != new.id {
							changes << ChangedEntry{ path: old.path, entry_id: old.id, change: .removed }
						}
						changes << ChangedEntry{ path: new.path, entry_id: new.id, change: .added_or_updated }
					} else if old.id != new.id {
						changes << ChangedEntry{ path: old.path, entry_id: old.id, change: .removed }
						changes << ChangedEntry{ path: new.path, entry_id: new.id, change: .added }
					} else if old != new {
						if old.kind.is_unloaded() { loaded_dir = new.path.clone() }
						changes << ChangedEntry{
							path:     new.path
							entry_id: new.id
							change:   if old.kind.is_unloaded() {
								.loaded
							} else {
								.updated
							}
						}
					} else if root.was_rescanned {
						changes << ChangedEntry{ path: new.path, entry_id: new.id, change: .updated }
					}
					old_index++
					new_index++
					continue
				}
			} else if old_index < old_entries.len {
				old := old_entries[old_index]
				changes << ChangedEntry{ path: old.path, entry_id: old.id, change: .removed }
				old_index++
				continue
			}
			new := new_entries[new_index]
			newly_loaded := phase == .initial_scan || if dir := loaded_dir {
				path_starts_with(new.path, dir)
			} else {
				false
			}
			changes << ChangedEntry{
				path:     new.path
				entry_id: new.id
				change:   if newly_loaded {
					.loaded
				} else {
					.added
				}
			}
			new_index++
		}
	}
	return changes
}
