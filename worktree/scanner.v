// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub struct AncestorRepository implements IClone {
pub mut:
	ignores        map[string]IgnoreRecord
	exclude        ?IgnoreRule
	dot_git        ?string
	work_directory WorkDirectory
}

pub fn discover_ancestor_git_repo(fs &FsBridge, root string, home string) AncestorRepository {
	mut result := AncestorRepository{}
	mut ancestor := root.clone()
	mut index := 0
	for {
		if index != 0 {
			if native_paths_equal(ancestor.clone(), home.clone(), fs.style) { break }
			if ignore := build_gitignore(fs.style.join(ancestor.clone(), '.gitignore'), fs) {
				result.ignores[ancestor] = IgnoreRecord{ rule: ignore }
			}
		}
		dot_git := fs.style.join(ancestor.clone(), '.git')
		metadata := (fs.metadata(dot_git.clone()) or { OptionalValue[Metadata]{} }).value
		if metadata != none {
			mut canonical := dot_git.clone()
			if index != 0 {
				canonical = fs.canonicalize(dot_git) or {
					ancestor = fs.style.parent(ancestor) or { break }
					index++
					continue
				}
			}
			paths := discover_git_paths(canonical.clone(), fs)
			if exclude := build_gitignore_with_root(fs.style.join(paths.common_dir, 'info/exclude'), ancestor.clone(), fs) {
				result.exclude = exclude
			}
			if index != 0 {
				result.dot_git = canonical
				result.work_directory = WorkDirectory{
					above_project:    true
					absolute_path:    ancestor.clone()
					location_in_repo: fs.style.strip_prefix(root.clone(), ancestor.clone()) or { '' }
				}
			}
			break
		}
		ancestor = fs.style.parent(ancestor) or { break }
		index++
	}
	return result.clone()
}

