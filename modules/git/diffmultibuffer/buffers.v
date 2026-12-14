// SPDX-License-Identifier: GPL-3.0-or-later
module diffmultibuffer

import modules.project.lsplogstore as native

fn (mut value LoadedBuffer) drop() {
	value.display_buffer.release()
	value.main_buffer.release()
	value.diff.release()
	for mut conflict in value.conflict_set { conflict.release() }
}

pub fn (binding &BufferBinding) invoke(event BufferEvent, mut view DiffMultibuffer, mut host Host) bool {
	if binding.kind == .diff && event != .diff_changed { return false }
	mut owner := binding.view.upgrade() or { return false }
	defer { owner.release() }
	if owner.id() != view.identity.id { return false }
	view.buffer_ranges_changed(binding.repo_path.clone(), binding.path_key.clone(), binding.file_status, binding.loaded.clone(), mut host)
	return true
}

pub fn (mut view DiffMultibuffer) register_buffer(repo_path string, path_key PathKey, status FileStatus, loaded LoadedBuffer, mut host Host) ?u64 {
	mut owned := loaded
	defer { owned.drop() }
	return view.register_buffer_borrowed(repo_path, path_key, status, &owned, mut host)
}

// Reading the optional pending path must not take it out of the view. Rust
// compares pending_scroll.as_ref(); an owning option extraction would lose a
// request when an earlier, unrelated buffer is registered.
fn (view &DiffMultibuffer) pending_path_matches(path &PathKey) bool {
	if pending := view.pending_scroll { return pending == *path }
	return false
}

fn (mut view DiffMultibuffer) register_buffer_borrowed(repo_path string, path_key PathKey, status FileStatus, loaded &LoadedBuffer, mut host Host) ?u64 {
	diff_subscription := host.bind_buffer(BufferBinding{ kind: .diff, view: view.identity.clone(), repo_path: repo_path.clone(), path_key: path_key.clone(), file_status: status, loaded: loaded.clone() })
	mut conflict_subscription := []native.Entity{}
	if loaded.conflict_set.len > 0 {
		conflict_subscription << host.bind_buffer(BufferBinding{ kind: .conflict, view: view.identity.clone(), repo_path: repo_path.clone(), path_key: path_key.clone(), file_status: status, loaded: loaded.clone() })
	}
	view.buffer_subscriptions[repo_path] = BufferSubscriptions{ diff: loaded.diff.clone(), display_buffer: loaded.display_buffer.clone(), diff_subscription: diff_subscription, conflict_set: loaded.conflict_set.clone(), conflict_subscription: conflict_subscription }
	mut snapshot := host.buffer_snapshot(&loaded.display_buffer)
	defer { snapshot.release() }
	mut ranges := []PointRange{}
	if loaded.conflict_set.len > 0 {
		ranges = host.conflict_ranges(&loaded.conflict_set[0], &snapshot)
	}
	if ranges.len == 0 { ranges = host.diff_ranges(&loaded.diff, &snapshot) }
	buffer_id := snapshot.remote_id
	was_empty := host.buffer_state(&view.buffer).empty
	is_new := host.update_excerpts(&view.split_editor, path_key.clone(), loaded.display_buffer.clone(), ranges, host.context_lines(), loaded.diff.clone())
	if loaded.conflict_set.len > 0 {
		host.conflict_ranges_updated(&view.split_editor, loaded.conflict_set[0].clone())
	}
	if was_empty {
		anchor := MultiAnchor{ kind: .minimum }
		host.select(&view.split_editor, [MultiRange{ start: anchor, end: anchor }], .no_scroll)
	}
	needs_fold := is_new && (status.is_deleted() || (status.is_untracked() && host.settings().collapse_untracked_diff))
	if host.buffer_state(&view.buffer).empty && host.focus_state(&view.split_editor, &view.focus).editor_contains_focused {
		host.focus_handle(&view.focus)
	} else if host.focus_state(&view.split_editor, &view.focus).view_focused && !host.buffer_state(&view.buffer).empty {
		mut editor_focus := host.editor_focus(&view.split_editor)
		defer { editor_focus.release() }
		host.focus_handle(&editor_focus)
	}
	if view.pending_path_matches(&path_key) { view.move_to_path(path_key.clone(), mut host) }
	return if needs_fold { ?u64(buffer_id) } else { none }
}

pub fn (mut view DiffMultibuffer) buffer_ranges_changed(repo_path string, path_key PathKey, status FileStatus, loaded LoadedBuffer, mut host Host) {
	mut owned := loaded
	defer { owned.drop() }
	if host.buffer_state(&owned.display_buffer).dirty { return }
	_ := view.register_buffer_borrowed(repo_path, path_key, status, &owned, mut host)
}

fn (mut snapshot BufferSnapshot) release() { snapshot.owner.release() }

fn (mut snapshot Snapshot) release() { snapshot.owner.release() }

fn (mut batch LoadBatch) release() {
	batch.repo.clear()
	batch.entries.clear()
}

pub fn refresh(view native.WeakEntity) Work { return Work{ view: view } }

fn (mut work Work) drop() {
	work.view.release()
	for mut entry in work.entries {
		entry.load.release()
		for mut loaded in entry.loaded { loaded.drop() }
	}
	for mut task in work.yield_task { task.release() }
}

