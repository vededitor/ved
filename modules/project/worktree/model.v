// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

pub fn new_local(input_path string, visible bool, input_fs FsBridge, scanning_enabled bool, worktree_id u64, settings WorktreeSettings, mut cx WorktreeContext) !Worktree {
	cx.drain_file_releases()
	if cx.closed { return error('worktree context is closed') }
	fs := input_fs.into_owned()
	if fs.resource.token == 0 {
		return error('a local worktree requires a native filesystem lease')
	}
	path := normalize_native_path(input_path, fs)!
	metadata := (fs.metadata(path.clone())!).value
	case_reply := fs.call(FsRequest{ operation: .is_case_sensitive })!
	mut root_handle := ?OwnedNativeResource(none)
	if metadata != none {
		if reply := fs.call(FsRequest{ operation: .open_handle, path: path }) {
			owned := reply.owned.clone()
			if _ := owned.require_kind(.file_handle) {
				root_handle = owned
			} else {
				cx.logs << err.msg()
			}
		} else {
			cx.logs << 'failed to open local worktree root at ${path}: ${err}'
		}
	}
	root_name := fs.style.file_name(path) or { '' }
	mut local := LocalSnapshot{ snapshot: new_snapshot(worktree_id, root_name.clone(), path, fs.style), root_file_handle: root_handle }
	if visible {
		if repo := discover_root_repo_metadata(path, fs) {
			local.snapshot.common_dir = repo.common_dir
			local.snapshot.linked_worktree = repo.is_linked_worktree
			local.snapshot.repo_work_directory = path.clone()
			local.snapshot.source_common_dir = repo.source_common_dir
		}
	}
	if value := metadata {
		mut entry := new_entry('', value, new_project_entry_id(mut cx.next_entry_id), local.snapshot.root_char_bag.clone(), none)
		if value.is_dir {
			if !scanning_enabled { entry.kind = .unloaded_dir }
		} else if name := valid_rel_path(root_name) {
			entry.is_private = settings.is_path_private(name)
			entry.is_hidden = settings.is_path_hidden(name)
		}
		local.insert_entry(entry, fs)
	}
	id := cx.allocate_id()
	handle := Worktree{ id: id, kind: .local }
	cx.strong_refs[id] = 1
	cx.states[id] = WorktreeState{
		handle:            handle
		local_snapshot:    local
		fs:                fs
		fs_case_sensitive: case_reply.flag
		visible:           visible
		settings:          settings
		scanning_enabled:  scanning_enabled
		is_scanning:       true
	}
	LocalWorktree{ id: id }.start_background_scanner(mut cx) or {
		cx.release(id)
		return err
	}
	return handle
}

pub fn new_remote(project_id u64, replica_id u32, metadata WorktreeMetadata, client NativeLease, input_fs FsBridge, style gitstore.PathStyle, settings WorktreeSettings, mut cx WorktreeContext) !Worktree {
	cx.drain_file_releases()
	if cx.closed { return error('worktree context is closed') }
	fs := input_fs.into_owned()
	if client.token == 0 { return error('a remote worktree requires a native client lease') }
	root := valid_rel_path(metadata.root_name) or { '' }
	mut snapshot := new_snapshot(metadata.id, root, metadata.abs_path, style)
	snapshot.common_dir = metadata.root_repo_common_dir
	snapshot.linked_worktree = metadata.root_repo_is_linked_worktree
	id := cx.allocate_id()
	handle := Worktree{ id: id, kind: .remote }
	cx.strong_refs[id] = 1
	cx.states[id] = WorktreeState{
		handle:              handle
		remote_snapshot:     snapshot.clone()
		background_snapshot: snapshot
		project_id:          project_id
		replica_id:          replica_id
		client:              client
		fs:                  fs
		settings:            settings
		visible:             metadata.visible
	}
	return handle
}

pub fn (tree &Worktree) as_local() ?LocalWorktree {
	if tree.kind == .local { return LocalWorktree{ id: tree.id } }
	return none
}

pub fn (tree &Worktree) as_remote() ?RemoteWorktree {
	if tree.kind == .remote { return RemoteWorktree{ id: tree.id } }
	return none
}

