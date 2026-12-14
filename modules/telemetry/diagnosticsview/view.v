// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticsview

import modules.project.lsplogstore as native

pub fn init(mut host Host) {
	host.install_renderer()
	host.observe_new('ProjectDiagnosticsEditor')
	host.observe_new('BufferDiagnosticsEditor')
}

pub fn register(mut host Host) { host.register_action(.deploy) }

pub fn new_view(include_warnings bool, project native.Entity, workspace native.WeakEntity, identity &native.Entity, mut host Host) DiagnosticsView {
	project_subscription := host.bind(Binding{ kind: .project, target: project.clone(), view: identity.downgrade() })
	focus := host.create(.focus, []native.Entity{}, CreateOptions{})
	host.detach(host.bind(Binding{ kind: .focus_in, target: focus.clone(), view: identity.downgrade() }))
	host.detach(host.bind(Binding{ kind: .focus_out, target: focus.clone(), view: identity.downgrade() }))
	project_state := host.project_state(&project)
	multi := host.create(.multibuffer, []native.Entity{}, CreateOptions{ capability: project_state.capability.clone() })
	editor := host.create(.editor, [multi.clone(), project.clone()], CreateOptions{
		max_severity: if include_warnings {
			.warning
		} else {
			.error
		}
	})
	host.detach(host.bind(Binding{ kind: .editor, target: editor.clone(), view: identity.downgrade() }))
	host.detach(host.bind(Binding{ kind: .global_warnings, target: identity.clone(), view: identity.downgrade() }))
	mut view := DiagnosticsView{ identity: identity.downgrade(), project: project, workspace: workspace, focus: focus, editor: editor, multibuffer: multi, subscription: project_subscription, summary: project_state.summary, include_warnings: include_warnings }
	view.refresh(mut host)
	return view
}

pub fn (mut view DiagnosticsView) project_event(event ProjectEvent, mut host Host) {
	match event.kind {
		.disk_started { host.notify() }
		.disk_finished {
			host.log_debug('disk based diagnostics finished for server ${event.language_server_id}')
			state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
			view.close_diagnosticless_buffers(state.editor_contains_focused || state.focus_contains_focused, mut host)
		}
		.diagnostics_updated {
			for path in event.paths { view.insert_path(path.clone()) }
			view.diagnostic_summary_update = [host.spawn(Work{ kind: .summary, view: view.identity.clone(), project: view.project.clone() })]
			host.log_debug('diagnostics updated for server ${event.language_server_id}, paths ${event.paths}. updating excerpts')
			view.update_stale_excerpts(mut host)
		}
		.other {}
	}
}

pub fn (mut view DiagnosticsView) editor_event(event EditorEvent, mut host Host) {
	host.emit(event.clone())
	match event.kind {
		.focused {
			state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
			if state.multibuffer_empty {
				_ := host.command(&view.focus, EditorCommand{ kind: .focus })
			}
		}
		.blurred { view.close_diagnosticless_buffers(false, mut host) }
		.saved, .selections_changed { view.close_diagnosticless_buffers(true, mut host) }
		else {}
	}
}

pub fn (mut view DiagnosticsView) warnings_changed(mut host Host) {
	view.include_warnings = host.global_warnings() or { panic('IncludeWarnings global is missing') }
	_ := host.command(&view.editor, EditorCommand{
		kind:     .set_max_severity
		severity: if view.include_warnings {
			.warning
		} else {
			.error
		}
	})
	view.refresh(mut host)
}

fn (mut view DiagnosticsView) insert_path(path ProjectPath) {
	mut at := 0
	for at < view.paths_to_update.len {
		old := &view.paths_to_update[at]
		if old.worktree_id == path.worktree_id && old.path == path.path { return }
		if old.worktree_id > path.worktree_id || (old.worktree_id == path.worktree_id && old.path > path.path) {
			break
		}
		at++
	}
	view.paths_to_update.insert(at, path)
}

/// Closes all excerpts of buffers that:
///  - have no diagnostics anymore
///  - are saved (not dirty)
///  - and, if `retain_selections` is true, do not have selections within them
pub fn (mut view DiagnosticsView) close_diagnosticless_buffers(retain_selections bool, mut host Host) {
	state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
	mut previous := ?u64(none)
	for excerpt in state.excerpts {
		id := excerpt.buffer_id
		if previous == ?u64(id) { continue }
		previous = id
		if retain_selections && id in state.selected_buffer_ids { continue }
		if view.blocks[id].len > 0 { continue }
		buffer := host.buffer_for_id(&view.multibuffer, id) or { continue }
		if host.buffer_dirty(&buffer) { continue }
		_ := host.command(&view.multibuffer, EditorCommand{ kind: .remove_excerpts, path: host.path_key(&buffer) })
	}
}

pub fn (mut view DiagnosticsView) update_stale_excerpts(mut host Host) {
	if view.update_excerpts_task.len > 0 { return }
	view.update_excerpts_task = [host.spawn(Work{ kind: .stale, view: view.identity.clone(), project: view.project.clone() })]
}

