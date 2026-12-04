// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

pub fn (value &MultiWorkspace) add(workspace Native) ! {
	mut incoming := workspace
	defer { incoming.drop() }
	if value.is_workspace_retained(&incoming) { return }
	mut key := value.project_group_key_for_workspace(&incoming)!
	defer { key.drop() }
	index := value.hold(incoming.clone())!
	value.pin(index, key.clone())!
	mut state := value.snapshot()
	defer { state.drop() }
	mut count := 0
	for i in 0 .. state.held.len { if state.held[i].pinned { count++ } }
	value.host().perform(Call{ kind: .telemetry, text: 'Workspace Added', count: count })!
	value.notify()!
}

pub fn (value &MultiWorkspace) activate(workspace Native, source_workspace []WeakNative) ! {
	mut incoming := workspace
	defer { incoming.drop() }
	mut source := Call{ weak_workspaces: source_workspace }
	defer { source.drop() }
	mut old := value.workspace()
	defer { old.drop() }
	if same_workspace(&old, &incoming) {
		value.focus_active_workspace()!
		return
	}
	old_pinned := value.active_workspace_is_retained()
	enabled := value.multi_workspace_enabled()!
	if enabled && !old_pinned {
		index := value.hold(old.clone())!
		value.pin(index, value.project_group_key_for_workspace(&old)!)!
	}
	index := value.hold(incoming.clone())!
	if enabled { value.pin(index, value.project_group_key_for_workspace(&incoming)!)! }
	// Publish chrome ownership before refreshing either member's window state.
	value.session().active_workspace_id.replace(incoming.resource().id)
	mut state := value.snapshot()
	defer { state.drop() }
	mut maximum := ?u64(none)
	for i in 0 .. state.held.len {
		if stamp := state.held[i].activated_at {
			if best := maximum {
				if stamp > best { maximum = stamp }
			} else {
				maximum = stamp
			}
		}
	}
	state.held[index].activated_at = if stamp := maximum { stamp + 1 } else { u64(0) }
	value.session().state.replace(state.clone())
	if !enabled && !old_pinned { value.detach_workspace(&old)! }
	value.host().perform(Call{ kind: .refresh_window_state, objects: [incoming.clone()], window_id: value.session().window_id })!
	value.emit(.active_workspace_changed, []Native{}, source.weak_workspaces.clone(), 0)!
	value.serialize()!
	value.focus_active_workspace()!
	value.notify()!
}

pub fn (value &MultiWorkspace) retain_active_workspace() ! {
	if value.active_workspace_is_retained() { return }
	mut active := value.workspace()
	defer { active.drop() }
	value.pin(value.displayed_index(), value.project_group_key_for_workspace(&active)!)!
	value.serialize()!
	value.notify()!
}

pub fn (value &MultiWorkspace) collapse_to_single_workspace() ! {
	if value.sidebar_open() { value.close_sidebar()! }
	mut active := value.workspace()
	defer { active.drop() }
	mut members := value.workspaces()
	defer { members.drop() }
	for i in 0 .. members.values.len {
		if !same_workspace(&members.values[i], &active) {
			value.detach_workspace(&members.values[i])!
		}
	}
	mut state := value.snapshot()
	defer { state.drop() }
	for i in 0 .. state.held.len { state.held[i].pinned = false }
	state.project_groups.clear()
	value.session().state.replace(state.clone())
	value.notify()!
}

pub fn (value &MultiWorkspace) detach_workspace(workspace &Native) ! {
	mut state := value.snapshot()
	defer { state.drop() }
	if index := state.held_index(workspace) {
		assert index != state.displayed_index(), 'cannot detach the displayed workspace'
		state.held.delete(index)
		value.session().state.replace(state.clone())
	}
	value.emit(.workspace_removed, []Native{}, []WeakNative{}, workspace.resource().id)!
	value.host().perform(Call{ kind: .clear_workspace_binding, objects: [workspace.clone()] })!
	value.host().perform(Call{ kind: .clear_workspace_serialize_tasks, objects: [workspace.clone()] })!
	mut snapshot := value.host().workspace_snapshot(workspace)!
	defer { snapshot.drop() }
	if id := snapshot.database_id {
		mut current := value.snapshot()
		defer { current.drop() }
		mut retained := NativeList{}
		defer { retained.drop() }
		for i in 0 .. current.pending_removal_tasks.len {
			if !value.host().is_ready(value.host().resource.resource(), &current.pending_removal_tasks[i])! {
				retained.values << current.pending_removal_tasks[i].clone()
			}
		}
		retained.values << value.host().one_native(Call{ kind: .database_clear_binding, database_id: id })!
		current.pending_removal_tasks = retained.values.clone()
		value.session().state.replace(current.clone())
	}
}

pub fn (value &MultiWorkspace) panel(type_key &string) !NativeList {
	return value.forward_list(.panel, type_key)!
}

pub fn (value &MultiWorkspace) active_modal(type_key &string) !NativeList {
	return value.forward_list(.active_modal, type_key)!
}

pub fn (value &MultiWorkspace) focus_panel(type_key &string) !NativeList {
	return value.forward_list(.focus_panel, type_key)!
}

pub fn (value &MultiWorkspace) active_item_as(type_key &string) !NativeList {
	return value.forward_list(.active_item, type_key)!
}

pub fn (value &MultiWorkspace) items_of_type(type_key &string) !NativeList {
	return value.forward_list(.items_of_type, type_key)!
}

fn (value &MultiWorkspace) forward_list(kind CallKind, type_key &string) !NativeList {
	mut workspace := value.workspace()
	defer { workspace.drop() }
	return value.host().native_list(Call{ kind: kind, objects: [workspace.clone()], type_key: type_key.clone(), window_id: value.session().window_id })!
}

pub fn (value &MultiWorkspace) add_panel(panel Native) ! {
	mut incoming := panel
	defer { incoming.drop() }
	mut workspace := value.workspace()
	defer { workspace.drop() }
	value.host().perform(Call{ kind: .add_panel, objects: [workspace.clone(), incoming.clone()], window_id: value.session().window_id })!
}

pub fn (value &MultiWorkspace) toggle_modal(type_key &string, builder Native) ! {
	mut incoming := builder
	defer { incoming.drop() }
	mut workspace := value.workspace()
	defer { workspace.drop() }
	value.host().perform(Call{ kind: .toggle_modal, objects: [workspace.clone(), incoming.clone()], type_key: type_key.clone(), window_id: value.session().window_id })!
}

pub fn (value &MultiWorkspace) toggle_dock(side DockPosition) ! {
	mut workspace := value.workspace()
	defer { workspace.drop() }
	value.host().perform(Call{ kind: .toggle_dock, objects: [workspace.clone()], dock: side, window_id: value.session().window_id })!
}

pub fn (value &MultiWorkspace) database_id() !DatabaseIdResult {
	mut workspace := value.workspace()
	defer { workspace.drop() }
	mut snapshot := value.host().workspace_snapshot(&workspace)!
	defer { snapshot.drop() }
	return DatabaseIdResult{ value: snapshot.database_id }
}