pub fn (tree &Worktree) as_local_mut() ?LocalWorktree { return tree.as_local() }

pub fn (tree &Worktree) as_remote_mut() ?RemoteWorktree { return tree.as_remote() }

pub fn (tree &Worktree) is_local() bool { return tree.kind == .local }

pub fn (tree &Worktree) is_remote() bool { return !tree.is_local() }

pub fn (tree &Worktree) settings_location(cx &WorktreeContext) ?SettingsLocation {
	snapshot := tree.snapshot(cx) or { return none }
	return SettingsLocation{ worktree_id: snapshot.worktree_id, path: '' }
}

pub fn (tree &Worktree) snapshot(cx &WorktreeContext) ?Snapshot {
	state := cx.state(tree.id) or { return none }
	return if tree.is_local() {
		state.local_snapshot.snapshot.clone()
	} else {
		state.remote_snapshot.clone()
	}
}

pub fn (tree &Worktree) deref(cx &WorktreeContext) ?Snapshot { return tree.snapshot(cx) }

pub fn (tree &Worktree) scan_id(cx &WorktreeContext) u64 {
	return (tree.snapshot(cx) or { return 0 }).current_scan_id
}

pub fn (tree &Worktree) completed_scan_id(cx &WorktreeContext) u64 {
	return (tree.snapshot(cx) or { return 0 }).completed_scan_id
}

pub fn (tree &Worktree) is_visible(cx &WorktreeContext) bool {
	return (cx.state(tree.id) or { return false }).visible
}

pub fn (tree &Worktree) replica_id(cx &WorktreeContext) u32 {
	return if tree.is_local() { 0 } else { (cx.state(tree.id) or { return 0 }).replica_id }
}

pub fn (tree &Worktree) abs_path(cx &WorktreeContext) ?string {
	return (tree.snapshot(cx) or { return none }).root_path.clone()
}

pub fn (tree &Worktree) metadata_proto(cx &WorktreeContext) ?WorktreeMetadata {
	snapshot := tree.snapshot(cx) or { return none }
	return WorktreeMetadata{
		id:                           snapshot.worktree_id
		root_name:                    snapshot.root_label
		visible:                      tree.is_visible(cx)
		abs_path:                     snapshot.root_path
		root_repo_common_dir:         snapshot.common_dir
		root_repo_is_linked_worktree: snapshot.linked_worktree
	}
}

pub fn (tree &Worktree) root_file(mut cx WorktreeContext) !OptionalValue[File] {
	cx.drain_file_releases()
	snapshot := tree.snapshot(cx) or { return OptionalValue[File]{} }
	entry := snapshot.root_entry() or { return OptionalValue[File]{} }
	return OptionalValue[File]{ value: file_for_entry(entry, *tree, mut cx)! }
}

pub fn (tree &Worktree) is_single_file(cx &WorktreeContext) bool {
	return (tree.snapshot(cx) or { return true }).root_dir() == none
}

pub fn (tree &Worktree) full_path(path string, cx &WorktreeContext) ?string {
	snapshot := tree.snapshot(cx) or { return none }
	if tree.is_visible(cx) {
		return path_join(snapshot.root_label, path).replace('/', snapshot.style.primary_separator())
	}
	mut full := snapshot.root_path.clone()
	if tree.is_local() && cx.home_dir.len > 0 {
		if suffix := snapshot.style.strip_prefix(full.clone(), cx.home_dir.clone()) {
			full = snapshot.style.join('~', suffix)
		}
	}
	if path.len > 0 {
		full += snapshot.style.primary_separator() + path.replace('/', snapshot.style.primary_separator())
	}
	return full
}

pub fn (tree &LocalWorktree) fs(cx &WorktreeContext) ?FsBridge {
	return (cx.state(tree.id) or { return none }).fs.clone()
}

pub fn (tree &LocalWorktree) is_path_private(path string, cx &WorktreeContext) bool {
	state := cx.state(tree.id) or { return false }
	return !state.share_private && state.settings.is_path_private(path)
}

pub fn (tree &LocalWorktree) fs_is_case_sensitive(cx &WorktreeContext) bool {
	return (cx.state(tree.id) or { return false }).fs_case_sensitive
}

