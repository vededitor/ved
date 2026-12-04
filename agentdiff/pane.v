// SPDX-License-Identifier: GPL-3.0-or-later
module agentdiff

import sync.arc

pub fn deploy(thread_owner arc.Arc[Thread], workspace_owner &arc.Weak[Workspace], host &arc.Arc[Backend], mut runtime Runtime) !arc.Arc[AgentDiffPane] {
	owner := workspace_owner.upgrade() or { return error('agentdiff: workspace released') }
	return deploy_in_workspace(thread_owner, &owner, host, mut runtime)
}

pub fn deploy_in_workspace(thread_owner arc.Arc[Thread], owner &arc.Arc[Workspace], host &arc.Arc[Backend], mut runtime Runtime) arc.Arc[AgentDiffPane] {
	snapshot := owner.get().state.snapshot()
	for pane in snapshot.panes {
		if pane.get().thread.get().id == thread_owner.get().id {
			effect(host, Operation{ kind: .activate_item, target: pane.get().id, workspace_id: owner.get().id, focus: true, enabled: true }, mut runtime)
			mut next := owner.get().state.snapshot()
			next.active_pane = pane.get().id
			owner.get().state.replace(next)
			return pane.clone()
		}
	}
	pane := new_pane(thread_owner, owner.downgrade(), host.clone(), mut runtime)
	mut next := owner.get().state.snapshot()
	next.panes << pane.clone()
	next.active_pane = pane.get().id
	owner.get().state.replace(next)
	effect(host, Operation{ kind: .add_item, target: pane.get().id, workspace_id: owner.get().id, text: 'center' }, mut runtime)
	return pane
}

pub fn new_pane(thread_owner arc.Arc[Thread], workspace_owner arc.Weak[Workspace], host arc.Arc[Backend], mut runtime Runtime) arc.Arc[AgentDiffPane] {
	owner := workspace_owner.upgrade() or { panic('workspace must exist') }
	id := fresh_id(mut runtime)
	focus_id := fresh_id(mut runtime)
	editor_id := fresh_id(mut runtime)
	editor_focus := fresh_id(mut runtime)
	editor_owner := editor(editor_id, EditorData{ focus_id: editor_focus, workspace: [workspace_owner.clone()], addons: ['agent_diff'], diff_renderer: [agent_diff_renderer(&thread_owner, workspace_owner.clone(), &host)] })
	effect(&host, Operation{ kind: .configure_editor, target: editor_id, thread_id: thread_owner.get().id, workspace_id: owner.get().id, text: runtime.diff_view_style.clone(), payload: 'ReadWrite' }, mut runtime)
	mut subscriptions := observe(&host, Observation{ kind: 'action_log', target: thread_owner.get().id }, mut runtime)
	subscriptions << observe(&host, Observation{ kind: 'thread', target: thread_owner.get().id }, mut runtime)
	subscriptions << observe(&host, Observation{ kind: 'editor', target: editor_id }, mut runtime)
	pane := arc.new(AgentDiffPane{ id: id, backend: host, thread: thread_owner, editor: editor_owner, workspace: workspace_owner, focus_id: focus_id, state: share(PaneData{}), subscriptions: subscriptions })
	pane.get().update_excerpts(mut runtime)
	return pane
}

fn compare_changed(a &ChangedBuffer, b &ChangedBuffer) int {
	av := a.buffer.get().state.snapshot()
	bv := b.buffer.get().state.snapshot()
	if av.path.len == 0 { return if bv.path.len == 0 { 0 } else { -1 } }
	if bv.path.len == 0 { return 1 }
	return if av.path[0] < bv.path[0] {
		-1
	} else if av.path[0] > bv.path[0] {
		1
	} else {
		0
	}
}

