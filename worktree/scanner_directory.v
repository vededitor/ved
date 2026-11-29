// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub fn (mut scanner BackgroundScanner) scan_dir(job ScanJob) ! {
	if scanner.settings.is_path_excluded(job.path) {
		scanner.logs << 'skipping excluded directory ${job.path}'
		return
	}
	root := scanner.state.snapshot.snapshot.root_path.clone()
	root_bag := scanner.state.snapshot.snapshot.root_char_bag.clone()
	parent_private := scanner.is_path_private(job.path)
	parent_hidden := scanner.settings.is_path_hidden(job.path)
	mut stack := job.ignore_stack.clone()
	mut new_ignore := ?IgnoreRule(none)
	mut root_canonical := ?string(none)
	mut entries := []Entry{}
	mut jobs := []ScanJob{}
	mut job_indices := []int{}
	mut watched := ?string(none)
	if job.is_external {
		if canonical := scanner.fs.canonicalize(job.abs_path) { watched = canonical }
	} else {
		watched = job.abs_path.clone()
	}
	if abs_path := watched {
		scanner.watcher.add(abs_path.clone(), scanner.fs) or { scanner.logs << err.msg() }
		if job.is_external {
			scanner.state.snapshot.external_canonical_to_relative[abs_path] = job.path.clone()
		}
		if entry := scanner.state.snapshot.snapshot.entry_for_path(job.path) {
			scanner.state.watched_dir_abs_paths_by_entry_id[entry.id.value] = abs_path
		}
	}
	items := scanner.fs.read_dir(job.abs_path)!
	mut paths := []string{}
	for item in items {
		if item.failure.len > 0 { scanner.logs << item.failure } else { paths << item.path.clone() }
	}
	style := scanner.fs.style
	paths.sort_with_compare(fn [style] (a &string, b &string) int {
		an := native_file_name(*a, style) or { panic('directory child has no filename') }
		bn := native_file_name(*b, style) or { panic('directory child has no filename') }
		return if an < bn {
			-1
		} else if an > bn {
			1
		} else {
			0
		}
	})
	swap_to_front(mut paths, '.gitignore', style)
	swap_to_front(mut paths, '.git', style)
	if paths.len > 0 && native_file_name(paths[0].clone(), style) == ?string('.git') {
		stack.repo_root = job.abs_path.clone()
		stack.global_ignore_root = job.abs_path.clone()
	}
	first_id := scanner.next_entry_id.value
	scanner.next_entry_id.value += u64(paths.len)
	for child_index, abs_path in paths {
		name := native_file_name(abs_path.clone(), scanner.fs.style) or { continue }
		valid_name := valid_rel_path(name.clone()) or { continue }
		path := path_join(job.path, valid_name)
		if scanner.track_git_repositories {
			if name == '.git' {
				scanner.state.insert_git_repository(path.clone(), scanner.fs, scanner.watcher)
			} else if name == '.gitignore' {
				if ignore := build_gitignore(abs_path.clone(), scanner.fs) {
					stack = stack.append(.gitignore, ignore.clone())
					new_ignore = ignore
				} else {
					scanner.logs << 'error loading .gitignore ${name}: ${err}'
				}
			}
		}
		if scanner.settings.file_scan_exclusions.is_match(path.clone()) {
			scanner.state.remove_path_from_snapshot_and_unwatch(path, scanner.watcher, true, scanner.fs)
			continue
		}
		optional_metadata_result := scanner.fs.metadata(abs_path.clone()) or {
			scanner.logs << err.msg()
			continue
		}
		metadata := optional_metadata_result.value or { continue }
		mut entry := new_entry(path.clone(), metadata, ProjectEntryId{ value: first_id + u64(child_index) }, root_bag.clone(), none)
		if job.is_external {
			entry.is_external = true
		} else if metadata.is_symlink {
			canonical := scanner.fs.canonicalize(abs_path.clone()) or {
				scanner.logs << err.msg()
				continue
			}
			if root_canonical == none {
				root_canonical = scanner.fs.canonicalize(root) or {
					scanner.logs << err.msg()
					continue
				}
			}
			canonical_root := root_canonical or { continue }
			entry.is_external = !scanner.fs.style.starts_with(canonical.clone(), canonical_root)
			if metadata.is_dir {
				mut aliases := scanner.state.symlink_paths_by_target[canonical] or { []string{} }
				if path !in aliases { aliases << path.clone() }
				scanner.state.symlink_paths_by_target[canonical] = aliases
			}
			entry.canonical_path = canonical
		}
		entry.is_ignored = stack.is_abs_path_ignored(abs_path.clone(), entry.is_dir())
		entry.is_always_included = scanner.settings.is_path_always_included(path.clone(), entry.is_dir())
		if entry.is_dir() {
			if entry.inode !in job.ancestor_inodes {
				mut inodes := job.ancestor_inodes.clone()
				inodes << entry.inode
				job_indices << jobs.len
				jobs << ScanJob{
					abs_path:        abs_path
					path:            path.clone()
					is_external:     entry.is_external
					ignore_stack:    if entry.is_ignored {
						ignore_stack_all()
					} else {
						stack.clone()
					}
					ancestor_inodes: inodes
				}
			} else {
				job_indices << -1
			}
		} else {
			job_indices << -1
		}
		entry.is_private = parent_private || (!scanner.share_private_files && scanner.settings.private_files.is_match(path.clone()))
		entry.is_hidden = parent_hidden || scanner.settings.hidden_files.is_match(path.clone())
		entries << entry
	}
	mut children := scanner.state.snapshot.snapshot.child_entries(job.path)
	may_reuse := !scanner.state.removed_entries.is_empty() || children.next() != none
	mut skip_jobs := []int{}
	for i in 0 .. entries.len {
		mut entry := entries[i].clone()
		if may_reuse { scanner.state.reuse_entry_id(mut entry) }
		if entry.is_dir() && !scanner.should_scan_directory(scanner.state.clone(), entry.clone(), stack.repo_root != none) {
			entry.kind = .unloaded_dir
			if job_indices[i] >= 0 { skip_jobs << job_indices[i] }
			mut existing_children := scanner.state.snapshot.snapshot.child_entries(entry.path)
			if !entry.is_ignored && !entry.is_external && existing_children.next() != none {
				scanner.state.remove_path_from_snapshot_and_unwatch(entry.path, scanner.watcher, true, scanner.fs)
			}
		}
		entries[i] = entry
	}
	scanner.state.populate_dir(job.path, entries, new_ignore)
	for i, next in jobs { if i !in skip_jobs { scanner.jobs << next } }
}

