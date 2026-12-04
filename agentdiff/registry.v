// SPDX-License-Identifier: GPL-3.0-or-later
module agentdiff

import sync.arc

pub fn global_diff(mut app App, host &arc.Arc[Backend]) arc.Arc[AgentDiff] {
	if app.globals.len > 0 { return app.globals[0].clone() }
	owner := arc.new(AgentDiff{ backend: host.clone(), state: share(Registry{}) })
	app.globals << owner.clone()
	return owner
}

pub fn set_active_thread(mut app App, workspace_id u64, workspace_owner &arc.Weak[Workspace], thread_owner arc.Arc[Thread], host &arc.Arc[Backend], mut runtime Runtime) {
	owner := global_diff(mut app, host)
	owner.get().register_active_thread_impl(workspace_id, workspace_owner, thread_owner, mut runtime)
}

pub fn (controller &AgentDiff) register_active_thread_impl(workspace_id u64, workspace_owner &arc.Weak[Workspace], thread_owner arc.Arc[Thread], mut runtime Runtime) {
	mut subscriptions := observe(&controller.backend, Observation{ kind: 'action_log', target: thread_owner.get().id, workspace_id: workspace_id }, mut runtime)
	subscriptions << observe(&controller.backend, Observation{ kind: 'thread_events', target: thread_owner.get().id, workspace_id: workspace_id }, mut runtime)
	mut state := controller.state.snapshot()
	if workspace_id in state.workspaces {
		// replace thread and action log subscription, but keep editors
		mut record := state.workspaces[workspace_id].clone()
		record.thread = thread_owner.downgrade()
		record.thread_subscriptions = subscriptions
		state.workspaces[workspace_id] = record
		controller.state.replace(state)
		controller.update_reviewing_editors(workspace_id, mut runtime)
		return
	}
	settings_subscription := observe(&controller.backend, Observation{ kind: 'settings', workspace_id: workspace_id }, mut runtime)
	mut workspace_subscription := []arc.Arc[Lease]{}
	if owner := workspace_owner.upgrade() {
		workspace_subscription = observe(&controller.backend, Observation{ kind: 'workspace', target: owner.get().id, workspace_id: workspace_id }, mut runtime)
	}
	state.workspaces[workspace_id] = WorkspaceThread{ workspace: workspace_owner.clone(), thread: thread_owner.downgrade(), thread_subscriptions: subscriptions, settings_subscription: settings_subscription, workspace_subscription: workspace_subscription, was_active: runtime.single_file_review }
	state.deferred_registration << workspace_owner.clone()
	controller.state.replace(state)
}

pub fn (controller &AgentDiff) run_deferred_registration(mut runtime Runtime) {
	mut state := controller.state.snapshot()
	pending := state.deferred_registration.clone()
	state.deferred_registration.clear()
	controller.state.replace(state)
	for weak in pending {
		if owner := weak.upgrade() { controller.register_workspace(&owner, mut runtime) }
	}
}

pub fn (controller &AgentDiff) settings_changed(mut runtime Runtime) {
	mut state := controller.state.snapshot()
	mut changed := []u64{}
	for id, record in state.workspaces {
		if record.was_active != runtime.single_file_review {
			mut next := record.clone()
			next.was_active = runtime.single_file_review
			state.workspaces[id] = next
			changed << id
		}
	}
	controller.state.replace(state)
	for id in changed { controller.update_reviewing_editors(id, mut runtime) }
}

pub fn (controller &AgentDiff) register_workspace(owner &arc.Arc[Workspace], mut runtime Runtime) {
	for action in [ReviewAction.keep, .reject, .keep_all, .reject_all] {
		controller.register_review_action(owner.get().id, action, mut runtime)
	}
	data := owner.get().state.snapshot()
	for editor_owner in data.editors {
		if singleton := full_editor_buffer(editor_owner.get()) {
			controller.register_editor(owner.get().id, singleton, editor_owner.clone(), mut runtime)
		}
	}
	controller.update_reviewing_editors(owner.get().id, mut runtime)
}