pub fn (tree &LocalWorktree) snapshot(cx &WorktreeContext) ?LocalSnapshot {
	return (cx.state(tree.id) or { return none }).local_snapshot.clone()
}

pub fn (tree &LocalWorktree) settings(cx &WorktreeContext) ?WorktreeSettings {
	return (cx.state(tree.id) or { return none }).settings.clone()
}

pub fn (tree &LocalWorktree) deref(cx &WorktreeContext) ?Snapshot {
	return (tree.snapshot(cx) or { return none }).snapshot.clone()
}

pub fn (tree &LocalWorktree) debug_string(cx &WorktreeContext) string {
	snapshot := tree.snapshot(cx) or { return 'LocalWorktree(dropped)' }
	return snapshot.snapshot.debug_string()
}

pub fn (tree &RemoteWorktree) deref(cx &WorktreeContext) ?Snapshot {
	return (cx.state(tree.id) or { return none }).remote_snapshot.clone()
}

pub fn (tree &RemoteWorktree) project_id(cx &WorktreeContext) u64 {
	return (cx.state(tree.id) or { return 0 }).project_id
}

pub fn (tree &RemoteWorktree) client(cx &WorktreeContext) ?OwnedNativeResource {
	state := cx.state(tree.id) or { return none }
	lease := state.fs.retain(state.client) or { panic('client owning clone failed: ${err}') }
	return OwnedNativeResource{ value: BridgeNativeOwner{ value: lease, retain_value: state.fs.retain_native, release_value: state.fs.release_native } }
}

pub fn (tree &RemoteWorktree) observed_snapshot(scan_id u64, cx &WorktreeContext) bool {
	return (cx.state(tree.id) or { return false }).remote_snapshot.completed_scan_id >= scan_id
}

pub fn (tree &LocalWorktree) start_background_scanner(mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	cx.stop_scanner(tree.id)
	mut state := cx.state(tree.id) or { return error('worktree was dropped') }
	lease := state.fs.retain(state.fs.resource)!
	fs := FsBridge{ resource: lease, style: state.fs.style, execute: state.fs.execute, retain_native: state.fs.retain_native, release_native: state.fs.release_native }.into_owned()
	defer_reply := fs.call(FsRequest{ operation: .requires_poll_watcher, path: state.local_snapshot.snapshot.root_path }) or {
		fs.release(lease) or {}
		return err
	}
	defer_watch := state.force_defer_watch || (state.scanning_enabled && defer_reply.flag)
	mut watcher := Watcher{ null_watcher: true }
	if state.scanning_enabled && !defer_watch {
		reply := fs.call(FsRequest{ operation: .watch, path: state.local_snapshot.snapshot.root_path, latency_ms: fs_watch_latency }) or {
			fs.release(lease) or {}
			return err
		}
		watcher = Watcher{
			lease: reply.lease or {
				fs.release(lease) or {}
				return error('watch returned no lease')
			}
		}
	}
	state.scanner_generation++
	cx.scanners[tree.id] = BackgroundScanner{
		worktree_id:            tree.id
		generation:             state.scanner_generation
		state:                  BackgroundScannerState{ snapshot: state.local_snapshot.clone(), prev_snapshot: state.local_snapshot.snapshot.clone(), scanning_enabled: state.scanning_enabled }
		fs:                     fs
		fs_case_sensitive:      state.fs_case_sensitive
		watcher:                watcher
		settings:               state.settings.clone()
		share_private_files:    state.share_private
		track_git_repositories: state.visible
		is_single_file:         state.local_snapshot.snapshot.root_dir() == none
		defer_watch:            defer_watch
		global_ignore_path:     cx.global_gitignore_path
		home_dir:               cx.home_dir
		root_check_due:         cx.now_ms + root_path_check_interval
	}
	cx.states[tree.id] = state
}

pub fn (tree &LocalWorktree) restart_background_scanners(mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	tree.start_background_scanner(mut cx)!
	state := cx.state(tree.id) or { return error('worktree was dropped') }
	paths := state.local_snapshot.snapshot.sorted_entries().filter(it.is_always_included).map(it.path.clone())
	tree.refresh_entries_for_paths(paths, mut cx)!
}

