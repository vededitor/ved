// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub struct UpdateIgnoreStatusJob implements IClone {
pub mut:
	abs_path     string
	ignore_stack IgnoreStack
}

pub fn (mut scanner BackgroundScanner) update_global_gitignore(path string) {
	scanner.state.snapshot.global_gitignore = build_gitignore(path, scanner.fs) or {
		scanner.logs << err.msg()
		none
	}
	root := scanner.state.snapshot.snapshot.root_path.clone()
	stack := scanner.state.snapshot.ignore_stack_for_abs_path(root.clone(), true, scanner.fs)
	scanner.update_ignore_statuses_for_paths(scanner.state.snapshot.clone(), [UpdateIgnoreStatusJob{ abs_path: root, ignore_stack: stack }])
	scanner.global_scan_pending = true
}

pub fn (mut scanner BackgroundScanner) update_ignore_statuses_for_paths(previous LocalSnapshot, jobs []UpdateIgnoreStatusJob) {
	scanner.ignore_previous = previous.clone()
	scanner.ignore_jobs = jobs.clone()
}

pub fn (mut scanner BackgroundScanner) advance_ignore_statuses() bool {
	previous := scanner.ignore_previous or { return true }
	if request := scanner.next_scan_request() {
		if !scanner.process_scan_request(request, true) { scanner.stopped = true }
		return false
	}
	if scanner.ignore_jobs.len > 0 {
		job := scanner.ignore_jobs[0].clone()
		scanner.ignore_jobs.delete(0)
		scanner.ignore_jobs << scanner.update_ignore_status(job, previous)
	}
	if scanner.ignore_jobs.len > 0 { return false }
	scanner.ignore_previous = none
	return true
}

pub fn (mut scanner BackgroundScanner) ignores_needing_update() []string {
	mut updates := []string{}
	mut excludes_to_load := map[string]string{}
	root := scanner.state.snapshot.snapshot.root_path.clone()
	for work_dir, original in scanner.state.snapshot.repo_exclude_by_work_dir_abs_path.clone() {
		mut repository := ?LocalRepositoryEntry(none)
		for _, repo in scanner.state.snapshot.git_repositories {
			if repo.work_directory_abs_path == work_dir {
				repository = repo.clone()
				break
			}
		}
		has_repository := repository != none
		mut record := original.clone()
		if record.needs_update {
			record.needs_update = false
			updates << if scanner.fs.style.starts_with(work_dir.clone(), root.clone()) {
				work_dir.clone()
			} else {
				root.clone()
			}
			if repo := repository {
				excludes_to_load[work_dir] = scanner.fs.style.join(repo.common_dir_abs_path, 'info/exclude')
			}
		}
		if !has_repository {
			scanner.state.snapshot.repo_exclude_by_work_dir_abs_path.delete(work_dir)
		} else {
			scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[work_dir] = record
		}
	}
	for parent, original in scanner.state.snapshot.ignores_by_parent_abs_path.clone() {
		mut record := original.clone()
		if relative := scanner.fs.style.strip_prefix(parent.clone(), root) {
			if path := native_rel_path(relative, scanner.fs.style) {
				if record.needs_update {
					record.needs_update = false
					if scanner.state.snapshot.snapshot.entry_for_path(path) != none {
						updates << parent.clone()
					}
				}
				if scanner.state.snapshot.snapshot.entry_for_path(path_join(path, '.gitignore')) == none {
					scanner.state.snapshot.ignores_by_parent_abs_path.delete(parent)
					continue
				}
			} else {
				scanner.logs << err.msg()
			}
		}
		scanner.state.snapshot.ignores_by_parent_abs_path[parent] = record
	}
	for work_dir, path in excludes_to_load {
		if rule := build_gitignore_with_root(path, work_dir.clone(), scanner.fs) {
			if existing := scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[work_dir] {
				scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[work_dir] = IgnoreRecord{ rule: rule, needs_update: existing.needs_update }
			}
		}
	}
	return updates
}

pub fn (scanner &BackgroundScanner) order_ignores(paths []string) []UpdateIgnoreStatusJob {
	mut sorted := paths.clone()
	style := scanner.fs.style
	sorted.sort_with_compare(fn [style] (a &string, b &string) int {
		return compare_native_paths(*a, *b, style)
	})
	mut result := []UpdateIgnoreStatusJob{}
	mut i := 0
	for i < sorted.len {
		parent := sorted[i].clone()
		i++
		for i < sorted.len && scanner.fs.style.starts_with(sorted[i], parent.clone()) { i++ }
		stack := scanner.state.snapshot.ignore_stack_for_abs_path(parent.clone(), true, scanner.fs)
		result << UpdateIgnoreStatusJob{ abs_path: parent, ignore_stack: stack }
	}
	return result
}

