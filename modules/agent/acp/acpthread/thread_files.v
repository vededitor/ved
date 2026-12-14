// SPDX-License-Identifier: GPL-3.0-or-later
// acp_thread.rs:8292-8448. Project/file operations use explicit external adapters.
module acpthread

// Source rationale (acp_thread.rs:8301-8301):
// Args are 1-based, move to 0-based
pub fn (mut t AcpThread) read_text_file(path string, line ?u32, limit ?u32, reuse_shared_snapshot bool, mut cx App) !string {
	// Arguments are 1-based; convert to zero-based with saturating subtraction.
	requested_line := line or { u32(0) }
	first_line := if requested_line == 0 { u32(0) } else { requested_line - 1 }
	line_limit := limit or { u32(0xffffffff) }
	project_path := t.project.project_path_for_absolute_path(path.clone()) or { return error('Resource not found: ${path}') }
	buffer := t.project.open_buffer(project_path)!
	mut snapshot := BufferSnapshot{}
	mut reused := false
	if reuse_shared_snapshot {
		if old := t.shared_buffers[buffer.id] {
			snapshot = old.clone()
			reused = true
		}
	}
	if !reused {
		t.action_log.buffer_read(buffer.id.clone())
		snapshot = buffer.snapshot()
		t.shared_buffers[buffer.id.clone()] = snapshot.clone()
	}
	max_point := snapshot.max_point()
	start_position := Point{ row: first_line }
	if first_line > max_point.row {
		return error('Attempting to read beyond the end of the file, line ${max_point.row + 1}:${max_point.column}')
	}
	start := snapshot.anchor_before(start_position)
	end_line := if u64(first_line) + u64(line_limit) > u64(0xffffffff) {
		u32(0xffffffff)
	} else {
		first_line + line_limit
	}
	end := snapshot.anchor_before(Point{ row: end_line })
	if t.parent_session_id == none {
		t.project.set_agent_location(AgentLocation{ buffer_id: buffer.id.clone(), position: start }, mut cx)
	}
	return snapshot.text_for_range(start, end)
}

pub fn (mut t AcpThread) write_text_file(path string, content string, mut cx App) ! {
	project_path := t.project.project_path_for_absolute_path(path) or { return error('invalid path') }
	buffer := t.project.open_buffer(project_path)!
	snapshot := if old := t.shared_buffers[buffer.id] { old.clone() } else { buffer.snapshot() }
	// The external text_diff computes replacements against the retained snapshot;
	// the adapter preserves its anchors so concurrent buffer edits are respected.
	edits := text_diff_external(&snapshot, content)!
	if t.parent_session_id == none {
		position := if edits.len > 0 { edits.last().end } else { Point{} }
		t.project.set_agent_location(AgentLocation{ buffer_id: buffer.id.clone(), position: position }, mut cx)
	}
	t.action_log.buffer_read(buffer.id.clone())
	// Buffer.start_transaction/edit/end_transaction_with_source(Agent) is one
	// external operation. Its returned buffer includes the current settings.
	edited := apply_buffer_edits_external(&buffer, &edits)!
	t.action_log.buffer_edited(buffer.id.clone())
	if edited.format_on_save {
		t.project.format_buffer(buffer.id.clone()) or { cx.log_error(err.msg()) }
		t.action_log.buffer_edited(buffer.id.clone())
	}
	t.project.save_buffer(edited)!
}