pub fn (pane &AgentDiffPane) update_excerpts(mut runtime Runtime) {
	thread_state := pane.thread.get().state.snapshot()
	mut changed := thread_state.changed.clone()
	// Sort edited files alphabetically for consistency with Git diff view
	changed.sort_with_compare(compare_changed)
	mut state := pane.state.snapshot()
	mut obsolete := map[u64]bool{}
	for excerpt in state.excerpts { obsolete[excerpt.buffer_id] = true }
	for change in changed {
		data := change.buffer.get().state.snapshot()
		if data.path.len == 0 { continue }
		path := data.path[0].clone()
		id := change.buffer.get().id
		obsolete.delete(id)
		was_empty := state.excerpts.len == 0
		update := pane.backend.get().excerpts(&ExcerptRequest{ editor_id: pane.editor.get().id, path: path.clone(), path_key: PathKey{ sort_prefix: data.worktree_id, path: path.clone() }, buffer: change.buffer.clone(), ranges: change.diff.get().ranges.clone(), context_lines: runtime.context_lines, diff: change.diff.clone(), previous: state.excerpts.clone() }) or {
			runtime.errors << err.msg()
			continue
		}
		state.excerpts = update.excerpts.clone()
		mut editor_state := pane.editor.get().state.snapshot()
		editor_state.excerpts = update.excerpts.clone()
		editor_state.hunks = update.hunks.clone()
		mut present := false
		for b in editor_state.buffers {
			if b.get().id == id {
				present = true
				break
			}
		}
		if !present { editor_state.buffers << change.buffer.clone() }
		pane.editor.get().state.replace(editor_state)
		if was_empty {
			current := pane.editor.get().state.snapshot()
			ranges := all_ranges()
			hunks := pane.backend.get().hunks(&current, &ranges) or {
				runtime.errors << err.msg()
				[]Hunk{}
			}
			if hunks.len > 0 {
				select(&pane.editor, hunks[0].multi_range.start, false, &pane.backend, mut runtime)
			}
		}
		if update.newly_added && data.deleted {
			mut current := pane.editor.get().state.snapshot()
			current.folded_buffers << id
			pane.editor.get().state.replace(current)
			effect(&pane.backend, Operation{ kind: .fold, target: pane.editor.get().id, buffer_id: id }, mut runtime)
		}
	}
	if obsolete.len > 0 {
		mut retained := []Excerpt{}
		for excerpt in state.excerpts {
			if excerpt.buffer_id !in obsolete { retained << excerpt.clone() }
		}
		state.excerpts = retained
		mut current := pane.editor.get().state.snapshot()
		current.excerpts = state.excerpts.clone()
		mut hunks := []Hunk{}
		for hunk in current.hunks { if hunk.buffer_id !in obsolete { hunks << hunk } }
		current.hunks = hunks
		mut kept_buffers := []arc.Arc[Buffer]{}
		for item in current.buffers {
			if item.get().id !in obsolete { kept_buffers << item.clone() }
		}
		current.buffers = kept_buffers
		pane.editor.get().state.replace(current)
		for id, _ in obsolete {
			effect(&pane.backend, Operation{ kind: .remove_excerpts, target: pane.editor.get().id, buffer_id: id }, mut runtime)
		}
	}
	mut current := pane.editor.get().state.snapshot()
	if state.excerpts.len == 0 && current.contains_focus {
		state.focus_active = true
		current.focused = false
		current.contains_focus = false
		effect(&pane.backend, Operation{ kind: .focus, target: pane.focus_id }, mut runtime)
	} else if state.focus_active && state.excerpts.len > 0 {
		state.focus_active = false
		current.focused = true
		current.contains_focus = true
		effect(&pane.backend, Operation{ kind: .focus, target: current.focus_id }, mut runtime)
	}
	pane.editor.get().state.replace(current)
	pane.state.replace(state)
}

pub fn (pane &AgentDiffPane) handle_acp_thread_event(event ThreadEvent, mut runtime Runtime) {
	if event == .title_updated {
		effect(&pane.backend, Operation{ kind: .emit_editor_event, target: pane.id, text: 'TitleChanged' }, mut runtime)
	}
}