pub fn (mut scanner BackgroundScanner) run(now_ms i64) {
	if scanner.stopped { return }
	scanner.now_ms = now_ms
	// Each invocation is one executor turn. Keeping the pending directory queue
	// here lets the foreground apply status updates and enqueue higher-priority
	// refresh requests before the next directory is enumerated.
	if scanner.event_scan_pending {
		if !scanner.advance_ignore_statuses() { return }
		if !scanner.scan_dirs(false) { return }
		scanner.finish_event_scan()
		if scanner.after_scan_barriers.len > 0 {
			barriers := scanner.after_scan_barriers.clone()
			scanner.after_scan_barriers.clear()
			scanner.send_status_update(false, barriers, [])
		}
	}
	if scanner.global_scan_pending {
		if !scanner.advance_ignore_statuses() { return }
		if !scanner.scan_dirs(false) { return }
		scanner.global_scan_pending = false
		scanner.send_status_update(false, [], [])
	}
	root := scanner.state.snapshot.snapshot.root_path.clone()
	if !scanner.initialized {
		scanner.initialized = true
		if scanner.state.scanning_enabled && scanner.track_git_repositories {
			discovery := discover_ancestor_git_repo(scanner.fs, root.clone(), scanner.home_dir)
			for path, ignore in discovery.ignores {
				scanner.state.snapshot.ignores_by_parent_abs_path[path] = ignore.clone()
			}
			if exclude := discovery.exclude {
				work_path := if discovery.dot_git != none {
					scanner.state.snapshot.snapshot.work_directory_abs_path(discovery.work_directory.clone())
				} else {
					root.clone()
				}
				scanner.state.snapshot.repo_exclude_by_work_dir_abs_path[work_path] = IgnoreRecord{ rule: exclude }
			}
			if dot_git := discovery.dot_git {
				if _ := scanner.state.insert_git_repository_for_path(discovery.work_directory, dot_git.clone(), scanner.fs, scanner.watcher) {
					scanner.containing_repository = dot_git
				} else {
					scanner.logs << err.msg()
				}
			}
		}
		scanner.state.snapshot.global_gitignore = none
		if path := scanner.global_ignore_path {
			if scanner.state.scanning_enabled && scanner.track_git_repositories && scanner.fs.is_file(path.clone()) {
				scanner.state.snapshot.global_gitignore = build_gitignore(path.clone(), scanner.fs) or { none }
				if reply := scanner.fs.call(FsRequest{ operation: .watch, path: path, latency_ms: fs_watch_latency }) {
					scanner.global_ignore_watcher = reply.lease
				} else {
					scanner.logs << err.msg()
				}
			}
		}
		scanner.state.snapshot.snapshot.current_scan_id++
		if mut entry := scanner.state.snapshot.snapshot.root_entry() {
			stack := scanner.state.snapshot.ignore_stack_for_abs_path(root.clone(), true, scanner.fs)
			if stack.is_abs_path_ignored(root.clone(), true) {
				entry.is_ignored = true
				scanner.state.reuse_entry_id(mut entry)
				scanner.state.insert_entry(entry.clone(), scanner.fs, scanner.watcher)
			}
			if entry.is_dir() && scanner.state.scanning_enabled {
				if job := scanner.state.enqueue_scan_dir(root.clone(), entry, scanner.fs) {
					scanner.jobs << job
				}
			}
		}
		scanner.initial_stage = 1
	}
	if scanner.initial_stage == 1 {
		if !scanner.scan_dirs(true) { return }
		scanner.state.snapshot.snapshot.completed_scan_id = scanner.state.snapshot.snapshot.current_scan_id
		scanner.send_status_update(false, [], [])
		scanner.initial_stage = 2
	}
	if scanner.initial_stage == 2 {
		if scanner.defer_watch {
			if reply := scanner.fs.call(FsRequest{ operation: .watch, path: root.clone(), latency_ms: fs_watch_latency }) {
				if lease := reply.lease {
					scanner.watcher = Watcher{ lease: lease }
				} else {
					scanner.logs << 'watch returned no native lease'
					scanner.stopped = true
					return
				}
			} else {
				scanner.logs << err.msg()
				scanner.stopped = true
				return
			}
			for target, _ in scanner.state.symlink_paths_by_target {
				if !scanner.fs.style.starts_with(target.clone(), root.clone()) {
					scanner.watcher.add(target, scanner.fs) or { scanner.logs << err.msg() }
				}
			}
			for _, repo in scanner.state.snapshot.git_repositories {
				for path in [repo.common_dir_abs_path, repo.repository_dir_abs_path] {
					if !scanner.fs.style.starts_with(path.clone(), root.clone()) {
						scanner.watcher.add(path, scanner.fs) or { scanner.logs << err.msg() }
					}
				}
			}
		}
		scanner.phase = .events_received_during_initial_scan
		scanner.initial_stage = 3
	}
	if scanner.initial_stage == 3 {
		scanner.initial_stage = 4
		if scanner.events.len > 0 {
			events := scanner.events.clone()
			scanner.events.clear()
			scanner.process_events(events.filter(it.kind != .unknown))
			if scanner.event_scan_pending { return }
		}
	}
	if scanner.initial_stage == 4 {
		scanner.initial_stage = 5
		if path := scanner.containing_repository {
			scanner.containing_repository = none
			scanner.process_events([PathEvent{ path: path, kind: .changed }])
			if scanner.event_scan_pending { return }
		}
	}
	if scanner.initial_stage == 5 {
		if scanner.defer_watch { scanner.refresh_source_common_dirs() }
		scanner.phase = .events
		scanner.root_check_due = now_ms + root_path_check_interval
		scanner.initial_stage = 6
	}
	// A single owner serializes the same priority ordering as select_biased!.
	for {
		if request := scanner.next_scan_request() {
			if !scanner.process_scan_request(request, false) {
				scanner.stopped = true
				return
			}
			continue
		}
		if scanner.prefix_requests.len > 0 {
			request := scanner.prefix_requests[0].clone()
			scanner.prefix_requests.delete(0)
			if request.path !in scanner.state.path_prefixes_to_scan {
				did_scan := scanner.forcibly_load_paths([request.path])
				if did_scan {
					scanner.state.path_prefixes_to_scan[request.path] = true
					abs_path := scanner.state.snapshot.snapshot.absolutize(request.path)
					if path := scanner.fs.canonicalize(abs_path) {
						scanner.process_events([PathEvent{ path: path, kind: .changed }])
						if scanner.event_scan_pending {
							scanner.after_scan_barriers << request.done
							return
						}
					} else {
						scanner.logs << err.msg()
					}
				}
			}
			scanner.send_status_update(false, request.done, [])
			continue
		}
		if scanner.events.len > 0 {
			events := scanner.events.clone()
			scanner.events.clear()
			scanner.process_events(events.filter(it.kind != .unknown))
			if scanner.event_scan_pending { return }
			continue
		}
		if scanner.global_ignore_events {
			scanner.global_ignore_events = false
			if path := scanner.global_ignore_path { scanner.update_global_gitignore(path) }
			if scanner.global_scan_pending { return }
			continue
		}
		if now_ms >= scanner.root_check_due {
			if _ := scanner.fs.canonicalize(root.clone()) {
				scanner.root_path_missing = false
			} else {
				if !scanner.root_path_missing {
					scanner.root_path_missing = true
					scanner.report_root_moved_or_deleted(root.clone(), err.msg())
				}
			}
			scanner.root_check_due = now_ms + root_path_check_interval
		}
		break
	}
}