struct ScannedMetadata implements IClone {
mut:
	metadata            ?Metadata
	canonical           string
	failure             string
	removed_descendants []string
}

pub fn (mut scanner BackgroundScanner) reload_entries_for_paths(root string, canonical_root string, paths []string, abs_paths []string, recursive bool) {
	mut metadata := []ScannedMetadata{}
	for abs_path in abs_paths {
		optional_result := scanner.fs.metadata(abs_path.clone()) or {
			metadata << ScannedMetadata{ failure: err.msg() }
			continue
		}
		if value := optional_result.value {
			canonical := scanner.fs.canonicalize(abs_path.clone()) or {
				metadata << ScannedMetadata{ failure: err.msg() }
				continue
			}
			if !scanner.fs_case_sensitive && !value.is_symlink && native_file_name(canonical.clone(), scanner.fs.style) != native_file_name(abs_path.clone(), scanner.fs.style) {
				metadata << ScannedMetadata{}
			} else {
				metadata << ScannedMetadata{
					metadata:  value
					canonical: normalize_native_path(canonical, scanner.fs) or {
						scanner.logs << err.msg()
						continue
					}
				}
			}
		} else {
			metadata << ScannedMetadata{}
		}
	}
	mut discovery := ?AncestorRepository(none)
	if scanner.track_git_repositories && '' in paths {
		discovery = discover_ancestor_git_repo(scanner.fs, root.clone(), scanner.home_dir)
	}
	// Remove every old path before allocating new IDs: either ordering of the
	// two halves of a rename can then recover the removed entry's identity.
	for i, path in paths {
		if i >= metadata.len { break }
		mut item := metadata[i].clone()
		removed := item.failure.len == 0 && item.metadata == none
		if removed || recursive {
			item.removed_descendants = scanner.state.remove_path_from_snapshot(path, removed)
		}
		metadata[i] = item
	}
	for i, path in paths {
		if i >= metadata.len { break }
		item := metadata[i]
		abs_path := scanner.fs.style.join(root, path.replace('/', scanner.fs.style.primary_separator()))
		if item.failure.len > 0 {
			scanner.logs << 'error reading file ${abs_path} on event: ${item.failure}'
			scanner.state.unwatch_path(scanner.watcher, path, item.removed_descendants, false, scanner.fs)
			continue
		}
		if value := item.metadata {
			stack := scanner.state.snapshot.ignore_stack_for_abs_path(abs_path.clone(), value.is_dir, scanner.fs)
			id := scanner.state.entry_id_for(mut scanner.next_entry_id, path.clone(), value.clone())
			mut entry := new_entry(path.clone(), value, id, scanner.state.snapshot.snapshot.root_char_bag.clone(), if value.is_symlink {
				?string(item.canonical)
			} else {
				none
			})
			entry.is_ignored = stack.is_abs_path_ignored(abs_path.clone(), entry.is_dir())
			entry.is_external = !scanner.fs.style.starts_with(item.canonical, canonical_root)
			entry.is_private = scanner.is_path_private(path.clone())
			entry.is_always_included = scanner.settings.is_path_always_included(path.clone(), entry.is_dir())
			entry.is_hidden = scanner.settings.is_path_hidden(path.clone())
			if recursive && entry.is_dir() {
				if scanner.should_scan_directory(scanner.state.clone(), entry.clone(), stack.repo_root != none)
					|| (scanner.track_git_repositories && path.len == 0 && native_file_name(abs_path.clone(), scanner.fs.style) == ?string('.git')) {
					if job := scanner.state.enqueue_scan_dir(abs_path, entry.clone(), scanner.fs) {
						scanner.jobs << job
					}
				} else {
					entry.kind = .unloaded_dir
				}
			}
			scanner.state.insert_entry(entry, scanner.fs, scanner.watcher)
			if path.len == 0 {
				if found := discovery {
					for parent, ignore in found.ignores {
						scanner.state.snapshot.ignores_by_parent_abs_path[parent] = ignore.clone()
					}
					if dot_git := found.dot_git {
						if exclude := found.exclude {
							work_path := scanner.state.snapshot.snapshot.work_directory_abs_path(found.work_directory)
							scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[work_path] = IgnoreRecord{ rule: exclude }
						}
						scanner.state.insert_git_repository_for_path(found.work_directory, dot_git, scanner.fs, scanner.watcher) or { scanner.logs << err.msg() }
					}
					discovery = none
				}
			}
		} else {
			scanner.remove_repo_path(path.clone())
			scanner.state.unwatch_path(scanner.watcher, path, item.removed_descendants, false, scanner.fs)
		}
	}
	for path in paths { scanner.state.mark_changed(path) }
}

pub fn (mut scanner BackgroundScanner) remove_repo_path(path string) {
	if '.git' !in path.split('/') {
		if repo := scanner.state.snapshot.local_repo_for_work_directory_path(path) {
			scanner.state.snapshot.git_repositories.delete(repo.work_directory_id.value)
		}
	}
}

pub fn (mut cx WorktreeContext) fs_events(id u64, events []PathEvent) ! {
	cx.drain_file_releases()
	cx.drain_file_releases()
	mut scanner := cx.scanners[id] or { return error('worktree scanner is unavailable') }
	scanner.events << events
	cx.scanners[id] = scanner
}

pub fn (mut cx WorktreeContext) global_ignore_changed(id u64) ! {
	cx.drain_file_releases()
	cx.drain_file_releases()
	mut scanner := cx.scanners[id] or { return error('worktree scanner is unavailable') }
	scanner.global_ignore_events = true
	cx.scanners[id] = scanner
}