pub fn (pane &AgentDiffPane) handle_editor_event(event EditorEvent, mut runtime Runtime) {
	if event == .selections_changed_local {
		effect(&pane.backend, Operation{ kind: .emit_editor_event, target: pane.id, text: 'SelectionsChanged(local)' }, mut runtime)
	}
}

pub fn (pane &AgentDiffPane) move_to_path(path &PathKey, mut runtime Runtime) {
	state := pane.state.snapshot()
	for excerpt in state.excerpts {
		if excerpt.path_key != *path { continue }
		snapshot := pane.editor.get().state.snapshot()
		ranges := [AnchorRange{ start: excerpt.location, end: max_i64 }]
		hunks := pane.backend.get().hunks(&snapshot, &ranges) or {
			runtime.errors << err.msg()
			return
		}
		if hunks.len > 0 {
			select(&pane.editor, hunks[0].multi_range.start, false, &pane.backend, mut runtime)
		}
		return
	}
}

pub fn (pane &AgentDiffPane) keep(mut runtime Runtime) {
	snapshot := pane.editor.get().state.snapshot()
	keep_edits_in_selection(&pane.editor, &snapshot, &pane.thread, &pane.backend, mut runtime)
}

pub fn (pane &AgentDiffPane) reject(mut runtime Runtime) {
	snapshot := pane.editor.get().state.snapshot()
	reject_edits_in_selection(&pane.editor, &snapshot, &pane.thread, &pane.workspace, &pane.backend, mut runtime)
}

pub fn (pane &AgentDiffPane) reject_all(mut runtime Runtime) {
	snapshot := pane.editor.get().state.snapshot()
	reject_edits_in_ranges(&pane.editor, &snapshot, &pane.thread, all_ranges(), &pane.workspace, &pane.backend, mut runtime)
}

pub fn (pane &AgentDiffPane) keep_all(mut runtime Runtime) {
	effect(&pane.backend, Operation{ kind: .keep_all, thread_id: pane.thread.get().id }, mut runtime)
}

pub fn (pane &AgentDiffPane) focus_handle() u64 {
	return if pane.state.snapshot().excerpts.len == 0 {
		pane.focus_id
	} else {
		pane.editor.get().state.snapshot().focus_id
	}
}

pub fn (_ &AgentDiffPane) tab_icon() TabContent {
	return TabContent{ title: 'ZedAssistant', muted: true }
}

pub fn (pane &AgentDiffPane) to_item_events(event EditorEvent, mut runtime Runtime) []string {
	return call(&pane.backend, Operation{ kind: .item_events, target: pane.editor.get().id, text: event.str() }, mut runtime).strings.clone()
}

pub fn (pane &AgentDiffPane) deactivated(mut runtime Runtime) {
	effect(&pane.backend, Operation{ kind: .deactivated, target: pane.editor.get().id }, mut runtime)
}

pub fn (pane &AgentDiffPane) navigate(data string, mut runtime Runtime) bool {
	return call(&pane.backend, Operation{ kind: .navigate, target: pane.editor.get().id, payload: data }, mut runtime).boolean
}

pub fn (pane &AgentDiffPane) tab_content(selected bool) TabContent {
	return TabContent{ title: pane.tab_content_text(), muted: !selected }
}

pub fn (pane &AgentDiffPane) tab_tooltip_content() TabContent {
	data := pane.thread.get().state.snapshot()
	title := if data.title.len > 0 { data.title[0].clone() } else { 'Review' }
	return TabContent{ title: title.clone(), subtitle: 'Agent Diff', muted: true }
}

pub fn (_ &AgentDiffPane) telemetry_event_text() string { return 'Assistant Diff Opened' }

pub fn (pane &AgentDiffPane) as_searchable() arc.Arc[Editor] { return pane.editor.clone() }

pub fn (pane &AgentDiffPane) for_each_project_item(mut runtime Runtime) []u64 {
	return call(&pane.backend, Operation{ kind: .project_items, target: pane.editor.get().id }, mut runtime).ids.clone()
}

pub fn (pane &AgentDiffPane) active_project_path() ?ProjectPath {
	data := pane.editor.get().state.snapshot()
	if data.active_project_path.len == 0 { return none }
	return data.active_project_path[0].clone()
}

