// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticsview

import modules.project.lsplogstore as native

pub fn (view &DiagnosticsView) focus_handle() native.Entity { return view.focus.clone() }

pub fn to_item_events(event &EditorEvent, mut host Host) []ItemEvent {
	return host.item_events(event)
}

pub fn (mut view DiagnosticsView) deactivated(mut host Host) {
	_ := host.command(&view.editor, EditorCommand{ kind: .deactivated })
}

pub fn (mut view DiagnosticsView) navigate(data native.Entity, mut host Host) bool {
	return host.command(&view.editor, EditorCommand{ kind: .navigate, owners: [data] }).success
}

pub fn (view &DiagnosticsView) tab_tooltip_text() ?string { return 'Project Diagnostics' }

pub fn (view &DiagnosticsView) tab_content_text() string { return 'Diagnostics' }

pub fn (view &DiagnosticsView) tab_content(text_color string) RenderNode {
	mut children := []RenderNode{}
	if view.summary.error_count == 0 && view.summary.warning_count == 0 {
		children << RenderNode{
			kind:     'h_flex'
			gap:      1
			children: [
				RenderNode{ kind: 'icon', icon: 'check', color: 'success' },
				RenderNode{ kind: 'label', text: 'No problems', color: text_color.clone() },
			]
		}
	}
	if view.summary.error_count > 0 {
		children << RenderNode{
			kind:     'h_flex'
			gap:      1
			children: [
				RenderNode{ kind: 'icon', icon: 'x_circle', color: 'error' },
				RenderNode{ kind: 'label', text: view.summary.error_count.str(), color: text_color.clone() },
			]
		}
	}
	if view.summary.warning_count > 0 {
		children << RenderNode{
			kind:     'h_flex'
			gap:      1
			children: [
				RenderNode{ kind: 'icon', icon: 'warning', color: 'warning' },
				RenderNode{ kind: 'label', text: view.summary.warning_count.str(), color: text_color.clone() },
			]
		}
	}
	return RenderNode{ kind: 'h_flex', gap: 1, children: children }
}

pub fn (view &DiagnosticsView) telemetry_event_text() ?string {
	return 'Project Diagnostics Opened'
}

pub fn (view &DiagnosticsView) for_each_project_item(callback fn (&native.Entity), mut host Host) {
	items := host.project_items(&view.editor)
	for i in 0 .. items.len { callback(&items[i]) }
}

pub fn (view &DiagnosticsView) active_project_path(mut host Host) ?ProjectPath {
	return host.active_project_path(&view.editor)
}

pub fn (mut view DiagnosticsView) set_nav_history(history native.Entity, mut host Host) {
	_ := host.command(&view.editor, EditorCommand{ kind: .set_nav_history, owners: [history] })
}

pub fn (view &DiagnosticsView) can_split() bool { return true }

pub struct SplitView {
pub:
	identity native.Entity   @[required]
	value    DiagnosticsView @[required]
}

pub fn (view &DiagnosticsView) clone_on_split(mut host Host) SplitView {
	identity := host.create(.view, []native.Entity{}, CreateOptions{})
	cloned := new_view(view.include_warnings, view.project.clone(), view.workspace.clone(), &identity, mut host)
	return SplitView{ identity: identity, value: cloned }
}

pub fn (view &DiagnosticsView) is_dirty(mut host Host) bool {
	return host.editor_state(&view.editor, &view.multibuffer, &view.focus).dirty
}

pub fn (view &DiagnosticsView) has_deleted_file(mut host Host) bool {
	return host.editor_state(&view.editor, &view.multibuffer, &view.focus).deleted_file
}

pub fn (view &DiagnosticsView) has_conflict(mut host Host) bool {
	return host.editor_state(&view.editor, &view.multibuffer, &view.focus).conflict
}

pub fn (view &DiagnosticsView) can_save() bool { return true }

fn task_owner(result CommandResult) native.Entity {
	assert result.owners.len == 1
	return result.owners[0].clone()
}

pub fn (mut view DiagnosticsView) save(options string, project native.Entity, mut host Host) native.Entity {
	return task_owner(host.command(&view.editor, EditorCommand{ kind: .save, options: options, owners: [project] }))
}

pub fn (mut view DiagnosticsView) save_as() native.Entity {
	panic('unreachable: project diagnostics cannot save as')
}

pub fn (mut view DiagnosticsView) reload(project native.Entity, mut host Host) native.Entity {
	return task_owner(host.command(&view.editor, EditorCommand{ kind: .reload, owners: [project] }))
}

pub fn (view &DiagnosticsView) act_as_type(kind EntityType, self_handle &native.Entity) ?native.Entity {
	return match kind {
		.diagnostics { ?native.Entity(self_handle.clone()) }
		.editor { ?native.Entity(view.editor.clone()) }
		.other { none }
	}
}

pub fn (view &DiagnosticsView) as_searchable() ?native.Entity { return view.editor.clone() }

pub fn (mut view DiagnosticsView) added_to_workspace(workspace native.Entity, mut host Host) {
	_ := host.command(&view.editor, EditorCommand{ kind: .added_to_workspace, owners: [workspace] })
}

fn (toolbar &Toolbar) live(view &DiagnosticsView) bool {
	mut owner := toolbar.view.upgrade() or { return false }
	defer { owner.release() }
	return owner.id() == view.identity.id
}

pub fn (toolbar &Toolbar) include_warnings(view &DiagnosticsView) bool {
	return toolbar.live(view) && view.include_warnings
}

pub fn (toolbar &Toolbar) is_updating(view &DiagnosticsView, mut host Host) bool {
	if !toolbar.live(view) { return false }
	return view.update_excerpts_task.len > 0 || host.project_state(&view.project).disk_diagnostics_running
}

pub fn (toolbar &Toolbar) stop_updating(mut view DiagnosticsView, mut host Host) {
	if toolbar.live(&view) {
		view.update_excerpts_task = []native.Entity{}
		host.notify()
	}
}

pub fn (toolbar &Toolbar) refresh_diagnostics(mut view DiagnosticsView, mut host Host) {
	if toolbar.live(&view) { view.refresh(mut host) }
}

pub fn (toolbar &Toolbar) toggle_warnings(mut view DiagnosticsView, mut host Host) {
	if toolbar.live(&view) { view.toggle_warnings(mut host) }
}

pub fn (toolbar &Toolbar) get_diagnostics_for_buffer(view &DiagnosticsView, buffer_id u64) []DiagnosticEntry {
	if !toolbar.live(view) { return []DiagnosticEntry{} }
	if entries := view.diagnostics[buffer_id] { return entries.clone() }
	return []DiagnosticEntry{}
}