pub fn (mut cx WorktreeContext) settings_changed(id u64, settings WorktreeSettings) ! {
	cx.drain_file_releases()
	cx.drain_file_releases()
	mut state := cx.state(id) or { return error('worktree was dropped') }
	if state.handle.kind != .local || state.settings == settings { return }
	state.settings = settings
	cx.states[id] = state
	LocalWorktree{ id: id }.restart_background_scanners(mut cx)!
}

pub fn (tree &LocalWorktree) share_private_files(mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return error('worktree was dropped') }
	state.share_private = true
	cx.states[tree.id] = state
	tree.restart_background_scanners(mut cx)!
}

pub fn (tree &LocalWorktree) update_abs_path_and_refresh(new_path string, mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return error('worktree was dropped') }
	state.local_snapshot.git_repositories.clear()
	state.local_snapshot.ignores_by_parent_abs_path.clear()
	name := state.local_snapshot.snapshot.style.file_name(new_path) or { '' }
	state.local_snapshot.snapshot.update_abs_path(new_path, valid_rel_path(name) or { '' })
	cx.states[tree.id] = state
	tree.restart_background_scanners(mut cx)!
}

pub fn (tree &LocalWorktree) set_snapshot(input LocalSnapshot, changes []ChangedEntry, mut cx WorktreeContext) {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return }
	mut next := input.clone()
	repo_changes := tree.changed_repos(state.local_snapshot.clone(), next.clone())
	if repo := next.local_repo_for_work_directory_path('') {
		next.snapshot.common_dir = repo.common_dir_abs_path
		next.snapshot.linked_worktree = !paths_component_equal(repo.repository_dir_abs_path.clone(), repo.common_dir_abs_path.clone(), state.fs.style)
		next.snapshot.repo_work_directory = repo.work_directory_abs_path
		next.snapshot.source_common_dir = repo.source_common_dir_abs_path
	} else {
		next.snapshot.common_dir = none
		next.snapshot.linked_worktree = false
		next.snapshot.repo_work_directory = none
		next.snapshot.source_common_dir = none
	}
	old := state.local_snapshot.snapshot.clone()
	changed := old.common_dir != next.snapshot.common_dir || old.linked_worktree != next.snapshot.linked_worktree
		|| old.repo_work_directory != next.snapshot.repo_work_directory || old.source_common_dir != next.snapshot.source_common_dir
	state.local_snapshot = next
	if mut observer := state.update_observer {
		observer.updates << state.local_snapshot.build_update(observer.project_id, state.local_snapshot.snapshot.worktree_id, changes)
		state.update_observer = observer
	}
	mut waiting := []SnapshotSubscription{}
	for subscription in state.snapshot_subscriptions {
		if state.local_snapshot.snapshot.completed_scan_id >= subscription.scan_id {
			cx.finish_task(subscription.task_id)
		} else {
			waiting << subscription
		}
	}
	state.snapshot_subscriptions = waiting
	cx.states[tree.id] = state
	if changes.len > 0 {
		cx.emit(Event{ worktree_id: tree.id, kind: .updated_entries, entries: changes })
	}
	if repo_changes.len > 0 {
		cx.emit(Event{ worktree_id: tree.id, kind: .updated_git_repositories, repositories: repo_changes })
	}
	if changed {
		cx.emit(Event{ worktree_id: tree.id, kind: .updated_root_repo_common_dir, old_root_repo_common_dir: old.common_dir })
	}
}

