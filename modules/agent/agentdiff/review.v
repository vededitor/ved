// SPDX-License-Identifier: GPL-3.0-or-later
module agentdiff

import sync.arc

pub fn keep_edits_in_selection(owner &arc.Arc[Editor], snapshot &EditorData, thread_owner &arc.Arc[Thread], host &arc.Arc[Backend], mut runtime Runtime) {
	keep_edits_in_ranges(owner, snapshot, thread_owner, snapshot.selections.clone(), host, mut runtime)
}

pub fn reject_edits_in_selection(owner &arc.Arc[Editor], snapshot &EditorData, thread_owner &arc.Arc[Thread], workspace_owner &arc.Weak[Workspace], host &arc.Arc[Backend], mut runtime Runtime) {
	reject_edits_in_ranges(owner, snapshot, thread_owner, snapshot.selections.clone(), workspace_owner, host, mut runtime)
}

pub fn keep_edits_in_ranges(owner &arc.Arc[Editor], snapshot &EditorData, thread_owner &arc.Arc[Thread], ranges []AnchorRange, host &arc.Arc[Backend], mut runtime Runtime) {
	hunks := host.get().hunks(snapshot, &ranges) or {
		runtime.errors << err.msg()
		return
	}
	update_editor_selection(owner, snapshot, &hunks, host, mut runtime)
	for hunk in hunks {
		for buffer_owner in snapshot.buffers {
			if buffer_owner.get().id == hunk.buffer_id {
				effect(host, Operation{ kind: .keep_range, target: owner.get().id, thread_id: thread_owner.get().id, buffer_id: hunk.buffer_id, range: hunk.buffer_range }, mut runtime)
				break
			}
		}
	}
}

pub fn reject_edits_in_ranges(owner &arc.Arc[Editor], snapshot &EditorData, thread_owner &arc.Arc[Thread], ranges []AnchorRange, workspace_owner &arc.Weak[Workspace], host &arc.Arc[Backend], mut runtime Runtime) {
	hunks := host.get().hunks(snapshot, &ranges) or {
		runtime.errors << err.msg()
		return
	}
	update_editor_selection(owner, snapshot, &hunks, host, mut runtime)
	mut groups := map[u64][]AnchorRange{}
	for hunk in hunks {
		for buffer_owner in snapshot.buffers {
			if buffer_owner.get().id == hunk.buffer_id {
				mut existing := groups[hunk.buffer_id].clone()
				existing << hunk.buffer_range
				groups[hunk.buffer_id] = existing
				break
			}
		}
	}
	mut undo := []UndoBuffer{}
	for buffer_id, buffer_ranges in groups {
		for buffer_owner in snapshot.buffers {
			if buffer_owner.get().id != buffer_id { continue }
			result := host.get().reject(RejectRequest{ thread: thread_owner.clone(), buffer: buffer_owner.clone(), ranges: buffer_ranges.clone() }) or {
				runtime.errors << err.msg()
				continue
			}
			undo << result.undo.clone()
			for task in result.tasks {
				runtime.tasks << PendingTask{ backend: host.clone(), lease: task.clone() }
			}
			break
		}
	}
	if undo.len > 0 {
		mut state := thread_owner.get().state.snapshot()
		state.last_reject_undo = undo.clone()
		thread_owner.get().state.replace(state)
		effect(host, Operation{ kind: .set_last_undo, thread_id: thread_owner.get().id, undo: undo.clone() }, mut runtime)
		if owner_workspace := workspace_owner.upgrade() {
			runtime.deferred << Deferred{ operation: Operation{ kind: .undo_toast, workspace_id: owner_workspace.get().id, thread_id: thread_owner.get().id }, workspace: [owner_workspace.clone()], thread: [thread_owner.clone()] }
		}
	}
}

pub fn update_editor_selection(owner &arc.Arc[Editor], snapshot &EditorData, hunks &[]Hunk, host &arc.Arc[Backend], mut runtime Runtime) {
	mut inside := false
	for hunk in hunks {
		if snapshot.cursor.row >= hunk.rows.start && snapshot.cursor.row < hunk.rows.end {
			inside = true
			break
		}
	}
	if !inside || hunks.len == 0 { return }
	last := hunks[hunks.len - 1]
	after_ranges := [AnchorRange{ start: last.multi_range.end, end: max_i64 }]
	after := host.get().hunks(snapshot, &after_ranges) or {
		runtime.errors << err.msg()
		return
	}
	if after.len > 1 {
		select(owner, after[1].multi_range.start, false, host, mut runtime)
		return
	}
	first := hunks[0]
	before_ranges := [AnchorRange{ start: min_i64, end: first.multi_range.start }]
	before := host.get().hunks(snapshot, &before_ranges) or {
		runtime.errors << err.msg()
		return
	}
	if before.len > 0 { select(owner, before[0].multi_range.start, false, host, mut runtime) }
}