pub fn (pane &AgentDiffPane) set_nav_history(history string, mut runtime Runtime) {
	mut state := pane.editor.get().state.snapshot()
	state.nav_history = history.clone()
	pane.editor.get().state.replace(state)
	effect(&pane.backend, Operation{ kind: .set_nav_history, target: pane.editor.get().id, payload: history }, mut runtime)
}

pub fn (_ &AgentDiffPane) can_split() bool { return true }

pub fn (pane &AgentDiffPane) clone_on_split(mut runtime Runtime) arc.Arc[AgentDiffPane] {
	return new_pane(pane.thread.clone(), pane.workspace.clone(), pane.backend.clone(), mut runtime)
}

pub fn (pane &AgentDiffPane) is_dirty() bool { return pane.editor.get().state.snapshot().dirty }

pub fn (pane &AgentDiffPane) has_conflict() bool {
	return pane.editor.get().state.snapshot().conflict
}

pub fn (_ &AgentDiffPane) can_save() bool { return true }

pub fn (pane &AgentDiffPane) save(options string, project_id u64, mut runtime Runtime) {
	effect(&pane.backend, Operation{ kind: .save, target: pane.editor.get().id, payload: options, project_id: project_id }, mut runtime)
}

pub fn (_ &AgentDiffPane) save_as() ! {
	return error('agentdiff: AgentDiffPane.save_as is unreachable in the Rust source')
}

pub fn (pane &AgentDiffPane) reload(project_id u64, mut runtime Runtime) {
	effect(&pane.backend, Operation{ kind: .reload, target: pane.editor.get().id, project_id: project_id }, mut runtime)
}

pub fn (pane &AgentDiffPane) act_as_type(type_name &string, self_handle &arc.Arc[AgentDiffPane], mut runtime Runtime) TypeProjection {
	if *type_name == 'AgentDiffPane' { return TypeProjection{ panes: [self_handle.clone()] } }
	result := call(&pane.backend, Operation{ kind: .act_as_type, target: pane.editor.get().id, text: type_name.clone() }, mut runtime)
	return TypeProjection{ external: result.entities.clone() }
}

pub fn (pane &AgentDiffPane) added_to_workspace(workspace_id u64, mut runtime Runtime) {
	effect(&pane.backend, Operation{ kind: .added_to_workspace, target: pane.editor.get().id, workspace_id: workspace_id }, mut runtime)
}

pub fn (pane &AgentDiffPane) tab_content_text() string {
	data := pane.thread.get().state.snapshot()
	if data.title.len > 0 {
		title := data.title[0].clone()
		chars := title.runes()
		if chars.len > 20 { return 'Review: ' + chars[..20].string() + '…' }
		return 'Review: ' + title
	}
	return 'Review'
}

pub fn (pane &AgentDiffPane) render() PaneRender {
	empty := pane.state.snapshot().excerpts.len == 0
	// Only paint the background for the empty state. When the diff editor
	// is shown it already paints `editor_background`; painting it again
	// here double-composites into a darker patch on transparent windows.
	return PaneRender{
		empty:       empty
		key_context: if empty { 'EmptyPane' } else { 'AgentDiff' }
		background:  if empty {
			?string('editor_background')
		} else {
			none
		}
		focus_id:    pane.focus_id
		title:       if empty { 'No changes to review' } else { '' }
		editor_id:   if empty {
			u64(0)
		} else {
			pane.editor.get().id
		}
		buttons:     if empty {
			[ButtonView{ id: 'continue-iterating', title: 'Continue Iterating', icon: 'ForwardArrow', action: 'ToggleFocus', focus_id: pane.focus_id }]
		} else {
			[]ButtonView{}
		}
	}
}

pub fn (pane &AgentDiffPane) continue_iterating(mut runtime Runtime) {
	effect(&pane.backend, Operation{ kind: .dispatch_action, text: 'ToggleFocus' }, mut runtime)
}
