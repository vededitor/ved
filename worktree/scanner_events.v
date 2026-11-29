// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub struct IndexRange implements IClone {
pub mut:
	start int
	end   int
}

pub fn skip_ix(mut ranges []IndexRange, index int) {
	if ranges.len > 0 && ranges.last().end == index {
		ranges[ranges.len - 1].end++
	} else {
		ranges << IndexRange{ start: index, end: index + 1 }
	}
}

pub fn normalized_events_for_worktree(state BackgroundScannerState, root string, events []PathEvent, fs &FsBridge) ![]PathEvent {
	if state.symlink_paths_by_target.len == 0 { return events.clone() }
	style := fs.style
	mut kept := []PathEvent{}
	mut mapped := []PathEvent{}
	for event in events {
		abs_path := normalize_native_path(event.path.clone(), fs)!
		mut best := ?string(none)
		mut best_depth := 0
		for target, _ in state.symlink_paths_by_target {
			depth := native_path_depth(target.clone(), style)
			if native_path_starts_with(abs_path.clone(), target.clone(), style) && depth > best_depth {
				best = target.clone()
				best_depth = depth
			}
		}
		target := best or {
			kept << event.clone()
			continue
		}
		suffix := native_strip_prefix(abs_path.clone(), target.clone(), style) or {
			kept << event.clone()
			continue
		}
		if native_path_starts_with(target.clone(), root.clone(), style) { kept << event.clone() }
		aliases := state.symlink_paths_by_target[target] or { []string{} }
		for alias in aliases {
			base := style.join(root.clone(), alias.replace('/', style.primary_separator()))
			path := if suffix.len == 0 { base.clone() } else { style.join(base, suffix.clone()) }
			if !native_paths_equal(path.clone(), event.path.clone(), style) {
				mapped << PathEvent{ path: path, kind: event.kind }
			}
		}
	}
	kept << mapped
	return kept
}

