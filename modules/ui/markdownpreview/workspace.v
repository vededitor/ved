// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

pub struct PreviewLocation {
pub:
	view_index int
	item_index int
}

pub fn register(mut workspace WorkspaceState) []Action {
	workspace_emit(mut workspace, Effect{ kind: .subscribe_workspace, target: workspace.handle.id, weak_owners: [workspace.handle.downgrade()] })
	workspace_emit(mut workspace, Effect{ kind: .register_actions, target: workspace.handle.id, text: 'OpenPreview,OpenPreviewToTheSide,OpenFollowingPreview' })
	return [.open_preview, .open_preview_to_the_side, .open_following_preview]
}

pub fn resolve_active_item_as_markdown_editor(workspace &WorkspaceState) []EditorSnapshot {
	active := workspace.active_item or { return []EditorSnapshot{} }
	for i in 0 .. workspace.editors.len {
		if workspace.editors[i].handle.id == active && is_markdown_file(&workspace.editors[i]) {
			return [workspace.editors[i].clone()]
		}
	}
	for i in 0 .. workspace.views.len {
		if workspace.views[i].identity.id == active && workspace.views[i].active_editor.len == 1 && is_markdown_file(&workspace.views[i].active_editor[0]) {
			return [workspace.views[i].active_editor[0].clone()]
		}
	}
	return []EditorSnapshot{}
}

pub fn create_markdown_view(workspace &WorkspaceState, editor EditorSnapshot) !MarkdownPreviewView {
	return create_view(workspace, editor, .independent)
}

pub fn create_following_markdown_view(workspace &WorkspaceState, editor EditorSnapshot) !MarkdownPreviewView {
	return create_view(workspace, editor, .follow)
}

fn create_view(workspace &WorkspaceState, editor EditorSnapshot, mode MarkdownPreviewMode) !MarkdownPreviewView {
	spec := CreateSpec{ mode: mode, editor: editor.handle.clone(), workspace: workspace.handle.downgrade(), language_registry: workspace.project.language_registry.clone() }
	resources := workspace.host.create_view(&spec)!
	return new_preview(resources, mode, editor, workspace.handle.downgrade(), workspace.settings.clone(), workspace.host)
}

pub fn find_existing_independent_preview_item_idx(workspace &WorkspaceState, pane_index int, editor &EditorSnapshot) ?PreviewLocation {
	if !editor.singleton || pane_index < 0 || pane_index >= workspace.panes.len { return none }
	for item_index in 0 .. workspace.panes[pane_index].items.len {
		if workspace.panes[pane_index].items[item_index].kind != .preview { continue }
		id := workspace.panes[pane_index].items[item_index].handle.id
		for vi in 0 .. workspace.views.len {
			// Match the buffer, not the editor: restoration may replace the
			// canonical Editor. Following previews are deliberately excluded.
			if workspace.views[vi].identity.id == id && workspace.views[vi].mode == .independent && is_previewing(&workspace.views[vi], editor.buffer.id) {
				return PreviewLocation{ view_index: vi, item_index: item_index }
			}
		}
	}
	return none
}

pub fn activate_or_add_preview(mut workspace WorkspaceState, editor EditorSnapshot, pane_index int, activate bool, focus bool) !NativeHandle {
	if pane_index < 0 || pane_index >= workspace.panes.len {
		return error('preview pane is unavailable')
	}
	if location := find_existing_independent_preview_item_idx(&workspace, pane_index, &editor) {
		handle := workspace.views[location.view_index].identity.clone()
		workspace_emit(mut workspace, Effect{
			kind:     .activate_item
			target:   workspace.panes[pane_index].handle.id
			index:    location.item_index
			activate: activate
			focus:    focus
			owners:   [
				handle.clone(),
				workspace.panes[pane_index].handle.clone(),
			]
		})
		finish_pane_activation(mut workspace, pane_index, handle.id, activate)
		// The supplied Editor is unused on reuse. An early return keeps its
		// cleanup separate from the owning move in the new-view branch.
		return handle
	}
	view := create_markdown_view(&workspace, editor)!
	handle := view.identity.clone()
	workspace.panes[pane_index].items << PaneItem{ handle: view.identity.clone(), kind: .preview }
	workspace.views << view
	workspace_emit(mut workspace, Effect{
		kind:     .add_item
		target:   workspace.panes[pane_index].handle.id
		activate: activate
		focus:    focus
		owners:   [
			handle.clone(),
			workspace.panes[pane_index].handle.clone(),
		]
	})
	finish_pane_activation(mut workspace, pane_index, handle.id, activate)
	return handle
}