pub fn deploy(workspace &native.Entity, mut host Host) {
	state := host.workspace_state(workspace)
	if state.existing.len > 0 {
		existing := state.existing[0].clone()
		is_active := state.active_id == ?u64(existing.id())
		host.activate_item(workspace, existing, true, !is_active)
	} else {
		warnings := host.global_warnings() or { state.configured_warnings }
		identity := host.create(.view, []native.Entity{}, CreateOptions{})
		view := new_view(warnings, state.project.clone(), workspace.downgrade(), &identity, mut host)
		host.add_view(workspace, identity, view)
	}
}

pub fn (view &DiagnosticsView) toggle_warnings(mut host Host) {
	host.set_global_warnings(!view.include_warnings)
}

pub fn (mut view DiagnosticsView) toggle_diagnostics_refresh(mut host Host) {
	if view.update_excerpts_task.len > 0 {
		view.update_excerpts_task = []native.Entity{}
	} else {
		view.refresh(mut host)
	}
	host.notify()
}

pub fn (mut view DiagnosticsView) focus_in(mut host Host) {
	state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
	if state.focus_is_focused && !state.multibuffer_empty {
		_ := host.command(&view.editor, EditorCommand{ kind: .focus })
	}
}

pub fn (mut view DiagnosticsView) focus_out(mut host Host) {
	state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
	if !state.focus_is_focused && !state.editor_is_focused {
		view.close_diagnosticless_buffers(false, mut host)
	}
}

/// Clears all diagnostics in this view, and refetches them from the project.
pub fn (mut view DiagnosticsView) refresh(mut host Host) {
	view.diagnostics = map[u64][]DiagnosticEntry{}
	for _, ids in view.blocks { host.remove_blocks(&view.editor, ids.clone()) }
	view.blocks = map[u64][]u64{}
	view.close_diagnosticless_buffers(false, mut host)
	view.paths_to_update = []ProjectPath{}
	state := host.project_state(&view.project)
	for path in state.paths { view.insert_path(path.clone()) }
	view.update_stale_excerpts(mut host)
}

pub fn (view &DiagnosticsView) diagnostics_are_unchanged(existing &[]DiagnosticEntry, current &[]DiagnosticEntry, snapshot &BufferSnapshot, mut host Host) bool {
	if existing.len != current.len { return false }
	for i in 0 .. existing.len {
		a := existing[i].clone()
		b := current[i].clone()
		if a.diagnostic.severity != b.diagnostic.severity || a.diagnostic.is_primary != b.diagnostic.is_primary || a.diagnostic.message != b.diagnostic.message || host.offset(snapshot, a.range.start) != host.offset(snapshot, b.range.start) || host.offset(snapshot, a.range.end) != host.offset(snapshot, b.range.end) {
			return false
		}
	}
	return true
}

pub fn (mut view DiagnosticsView) update_excerpts(buffer native.Entity, retain RetainExcerpts, mut host Host) Work {
	state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
	snapshot := host.buffer_snapshot(&buffer)
	return Work{
		kind:         .excerpts
		view:         view.identity.clone()
		project:      view.project.clone()
		retain:       retain
		buffer:       [buffer]
		snapshot:     [snapshot]
		was_empty:    state.multibuffer_empty
		max_severity: if view.include_warnings {
			.warning
		} else {
			.error
		}
	}
}

pub fn (mut view DiagnosticsView) update_diagnostic_summary(mut host Host) {
	view.summary = host.project_state(&view.project).summary
	host.emit(EditorEvent{ kind: .title_changed })
}

pub fn (view &DiagnosticsView) render(mut host Host) RenderNode {
	warnings := if view.include_warnings { view.summary.warning_count } else { u64(0) }
	state := host.editor_state(&view.editor, &view.multibuffer, &view.focus)
	mut children := []RenderNode{}
	if warnings + view.summary.error_count == 0 && state.empty {
		mut empty := []RenderNode{cap: 2}
		empty << RenderNode{
			kind:  'label'
			text:  if view.summary.warning_count == 0 {
				'No problems in workspace'
			} else {
				'No errors in workspace'
			}
			color: 'muted'
		}
		if view.summary.warning_count > 0 {
			suffix := if view.summary.warning_count > 1 { 's' } else { '' }
			empty << RenderNode{ kind: 'button', id: 'diagnostics-show-warning-label', text: 'Show ${view.summary.warning_count} warning${suffix}', actions: [.toggle_warnings] }
		}
		children << RenderNode{ kind: 'v_flex', key_context: 'EmptyPane', size_full: true, gap: 1, center: true, background: 'editor_background', children: empty }
	} else {
		children << RenderNode{ kind: 'div', size_full: true, owners: [view.editor.clone()] }
	}
	return RenderNode{
		kind:        'div'
		key_context: 'Diagnostics'
		size_full:   true
		owners:      [view.focus.clone()]
		actions:     [
			.toggle_warnings,
			.toggle_diagnostics_refresh,
		]
		children:    children
	}
}

// The warning button also notifies, as the original click listener does.
pub fn (view &DiagnosticsView) warning_button_clicked(mut host Host) {
	view.toggle_warnings(mut host)
	host.notify()
}
