// SPDX-License-Identifier: GPL-3.0-or-later
module actionlog

// Create an empty action log associated with a retained project entity. log_id
// is GPUI's identity used for weak callback delivery; it does not retain self.
// BEGIN action_log source comments L67-L67
// Create an empty action log that takes ownership of its project entity lease.
// END action_log source comments
pub fn new_action_log(project Entity, log_id u64) ActionLog {
	assert project.kind() == .project
	return ActionLog{ project_handle: project, log_id: log_id }
}

// This consuming builder moves the log, just as Rust's `mut self` does.
pub fn (log ActionLog) with_linked_action_log(linked Entity) ActionLog {
	assert linked.kind() == .action_log
	mut moved := log
	moved.linked_action_log = [linked]
	return moved
}

// The returned lease shares project identity and can safely outlive this log.
pub fn (log &ActionLog) project() Entity { return log.project_handle.clone() }

pub fn (log &ActionLog) file_read_time(path &string) ?i64 {
	if value := log.file_read_times[*path] { return value }
	return none
}

fn (log &'a ActionLog) host['a]() &'a Host { return log.project_handle.host() }

fn (log &ActionLog) index_of(buffer_id u64) ?int {
	for index in 0 .. log.tracked_buffers.len {
		tracked := &log.tracked_buffers[index]
		if tracked.buffer.id() == buffer_id { return index }
	}
	return none
}

fn (mut log ActionLog) notify() {
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	core.api.notify(core.id, log.log_id)
}

fn (mut log ActionLog) update_file_read_time(buffer &Entity) ! {
	mut snapshot := buffer.snapshot()!
	defer { snapshot.drop() }
	if file := snapshot.data_ref().file {
		if file.is_local {
			if mtime := file.mtime { log.file_read_times[file.absolute_path] = mtime }
		}
	}
}

fn (mut log ActionLog) remove_file_read_time(buffer &Entity) ! {
	mut snapshot := buffer.snapshot()!
	defer { snapshot.drop() }
	if file := snapshot.data_ref().file {
		if file.is_local { log.file_read_times.delete(file.absolute_path) }
	}
}

fn (mut log ActionLog) track_buffer_internal(buffer &Entity, is_created bool) !int {
	mut status := TrackedBufferStatus{ kind: .modified }
	mut snapshot := buffer.snapshot()!
	defer { snapshot.drop() }
	if is_created {
		mut existing := ?string(none)
		if index := log.index_of(buffer.id()) {
			tracked := &log.tracked_buffers[index]
			if tracked.status.kind == .created {
				if text := tracked.status.existing_file_content { existing = text.clone() }
			} else {
				existing = tracked.diff_base.clone()
			}
			// Removing a tracker cancels its worker/subscription and releases its LSP
			// registration before installing a fresh Created tracker.
			log.tracked_buffers.delete(index)
		} else if file := snapshot.data_ref().file {
			if file.exists { existing = snapshot.data_ref().text.clone() }
		}
		status = TrackedBufferStatus{ kind: .created, existing_file_content: existing }
	}
	if index := log.index_of(buffer.id()) {
		log.tracked_buffers[index].version = snapshot.data_ref().version.clone()
		return index
	}
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	lsp_id := core.api.register_lsp(core.id, log.project_handle.id(), buffer.id())!
	lsp := new_resource(&host, .lsp_handle, lsp_id)
	diff_id := core.api.create_diff(core.id, snapshot.data_ref())!
	diff := new_entity(&host, .diff, diff_id)!
	core.api.install_restore_operations(core.id, diff.id())!
	mut base := snapshot.data_ref().text.clone()
	mut unreviewed := []RowEdit{}
	if is_created {
		if previous := optional_existing(&status) { base = previous.clone() } else { base = '' }
		unreviewed << RowEdit{ old: RowRange{0, max_point(&base).row + 1}, new: RowRange{0, max_point(&snapshot.data_ref().text).row + 1} }
	}
	worker_id := core.api.start_maintainer(core.id, log.log_id, buffer.id())!
	worker := new_resource(&host, .maintainer, worker_id)
	subscription_id := core.api.subscribe_buffer(core.id, log.log_id, buffer.id())!
	subscription := new_resource(&host, .subscription, subscription_id)
	version := snapshot.data_ref().version.clone()
	// BTreeMap<Entity<Buffer>, _> iteration is entity-ID order, retained here by
	// insertion into an ordered vector rather than an unordered V map.
	mut index := 0
	for index < log.tracked_buffers.len && log.tracked_buffers[index].buffer.id() < buffer.id() {
		index++
	}
	tracked := TrackedBuffer{
		buffer:           buffer.clone()
		diff:             diff
		lsp_handle:       lsp
		maintainer:       worker
		subscription:     subscription
		diff_base:        base
		unreviewed_edits: unreviewed
		status:           status
		version:          version
		snapshot:         snapshot.clone()
	}
	log.tracked_buffers.insert(index, tracked)
	return index
}

