// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiagnostics

import sync.arc

pub fn (editor &BufferDiagnosticsEditor) focus_handle() u64 { return editor.focus_id }

pub enum EntityType {
	diagnostics
	editor
	other
}

pub fn (editor &BufferDiagnosticsEditor) act_as_type(kind EntityType) ?arc.Arc[EntityIdentity] {
	return match kind {
		.diagnostics { editor.identity.clone() }
		.editor { editor.editor.clone() }
		.other { none }
	}
}

pub fn (editor &BufferDiagnosticsEditor) added_to_workspace(mut host Host) {
	call(mut host, Command{ op: .added_to_workspace, editor_id: editor.editor.get().id })
}

pub fn (_ &BufferDiagnosticsEditor) can_save() bool { return true }

pub fn (_ &BufferDiagnosticsEditor) can_split() bool { return true }

pub fn (editor &BufferDiagnosticsEditor) clone_on_split(mut host Host) BufferDiagnosticsEditor {
	mut buffer := []arc.Arc[EntityIdentity]{}
	for i in 0 .. editor.buffer.len { buffer << editor.buffer[i].clone() }
	return new_editor(editor.project_path.clone(), editor.project.clone(), buffer, editor.include_warnings_value, mut host)
}

pub fn (editor &BufferDiagnosticsEditor) deactivated(mut host Host) {
	call(mut host, Command{ op: .deactivated, editor_id: editor.editor.get().id })
}

pub fn (editor &BufferDiagnosticsEditor) for_each_project_item(mut host Host, visit fn (u64)) {
	reply := call(mut host, Command{ op: .project_items, editor_id: editor.editor.get().id })
	for id in reply.project_items { visit(id) }
}

pub fn (editor &BufferDiagnosticsEditor) active_project_path() ?string {
	return editor.project_path.clone()
}

pub fn (editor &BufferDiagnosticsEditor) has_conflict(mut host Host) bool {
	return call(mut host, Command{ op: .flags, editor_id: editor.multibuffer.get().id }).conflict
}

pub fn (editor &BufferDiagnosticsEditor) has_deleted_file(mut host Host) bool {
	return call(mut host, Command{ op: .flags, editor_id: editor.multibuffer.get().id }).deleted
}

pub fn (editor &BufferDiagnosticsEditor) is_dirty(mut host Host) bool {
	return call(mut host, Command{ op: .flags, editor_id: editor.multibuffer.get().id }).dirty
}

pub fn (editor &BufferDiagnosticsEditor) capability(mut host Host) Capability {
	return call(mut host, Command{ op: .flags, editor_id: editor.multibuffer.get().id }).capability
}

pub fn (editor &BufferDiagnosticsEditor) navigate(data string, mut host Host) bool {
	return call(mut host, Command{ op: .navigate, editor_id: editor.editor.get().id, data: data }).flag
}

pub fn (editor &BufferDiagnosticsEditor) reload(project_id u64, mut host Host) ! {
	host.execute(Command{ op: .reload, editor_id: editor.editor.get().id, project_id: project_id })!
}

pub fn (editor &BufferDiagnosticsEditor) save(options string, project_id u64, mut host Host) ! {
	host.execute(Command{ op: .save, editor_id: editor.editor.get().id, project_id: project_id, data: options })!
}

pub fn (_ &BufferDiagnosticsEditor) save_as() ! {
	panic('unreachable: BufferDiagnosticsEditor.save_as')
}

pub fn (editor &BufferDiagnosticsEditor) set_nav_history(data string, mut host Host) {
	call(mut host, Command{ op: .nav_history, editor_id: editor.editor.get().id, data: data })
}

pub struct TabContent {
pub:
	label    string
	errors   int
	warnings int
	check    bool
}

pub fn (editor &BufferDiagnosticsEditor) tab_content() TabContent {
	parts := editor.project_path.replace('\\', '/').trim_right('/').split('/')
	label := if parts.len > 0 && parts.last() != '' {
		parts.last().clone()
	} else {
		editor.project_path.clone()
	}
	return TabContent{ label: label, errors: editor.summary_value.error_count, warnings: editor.summary_value.warning_count, check: editor.summary_value.error_count == 0 && editor.summary_value.warning_count == 0 }
}

pub fn (_ &BufferDiagnosticsEditor) tab_content_text() string { return 'Buffer Diagnostics' }