fn finish_pane_activation(mut workspace WorkspaceState, pane_index int, preview_id u64, activate bool) {
	if activate {
		workspace.panes[pane_index].active_item = preview_id
		workspace.active_item = preview_id
		workspace.active_pane = pane_index
	}
	workspace_emit(mut workspace, Effect{ kind: .notify, target: workspace.handle.id })
}

pub fn open_preview_in_pane(mut workspace WorkspaceState, editor EditorSnapshot, pane_index int) !NativeHandle {
	return activate_or_add_preview(mut workspace, editor, pane_index, true, true)
}

pub fn open_preview_to_the_side_of_pane(mut workspace WorkspaceState, editor EditorSnapshot, origin_pane int) !NativeHandle {
	if origin_pane < 0 || origin_pane >= workspace.panes.len {
		return error('origin pane is unavailable')
	}
	adjacent_id := workspace.host.adjacent_pane(workspace.panes[origin_pane].handle.id)!
	mut target := -1
	for i in 0 .. workspace.panes.len {
		if workspace.panes[i].handle.id == adjacent_id {
			target = i
			break
		}
	}
	if target < 0 { return error('adjacent pane snapshot is unavailable') }
	result := activate_or_add_preview(mut workspace, editor.clone(), target, false, false)!
	workspace_emit(mut workspace, Effect{ kind: .focus_editor, target: editor.handle.id, owners: [editor.handle.clone()] })
	return result
}

pub fn on_item_added(mut workspace WorkspaceState, editor EditorSnapshot, pane_index int) ![]NativeHandle {
	if editor.handle.id in workspace.suppressed_auto_previews || !workspace.settings.open_markdown_files_in_preview || workspace.is_restoring || !is_markdown_editor(&workspace, &editor) {
		return []NativeHandle{}
	}
	if pane_index < 0 || pane_index >= workspace.panes.len { return []NativeHandle{} }
	replaces_editor := !editor.dirty
	replaces_temporary := replaces_editor && (workspace.panes[pane_index].preview_item or { u64(0) }) == editor.handle.id
	activate := workspace.active_pane == pane_index && (workspace.panes[pane_index].active_item or { u64(0) }) == editor.handle.id
	preview := activate_or_add_preview(mut workspace, editor.clone(), pane_index, activate, editor.contains_focused)!
	if replaces_editor {
		if replaces_temporary {
			workspace.panes[pane_index].preview_item = preview.id
			workspace_emit(mut workspace, Effect{ kind: .replace_preview, target: workspace.panes[pane_index].handle.id, owners: [preview.clone()] })
		} else {
			for i in 0 .. workspace.panes[pane_index].items.len {
				if workspace.panes[pane_index].items[i].handle.id == editor.handle.id {
					workspace.panes[pane_index].items.delete(i)
					break
				}
			}
			workspace_emit(mut workspace, Effect{ kind: .remove_item, target: workspace.panes[pane_index].handle.id, owners: [editor.handle.clone()] })
		}
	}
	return [preview]
}

