// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

fn (e &Editor) editing_supports_range_formatting(buffer_id u64, cx &EditorContext) bool {
	for buffer in cx.editing_host.buffers {
		if buffer.id == buffer_id { return buffer.supports_range_formatting }
	}
	return false
}

// editor.rs:8465. Repeated adjacent endpoint buffers are checked once; a
// selection spanning excerpts can enable formatting through either endpoint.
pub fn (e &Editor) can_format_selections(cx &EditorContext) bool {
	if e.mode.kind != .full || e.project_id == none { return false }
	if e.buffer.singleton {
		return e.selections.len > 0 && e.editing_supports_range_formatting(e.buffer.id, cx)
	}
	mut previous := ?u64(none)
	for selection in e.selections {
		for anchor in [selection.start, selection.end] {
			mut buffer_id := anchor.buffer_id
			if buffer_id == 0 {
				position := cx.editing_host.buffer_position(anchor, &e.buffer) or { continue }
				buffer_id = position.buffer_id
			}
			if old := previous {
				if old == buffer_id { continue }
			}
			previous = buffer_id
			if e.editing_supports_range_formatting(buffer_id, cx) { return true }
		}
	}
	return false
}

pub fn (mut e Editor) format(mut window EditorWindow, mut cx EditorContext) ?u64 {
	if e.is_read_only() || e.project_id == none { return none }
	return e.perform_format(.manual, EditingFormatTarget{ kind: .buffers, buffer_ids: e.state_all_buffer_ids() }, mut window, mut cx)
}

pub fn (mut e Editor) format_selections(mut window EditorWindow, mut cx EditorContext) ?u64 {
	if e.is_read_only() || e.project_id == none { return none }
	mut ranges := []PointRange{}
	for selection in e.editing_points() {
		ranges << PointRange{ start: selection.start, end: selection.end }
	}
	return e.perform_format(.manual, EditingFormatTarget{ kind: .ranges, ranges: ranges }, mut window, mut cx)
}

fn (e &Editor) editing_buffer_read_only(id u64, cx &EditorContext) bool {
	if e.buffer.singleton && e.buffer.id == id {
		return e.buffer.read_only || e.buffer.capability != 'read_write'
	}
	if buffer := e.buffer.buffers[id] {
		return buffer.read_only || buffer.capability != 'read_write'
	}
	for buffer in cx.editing_host.buffers {
		if buffer.id == id { return buffer.capability != .read_write }
	}
	return false
}

fn (e &Editor) editing_ranges_by_buffer(ranges []PointRange) []EditingBufferRanges {
	mut result := map[u64][]OffsetRange{}
	for range in ranges {
		start := e.buffer.point_to_offset(range.start)
		end := e.buffer.point_to_offset(range.end)
		if e.buffer.singleton {
			mut entries := result[e.buffer.id].clone()
			entries << OffsetRange{ start: start, end: end }
			result[e.buffer.id] = entries
		} else {
			for excerpt in e.buffer.excerpts {
				if end < excerpt.range.start || start > excerpt.range.end { continue }
				intersection_start := editing_max(start, excerpt.range.start)
				intersection_end := editing_min(end, excerpt.range.end)
				mut entries := result[excerpt.buffer_id].clone()
				entries << OffsetRange{ start: excerpt.buffer_range.start + intersection_start - excerpt.range.start, end: excerpt.buffer_range.start + intersection_end - excerpt.range.start }
				result[excerpt.buffer_id] = entries
			}
		}
	}
	mut keys := result.keys()
	keys.sort()
	mut sorted := []EditingBufferRanges{}
	for key in keys {
		version := if buffer := e.buffer.buffers[key] { buffer.version } else { e.buffer.version }
		mut anchors := []AnchorRange{}
		for range in result[key] {
			anchors << AnchorRange{ start: Anchor{ offset: range.start, version: version, buffer_id: key, bias: .left }, end: Anchor{ offset: range.end, version: version, buffer_id: key, bias: .right } }
		}
		sorted << EditingBufferRanges{ buffer_id: key, ranges: result[key].clone(), anchor_ranges: anchors }
	}
	return sorted
}

// editor.rs:8558. The asynchronous body is split into request and completion;
// the captured pre-format selection history survives intervening UI work.
pub fn (mut e Editor) perform_format(trigger EditingFormatTrigger, target EditingFormatTarget, mut window EditorWindow, mut cx EditorContext) u64 {
	if e.is_read_only() { return 0 }
	project_id := e.project_id or { return 0 }
	mut ids := []u64{}
	mut ranges := []EditingBufferRanges{}
	if target.kind == .buffers {
		ids = target.buffer_ids.clone()
	} else {
		ranges = e.editing_ranges_by_buffer(target.ranges)
		for buffer_ranges in ranges { ids << buffer_ranges.buffer_id }
	}
	mut writable := []u64{}
	for id in ids { if !e.editing_buffer_read_only(id, &cx) { writable << id } }
	previous_transaction := e.buffer.last_transaction_id()
	mut previous_selections := e.selections.clone()
	mut previous_add_selections := e.editing_add_state()
	if transaction := previous_transaction {
		if previous := e.selection_history.transaction(transaction) {
			previous_selections = previous.undo.clone()
			previous_add_selections = previous.undo_add_selections_state
		}
	}
	mut payload := {
		'target':          target.kind.str()
		'trigger':         trigger.str()
		'push_to_history': 'true'
		'race_bias':       'format_result_first'
	}
	payload['buffer_ids'] = writable.map(it.str()).join(',')
	mut flattened := []OffsetRange{}
	mut anchored := []AnchorRange{}
	for buffer_ranges in ranges {
		payload['ranges_buffer_${buffer_ranges.buffer_id}'] = buffer_ranges.ranges.len.str()
		flattened << buffer_ranges.ranges
		anchored << buffer_ranges.anchor_ranges
	}
	payload['coordinate_space'] = 'original_buffer'
	id := cx.request(EditorRequest{ editor_id: e.id, project_id: project_id, kind: 'project_format', payload: payload, ranges: anchored, offset_ranges: flattened, delay_ms: i64(cx.editing_host.format_timeout_ms) })
	e.editing.format_jobs[id] = EditingFormatJob{ id: id, previous_transaction: previous_transaction, previous_selections: previous_selections, previous_add_selections: previous_add_selections, buffer_ids: writable, ranges: ranges }
	return id
}