pub fn (mut scanner BackgroundScanner) process_events(input []PathEvent) {
	root := scanner.state.snapshot.snapshot.root_path.clone()
	canonical_path := scanner.fs.canonicalize(root.clone()) or {
		scanner.report_root_moved_or_deleted(root, err.msg())
		return
	}
	canonical := normalize_native_path(canonical_path, scanner.fs) or {
		scanner.logs << err.msg()
		return
	}
	mut events := normalized_events_for_worktree(scanner.state.clone(), canonical.clone(), input.clone(), scanner.fs) or {
		scanner.logs << err.msg()
		return
	}
	style := scanner.fs.style
	mut git_paths := []string{}
	mut exclude_roots := []string{}
	mut bare_paths := []string{}
	mut ignored_git_paths := []string{}
	mut retained := []PathEvent{}
	for event in events {
		abs_path := normalize_native_path(event.path.clone(), scanner.fs) or {
			scanner.logs << err.msg()
			return
		}
		mut git_path := ?string(none)
		mut inside := ''
		if scanner.track_git_repositories {
			mut ancestor := abs_path.clone()
			for {
				if is_dot_git(ancestor.clone(), scanner.fs) {
					git_path = ancestor.clone()
					inside = native_strip_prefix(abs_path.clone(), ancestor.clone(), style) or { panic('stripping off the ancestor') }
					break
				}
				ancestor = native_path_parent(ancestor, style) or { break }
			}
		}
		if dot_git := git_path {
			name := native_file_name(inside.clone(), style) or { '' }
			ext := native_path_extension(inside.clone(), style) or { '' }
			mut skipped_subdir := false
			for dir in ['fsmonitor--daemon', 'lfs', 'objects', 'hooks', 'rebase-merge', 'rebase-apply',
				'sequencer'] {
				if native_path_starts_with(inside.clone(), dir, style) {
					skipped_subdir = true
					break
				}
			}
			ignored := name in ['COMMIT_EDITMSG', 'FETCH_HEAD', 'ORIG_HEAD', 'BISECT_LOG', 'gc.pid']
				|| (native_path_starts_with(inside.clone(), 'logs', style) && !native_paths_equal(inside.clone(), 'logs/refs/stash', style))
				|| (native_path_starts_with(inside.clone(), 'info', style) && !native_paths_equal(inside.clone(), 'info/exclude', style))
				|| (skipped_subdir && !delta_source_input_changed(scanner.state.snapshot.clone(), dot_git.clone(), inside.clone(), scanner.fs, scanner.watcher))
				|| ext == 'lock' || (native_path_depth(inside.clone(), style) == 1 && ext in [
				'new',
				'tmp',
			])
			if ignored {
				if !native_path_list_contains(ignored_git_paths.clone(), dot_git.clone(), style) {
					ignored_git_paths << dot_git
				}
				continue
			}
			if native_paths_equal(inside.clone(), '', style) && event.kind == .changed && scanner.fs.is_dir(dot_git.clone()) {
				if !native_path_list_contains(bare_paths.clone(), dot_git.clone(), style) {
					bare_paths << dot_git
				}
				continue
			}
			if !native_path_list_contains(git_paths.clone(), dot_git.clone(), style) {
				git_paths << dot_git
			}
			if event.kind == .created && native_path_has_component(inside.clone(), 'refs', style) {
				watch_dir_tree(abs_path.clone(), scanner.fs, scanner.watcher)
			}
		}
		if scanner.track_git_repositories && event.kind == .rescan {
			for _, repo in scanner.state.snapshot.git_repositories {
				for path in [repo.dot_git_abs_path, repo.common_dir_abs_path,
					repo.repository_dir_abs_path] {
					if native_path_starts_with(path, abs_path.clone(), style)
						&& !native_path_list_contains(git_paths.clone(), repo.dot_git_abs_path.clone(), style) {
						git_paths << repo.dot_git_abs_path.clone()
					}
				}
			}
		}
		if scanner.track_git_repositories && native_path_ends_with(abs_path.clone(), '.git/info/exclude', style) {
			for _, repo in scanner.state.snapshot.git_repositories {
				if native_paths_equal(style.join(repo.common_dir_abs_path, 'info/exclude'), abs_path.clone(), style) {
					exclude_roots << repo.work_directory_abs_path.clone()
					break
				}
			}
		}
		retained << event.clone()
	}
	for path in bare_paths {
		if !native_path_list_contains(ignored_git_paths.clone(), path.clone(), style)
			&& !native_path_list_contains(git_paths.clone(), path.clone(), style) {
			git_paths << path.clone()
		}
	}
	events = retained.clone()
	events.sort_with_compare(fn [style] (a &PathEvent, b &PathEvent) int {
		return compare_native_paths(a.path, b.path, style)
	})
	mut deduplicated := []PathEvent{}
	for event in events {
		if deduplicated.len > 0 && native_path_starts_with(event.path.clone(), deduplicated.last().path, style) {
			if event.kind == .rescan { deduplicated[deduplicated.len - 1].kind = .rescan }
		} else {
			deduplicated << event.clone()
		}
	}
	mut relative_roots := []EventRoot{}
	mut absolute_paths := []string{}
	for event in deduplicated {
		abs_path := normalize_native_path(event.path.clone(), scanner.fs) or {
			scanner.logs << err.msg()
			return
		}
		mut relative := ?string(none)
		if suffix := native_strip_prefix(abs_path.clone(), canonical.clone(), style) {
			if path := native_rel_path(suffix, style) { relative = path }
		}
		if relative == none {
			if suffix := native_strip_prefix(abs_path.clone(), root.clone(), style) {
				if path := native_rel_path(suffix, style) { relative = path }
			}
		}
		if relative == none {
			relative = scanner.state.snapshot.relative_path_for_external_abs_path(abs_path.clone())
		}
		path := relative or { continue }
		if scanner.track_git_repositories && native_file_name(abs_path.clone(), style) == ?string('.gitignore') {
			for _, repo in scanner.state.snapshot.git_repositories {
				if repo.work_directory.directory_contains(path.clone())
					&& !native_path_list_contains(git_paths.clone(), repo.common_dir_abs_path.clone(), style) {
					git_paths << repo.common_dir_abs_path.clone()
				}
			}
		}
		if parent := path_parent(path.clone()) {
			entry := scanner.state.snapshot.snapshot.entry_for_path(parent) or { continue }
			if entry.kind != .dir { continue }
		}
		if scanner.settings.is_path_excluded(path.clone()) { continue }
		relative_roots << EventRoot{ path: path, was_rescanned: event.kind == .rescan }
		absolute_paths << event.path.clone()
	}
	if relative_roots.len == 0 && git_paths.len == 0 { return }
	for root_path in exclude_roots {
		if record := scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[root_path] {
			mut updated := record.clone()
			updated.needs_update = true
			scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[root_path] = updated
		}
	}
	scanner.state.snapshot.snapshot.current_scan_id++
	scanner.reload_entries_for_paths(root, canonical, relative_roots.map(it.path.clone()), absolute_paths, true)
	mut affected := []string{}
	if git_paths.len > 0 { affected = scanner.update_git_repositories(git_paths) }
	mut ignored := scanner.ignores_needing_update()
	ignored << affected
	ordered := scanner.order_ignores(ignored)
	scanner.update_ignore_statuses_for_paths(scanner.state.snapshot.clone(), ordered)
	scanner.pending_event_roots = relative_roots
	scanner.event_scan_pending = true
}

pub fn (mut scanner BackgroundScanner) finish_event_scan() {
	scanner.state.snapshot.snapshot.completed_scan_id = scanner.state.snapshot.snapshot.current_scan_id
	for entry in scanner.state.removed_entries.rotate() {
		scanner.state.scanned_dirs.delete(entry.id.value)
	}
	roots := scanner.pending_event_roots.clone()
	scanner.pending_event_roots.clear()
	scanner.event_scan_pending = false
	scanner.send_status_update(false, [], roots)
}