pub fn (mut scanner BackgroundScanner) update_ignore_status(job UpdateIgnoreStatusJob, previous LocalSnapshot) []UpdateIgnoreStatusJob {
	mut jobs := []UpdateIgnoreStatusJob{}
	mut stack := job.ignore_stack.clone()
	if rule := previous.ignores_by_parent_abs_path[job.abs_path] {
		stack = stack.append(.gitignore, rule.rule)
	}
	relative := scanner.fs.style.strip_prefix(job.abs_path, previous.snapshot.root_path) or {
		scanner.logs << 'Failed to strip worktree prefix from ${job.abs_path}'
		return jobs
	}
	path := native_rel_path(relative, scanner.fs.style) or {
		scanner.logs << err.msg()
		return jobs
	}
	metadata := (scanner.fs.metadata(scanner.fs.style.join(job.abs_path, '.git')) or { OptionalValue[Metadata]{} }).value
	if metadata != none {
		stack.repo_root = job.abs_path.clone()
		stack.global_ignore_root = job.abs_path.clone()
	}
	mut changed := []Entry{}
	mut children := previous.snapshot.child_entries(path)
	for {
		mut entry := children.next() or { break }
		was_ignored := entry.is_ignored
		abs_path := previous.snapshot.absolutize(entry.path)
		entry.is_ignored = stack.is_abs_path_ignored(abs_path, entry.is_dir())
		if entry.is_dir() {
			current := scanner.state.snapshot.snapshot.entry_for_id(entry.id) or { continue }
			if current.path != entry.path || !current.is_dir() { continue }
			ignored := entry.is_ignored
			entry = current
			if indexed := scanner.state.snapshot.snapshot.entries_by_id[entry.id.value] {
				if indexed.scan_id <= previous.snapshot.current_scan_id {
					entry.is_ignored = ignored
				}
			}
			child_stack := if entry.is_ignored { ignore_stack_all() } else { stack.clone() }
			if !entry.is_ignored && entry.kind.is_unloaded() && (was_ignored || stack.repo_root != none)
				&& scanner.should_scan_directory(scanner.state.clone(), entry.clone(), stack.repo_root != none) {
				if scan_job := scanner.state.enqueue_scan_dir(abs_path, entry.clone(), scanner.fs) {
					scanner.jobs << scan_job
				}
			}
			jobs << UpdateIgnoreStatusJob{ abs_path: abs_path, ignore_stack: child_stack }
		}
		if entry.is_ignored != was_ignored { changed << entry }
	}
	for change in changed {
		mut indexed := scanner.state.snapshot.snapshot.entries_by_id[change.id.value] or { continue }
		if indexed.path != change.path || indexed.scan_id > previous.snapshot.current_scan_id {
			continue
		}
		mut entry := scanner.state.snapshot.snapshot.entry_for_path(change.path) or { continue }
		if entry.id != change.id || entry.is_ignored == change.is_ignored { continue }
		indexed.scan_id = scanner.state.snapshot.snapshot.current_scan_id
		entry.is_ignored = change.is_ignored
		scanner.state.mark_changed(change.path)
		scanner.state.snapshot.snapshot.entries_by_id[change.id.value] = indexed
		scanner.state.snapshot.snapshot.entries_by_path[entry.path] = entry
	}
	return jobs
}

pub fn (mut scanner BackgroundScanner) refresh_source_common_dirs() {
	mut repo := scanner.state.snapshot.local_repo_for_work_directory_path('') or { return }
	change := discover_delta_source_change(repo.common_dir_abs_path, repo.source_common_dir_abs_path, scanner.fs, scanner.watcher)
	if !change.replaced { return }
	repo.source_common_dir_abs_path = change.source
	scanner.state.snapshot.git_repositories[repo.work_directory_id.value] = repo
	scanner.send_status_update(false, [], [])
}

pub fn (mut scanner BackgroundScanner) update_git_repositories(paths []string) []string {
	mut affected := []string{}
	scan_id := scanner.state.snapshot.snapshot.current_scan_id
	for path in paths {
		mut existing := []u64{}
		for id, repo in scanner.state.snapshot.git_repositories {
			if sanitized_paths_equal(path.clone(), repo.common_dir_abs_path.clone(), scanner.fs) || sanitized_paths_equal(path.clone(), repo.repository_dir_abs_path.clone(), scanner.fs) || sanitized_paths_equal(path.clone(), repo.dot_git_abs_path.clone(), scanner.fs) {
				existing << id
			}
		}
		if existing.len == 0 {
			relative := scanner.fs.style.strip_prefix(path.clone(), scanner.state.snapshot.snapshot.root_path) or { continue }
			affected << scanner.fs.style.parent(path) or { '' }
			relative_path := native_rel_path(relative, scanner.fs.style) or {
				scanner.logs << err.msg()
				continue
			}
			scanner.state.insert_git_repository(relative_path, scanner.fs, scanner.watcher)
		} else {
			for id in existing {
				mut repo := scanner.state.snapshot.git_repositories[id] or { continue }
				if repo.work_directory.path_key().path.len == 0 {
					change := discover_delta_source_change(repo.common_dir_abs_path, repo.source_common_dir_abs_path, scanner.fs, scanner.watcher)
					if change.replaced { repo.source_common_dir_abs_path = change.source }
				}
				repo.git_dir_scan_id = scan_id
				scanner.state.snapshot.git_repositories[id] = repo
			}
		}
	}
	for id, repo in scanner.state.snapshot.git_repositories.clone() {
		mut in_snapshot := false
		if entry := scanner.state.snapshot.snapshot.entry_for_id(project_entry_id_from_proto(id)) {
			in_snapshot = scanner.state.snapshot.snapshot.entry_for_path(path_join(entry.path, '.git')) != none
		}
		mut confirmed_absent := false
		if metadata := scanner.fs.metadata(repo.dot_git_abs_path) {
			confirmed_absent = metadata.value == none
		}
		if !in_snapshot && confirmed_absent {
			affected << scanner.fs.style.parent(repo.dot_git_abs_path) or { '' }
			scanner.state.snapshot.repo_exclude_by_work_dir_abs_path.delete(repo.work_directory_abs_path)
			scanner.state.snapshot.git_repositories.delete(id)
		}
	}
	return affected
}
