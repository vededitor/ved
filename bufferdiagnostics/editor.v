// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiagnostics

import sync.arc

pub fn new_editor(path string, project arc.Arc[EntityIdentity], buffer []arc.Arc[EntityIdentity], include_warnings bool, mut host Host) BufferDiagnosticsEditor {
	subscription := call(mut host, Command{ op: .subscribe_project, project_id: project.get().id })
	focus := call(mut host, Command{ op: .focus_handle })
	call(mut host, Command{ op: .subscribe_focus, editor_id: focus.id })
	summary := call(mut host, Command{ op: .summary, project_id: project.get().id, path: path.clone() })
	multibuffer := call(mut host, Command{ op: .create_multibuffer, project_id: project.get().id })
	editor := call(mut host, Command{ op: .create_editor, project_id: project.get().id, buffer_id: multibuffer.id })
	call(mut host, Command{ op: .configure_editor, editor_id: editor.id, margin: 5, severity: max_diagnostics_severity(include_warnings), set_vertical_margin: true, disable_inline_diagnostics: true, all_diagnostics_active: true, set_max_severity: true })
	call(mut host, Command{ op: .subscribe_editor, editor_id: editor.id })
	mut result := BufferDiagnosticsEditor{
		project:                project
		identity:               arc.new(EntityIdentity{ id: focus.identity_id, lifetime: focus.lease })
		editor:                 arc.new(EntityIdentity{ id: editor.id, lifetime: editor.lease })
		multibuffer:            arc.new(EntityIdentity{ id: multibuffer.id, lifetime: multibuffer.lease })
		buffer:                 buffer
		project_path:           path
		focus_id:               focus.id
		subscription:           subscription.lease
		summary_value:          summary.summary
		include_warnings_value: include_warnings
	}
	result.disk_diagnostics_running = call(mut host, Command{ op: .project_diagnostics_running, project_id: result.project.get().id }).flag
	result.update_all_diagnostics(mut host)
	return result
}

pub enum ProjectEvent {
	disk_started
	disk_finished
	diagnostics_updated
	other
}

pub fn (mut editor BufferDiagnosticsEditor) project_event(event ProjectEvent, paths &[]string, mut host Host) {
	match event {
		.disk_started {
			editor.disk_diagnostics_running = call(mut host, Command{ op: .project_diagnostics_running, project_id: editor.project.get().id }).flag
			call(mut host, Command{ op: .notify })
		}
		.disk_finished {
			editor.disk_diagnostics_running = call(mut host, Command{ op: .project_diagnostics_running, project_id: editor.project.get().id }).flag
			editor.update_all_excerpts(mut host)
		}
		.diagnostics_updated {
			if editor.project_path in paths {
				editor.update_diagnostic_summary(mut host)
				if !editor.container_focused && !editor.editor_focused {
					editor.update_all_excerpts(mut host)
				}
			}
		}
		.other {}
	}
}

pub enum EditorEvent {
	focused
	blurred
	other
}

pub fn (mut editor BufferDiagnosticsEditor) editor_event(event EditorEvent, mut host Host) {
	call(mut host, Command{ op: .emit_editor_event, editor_id: editor.editor.get().id, data: event.str() })
	match event {
		.focused {
			if editor.excerpts.len == 0 {
				call(mut host, Command{ op: .focus_container, editor_id: editor.focus_id })
			}
		}
		.blurred { editor.update_all_excerpts(mut host) }
		.other {}
	}
}

pub struct WorkspaceState {
pub:
	active_path              ?string
	project                  arc.Arc[EntityIdentity]
	buffer                   []arc.Arc[EntityIdentity]
	global_include_warnings  ?bool
	default_include_warnings bool
	existing_paths           []string
	existing_ids             []u64
}

pub fn deploy(workspace &WorkspaceState, mut host Host) ?BufferDiagnosticsEditor {
	path := workspace.active_path or { return none }
	for i, existing in workspace.existing_paths {
		if existing == path {
			call(mut host, Command{ op: .activate_item, editor_id: workspace.existing_ids[i], flag: true })
			return none
		}
	}
	include := workspace.global_include_warnings or { workspace.default_include_warnings }
	mut buffers := []arc.Arc[EntityIdentity]{}
	for i in 0 .. workspace.buffer.len { buffers << workspace.buffer[i].clone() }
	editor := new_editor(path.clone(), workspace.project.clone(), buffers, include, mut host)
	call(mut host, Command{ op: .add_item, editor_id: editor.identity.get().id, flag: true })
	return editor
}

pub fn register(mut host Host) {
	call(mut host, Command{ op: .register_action, data: 'diagnostics::DeployCurrentFile' })
}

pub fn (mut editor BufferDiagnosticsEditor) update_all_diagnostics(mut host Host) {
	editor.update_all_excerpts(mut host)
}

pub fn (mut editor BufferDiagnosticsEditor) update_diagnostic_summary(mut host Host) {
	reply := call(mut host, Command{ op: .summary, project_id: editor.project.get().id, path: editor.project_path.clone() })
	editor.summary_value = reply.summary
}

pub fn (mut editor BufferDiagnosticsEditor) update_all_excerpts(mut host Host) {
	if editor.update_tasks.len > 0 { return }
	editor.generation++
	reply := call(mut host, Command{ op: .schedule_update, editor_id: editor.identity.get().id, task_generation: editor.generation })
	editor.update_tasks << reply.lease
}

// The executor invokes this after DIAGNOSTICS_UPDATE_DEBOUNCE. Its generation
// also prevents cancelled tasks from modifying a subsequently reused view.
pub fn (mut editor BufferDiagnosticsEditor) run_update(generation u64, context_lines int, mut host Host) ! {
	if generation != editor.generation || editor.update_tasks.len == 0 { return }
	if editor.buffer.len > 0 {
		editor.update_excerpts(editor.buffer[0].get().id, context_lines, mut host)!
	}
	editor.update_tasks.clear()
	call(mut host, Command{ op: .notify })
}

pub fn (mut editor BufferDiagnosticsEditor) focus_in(container_focused bool, mut host Host) {
	editor.container_focused = container_focused
	if container_focused && editor.excerpts.len > 0 {
		call(mut host, Command{ op: .focus_editor, editor_id: editor.editor.get().id })
	}
}

pub fn (mut editor BufferDiagnosticsEditor) focus_out(container_focused bool, editor_focused bool, mut host Host) {
	editor.container_focused = container_focused
	editor.editor_focused = editor_focused
	if !container_focused && !editor_focused { editor.update_all_excerpts(mut host) }
}

pub fn (mut editor BufferDiagnosticsEditor) toggle_warnings(mut host Host) {
	editor.include_warnings_value = !editor.include_warnings_value
	call(mut host, Command{ op: .configure_editor, editor_id: editor.editor.get().id, severity: max_diagnostics_severity(editor.include_warnings_value), set_max_severity: true })
	editor.diagnostics.clear()
	editor.update_all_diagnostics(mut host)
}

pub fn max_diagnostics_severity(include bool) Severity {
	return if include { .warning } else { .error }
}