pub fn (mut log ActionLog) handle_buffer_event(buffer &Entity, event BufferEvent) ! {
	match event {
		.edited {
			index := log.index_of(buffer.id()) or { return }
			mut snapshot := buffer.snapshot()!
			defer { snapshot.drop() }
			if !snapshot.data_ref().version.changed_since(&log.tracked_buffers[index].version) {
				return
			}
			log.handle_buffer_edited(buffer)!
		}
		.file_handle_changed { log.handle_buffer_file_changed(buffer)! }
		.other {}
	}
}

fn (mut log ActionLog) handle_buffer_edited(buffer &Entity) ! {
	index := log.index_of(buffer.id()) or { return }
	log.tracked_buffers[index].schedule_diff_update(.user, log.log_id)!
}

fn (mut log ActionLog) handle_buffer_file_changed(buffer &Entity) ! {
	index := log.index_of(buffer.id()) or { return }
	mut snapshot := buffer.snapshot()!
	defer { snapshot.drop() }
	status := log.tracked_buffers[index].status.kind
	if status == .created || status == .modified {
		if file := snapshot.data_ref().file {
			if file.deleted {
				// BEGIN action_log source comments L258-L259
				// When an external actor deletes a tool-edited buffer, remove its tracker.
				// END action_log source comments
				// Stop tracking a tool-edited buffer when an external actor deletes it.
				log.tracked_buffers.delete(index)
			}
		}
	} else if file := snapshot.data_ref().file {
		if !file.deleted {
			// BEGIN action_log source comments L270-L272
			// When an externally resurrected buffer was tracked as deleted, discard its old
			// review state and register it again as an ordinary modified buffer.
			// END action_log source comments
			// External resurrection clears the old tracked edits and starts afresh.
			log.tracked_buffers.delete(index)
			log.track_buffer_internal(buffer, false)!
		}
	}
	log.notify()
}

// The host drives this foreground worker after wake_maintainer. Its resource ID
// prevents a stale callback from advancing a replacement tracker. The worker
// owns queued snapshots and gives buffer updates priority over coalesced Git
// base notifications, preserving select_biased! and watch::channel behavior.
pub fn (mut log ActionLog) maintain_diff(buffer_id u64, maintainer_id u64) ! {
	index := log.index_of(buffer_id) or { return }
	if log.tracked_buffers[index].maintainer.id != maintainer_id || log.tracked_buffers[index].diff_worker_failed {
		return
	}
	log.maintain_diff_loop(buffer_id, maintainer_id) or {
		if current := log.index_of(buffer_id) {
			if log.tracked_buffers[current].maintainer.id == maintainer_id {
				// A failed Rust worker exits and drops its receiver. Future sends fail;
				// they must not silently restart that worker on a later notification.
				log.tracked_buffers[current].diff_worker_failed = true
				log.tracked_buffers[current].updates.clear()
			}
		}
		return err
	}
}