const min_i64 = i64(-9223372036854775807) - 1
const max_i64 = i64(9223372036854775807)

fn all_ranges() []AnchorRange { return [AnchorRange{ start: min_i64, end: max_i64 }] }

fn select(owner &arc.Arc[Editor], position i64, center bool, host &arc.Arc[Backend], mut runtime Runtime) {
	mut data := owner.get().state.snapshot()
	data.selections = [AnchorRange{ start: position, end: position }]
	owner.get().state.replace(data)
	effect(host, Operation{
		kind:   .select
		target: owner.get().id
		range:  AnchorRange{ start: position, end: position }
		text:   if center {
			'center'
		} else {
			'default'
		}
	}, mut runtime)
}

pub fn agent_diff_renderer(thread_owner &arc.Arc[Thread], workspace_owner arc.Weak[Workspace], host &arc.Arc[Backend]) arc.Arc[AgentDiffHunkRenderer] {
	return arc.new(AgentDiffHunkRenderer{ thread: thread_owner.clone(), workspace: workspace_owner, backend: host.clone() })
}

pub fn (renderer &AgentDiffHunkRenderer) render_hunk_controls(row u32, hunk_range AnchorRange, created bool, line_height f32, owner &arc.Arc[Editor], runtime &Runtime) HunkControls {
	return render_diff_hunk_controls(row, hunk_range, created, line_height, &renderer.thread, owner, renderer.workspace.clone(), &renderer.backend, runtime)
}

pub fn (_ &AgentDiffHunkRenderer) render_hunk_as_staged() bool { return false }

pub fn render_diff_hunk_controls(row u32, hunk_range AnchorRange, created bool, line_height f32, thread_owner &arc.Arc[Thread], owner &arc.Arc[Editor], workspace_owner arc.Weak[Workspace], host &arc.Arc[Backend], runtime &Runtime) HunkControls {
	// Drop shadows render as a dark halo on transparent windows.
	snapshot := owner.get().state.snapshot()
	mut buttons := [
		ButtonView{ id: 'reject', title: 'Reject', action: 'reject', disabled: created, row: row, focus_id: snapshot.focus_id, range: hunk_range },
		ButtonView{ id: 'keep', title: 'Keep', action: 'keep', row: row, focus_id: snapshot.focus_id, range: hunk_range },
	]
	if !snapshot.all_hunks_expanded {
		// .disabled(!has_multiple_hunks)
		buttons << ButtonView{ id: 'next-hunk', icon: 'ArrowDown', action: 'next_hunk', tooltip: 'Next Hunk', row: row, focus_id: snapshot.focus_id, range: hunk_range }
		// .disabled(!has_multiple_hunks)
		buttons << ButtonView{ id: 'prev-hunk', icon: 'ArrowUp', action: 'previous_hunk', tooltip: 'Previous Hunk', row: row, focus_id: snapshot.focus_id, range: hunk_range }
	}
	return HunkControls{ renderer: agent_diff_renderer(thread_owner, workspace_owner, host), editor: owner.clone(), range: hunk_range, line_height: line_height, shadow: runtime.opaque_window, buttons: buttons }
}

pub fn (controls &HunkControls) activate(action &string, mut runtime Runtime) {
	renderer := controls.renderer.get()
	snapshot := controls.editor.get().state.snapshot()
	match *action {
		'keep' {
			keep_edits_in_ranges(&controls.editor, &snapshot, &renderer.thread, [AnchorRange{ start: controls.range.start, end: controls.range.start }], &renderer.backend, mut runtime)
		}
		'reject' {
			for button in controls.buttons {
				if button.action == 'reject' && button.disabled { return }
			}
			reject_edits_in_ranges(&controls.editor, &snapshot, &renderer.thread, [AnchorRange{ start: controls.range.start, end: controls.range.start }], &renderer.workspace, &renderer.backend, mut runtime)
		}
		'next_hunk', 'previous_hunk' {
			effect(&renderer.backend, Operation{
				kind:     .go_to_hunk
				target:   controls.editor.get().id
				position: if *action == 'next_hunk' {
					controls.range.end
				} else {
					controls.range.start
				}
				reverse:  *action == 'previous_hunk'
				enabled:  true
			}, mut runtime)
			effect(&renderer.backend, Operation{ kind: .expand_selected, target: controls.editor.get().id }, mut runtime)
		}
		else {}
	}
}

pub fn (_ AgentDiffAddon) to_any() string { return 'AgentDiffAddon' }

pub fn (_ AgentDiffAddon) extend_key_context(mut context []string) { context << 'agent_diff' }

pub fn (_ EditorAgentDiffAddon) to_any() string { return 'EditorAgentDiffAddon' }

pub fn (_ EditorAgentDiffAddon) extend_key_context(mut context []string) {
	context << 'agent_diff'
	context << 'editor_agent_diff'
}
