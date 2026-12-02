// SPDX-License-Identifier: GPL-3.0-or-later
module actionlog

// Keep every hunk touching the selected row interval, including boundary-only
// intersections. Accepting an earlier hunk shifts old rows of subsequent edits.
pub fn (mut log ActionLog) keep_edits_in_range(buffer &Entity, range PointRange, telemetry ?&ActionLogTelemetry) ! {
	index := log.index_of(buffer.id()) or { return }
	mut current := buffer.snapshot()!
	defer { current.drop() }
	mut metrics := metrics_for_buffer(current.data_ref())
	if log.tracked_buffers[index].status.kind == .deleted {
		metrics.add_edits(&log.tracked_buffers[index].unreviewed_edits)
		log.tracked_buffers.delete(index)
		log.notify()
	} else {
		mut delta := i64(0)
		mut retained := []RowEdit{}
		mut base := log.tracked_buffers[index].diff_base.clone()
		mut snapshot := log.tracked_buffers[index].snapshot.clone()
		defer { snapshot.drop() }
		for value in log.tracked_buffers[index].unreviewed_edits {
			mut edit := value
			edit.old.start = u32(i64(edit.old.start) + delta)
			edit.old.end = u32(i64(edit.old.end) + delta)
			if range.end.row < edit.new.start || range.start.row > edit.new.end {
				retained << edit
			} else {
				replacement := slice_rows(&snapshot.data_ref().text, edit.new)
				base = replace_bytes(&base, row_bytes(&base, edit.old), &replacement)
				delta += i64(edit.new_len()) - i64(edit.old_len())
				metrics.add_edit(&edit)
			}
		}
		log.tracked_buffers[index].diff_base = base
		log.tracked_buffers[index].unreviewed_edits = retained
		if log.tracked_buffers[index].unreviewed_edits.len == 0 && log.tracked_buffers[index].status.kind == .created {
			log.tracked_buffers[index].status = TrackedBufferStatus{ kind: .modified }
		}
		log.tracked_buffers[index].schedule_diff_update(.user, log.log_id)!
	}
	if event := telemetry {
		mut host := log.host().clone()
		defer { host.drop() }
		telemetry_report_accepted_edits(&host, event, metrics)
	}
}