fn (mut log ActionLog) maintain_diff_loop(buffer_id u64, maintainer_id u64) ! {
	mut index := log.index_of(buffer_id) or { return }
	if log.tracked_buffers[index].maintainer.id != maintainer_id { return }
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	if !log.tracked_buffers[index].git_opened {
		log.tracked_buffers[index].git_opened = true
		if git_id := core.api.open_git_diff(core.id, log.project_handle.id(), buffer_id) {
			git := new_entity(&host, .diff, git_id)!
			subscription_id := core.api.subscribe_git(core.id, maintainer_id, git_id)!
			log.tracked_buffers[index].git_diff = [git]
			log.tracked_buffers[index].git_subscription = [new_resource(&host, .git_subscription, subscription_id)]
		}
		// A missing/unavailable Git diff is intentionally ignored, as .await.ok().
	}
	for {
		index = log.index_of(buffer_id) or { return }
		if log.tracked_buffers[index].maintainer.id != maintainer_id { return }
		if log.tracked_buffers[index].updates.len > 0 {
			mut update := log.tracked_buffers[index].updates.pop_left()
			defer { update.snapshot.drop() }
			log.track_edits(buffer_id, update.author, &update.snapshot)!
		} else if log.tracked_buffers[index].git_base_changed {
			log.tracked_buffers[index].git_base_changed = false
			if git := clone_git(&log.tracked_buffers[index]) {
				log.keep_committed_edits(buffer_id, &git)!
			}
		} else {
			break
		}
	}
}

pub fn (mut log ActionLog) git_base_changed(buffer_id u64, maintainer_id u64) {
	index := log.index_of(buffer_id) or { return }
	if log.tracked_buffers[index].maintainer.id != maintainer_id || log.tracked_buffers[index].diff_worker_failed {
		return
	}
	log.tracked_buffers[index].git_base_changed = true
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	core.api.wake_maintainer(core.id, log.log_id, buffer_id)
}

fn (mut log ActionLog) track_edits(buffer_id u64, author ChangeAuthor, snapshot &Snapshot) ! {
	index := log.index_of(buffer_id) or { return error('buffer not tracked') }
	mut host := log.host().clone()
	defer { host.drop() }
	mut base := log.tracked_buffers[index].diff_base.clone()
	mut old_snapshot := log.tracked_buffers[index].snapshot.clone()
	defer { old_snapshot.drop() }
	patch := log.tracked_buffers[index].unreviewed_edits.clone()
	edits := diff_snapshots(&host, &old_snapshot, snapshot)!
	if author == .user {
		application := apply_non_conflicting_edits(&patch, edits, base, &snapshot.data_ref().text)
		base = application.text
	}
	log.update_diff(buffer_id, snapshot, base)!
}

fn (mut log ActionLog) keep_committed_edits(buffer_id u64, git_diff &Entity) ! {
	index := log.index_of(buffer_id) or { return error('buffer not tracked') }
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	mut snapshot := log.tracked_buffers[index].snapshot.clone()
	defer { snapshot.drop() }
	git_base := core.api.git_base(core.id, git_diff.id())!
	agent_base := log.tracked_buffers[index].diff_base.clone()
	old_unreviewed := log.tracked_buffers[index].unreviewed_edits.clone()
	mut base := ''
	if snapshot.data_ref().text == git_base {
		base = git_base.clone()
	} else {
		committed := core.api.line_diff(core.id, &agent_base, &git_base)!
		base = keep_matching_committed_edits(&agent_base, &git_base, &snapshot.data_ref().text, &old_unreviewed, &committed)
	}
	log.update_diff(buffer_id, &snapshot, base)!
}

fn (mut log ActionLog) update_diff(buffer_id u64, snapshot &Snapshot, new_base string) ! {
	index := log.index_of(buffer_id) or { return error('buffer not tracked') }
	mut diff := log.tracked_buffers[index].diff.clone()
	defer { diff.drop() }
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	hunks := core.api.set_diff_base(core.id, diff.id(), &new_base, snapshot.data_ref())!
	mut unreviewed := []RowEdit{}
	for hunk in hunks {
		old_range := PointRange{offset_to_point(&new_base, hunk.diff_base_byte_range.start), offset_to_point(&new_base, hunk.diff_base_byte_range.end)}
		push_patch(mut unreviewed, point_to_row_edit(PointEdit{ old: old_range, new: hunk.range }, &new_base, &snapshot.data_ref().text))
	}
	target := log.index_of(buffer_id) or { return error('buffer not tracked') }
	log.tracked_buffers[target].diff_base = new_base
	log.tracked_buffers[target].snapshot = snapshot.clone()
	log.tracked_buffers[target].unreviewed_edits = unreviewed
	log.notify()
}