pub fn (editor &BufferDiagnosticsEditor) tab_tooltip_text() ?string {
	return 'Buffer Diagnostics - ${editor.project_path}'
}

pub fn (_ &BufferDiagnosticsEditor) telemetry_event_text() ?string {
	return 'Buffer Diagnostics Opened'
}

pub fn (editor &BufferDiagnosticsEditor) to_item_events(event string, mut host Host) []string {
	return call(mut host, Command{ op: .item_events, editor_id: editor.editor.get().id, data: event }).data
}

pub struct RenderView {
pub:
	empty             bool
	label             string
	filename          string
	warning_button    ?string
	focus_id          u64
	editor_id         u64
	key_context       string = 'Diagnostics'
	empty_key_context string = 'EmptyPane'
}

pub fn (editor &BufferDiagnosticsEditor) render() RenderView {
	warnings := if editor.include_warnings_value { editor.summary_value.warning_count } else { 0 }
	empty := editor.summary_value.error_count + warnings == 0
	button := if editor.summary_value.warning_count == 0 {
		?string(none)
	} else if editor.summary_value.warning_count == 1 {
		?string('Show 1 warning')
	} else {
		?string('Show ${editor.summary_value.warning_count} warnings')
	}
	return RenderView{
		empty:          empty
		label:          if warnings == 0 {
			'No problems in'
		} else {
			'No errors in'
		}
		filename:       editor.project_path.clone()
		warning_button: button
		focus_id:       editor.focus_id
		editor_id:      editor.editor.get().id
	}
}

pub fn (editor &BufferDiagnosticsEditor) open_file(mut host Host) {
	call(mut host, Command{ op: .open_path, path: editor.project_path.clone(), flag: true })
}

pub fn (mut editor BufferDiagnosticsEditor) show_warnings(mut host Host) {
	editor.toggle_warnings(mut host)
	call(mut host, Command{ op: .notify })
}

pub fn (editor &BufferDiagnosticsEditor) include_warnings() bool {
	return editor.include_warnings_value
}

pub fn (editor &BufferDiagnosticsEditor) is_updating() bool {
	return editor.update_tasks.len > 0 || editor.disk_diagnostics_running
}

pub fn (mut editor BufferDiagnosticsEditor) stop_updating(mut host Host) {
	editor.update_tasks.clear()
	editor.generation++
	call(mut host, Command{ op: .notify })
}

pub fn (mut editor BufferDiagnosticsEditor) refresh_diagnostics(mut host Host) {
	editor.update_all_excerpts(mut host)
}

pub fn (editor &BufferDiagnosticsEditor) get_diagnostics_for_buffer(_ u64) []DiagnosticEntry {
	return editor.diagnostics.clone()
}

pub fn (editor &BufferDiagnosticsEditor) weak() WeakToolbar {
	return WeakToolbar{ identity: editor.identity.downgrade() }
}

pub struct WeakToolbar {
	identity arc.Weak[EntityIdentity]
}

pub fn (weak &WeakToolbar) alive() bool { return weak.identity.upgrade() != none }

pub fn (weak &WeakToolbar) include_warnings(editor &BufferDiagnosticsEditor) bool {
	return weak.matches(editor) && editor.include_warnings()
}

pub fn (weak &WeakToolbar) is_updating(editor &BufferDiagnosticsEditor) bool {
	return weak.matches(editor) && editor.is_updating()
}

pub fn (weak &WeakToolbar) stop_updating(mut editor BufferDiagnosticsEditor, mut host Host) {
	if weak.matches(editor) { editor.stop_updating(mut host) }
}

pub fn (weak &WeakToolbar) refresh_diagnostics(mut editor BufferDiagnosticsEditor, mut host Host) {
	if weak.matches(editor) { editor.refresh_diagnostics(mut host) }
}

pub fn (weak &WeakToolbar) toggle_warnings(mut editor BufferDiagnosticsEditor, mut host Host) {
	if weak.matches(editor) { editor.toggle_warnings(mut host) }
}

pub fn (weak &WeakToolbar) get_diagnostics_for_buffer(editor &BufferDiagnosticsEditor, id u64) []DiagnosticEntry {
	if weak.matches(editor) { return editor.get_diagnostics_for_buffer(id) }
	return []DiagnosticEntry{}
}

fn (weak &WeakToolbar) matches(editor &BufferDiagnosticsEditor) bool {
	owner := weak.identity.upgrade() or { return false }
	return arc.ptr_eq(&owner, &editor.identity)
}