pub fn (tree &LocalWorktree) changed_repos(old LocalSnapshot, new LocalSnapshot) []UpdatedGitRepository {
	mut changes := []UpdatedGitRepository{}
	mut old_ids := old.git_repositories.keys()
	old_ids.sort()
	mut new_ids := new.git_repositories.keys()
	new_ids.sort()
	mut i := 0
	mut j := 0
	for i < old_ids.len || j < new_ids.len {
		if j < new_ids.len && (i >= old_ids.len || new_ids[j] < old_ids[i]) {
			repo := new.git_repositories[new_ids[j]] or {
				j++
				continue
			}
			changes << UpdatedGitRepository{
				work_directory_id:           repo.work_directory_id
				new_work_directory_abs_path: repo.work_directory_abs_path
				dot_git_abs_path:            repo.dot_git_abs_path
				repository_dir_abs_path:     repo.repository_dir_abs_path
				common_dir_abs_path:         repo.common_dir_abs_path
			}
			j++
			continue
		}
		if i < old_ids.len && (j >= new_ids.len || old_ids[i] < new_ids[j]) {
			repo := old.git_repositories[old_ids[i]] or {
				i++
				continue
			}
			changes << UpdatedGitRepository{
				work_directory_id:           repo.work_directory_id
				old_work_directory_abs_path: repo.work_directory_abs_path
				dot_git_abs_path:            if j >= new_ids.len {
					?string(repo.dot_git_abs_path)
				} else {
					none
				}
				repository_dir_abs_path:     if j >= new_ids.len {
					?string(repo.repository_dir_abs_path)
				} else {
					none
				}
				common_dir_abs_path:         if j >= new_ids.len {
					?string(repo.common_dir_abs_path)
				} else {
					none
				}
			}
			i++
			continue
		}
		old_repo := old.git_repositories[old_ids[i]] or {
			i++
			j++
			continue
		}
		new_repo := new.git_repositories[new_ids[j]] or {
			i++
			j++
			continue
		}
		assert new_repo.git_dir_scan_id >= old_repo.git_dir_scan_id
		if new_repo.git_dir_scan_id != old_repo.git_dir_scan_id || new_repo.work_directory_abs_path != old_repo.work_directory_abs_path {
			changes << UpdatedGitRepository{
				work_directory_id:           new_repo.work_directory_id
				old_work_directory_abs_path: old_repo.work_directory_abs_path
				new_work_directory_abs_path: new_repo.work_directory_abs_path
				dot_git_abs_path:            new_repo.dot_git_abs_path
				repository_dir_abs_path:     new_repo.repository_dir_abs_path
				common_dir_abs_path:         new_repo.common_dir_abs_path
			}
		}
		i++
		j++
	}
	return changes
}

pub fn (mut cx WorktreeContext) apply_scan_state(id u64, status ScanState) {
	cx.drain_file_releases()
	cx.drain_file_releases()
	mut state := cx.state(id) or { return }
	match status.kind {
		.started {
			state.is_scanning = true
			cx.states[id] = state
		}
		.updated {
			state.is_scanning = status.scanning
			if !status.scanning {
				for waiter in state.scan_waiters { cx.finish_task(waiter) }
				state.scan_waiters.clear()
			}
			cx.states[id] = state
			LocalWorktree{ id: id }.set_snapshot(status.snapshot, status.changes, mut cx)
			for barrier in status.barriers { cx.finish_task(barrier) }
		}
		.root_updated {
			LocalWorktree{ id: id }.update_abs_path_and_refresh(status.new_path, mut cx) or { cx.logs << err.msg() }
		}
		.root_deleted { cx.emit(Event{ worktree_id: id, kind: .deleted }) }
	}
}

pub fn (tree &RemoteWorktree) disconnected_from_host(mut cx WorktreeContext) {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return }
	state.disconnected = true
	for subscription in state.snapshot_subscriptions {
		cx.fail_task(subscription.task_id, 'snapshot channel closed')
	}
	state.snapshot_subscriptions.clear()
	cx.states[tree.id] = state
}

pub fn (tree &RemoteWorktree) update_from_remote(update UpdateWorktree, mut cx WorktreeContext) {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return }
	if state.disconnected { return }
	state.background_snapshot.apply_remote_update(update.clone(), state.settings.parent_dir_scan_inclusions)
	state.background_updates << update
	cx.states[tree.id] = state
}