pub fn (mut scanner BackgroundScanner) next_scan_request() ?ScanRequest {
	if scanner.scan_requests.len == 0 { return none }
	mut request := scanner.scan_requests[0].clone()
	for next in scanner.scan_requests[1..] {
		request.relative_paths << next.relative_paths
		request.done << next.done
	}
	scanner.scan_requests.clear()
	return request
}

pub fn (mut scanner BackgroundScanner) process_scan_request(input ScanRequest, scanning bool) bool {
	mut request := input.clone()
	mut missing := []string{}
	for path in request.relative_paths {
		mut candidates := []string{}
		mut covered := false
		ancestors := path_ancestors(path.clone())
		for ancestor in ancestors[1..] {
			if entry := scanner.state.snapshot.snapshot.entry_for_path(ancestor.clone()) {
				covered = entry.kind in [.unloaded_dir, .file]
				break
			}
			candidates << ancestor.clone()
		}
		if !covered { missing << candidates }
	}
	request.relative_paths << missing
	request.relative_paths = unique_paths(request.relative_paths)
	scanner.forcibly_load_paths(request.relative_paths)
	root := scanner.state.snapshot.snapshot.root_path.clone()
	canonical_path := scanner.fs.canonicalize(root.clone()) or {
		scanner.logs << 'failed to canonicalize root path ${root}: ${err}'
		// Dropping the source barrier senders still releases their receivers.
		scanner.statuses << ScanState{ kind: .updated, snapshot: scanner.state.snapshot.clone(), barriers: request.done, scanning: scanning }
		return true
	}
	canonical := normalize_native_path(canonical_path, scanner.fs) or {
		scanner.logs << err.msg()
		return true
	}
	abs_paths := request.relative_paths.map(scanner.fs.style.join(canonical.clone(), it.replace('/', scanner.fs.style.primary_separator())))
	idle := scanner.state.snapshot.snapshot.current_scan_id == scanner.state.snapshot.snapshot.completed_scan_id
	scanner.state.snapshot.snapshot.current_scan_id++
	if idle {
		scanner.state.snapshot.snapshot.completed_scan_id = scanner.state.snapshot.snapshot.current_scan_id
	}
	scanner.reload_entries_for_paths(root, canonical, request.relative_paths, abs_paths, false)
	return scanner.send_status_update(scanning, request.done, [])
}

pub fn (mut scanner BackgroundScanner) report_root_moved_or_deleted(root string, failure string) {
	if handle := scanner.state.snapshot.root_file_handle {
		if reply := scanner.fs.call(FsRequest{
			operation: .current_path
			resource:  handle.require_kind(.file_handle) or {
				scanner.logs << err.msg()
				return
			}
		}) {
			if !sanitized_paths_equal(reply.path.clone(), root, scanner.fs) {
				new_path := normalize_native_path(reply.path, scanner.fs) or {
					scanner.logs << err.msg()
					return
				}
				scanner.statuses << ScanState{ kind: .root_updated, new_path: new_path }
				return
			}
		} else {
			scanner.logs << 'Failed to refresh worktree root path: ${err}'
		}
	}
	scanner.logs << 'root path could not be canonicalized: ${failure}'
	if scanner.is_single_file { scanner.statuses << ScanState{ kind: .root_deleted } }
}