// Reject either an entire created/deleted file or selected modified hunks. Save
// and delete outcomes remain owned pending tasks. The separate undo record is
// available even when the eventual save fails.
pub fn (mut log ActionLog) reject_edits_in_ranges(buffer &Entity, ranges []PointRange, telemetry ?&ActionLogTelemetry) !RejectResult {
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	index := log.index_of(buffer.id()) or { return RejectResult{ task: ready_task(&host) } }
	mut current := buffer.snapshot()!
	defer { current.drop() }
	mut metrics := metrics_for_buffer(current.data_ref())
	status := log.tracked_buffers[index].status.clone()
	mut undo := []PerBufferUndo{}
	mut task := ready_task(&host)
	match status.kind {
		.created {
			if previous := status.existing_file_content {
				// BEGIN action_log source comments L729-L729
				// Save the agent text before replacing an overwritten file with its original
				// contents, so a later undo can restore the rejected text.
				// END action_log source comments
				// Capture the agent's text before restoring the overwritten file contents.
				agent_text := current.data_ref().text.clone()
				remote_id := current.data_ref().buffer_id
				core.api.restore_transaction(core.id, buffer.id(), &previous)!
				undo << PerBufferUndo{
					buffer:           buffer.downgrade()!
					edits_to_restore: [AnchorEdit{ range: whole_buffer_range(remote_id), text: agent_text }]
					status:           UndoBufferStatus{ kind: .created, had_existing_content: true }
				}
				task = log.save_buffer(buffer)
			} else {
				// BEGIN action_log source comments L756-L758
				// Delete an agent-created file with no previous contents only if its version and
				// text still match the tracked agent snapshot, proving no user edit was added.
				// END action_log source comments
				// Delete a new AI-created file only when both its version and contents are
				// still exactly those recorded for the agent. User changes must survive.
				initial := &log.tracked_buffers[index].version
				mut tracked := log.tracked_buffers[index].snapshot.clone()
				defer { tracked.drop() }
				ai_only := initial.equals(&current.data_ref().version) && current.data_ref().text == tracked.data_ref().text
				if ai_only {
					if file := current.data_ref().file {
						if entry_id := file.entry_id {
							if pending := core.api.delete_entry(core.id, log.project_handle.id(), entry_id) {
								if pending.present { task = ticket_task(&host, pending.id) }
							} else {
								task = failed_task(&host, err.msg())
							}
						}
					}
				}
				// BEGIN action_log source comments L784-L789
				// If user and AI edits cannot be separated, preserve both instead of risking
				// data loss. TODO: disable Reject after user editing or distinguish the authors.
				// END action_log source comments
				// When edits cannot be disentangled, keep both user and agent text to avoid
				// data loss. TODO: disable Reject after user edits or classify them precisely.
			}
			metrics.add_edits(&log.tracked_buffers[index].unreviewed_edits)
			log.tracked_buffers.delete(index)
			log.notify()
		}
		.deleted {
			base := log.tracked_buffers[index].diff_base.clone()
			core.api.set_text(core.id, buffer.id(), &base)!
			task = log.save_buffer(buffer)
			// BEGIN action_log source comments L807-L807
			// After restoring a deleted buffer, discard its old review patch and track it
			// again as though the agent had just read it.
			// END action_log source comments
			// Clear tracked edits and restart tracking as though the file was just read.
			metrics.add_edits(&log.tracked_buffers[index].unreviewed_edits)
			log.tracked_buffers.delete(index)
			log.buffer_read(buffer)!
			log.notify()
		}
		.modified {
			mut snapshot := log.tracked_buffers[index].snapshot.clone()
			defer { snapshot.drop() }
			base := log.tracked_buffers[index].diff_base.clone()
			mut range_index := 0
			mut revert_edits := []AnchorEdit{}
			mut restore_edits := []AnchorEdit{}
			for edit in log.tracked_buffers[index].unreviewed_edits {
				start := core.api.make_anchor(core.id, snapshot.data_ref(), Point{ row: edit.new.start }, .before)!
				end := core.api.make_anchor(core.id, snapshot.data_ref(), min_point(Point{ row: edit.new.end }, max_point(&snapshot.data_ref().text)), .after)!
				anchored := AnchorRange{ start: start, end: end }
				start_offset := core.api.resolve_anchor(core.id, buffer.id(), start)!
				end_offset := core.api.resolve_anchor(core.id, buffer.id(), end)!
				new_range := RowRange{offset_to_point(&current.data_ref().text, start_offset).row, offset_to_point(&current.data_ref().text, end_offset).row}
				mut revert := false
				for range_index < ranges.len {
					range := ranges[range_index]
					if range.end.row < new_range.start {
						range_index++
					} else if range.start.row > new_range.end {
						break
					} else {
						revert = true
						break
					}
				}
				if revert {
					metrics.add_edit(&edit)
					old_text := slice_rows(&base, edit.old)
					// BEGIN action_log source comments L862-L862
					// Before each hunk is reverted, capture the current agent text under the same
					// stable anchors so undo can restore it after the replacement.
					// END action_log source comments
					// Capture the agent text at the anchored current range before reverting;
					// the same anchors remain stable through edits and later undo.
					agent_text := current.data_ref().text[start_offset..end_offset]
					restore_edits << AnchorEdit{ range: anchored, text: agent_text }
					revert_edits << AnchorEdit{ range: anchored, text: old_text }
				}
			}
			core.api.edit_buffer(core.id, buffer.id(), &revert_edits)!
			if restore_edits.len > 0 {
				undo << PerBufferUndo{ buffer: buffer.downgrade()!, edits_to_restore: restore_edits, status: UndoBufferStatus{ kind: .modified } }
			}
			task = log.save_buffer(buffer)
		}
	}
	if event := telemetry { telemetry_report_rejected_edits(&host, event, metrics) }
	return RejectResult{ task: task, undo: undo }
}

pub fn (mut log ActionLog) keep_all_edits(telemetry ?&ActionLogTelemetry) ! {
	mut host := log.host().clone()
	defer { host.drop() }
	mut index := 0
	for index < log.tracked_buffers.len {
		mut snapshot := log.tracked_buffers[index].buffer.snapshot()!
		defer { snapshot.drop() }
		mut metrics := metrics_for_buffer(snapshot.data_ref())
		metrics.add_edits(&log.tracked_buffers[index].unreviewed_edits)
		if event := telemetry { telemetry_report_accepted_edits(&host, event, metrics) }
		if log.tracked_buffers[index].status.kind == .deleted {
			log.tracked_buffers.delete(index)
		} else {
			if log.tracked_buffers[index].status.kind == .created {
				log.tracked_buffers[index].status = TrackedBufferStatus{ kind: .modified }
			}
			log.tracked_buffers[index].unreviewed_edits.clear()
			log.tracked_buffers[index].diff_base = log.tracked_buffers[index].snapshot.data_ref().text.clone()
			log.tracked_buffers[index].schedule_diff_update(.user, log.log_id)!
			index++
		}
	}
	log.notify()
}

pub fn (mut log ActionLog) reject_all_edits(telemetry ?&ActionLogTelemetry) !Task {
	// BEGIN action_log source comments L928-L928
	// Discard the previous undo as soon as a new reject-all operation begins.
	// END action_log source comments
	// Starting a new reject clears the previous undo immediately.
	log.last_reject_undo.clear()
	mut undo_buffers := []PerBufferUndo{}
	mut tasks := []Task{}
	changed := log.changed_buffers()!
	for item in changed {
		// Anchor::min_max_range resolves to the entire buffer's current point range.
		mut snapshot := item.buffer.snapshot()!
		defer { snapshot.drop() }
		ranges := [PointRange{ start: Point{}, end: max_point(&snapshot.data_ref().text) }]
		result := log.reject_edits_in_ranges(&item.buffer, ranges, telemetry)!
		for undo in result.undo { undo_buffers << undo.clone() }
		tasks << result.task
	}
	// BEGIN action_log source comments L954-L954
	// Publish a new last-reject undo only when at least one buffer has restoration
	// information; all save/delete tasks still join regardless of that decision.
	// END action_log source comments
	// Retain the undo information only when some rejection can be undone.
	if undo_buffers.len > 0 { log.last_reject_undo = [LastRejectUndo{ buffers: undo_buffers }] }
	mut host := log.host().clone()
	defer { host.drop() }
	return join_tasks(&host, mut tasks, true)
}