pub fn (controller &AgentDiff) register_review_action(workspace_id u64, action ReviewAction, mut runtime Runtime) {
	effect(&controller.backend, Operation{ kind: .register_action, workspace_id: workspace_id, text: action.str() }, mut runtime)
}

pub fn (controller &AgentDiff) dispatch_review_action(owner &arc.Arc[Workspace], action ReviewAction, mut runtime Runtime) {
	if !controller.review_in_active_editor(owner, action, mut runtime) {
		effect(&controller.backend, Operation{ kind: .propagate }, mut runtime)
	}
}

pub fn (controller &AgentDiff) handle_acp_thread_event(workspace_id u64, thread_owner &arc.Arc[Thread], event ThreadEvent, index int, mut runtime Runtime) {
	snapshot := thread_owner.get().state.snapshot()
	update := match event {
		.new_entry { snapshot.entries_with_diffs.len > 0 && snapshot.entries_with_diffs.last() }
		.entry_updated {
			index >= 0 && index < snapshot.entries_with_diffs.len && snapshot.entries_with_diffs[index]
		}
		.stopped, .error, .connection_lost, .load_error, .refusal { true }
		else { false }
	}
	if update { controller.update_reviewing_editors(workspace_id, mut runtime) }
}

pub fn (controller &AgentDiff) handle_workspace_event(owner &arc.Arc[Workspace], item_added bool, editors &[]arc.Arc[Editor], mut runtime Runtime) {
	if item_added && editors.len > 0 {
		if singleton := full_editor_buffer(editors[0].get()) {
			controller.register_editor(owner.get().id, singleton, editors[0].clone(), mut runtime)
		}
	}
}

pub struct FullBuffer implements Owned, IClone {
pub:
	id   u64
	weak arc.Weak[Buffer]
}

pub fn full_editor_buffer(editor_value &Editor) ?FullBuffer {
	snapshot := editor_value.state.snapshot()
	if snapshot.full && snapshot.buffers.len == 1 {
		return FullBuffer{ id: snapshot.buffers[0].get().id, weak: snapshot.buffers[0].downgrade() }
	}
	return none
}

pub fn (controller &AgentDiff) register_editor(workspace_id u64, singleton FullBuffer, editor_owner arc.Arc[Editor], mut runtime Runtime) {
	mut state := controller.state.snapshot()
	if workspace_id !in state.workspaces { return }
	mut record := state.workspaces[workspace_id].clone()
	mut group := if singleton.id in record.editors {
		record.editors[singleton.id].clone()
	} else {
		EditorGroup{ buffer: singleton.weak.clone() }
	}
	id := editor_owner.get().id
	if id !in group.editors {
		subscriptions := observe(&controller.backend, Observation{ kind: 'editor_release', target: id, workspace_id: workspace_id, buffer_id: singleton.id }, mut runtime)
		if subscriptions.len > 0 {
			group.editors[id] = EditorLink{ editor: editor_owner.downgrade(), subscription: subscriptions[0].clone() }
		}
	}
	record.editors[singleton.id] = group
	state.workspaces[workspace_id] = record
	controller.state.replace(state)
	controller.update_reviewing_editors(workspace_id, mut runtime)
}

pub fn (controller &AgentDiff) editor_released(workspace_id u64, buffer_id u64, editor_id u64) {
	mut state := controller.state.snapshot()
	if workspace_id !in state.workspaces { return }
	mut record := state.workspaces[workspace_id].clone()
	if buffer_id !in record.editors { return }
	mut group := record.editors[buffer_id].clone()
	group.editors.delete(editor_id)
	if group.editors.len == 0 {
		record.editors.delete(buffer_id)
	} else {
		record.editors[buffer_id] = group
	}
	state.workspaces[workspace_id] = record
	controller.state.replace(state)
}

fn remove_review_renderer(owner &arc.Arc[Editor], host &arc.Arc[Backend], mut runtime Runtime) {
	mut data := owner.get().state.snapshot()
	data.diff_renderer.clear()
	data.addons = data.addons.filter(it != 'editor_agent_diff')
	owner.get().state.replace(data)
	effect(host, Operation{ kind: .clear_renderer, target: owner.get().id }, mut runtime)
	effect(host, Operation{ kind: .unregister_addon, target: owner.get().id, text: 'editor_agent_diff' }, mut runtime)
}