pub fn (mut cx WorktreeContext) apply_remote_updates(id u64) {
	cx.drain_file_releases()
	cx.drain_file_releases()
	mut state := cx.state(id) or { return }
	if state.handle.kind != .remote || state.background_updates.len == 0 { return }
	old := state.remote_snapshot.clone()
	state.remote_snapshot = state.background_snapshot.clone()
	mut changed := []ChangedEntry{}
	for update in state.background_updates {
		for removed in update.removed_entries {
			if entry := old.entry_for_id(project_entry_id_from_proto(removed)) {
				changed << ChangedEntry{ path: entry.path, entry_id: entry.id, change: .removed }
			}
		}
		for entry in update.updated_entries {
			if path := valid_rel_path(entry.path) {
				changed << ChangedEntry{ path: path, entry_id: project_entry_id_from_proto(entry.id), change: .added_or_updated }
			} else {
				cx.logs << err.msg()
			}
		}
		if mut observer := state.update_observer {
			observer.updates << update.clone()
			state.update_observer = observer
		}
	}
	state.background_updates.clear()
	first := !state.received_initial_update
	state.received_initial_update = true
	next := state.remote_snapshot.clone()
	if changed.len > 0 {
		cx.emit(Event{ worktree_id: id, kind: .updated_entries, entries: changed })
	}
	if next.common_dir != old.common_dir || next.linked_worktree != old.linked_worktree || next.repo_work_directory != old.repo_work_directory
		|| next.source_common_dir != old.source_common_dir || (first && next.common_dir == none) {
		cx.emit(Event{ worktree_id: id, kind: .updated_root_repo_common_dir, old_root_repo_common_dir: old.common_dir })
	}
	mut waiting := []SnapshotSubscription{}
	for subscription in state.snapshot_subscriptions {
		if next.completed_scan_id >= subscription.scan_id {
			cx.finish_task(subscription.task_id)
		} else {
			waiting << subscription
		}
	}
	state.snapshot_subscriptions = waiting
	cx.states[id] = state
	cx.notify(id)
}

pub fn (tree &Worktree) wait_for_snapshot(scan_id u64, mut cx WorktreeContext) !u64 {
	cx.drain_file_releases()
	return if tree.is_local() {
		LocalWorktree{ id: tree.id }.wait_for_snapshot(scan_id, mut cx)!
	} else {
		RemoteWorktree{ id: tree.id }.wait_for_snapshot(scan_id, mut cx)!
	}
}

pub fn (tree &LocalWorktree) wait_for_snapshot(scan_id u64, mut cx WorktreeContext) !u64 {
	cx.drain_file_releases()
	return cx.subscribe_snapshot(tree.id, scan_id)
}

pub fn (tree &RemoteWorktree) wait_for_snapshot(scan_id u64, mut cx WorktreeContext) !u64 {
	cx.drain_file_releases()
	return cx.subscribe_snapshot(tree.id, scan_id)
}

fn (mut cx WorktreeContext) subscribe_snapshot(id u64, scan_id u64) !u64 {
	mut state := cx.state(id) or { return error('worktree was dropped') }
	mut task := cx.begin_task(id, .wait_snapshot)!
	task.scan_id = scan_id
	snapshot := state.handle.snapshot(cx) or { return error('worktree was dropped') }
	if snapshot.completed_scan_id >= scan_id {
		task.status = .ready
	} else if state.disconnected {
		task.status = .failed
		task.failure = 'snapshot channel closed'
	} else {
		state.snapshot_subscriptions << SnapshotSubscription{ scan_id: scan_id, task_id: task.id }
		state.snapshot_subscriptions.sort(a.scan_id < b.scan_id)
	}
	cx.states[id] = state
	return cx.store_task(task)
}

pub fn (tree &LocalWorktree) scan_complete(mut cx WorktreeContext) !u64 {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return error('worktree was dropped') }
	mut task := cx.begin_task(tree.id, .scan_complete)!
	if state.is_scanning { state.scan_waiters << task.id } else { task.status = .ready }
	cx.states[tree.id] = state
	return cx.store_task(task)
}

pub fn example_summary() string {
	mut snapshot := new_snapshot(1, 'worktree', '/worktree', .posix)
	root := entry_to_proto(new_entry('', Metadata{ is_dir: true }, ProjectEntryId{ value: 1 }, snapshot.root_char_bag.clone(), none))
	snapshot.insert_entry(root, PathMatcher{}) or { return err.msg() }
	return 'worktree: ${snapshot.entry_count()} indexed root, scan ${snapshot.scan_id()}, ${snapshot.file_count()} files'
}