// `ready` and `timed_out` can both be true. Formatting prefers the ready
// result, while code actions intentionally prefer the timeout branch.
pub fn (mut e Editor) complete_format(task_id u64, ready bool, transaction ?EditingProjectTransaction, timed_out bool, failure ?string, mut window EditorWindow, mut cx EditorContext) {
	job := e.editing.format_jobs[task_id] or { return }
	if !ready && !timed_out { return }
	e.editing.format_jobs.delete(task_id)
	use_result := ready && !(job.code_action && timed_out)
	mut accepted := false
	if use_result {
		if message := failure {
			cx.log_error(message)
		} else if result := transaction {
			accepted = true
			if !result.already_applied && result.edits.len > 0 {
				e.buffer.start_transaction_at(cx.now_ms)
				e.buffer.apply_edits(result.edits) or { cx.log_error(err.msg()) }
				e.buffer.end_transaction_at(cx.now_ms)
				e.display.buffer = e.buffer.snapshot()
			}
			if !e.buffer.singleton {
				e.editing_effect('multibuffer_push_transaction', {
					'transaction_id': result.id.str()
				}, mut cx)
			}
		}
	} else if timed_out {
		cx.logs << if job.code_action {
			'timed out waiting for code action'
		} else {
			'timed out waiting for formatting'
		}
	}
	_ = accepted
	e.editing_effect('buffer_notify', map[string]string{}, mut cx)
	if !job.code_action {
		if current_transaction := e.buffer.last_transaction_id() {
			if (job.previous_transaction or { u64(0) }) != current_transaction {
				e.selection_history.insert_transaction(current_transaction, job.previous_selections, job.previous_add_selections, mut cx)
			}
		}
	}
}

pub fn (mut e Editor) organize_imports(mut window EditorWindow, mut cx EditorContext) ?u64 {
	if e.is_read_only() || e.project_id == none { return none }
	return e.perform_code_action_kind('source.organizeImports', mut window, mut cx)
}

// editor.rs:8686. The timeout-first selection order is retained separately
// from formatting even when both futures complete in the same executor tick.
pub fn (mut e Editor) perform_code_action_kind(kind string, mut window EditorWindow, mut cx EditorContext) u64 {
	project_id := e.project_id or { return 0 }
	ids := e.state_all_buffer_ids()
	id := cx.request(EditorRequest{
		editor_id:  e.id
		project_id: project_id
		kind:       'project_code_action'
		payload:    {
			'kind':            kind
			'buffer_ids':      ids.map(it.str()).join(',')
			'push_to_history': 'true'
			'race_bias':       'timeout_first'
		}
		delay_ms:   i64(cx.editing_host.code_action_timeout_ms)
	})
	e.editing.format_jobs[id] = EditingFormatJob{ id: id, buffer_ids: ids, code_action: true }
	return id
}

pub fn (mut e Editor) restart_language_server(mut window EditorWindow, mut cx EditorContext) {
	project_id := e.project_id or { return }
	ids := e.state_all_buffer_ids()
	cx.request(EditorRequest{
		editor_id:  e.id
		project_id: project_id
		kind:       'project_restart_language_servers'
		payload:    {
			'buffer_ids': ids.map(it.str()).join(',')
			'server_ids': ''
		}
	})
}

pub fn (mut e Editor) stop_language_server(mut window EditorWindow, mut cx EditorContext) {
	project_id := e.project_id or { return }
	ids := e.state_all_buffer_ids()
	cx.request(EditorRequest{
		editor_id:  e.id
		project_id: project_id
		kind:       'project_stop_language_servers'
		payload:    {
			'buffer_ids': ids.map(it.str()).join(',')
			'server_ids': ''
		}
	})
}

// editor.rs:8758. Workspace action dispatch supplies the optional active
// editor; the project still receives an empty collection for a different item.
pub fn Editor.cancel_language_server_work(workspace_id u64, project_id u64, active_editor ?u64, mut cx EditorContext) {
	mut ids := []u64{}
	if editor_id := active_editor {
		if editor := cx.editors[editor_id] { ids = editor.state_all_buffer_ids() }
	}
	cx.request(EditorRequest{
		workspace_id: workspace_id
		project_id:   project_id
		kind:         'project_cancel_language_server_work'
		payload:      {
			'buffer_ids': ids.map(it.str()).join(',')
		}
	})
}