pub fn (controller &AgentDiff) update_reviewing_editors(workspace_id u64, mut runtime Runtime) {
	mut state := controller.state.snapshot()
	if !runtime.single_file_review {
		for _, record in state.reviewing {
			if owner := record.editor.upgrade() {
				remove_review_renderer(&owner, &controller.backend, mut runtime)
			}
		}
		state.reviewing.clear()
		controller.state.replace(state)
		return
	}
	if workspace_id !in state.workspaces { return }
	record := state.workspaces[workspace_id].clone()
	thread_owner := record.thread.upgrade() or { return }
	thread_snapshot := thread_owner.get().state.snapshot()
	mut unaffected := state.reviewing.clone()
	for changed in thread_snapshot.changed {
		buffer_state := changed.buffer.get().state.snapshot()
		if buffer_state.path.len == 0 { continue }
		buffer_id := changed.buffer.get().id
		if buffer_id !in record.editors { continue }
		group := record.editors[buffer_id].clone()
		for editor_id, link in group.editors {
			owner := link.editor.upgrade() or { continue }
			effect(&controller.backend, Operation{ kind: .add_diff, target: editor_id, buffer_id: buffer_id, thread_id: thread_owner.get().id, payload: changed.diff.get().id.str() }, mut runtime)
			previous_present := editor_id in state.reviewing
			previous_state := if previous_present {
				state.reviewing[editor_id].state
			} else {
				EditorState.idle
			}
			state.reviewing[editor_id] = ReviewRecord{ editor: link.editor.clone(), state: .reviewing }
			if !previous_present {
				mut editor_state := owner.get().state.snapshot()
				editor_state.diff_renderer = [agent_diff_renderer(&thread_owner, record.workspace.clone(), &controller.backend)]
				editor_state.all_hunks_expanded = true
				editor_state.addons << 'editor_agent_diff'
				owner.get().state.replace(editor_state)
				effect(&controller.backend, Operation{ kind: .set_renderer, target: editor_id, thread_id: thread_owner.get().id, workspace_id: workspace_id }, mut runtime)
				effect(&controller.backend, Operation{ kind: .expand_all, target: editor_id }, mut runtime)
				effect(&controller.backend, Operation{ kind: .register_addon, target: editor_id, text: 'editor_agent_diff' }, mut runtime)
			} else {
				unaffected.delete(editor_id)
			}
			if !previous_present || previous_state != .reviewing {
				// Jump to first hunk when we enter review mode
				snapshot := owner.get().state.snapshot()
				if snapshot.hunks.len > 0 {
					select(&owner, snapshot.hunks[0].multi_range.start, true, &controller.backend, mut runtime)
				}
			}
		}
	}
	// Remove editors from this workspace that are no longer under review
	for editor_id, prior in unaffected {
		// Note: We could avoid this check by storing `reviewing_editors` by Workspace,
		// but that would add another lookup in `AgentDiff::editor_state`
		// which gets called much more frequently.
		if owner := prior.editor.upgrade() {
			snapshot := owner.get().state.snapshot()
			if workspace_owner := upgrade_workspace(&snapshot.workspace) {
				if workspace_owner.get().id == workspace_id {
					remove_review_renderer(&owner, &controller.backend, mut runtime)
					state.reviewing.delete(editor_id)
				}
			}
		}
	}
	controller.state.replace(state)
	notify(&controller.backend, mut runtime)
}

pub fn (controller &AgentDiff) editor_state(editor_id u64) EditorState {
	state := controller.state.snapshot()
	if editor_id in state.reviewing { return state.reviewing[editor_id].state }
	return .idle
}