pub fn (log &ActionLog) has_pending_undo() bool { return log.last_reject_undo.len > 0 }

pub fn (mut log ActionLog) set_last_reject_undo(undo LastRejectUndo) {
	log.last_reject_undo = [undo]
}

// Undo the latest rejection on a best-effort basis. Closed buffers and anchor
// records belonging to another buffer are skipped; successful edits are saved.
// BEGIN action_log source comments L975-L977
// Restore the most recent rejected agent changes on a best-effort basis. Skip
// closed buffers and anchors belonging to another buffer; valid records retain
// the native CRDT anchor behavior for externally changed buffers.
// END action_log source comments
pub fn (mut log ActionLog) undo_last_reject() !Task {
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	if log.last_reject_undo.len > 0 {
		undo := log.last_reject_undo.pop()
		mut tasks := []Task{}
		for per_buffer in undo.buffers {
			// BEGIN action_log source comments L986-L986
			// Skip a native buffer whose generation-safe weak entity can no longer upgrade.
			// END action_log source comments
			// A WeakEntity must not resurrect a deallocated buffer.
			if buffer := per_buffer.buffer.upgrade() {
				mut snapshot := buffer.snapshot()!
				defer { snapshot.drop() }
				mut valid := []AnchorEdit{}
				for edit in per_buffer.edits_to_restore {
					if edit.range.start.buffer_id == snapshot.data_ref().buffer_id && edit.range.end.buffer_id == snapshot.data_ref().buffer_id {
						valid << edit.clone()
					}
				}
				core.api.edit_buffer(core.id, buffer.id(), &valid)!
				if log.index_of(buffer.id()) == none { log.buffer_edited(&buffer)! }
				tasks << log.save_buffer(&buffer)
			}
		}
		log.notify()
		// join_all waits for all saves; the source deliberately ignores their errors.
		return join_tasks(&host, mut tasks, false)
	}
	return ready_task(&host)
}

fn whole_buffer_range(buffer_id u64) AnchorRange {
	return AnchorRange{ start: Anchor{ buffer_id: buffer_id, extreme: -1 }, end: Anchor{ buffer_id: buffer_id, extreme: 1 } }
}

fn (log &ActionLog) save_buffer(buffer &Entity) Task {
	mut host := log.host().clone()
	defer { host.drop() }
	core := host.core.get()
	if ticket := core.api.save_buffer(core.id, log.project_handle.id(), buffer.id()) {
		return ticket_task(&host, ticket)
	} else {
		return failed_task(&host, err.msg())
	}
}

pub fn metrics_for_buffer(buffer &SnapshotData) ActionLogMetrics {
	return ActionLogMetrics{ language: clone_optional_language(buffer) }
}

pub fn (mut metrics ActionLogMetrics) add_edits(edits &[]RowEdit) {
	for edit in edits { metrics.add_edit(edit) }
}

pub fn (mut metrics ActionLogMetrics) add_edit(edit &RowEdit) {
	metrics.lines_added += edit.new_len()
	metrics.lines_removed += edit.old_len()
}

pub fn telemetry_report_accepted_edits(host &Host, telemetry &ActionLogTelemetry, metrics ActionLogMetrics) {
	core := host.core.get()
	event := TelemetryEvent{
		name:          'Agent Edits Accepted'
		agent:         telemetry.agent_telemetry_id.clone()
		session:       telemetry.session_id.get().clone()
		language:      clone_metrics_language(&metrics)
		lines_added:   metrics.lines_added
		lines_removed: metrics.lines_removed
	}
	core.api.telemetry(core.id, &event)
}

pub fn telemetry_report_rejected_edits(host &Host, telemetry &ActionLogTelemetry, metrics ActionLogMetrics) {
	core := host.core.get()
	event := TelemetryEvent{
		name:          'Agent Edits Rejected'
		agent:         telemetry.agent_telemetry_id.clone()
		session:       telemetry.session_id.get().clone()
		language:      clone_metrics_language(&metrics)
		lines_added:   metrics.lines_added
		lines_removed: metrics.lines_removed
	}
	core.api.telemetry(core.id, &event)
}

fn clone_optional_language(buffer &SnapshotData) ?string {
	if language := buffer.language { return language.clone() }
	return none
}

fn clone_metrics_language(metrics &ActionLogMetrics) ?string {
	if language := metrics.language { return language.clone() }
	return none
}

pub fn (result &RejectResult) undo_info() !PerBufferUndo {
	if result.undo.len > 0 { return result.undo[0].clone() }
	return error('reject operation has no undo information')
}