pub fn dispatch_workspace_action(mut workspace WorkspaceState, action Action) ![]NativeHandle {
	if action == .open_preview {
		// OpenPreview uses item_for_action, which may differ from the active
		// item or pane (for example a focused item in another pane).
		item_id := workspace.action_item or { return []NativeHandle{} }
		mut action_editors := resolve_item_as_markdown_editor(&workspace, item_id)
		if action_editors.len == 0 { return []NativeHandle{} }
		mut pane_index := -1
		for pi in 0 .. workspace.panes.len {
			for ii in 0 .. workspace.panes[pi].items.len {
				if workspace.panes[pi].items[ii].handle.id == item_id {
					pane_index = pi
					break
				}
			}
		}
		if pane_index < 0 { return []NativeHandle{} }
		return [open_preview_in_pane(mut workspace, action_editors.pop(), pane_index)!]
	}
	mut editors := resolve_active_item_as_markdown_editor(&workspace)
	if editors.len == 0 { return []NativeHandle{} }
	editor := editors.pop()
	match action {
		.open_preview {
			return [open_preview_in_pane(mut workspace, editor, workspace.active_pane)!]
		}
		.open_preview_to_the_side {
			return [open_preview_to_the_side_of_pane(mut workspace, editor, workspace.active_pane)!]
		}
		.open_following_preview {
			pane_index := workspace.active_pane
			if pane_index < 0 || pane_index >= workspace.panes.len { return []NativeHandle{} }
			for item_index in 0 .. workspace.panes[pane_index].items.len {
				for vi in 0 .. workspace.views.len {
					if workspace.views[vi].identity.id == workspace.panes[pane_index].items[item_index].handle.id && workspace.views[vi].mode == .follow {
						handle := workspace.views[vi].identity.clone()
						workspace_emit(mut workspace, Effect{ kind: .activate_item, target: workspace.panes[pane_index].handle.id, index: item_index, activate: true, focus: true, owners: [handle.clone()] })
						workspace.panes[pane_index].active_item = handle.id
						workspace.active_item = handle.id
						workspace_emit(mut workspace, Effect{ kind: .notify, target: workspace.handle.id })
						return [handle]
					}
				}
			}
			view := create_following_markdown_view(&workspace, editor)!
			handle := view.identity.clone()
			workspace.views << view
			workspace.panes[pane_index].items << PaneItem{ handle: handle.clone(), kind: .preview }
			workspace.panes[pane_index].active_item = handle.id
			workspace.active_item = handle.id
			workspace_emit(mut workspace, Effect{ kind: .add_item, target: workspace.panes[pane_index].handle.id, activate: true, focus: true, owners: [handle.clone()] })
			workspace_emit(mut workspace, Effect{ kind: .notify, target: workspace.handle.id })
			return [handle]
		}
		else { return error('not a workspace Markdown preview action') }
	}
}

pub fn open_for_project_path(mut workspace WorkspaceState, path ProjectPath) u64 {
	id := workspace.next_request_id
	workspace.next_request_id++
	workspace.requests << Request{ id: id, kind: .open_project_path, workspace: [workspace.handle.downgrade()], owners: [workspace.project.handle.clone()], project_path: [path] }
	return id
}

pub fn complete_open_for_project_path(mut workspace WorkspaceState, request &Request, buffer OpenedBuffer) !NativeHandle {
	if request.kind != .open_project_path || request.workspace.len != 1 || request.workspace[0].id != workspace.handle.id || !request.workspace[0].is_alive() {
		return error('stale project path completion')
	}
	editor := workspace.host.create_editor(&buffer, &workspace.project)!
	// Direct project-path opening always creates a fresh preview; it does not
	// run the action path's existing-preview lookup.
	pane_index := workspace.active_pane
	if pane_index < 0 || pane_index >= workspace.panes.len {
		return error('active pane is unavailable')
	}
	view := create_markdown_view(&workspace, editor)!
	handle := view.identity.clone()
	workspace.views << view
	workspace.panes[pane_index].items << PaneItem{ handle: handle.clone(), kind: .preview }
	workspace.panes[pane_index].active_item = handle.id
	workspace.active_item = handle.id
	workspace_emit(mut workspace, Effect{ kind: .add_item, target: workspace.panes[pane_index].handle.id, activate: true, focus: true, owners: [handle.clone()] })
	return handle
}

