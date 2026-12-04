module commitview

import sync.arc

pub fn (view &CommitView) focus_handle() string { return view.editor.focus.clone() }

pub fn (view &CommitView) tab_icon() UiNode {
	return UiNode{
		kind:       'icon'
		properties: {
			'icon':  'git_commit'
			'color': 'muted'
		}
	}
}

pub fn (view &CommitView) tab_content_text() string {
	sha := short_sha(view.commit_sha(), 7)
	subject := view.core.get().commit.get().message.split('\n')[0].clone()
	runes := subject.runes()
	label := if runes.len > 20 { runes[..20].string() + '…' } else { subject.clone() }
	return '${sha} — ${label}'
}

pub fn (view &CommitView) tab_tooltip_content() UiNode {
	sha := short_sha(view.commit_sha(), 16)
	subject := view.core.get().commit.get().message.split('\n')[0].clone()
	return UiNode{
		kind:     'tooltip'
		children: [UiNode{
			kind:     'v_flex'
			children: [
				UiNode{ kind: 'label', label: subject },
				UiNode{
					kind:       'label'
					label:      sha
					properties: {
						'color': 'muted'
						'size':  'small'
					}
				},
			]
		}]
	}
}

pub fn to_item_events(event string, owner &arc.Arc[Backend]) ![]string {
	callback := owner.get().editor
	response := callback(EditorRequest{ operation: 'to_item_events', data: event })!
	return response.events.clone()
}

pub fn (view &CommitView) telemetry_event_text() string { return 'Commit View Opened' }

pub fn (mut view CommitView) deactivated(mut runtime Runtime) {
	callback := view.owner.get().editor
	callback(EditorRequest{ editor_id: view.editor_core.get().id, operation: 'deactivated' }) or {
		runtime.errors << err.msg()
		return
	}
	view.editor.deactivated = true
}

pub fn (view &CommitView) act_as_type(kind EntityKind) []EntityHandle {
	if kind == .other { return []EntityHandle{} }
	return [EntityHandle{ kind: kind, view: view.core.clone(), editor: view.editor_core.clone() }]
}

pub fn (view &CommitView) as_searchable() EntityHandle {
	return EntityHandle{ kind: .splittable_editor, view: view.core.clone(), editor: view.editor_core.clone() }
}

pub fn (view &CommitView) for_each_project_item() []arc.Arc[Buffer] {
	snapshot := view.core.get().multibuffer.snapshot()
	mut buffers := []arc.Arc[Buffer]{}
	for file in snapshot.files { buffers << file.buffer.clone() }
	return buffers
}

pub fn (view &CommitView) active_project_path() ?ProjectPath {
	snapshot := view.core.get().multibuffer.snapshot()
	for file in snapshot.files {
		if file.buffer.get().id == view.editor.active_buffer_id {
			return ProjectPath{ worktree_id: file.buffer.get().blob.get().worktree, path: file.path.clone() }
		}
	}
	return none
}

pub fn (mut view CommitView) set_nav_history(nav_history string, mut runtime Runtime) {
	callback := view.owner.get().editor
	callback(EditorRequest{ editor_id: view.editor_core.get().id, operation: 'set_nav_history', data: nav_history.clone() }) or {
		runtime.errors << err.msg()
		return
	}
	view.editor.nav_history = nav_history
}

pub fn (mut view CommitView) navigate(data string, mut runtime Runtime) bool {
	callback := view.owner.get().editor
	response := callback(EditorRequest{ editor_id: view.editor_core.get().id, operation: 'navigate', data: data }) or {
		runtime.errors << err.msg()
		return false
	}
	return response.handled
}

pub fn (mut view CommitView) added_to_workspace(mut runtime Runtime) {
	callback := view.owner.get().editor
	callback(EditorRequest{ editor_id: view.editor_core.get().id, operation: 'added_to_workspace', workspace_id: runtime.workspace_id }) or {
		runtime.errors << err.msg()
		return
	}
	view.editor.added_workspace_id = runtime.workspace_id
}

pub fn (view &CommitView) can_split() bool { return true }

pub fn (view &CommitView) clone_on_split(mut runtime Runtime) []CommitView {
	if !runtime.workspace_alive { return []CommitView{} }
	statuses := if view.addons.len > 0 {
		view.addons[0].file_statuses.clone()
	} else {
		map[u64]FileStatus{}
	}
	original := view.core.get()
	mut core := arc.new(ViewCore{ owner: view.owner.clone(), id: runtime.allocate_id(), commit: original.commit.clone(), repository: original.repository.clone(), project: original.project.clone(), multibuffer: original.multibuffer.clone(), options: original.options.clone(), remotes: original.remotes.clone(), is_shallow_boundary: original.is_shallow_boundary })
	defer { core.drop() }
	return [CommitView{ core: core.clone(), owner: view.owner.clone(), editor_core: arc.new(EditorCore{ id: runtime.allocate_id(), multibuffer: original.multibuffer.clone(), project: original.project.clone() }), editor: EditorState{ style: view.editor.style, focus: 'commit-editor-${core.get().id}' }, message: original.commit.get().message.clone(), message_expanded: view.message_expanded, message_scroll_id: runtime.allocate_id(), addons: [CommitDiffAddon{ file_statuses: statuses, view: core.downgrade() }] }]
}

pub fn new_toolbar() CommitViewToolbar { return CommitViewToolbar{} }

pub fn (mut toolbar CommitViewToolbar) set_active_pane_item(views &[]CommitView, active_index int) string {
	if active_index >= 0 && active_index < views.len {
		toolbar.views = [(*views)[active_index].core.downgrade()]
		return 'primary_right'
	}
	toolbar.views.clear()
	return 'hidden'
}

pub fn (mut toolbar CommitViewToolbar) pane_focus_update(_pane_focused bool) {}