pub fn (controller &AgentDiff) deploy_pane_from_editor(editor_owner &arc.Arc[Editor], mut runtime Runtime) {
	data := editor_owner.get().state.snapshot()
	owner := upgrade_workspace(&data.workspace) or { return }
	state := controller.state.snapshot()
	id := owner.get().id
	if id !in state.workspaces { return }
	record := state.workspaces[id].clone()
	thread_owner := record.thread.upgrade() or { return }
	_ = deploy(thread_owner, &record.workspace, &controller.backend, mut runtime) or {
		runtime.errors << err.msg()
		return
	}
}

pub fn review_keep_all(owner &arc.Arc[Editor], thread_owner &arc.Arc[Thread], host &arc.Arc[Backend], mut runtime Runtime) PostReviewState {
	snapshot := owner.get().state.snapshot()
	keep_edits_in_ranges(owner, &snapshot, thread_owner, all_ranges(), host, mut runtime)
	return .all_reviewed
}

pub fn review_reject_all(owner &arc.Arc[Editor], thread_owner &arc.Arc[Thread], workspace_owner &arc.Weak[Workspace], host &arc.Arc[Backend], mut runtime Runtime) PostReviewState {
	snapshot := owner.get().state.snapshot()
	reject_edits_in_ranges(owner, &snapshot, thread_owner, all_ranges(), workspace_owner, host, mut runtime)
	return .all_reviewed
}

pub fn review_keep(owner &arc.Arc[Editor], thread_owner &arc.Arc[Thread], host &arc.Arc[Backend], mut runtime Runtime) PostReviewState {
	snapshot := owner.get().state.snapshot()
	keep_edits_in_selection(owner, &snapshot, thread_owner, host, mut runtime)
	return post_review_state(&snapshot)
}

pub fn review_reject(owner &arc.Arc[Editor], thread_owner &arc.Arc[Thread], workspace_owner &arc.Weak[Workspace], host &arc.Arc[Backend], mut runtime Runtime) PostReviewState {
	snapshot := owner.get().state.snapshot()
	reject_edits_in_selection(owner, &snapshot, thread_owner, workspace_owner, host, mut runtime)
	return post_review_state(&snapshot)
}

pub fn post_review_state(snapshot &EditorData) PostReviewState {
	return if snapshot.hunks.len > 1 { .pending } else { .all_reviewed }
}

pub fn (controller &AgentDiff) review_in_active_editor(workspace_owner &arc.Arc[Workspace], action ReviewAction, mut runtime Runtime) bool {
	workspace_state := workspace_owner.get().state.snapshot()
	if workspace_state.active_editor.len == 0 { return false }
	owner := workspace_state.active_editor[0].clone()
	if controller.editor_state(owner.get().id) != .reviewing { return false }
	state := controller.state.snapshot()
	workspace_id := workspace_owner.get().id
	if workspace_id !in state.workspaces { return false }
	record := state.workspaces[workspace_id].clone()
	thread_owner := record.thread.upgrade() or { return false }
	result := match action {
		.keep { review_keep(&owner, &thread_owner, &controller.backend, mut runtime) }
		.reject {
			review_reject(&owner, &thread_owner, &record.workspace, &controller.backend, mut runtime)
		}
		.keep_all { review_keep_all(&owner, &thread_owner, &controller.backend, mut runtime) }
		.reject_all {
			review_reject_all(&owner, &thread_owner, &record.workspace, &controller.backend, mut runtime)
		}
	}
	if result == .all_reviewed {
		snapshot := owner.get().state.snapshot()
		if snapshot.buffers.len == 1 {
			current := snapshot.buffers[0].get().id
			changed := thread_owner.get().state.snapshot()
			mut index := 0
			for index < changed.changed.len && changed.changed[index].buffer.get().id != current {
				index++
			}
			index++
			if index < changed.changed.len && changed.changed[index].buffer.get().id != current {
				next := changed.changed[index].buffer.get().state.snapshot()
				if next.project_path.len > 0 {
					path := &next.project_path[0]
					effect(&controller.backend, Operation{ kind: .open_path, workspace_id: workspace_id, text: path.path.clone(), project_path: [path.clone()], focus: true }, mut runtime)
				}
			}
		}
	}
	return true
}