fn resolve_item_as_markdown_editor(workspace &WorkspaceState, item_id u64) []EditorSnapshot {
	for i in 0 .. workspace.editors.len {
		if workspace.editors[i].handle.id == item_id && is_markdown_file(&workspace.editors[i]) {
			return [workspace.editors[i].clone()]
		}
	}
	for i in 0 .. workspace.views.len {
		if workspace.views[i].identity.id == item_id && workspace.views[i].active_editor.len == 1 && is_markdown_file(&workspace.views[i].active_editor[0]) {
			return [workspace.views[i].active_editor[0].clone()]
		}
	}
	return []EditorSnapshot{}
}

pub fn find_preview_for_buffer(workspace &WorkspaceState, buffer_id u64) ?int {
	for i in 0 .. workspace.views.len {
		if workspace.views[i].mode == .independent && is_previewing(&workspace.views[i], buffer_id) {
			return i
		}
	}
	return none
}

pub fn close_and_return_to_editor(mut view MarkdownPreviewView) {
	if view.active_editor.len == 0 || !view.workspace.is_alive() { return }
	id := view.next_request_id
	view.next_request_id++
	// Deferred captures own the editor and workspace until the callback starts.
	mut owners := [view.active_editor[0].handle.clone()]
	if workspace := view.workspace.upgrade() { owners << workspace } else { return }
	view.requests << Request{ id: id, kind: .close_source, view: [view.identity.downgrade()], workspace: [view.workspace.clone()], owners: owners, editor_id: view.active_editor[0].handle.id }
}

pub fn complete_close_and_return_to_editor(mut workspace WorkspaceState, request &Request) bool {
	if request.kind != .close_source || request.view.len != 1 || request.workspace.len != 1 || request.workspace[0].id != workspace.handle.id || !request.workspace[0].is_alive() {
		return false
	}
	preview_id := request.view[0].id
	mut pane_index := -1
	mut preview_item := -1
	mut editor_pane := -1
	mut editor_item := -1
	for pi in 0 .. workspace.panes.len {
		for ii in 0 .. workspace.panes[pi].items.len {
			if workspace.panes[pi].items[ii].handle.id == preview_id {
				pane_index = pi
				preview_item = ii
			}
			if workspace.panes[pi].items[ii].handle.id == request.editor_id {
				editor_pane = pi
				editor_item = ii
			}
		}
	}
	if pane_index < 0 { return false }
	if editor_pane >= 0 {
		workspace_emit(mut workspace, Effect{ kind: .activate_item, target: workspace.panes[editor_pane].handle.id, index: editor_item, activate: true, focus: true, owners: [request.owners[0].clone()] })
		workspace.active_pane = editor_pane
		workspace.panes[editor_pane].active_item = request.editor_id
	} else {
		// Re-adding emits ItemAdded. Suppression lasts for the native Editor's
		// lifetime, and its release callback removes the ID from this set.
		workspace.suppressed_auto_previews[request.editor_id] = true
		workspace_emit(mut workspace, Effect{ kind: .observe_editor_release, target: request.editor_id, weak_owners: [request.owners[0].downgrade()] })
		workspace.panes[pane_index].items << PaneItem{ kind: .editor, handle: request.owners[0].clone() }
		workspace_emit(mut workspace, Effect{ kind: .add_item, target: workspace.panes[pane_index].handle.id, activate: true, focus: true, owners: [request.owners[0].clone()] })
		workspace.active_pane = pane_index
		workspace.panes[pane_index].active_item = request.editor_id
	}
	workspace.active_item = request.editor_id
	workspace_emit(mut workspace, Effect{ kind: .close_preview, target: preview_id, text: 'skip', owners: [workspace.panes[pane_index].items[preview_item].handle.clone()] })
	workspace.panes[pane_index].items.delete(preview_item)
	for i in 0 .. workspace.views.len {
		if workspace.views[i].identity.id == preview_id {
			workspace.views.delete(i)
			break
		}
	}
	return true
}

pub fn editor_released(mut workspace WorkspaceState, editor_id u64) {
	workspace.suppressed_auto_previews.delete(editor_id)
}