fn (mut work Work) finish(message string) PollState {
	work.error_message = message
	work.done = true
	work.entries.clear()
	work.yield_task.clear()
	return .ready
}

fn (mut work Work) prepare(mut view DiffMultibuffer, mut host Host) {
	mut batch := host.load_buffers(&view.diff_list)
	defer { batch.release() }
	work.was_loading = batch.was_loading
	mut snapshot := host.snapshot(&view.buffer)
	defer { snapshot.release() }
	mut previous := map[string]BufferPath{}
	for path in snapshot.buffer_paths { previous[path.path.identity()] = path.clone() }
	mut live := []string{}
	if batch.repo.len > 0 {
		for batch.entries.len > 0 {
			entry := batch.entries.pop_left()
			if entry.repo_path !in live { live << entry.repo_path.clone() }
			path_key := project_diff_path_key(&batch.repo[0], &entry.repo_path, entry.status, mut host)
			previous.delete(path_key.identity())
			mut at := 0
			for at < work.entries.len && work.entries[at].path_key.cmp(&path_key) < 0 { at++ }
			queued := QueuedLoad{ path_key: path_key, repo_path: entry.repo_path, status: entry.status, load: entry.load }
			if at < work.entries.len && work.entries[at].path_key == queued.path_key {
				work.entries[at] = queued
			} else {
				work.entries.insert(at, queued)
			}
		}
	}
	mut repo_path_by_id := map[u64]string{}
	for path, subscription in &view.buffer_subscriptions {
		repo_path_by_id[host.remote_id(&subscription.display_buffer)] = path.clone()
	}
	for _, previous_path in previous {
		if repo_path := repo_path_by_id[previous_path.buffer_id] {
			view.buffer_subscriptions.delete(repo_path)
		}
		host.remove_conflict_buffers(&view.split_editor, [previous_path.buffer_id])
		host.remove_excerpts(&view.split_editor, previous_path.path.clone())
	}
	mut obsolete := []string{}
	for path, _ in view.buffer_subscriptions { if path !in live { obsolete << path.clone() } }
	for path in obsolete { view.buffer_subscriptions.delete(path) }
	work.started = true
}

// The loaded result has one owner even when a weak update is skipped. Keeping
// it in this consuming scope releases its buffers on every exit, matching the
// dropped Rust update closure when the view has already disappeared.
fn (mut work Work) register_loaded(loaded LoadedBuffer, mut view DiffMultibuffer, mut host Host) {
	mut owned := loaded
	defer { owned.drop() }
	mut owner := work.view.upgrade() or { return }
	defer { owner.release() }
	if owner.id() != view.identity.id { return }
	if id := view.register_buffer_borrowed(work.entries[work.index].repo_path.clone(), work.entries[work.index].path_key.clone(), work.entries[work.index].status, &owned, mut host) {
		work.buffers_to_fold << id
	}
}

// Polling drives only the first sixteen unfinished entries. Completed results
// are retained in their sorted slots until preceding entries have been applied.
pub fn (mut work Work) poll(mut view DiffMultibuffer, mut host Host) PollState {
	if work.done { return .ready }
	if !work.started {
		mut owner := work.view.upgrade() or { return work.finish('diff multibuffer was released') }
		defer { owner.release() }
		if owner.id() != view.identity.id {
			return work.finish('diff multibuffer identity mismatch')
		}
		work.prepare(mut view, mut host)
	}
	if work.yield_task.len > 0 {
		if host.poll_yield(&work.yield_task[0]) == .pending { return .pending }
		work.yield_task.clear()
		if message := work.entries[work.index].error_message {
			host.log_error(message.clone())
		} else {
			assert work.entries[work.index].loaded.len == 1
			if !host.window_available() { return work.finish('window was released') }
			work.register_loaded(work.entries[work.index].loaded.pop(), mut view, mut host)
		}
		work.index++
	}
	if work.index == work.entries.len {
		mut owner := work.view.upgrade() or { return work.finish('diff multibuffer was released') }
		defer { owner.release() }
		if owner.id() != view.identity.id {
			return work.finish('diff multibuffer identity mismatch')
		}
		if work.buffers_to_fold.len > 0 {
			host.fold_buffers(&view.split_editor, work.buffers_to_fold.clone())
		}
		// A list still loading had no files to scroll to, so the scroll
		// waits for the refresh that brings them.
		if !work.was_loading { view.pending_scroll = none }
		host.notify()
		return work.finish('')
	}
	// Ordered, so excerpts don't shift under the reader as later files arrive.
	limit := if work.index + max_concurrent_buffer_loads < work.entries.len {
		work.index + max_concurrent_buffer_loads
	} else {
		work.entries.len
	}
	for index in work.index .. limit {
		if work.entries[index].ready { continue }
		result := host.poll_load(&work.entries[index].load)
		if result.state == .ready {
			work.entries[index].ready = true
			work.entries[index].error_message = result.error_message
			work.entries[index].loaded = result.loaded
			work.entries[index].load.release()
		}
	}
	if work.entries[work.index].ready {
		// Buffered loads can already be complete when we poll them, in which
		// case this loop never awaits and starves the foreground thread.
		work.yield_task = [host.yield_now()]
	}
	return .pending
}