// Record a read so subsequent user edits make this buffer stale for the agent.
// BEGIN action_log source comments L532-L532
// Track this agent read so a later user edit can make the buffer stale.
// END action_log source comments
pub fn (mut log ActionLog) buffer_read(buffer &Entity) ! { log.buffer_read_impl(buffer, true)! }

pub fn (mut log ActionLog) buffer_read_impl(buffer &Entity, record_file_read_time bool) ! {
	log.forward(.read, buffer, false)!
	// BEGIN action_log source comments L544-L544
	// Forward the read for shared review tracking while leaving the linked agent's
	// file-read timestamp untouched.
	// END action_log source comments
	// Linked agents may not have read the file, so only this log records mtime.
	if record_file_read_time { log.update_file_read_time(buffer)! }
	log.track_buffer_internal(buffer, false)!
}

// Track a created buffer, retaining the preexisting content for rejection.
// BEGIN action_log source comments L555-L555
// Track a file created by the agent so its context and review state can refresh.
// END action_log source comments
pub fn (mut log ActionLog) buffer_created(buffer &Entity) ! {
	log.buffer_created_impl(buffer, true)!
}

pub fn (mut log ActionLog) buffer_created_impl(buffer &Entity, record_file_read_time bool) ! {
	log.forward(.created, buffer, false)!
	// BEGIN action_log source comments L567-L567
	// Forward creation without recording a read timestamp for an agent that may
	// never have read the file.
	// END action_log source comments
	// Forwarding Created must not imply that the parent agent read this file.
	if record_file_read_time { log.update_file_read_time(buffer)! }
	log.track_buffer_internal(buffer, true)!
}

// Mark a tool edit and enqueue its snapshot without rebasing it into the base.
// BEGIN action_log source comments L578-L578
// Record an agent edit and its version, then queue an agent-authored diff update.
// END action_log source comments
pub fn (mut log ActionLog) buffer_edited(buffer &Entity) ! { log.buffer_edited_impl(buffer, true)! }

pub fn (mut log ActionLog) buffer_edited_impl(buffer &Entity, record_file_read_time bool) ! {
	log.forward(.edited, buffer, false)!
	// BEGIN action_log source comments L590-L590
	// A forwarded edit affects shared review state, but its read mtime belongs only
	// to the agent that actually performed the operation.
	// END action_log source comments
	// The read timestamp remains local even though the edit itself is forwarded.
	if record_file_read_time { log.update_file_read_time(buffer)! }
	mut snapshot := buffer.snapshot()!
	defer { snapshot.drop() }
	version := snapshot.data_ref().version.clone()
	index := log.track_buffer_internal(buffer, false)!
	if log.tracked_buffers[index].status.kind == .deleted {
		log.tracked_buffers[index].status = TrackedBufferStatus{ kind: .modified }
	}
	log.tracked_buffers[index].version = version
	log.tracked_buffers[index].schedule_diff_update(.agent, log.log_id)!
}

fn (log &ActionLog) forward(kind ForwardKind, buffer &Entity, record_time bool) ! {
	if log.linked_action_log.len > 0 {
		linked := &log.linked_action_log[0]
		mut host := log.host().clone()
		defer { host.drop() }
		core := host.core.get()
		core.api.forward_buffer(core.id, linked.id(), kind, buffer.id(), record_time)!
	}
}

pub fn (mut log ActionLog) will_delete_buffer(buffer &Entity) ! {
	// BEGIN action_log source comments L609-L609
	// Deleting a tracked file may remove its file-read timestamp from linked logs.
	// END action_log source comments
	// File-read-time removal may propagate to the linked action log.
	log.remove_file_read_time(buffer)!
	has_linked := log.linked_action_log.len > 0
	index := log.track_buffer_internal(buffer, false)!
	match log.tracked_buffers[index].status.kind {
		.created {
			log.tracked_buffers.delete(index)
			log.notify()
		}
		.modified {
			log.tracked_buffers[index].status = TrackedBufferStatus{ kind: .deleted }
			if !has_linked {
				mut host := log.host().clone()
				defer { host.drop() }
				core := host.core.get()
				empty := ''
				core.api.set_text(core.id, buffer.id(), &empty)!
				log.tracked_buffers[index].schedule_diff_update(.agent, log.log_id)!
			}
		}
		.deleted {}
	}
	log.forward(.will_delete, buffer, false)!
	// The parent empties the buffer before the child captures its deletion diff.
	if has_linked {
		if current := log.index_of(buffer.id()) {
			log.tracked_buffers[current].schedule_diff_update(.agent, log.log_id)!
		}
	}
	log.notify()
}