pub fn (mut scanner BackgroundScanner) forcibly_load_paths(paths []string) bool {
	// This is the distinct channel owned by forcibly_load_paths in the source.
	outer_jobs := scanner.jobs.clone()
	scanner.jobs.clear()
	for path in paths {
		for ancestor in path_ancestors(path.clone()) {
			if entry := scanner.state.snapshot.snapshot.entry_for_path(ancestor.clone()) {
				if entry.kind == .unloaded_dir {
					abs_path := if entry.is_external {
						entry.canonical_path or { scanner.state.snapshot.snapshot.absolutize(ancestor) }
					} else {
						scanner.state.snapshot.snapshot.absolutize(ancestor)
					}
					if job := scanner.state.enqueue_scan_dir(abs_path, entry, scanner.fs) {
						scanner.jobs << job
					}
					scanner.state.paths_to_scan[path] = true
					break
				}
			}
		}
	}
	for scanner.jobs.len > 0 {
		job := scanner.jobs[0].clone()
		scanner.jobs.delete(0)
		scanner.scan_dir(job.clone()) or { scanner.logs << err.msg() }
	}
	did_scan := scanner.state.paths_to_scan.len > 0
	scanner.state.paths_to_scan.clear()
	scanner.jobs = outer_jobs
	return did_scan
}

pub fn (mut scanner BackgroundScanner) scan_dirs(progress bool) bool {
	if !scanner.scan_in_progress {
		scanner.scan_in_progress = true
		scanner.statuses << ScanState{ kind: .started }
		scanner.progress_due = scanner.progress_timer(progress) or { 0 }
	}
	if request := scanner.next_scan_request() {
		if !scanner.process_scan_request(request, true) { scanner.stopped = true }
		return false
	}
	if progress && scanner.now_ms >= scanner.progress_due {
		scanner.send_status_update(true, [], [])
		scanner.progress_due = scanner.progress_timer(true) or { 0 }
	}
	if scanner.jobs.len > 0 {
		job := scanner.jobs[0].clone()
		scanner.jobs.delete(0)
		scanner.scan_dir(job.clone()) or {
			if job.path.len == 0 {
				scanner.logs << 'error scanning directory ${job.abs_path}: ${err}'
			}
		}
	}
	if scanner.jobs.len > 0 || scanner.scan_requests.len > 0 { return false }
	scanner.scan_in_progress = false
	return true
}

pub fn (mut scanner BackgroundScanner) send_status_update(scanning bool, barriers []u64, roots []EventRoot) bool {
	if scanner.stopped { return false }
	if scanner.state.changed_paths.len == 0 && roots.len == 0 && scanning { return true }
	merged := merge_event_roots(scanner.state.changed_paths, roots)
	next_snapshot := scanner.state.snapshot.clone()
	old := scanner.state.prev_snapshot.clone()
	scanner.state.prev_snapshot = next_snapshot.snapshot.clone()
	changes := build_diff(scanner.phase, old, next_snapshot.snapshot.clone(), merged)
	scanner.state.changed_paths.clear()
	scanner.statuses << ScanState{ kind: .updated, snapshot: next_snapshot, changes: changes, barriers: barriers, scanning: scanning }
	return true
}

pub fn (scanner &BackgroundScanner) progress_timer(running bool) ?i64 {
	if !running { return none }
	return scanner.now_ms + fs_watch_latency
}

pub fn (scanner &BackgroundScanner) is_path_private(path string) bool {
	return !scanner.share_private_files && scanner.settings.is_path_private(path)
}

pub fn (scanner &BackgroundScanner) should_scan_directory(state BackgroundScannerState, entry Entry, in_repo bool) bool {
	beyond := !in_repo && is_beyond_scan_depth(scanner.settings.file_scan_depth, entry.path)
	scannable := state.scanning_enabled && (!entry.is_external || scanner.settings.scan_symlinks_always)
		&& (!(entry.is_ignored || beyond) || entry.is_always_included)
	if scannable || path_name(entry.path) in ['.git', '.zed', '.vscode'] || entry.id.value in state.scanned_dirs {
		return true
	}
	for path, _ in state.paths_to_scan { if path_starts_with(path, entry.path) { return true } }
	for prefix, _ in state.path_prefixes_to_scan {
		if path_starts_with(entry.path, prefix) { return true }
	}
	return false
}

fn unique_paths(paths []string) []string {
	mut result := []string{}
	for path in paths { if path !in result { result << path.clone() } }
	result.sort_with_compare(fn (a &string, b &string) int { return compare_paths(*a, *b) })
	return result
}