fn (tracked &TrackedBuffer) has_edits() !bool {
	mut host := tracked.buffer.host().clone()
	defer { host.drop() }
	core := host.core.get()
	return core.api.has_diff_hunks(core.id, tracked.diff.id(), tracked.buffer.id())
}

fn (mut tracked TrackedBuffer) schedule_diff_update(author ChangeAuthor, log_id u64) ! {
	if tracked.diff_worker_failed { return }
	mut snapshot := tracked.buffer.snapshot()!
	defer { snapshot.drop() }
	tracked.updates << DiffUpdate{ author: author, snapshot: snapshot.clone() }
	mut host := tracked.buffer.host().clone()
	defer { host.drop() }
	core := host.core.get()
	core.api.wake_maintainer(core.id, log_id, tracked.buffer.id())
}

// Owned clones retain the same native entities. The source's iterator is eager
// here; order remains BTreeMap order, and callers cannot invalidate internal rows.
// BEGIN action_log source comments L1022-L1022
// Return buffer and diff entity leases for buffers with unreviewed diff hunks,
// in the same ordered traversal as the source BTreeMap.
// END action_log source comments
pub fn (log &ActionLog) changed_buffers() ![]ChangedBuffer {
	mut changed := []ChangedBuffer{}
	for index in 0 .. log.tracked_buffers.len {
		tracked := &log.tracked_buffers[index]
		if tracked.has_edits()! {
			changed << ChangedBuffer{ buffer: tracked.buffer.clone(), diff: tracked.diff.clone() }
		}
	}
	return changed
}

// Buffer entities are retained in this snapshot of the original borrowed
// iterator; no mutable state or CRDT snapshot is independently duplicated.
// BEGIN action_log source comments L1038-L1038
// Report nondeleted file-backed buffers whose current vector version differs
// from the version last read or edited by this agent.
// END action_log source comments
pub fn (log &ActionLog) stale_buffers() ![]Entity {
	mut stale := []Entity{}
	for index in 0 .. log.tracked_buffers.len {
		tracked := &log.tracked_buffers[index]
		mut current := tracked.buffer.snapshot()!
		defer { current.drop() }
		if !tracked.version.equals(&current.data_ref().version) {
			if file := current.data_ref().file {
				if !file.deleted { stale << tracked.buffer }
			}
		}
	}
	return stale
}

// BEGIN action_log source comments L1033-L1033
// Sum the added and removed row counts across all currently unreviewed buffers.
// END action_log source comments
pub fn (log &ActionLog) diff_stats() !DiffStats {
	changed := log.changed_buffers()!
	return all_files(&changed)
}

pub fn single_file(diff &Entity) !DiffStats {
	mut host := diff.host().clone()
	defer { host.drop() }
	core := host.core.get()
	return core.api.diff_counts(core.id, diff.id())
}

pub fn all_files(changed &[]ChangedBuffer) !DiffStats {
	mut total := DiffStats{}
	for buffer in changed {
		stats := single_file(&buffer.diff)!
		total.lines_added += stats.lines_added
		total.lines_removed += stats.lines_removed
	}
	return total
}

fn optional_existing(status &TrackedBufferStatus) ?string {
	if text := status.existing_file_content { return text.clone() }
	return none
}

fn clone_git(tracked &TrackedBuffer) ?Entity {
	if tracked.git_diff.len > 0 { return tracked.git_diff[0].clone() }
	return none
}

@[markused]
pub fn (mut log ActionLog) drop() {
	log.tracked_buffers = []TrackedBuffer{}
	log.linked_action_log = []Entity{}
	log.last_reject_undo = []LastRejectUndo{}
	log.file_read_times = map[string]i64{}
	log.project_handle.drop()
}
