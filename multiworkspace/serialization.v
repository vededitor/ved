// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

pub fn (value &MultiWorkspace) serialize() ! {
	mut task := task_for(value, .serialize)
	defer { task.drop() }
	mut running := value.host().start(task.clone())!
	defer { running.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	state.serialize_task = [running.clone()]
	value.session().state.replace(state.clone())
}

pub fn (value &MultiWorkspace) serialize_now() !Task {
	mut workspace := value.workspace()
	defer { workspace.drop() }
	mut snapshot := value.host().workspace_snapshot(&workspace)!
	defer { snapshot.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	mut serialized := SerializedState{ active_workspace_id: snapshot.database_id, sidebar_open: state.sidebar_open }
	defer { serialized.drop() }
	for i in 0 .. state.project_groups.len {
		serialized.project_groups << SerializedProjectGroupState{ key: state.project_groups[i].key.clone(), expanded: state.project_groups[i].expanded }
	}
	if state.sidebar.len > 0 { serialized.sidebar_state = state.sidebar[0].serialized_state()! }
	mut kvp := value.host().one_native(Call{ kind: .global_kvp })!
	defer { kvp.drop() }
	mut task := task_for(value, .write_state)
	defer { task.drop() }
	task.objects = [kvp.clone()]
	task.serialization = [serialized.clone()]
	return task.clone()
}

pub fn (value &MultiWorkspace) flush_serialization() !Task {
	mut state := value.snapshot()
	defer { state.drop() }
	state.serialize_task.clear()
	value.session().state.replace(state.clone())
	return value.serialize_now()!
}

pub fn (value &MultiWorkspace) take_pending_removal_tasks() !NativeList {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := NativeList{}
	defer { result.drop() }
	for i in 0 .. state.pending_removal_tasks.len {
		if !value.host().is_ready(value.host().resource.resource(), &state.pending_removal_tasks[i])! {
			result.values << state.pending_removal_tasks[i].clone()
		}
	}
	state.pending_removal_tasks.clear()
	value.session().state.replace(state.clone())
	return result.clone()
}

pub fn (value &MultiWorkspace) flush_pending_serialization() !TaskList {
	mut members := value.workspaces()
	defer { members.drop() }
	mut result := TaskList{}
	defer { result.drop() }
	for i in 0 .. members.values.len {
		mut query := value.host().one_native(Call{ kind: .flush_workspace_serialization, objects: [members.values[i].clone()], window_id: value.session().window_id })!
		defer { query.drop() }
		result.values << native_task(&value.session().host, &query)
	}
	mut pending := value.take_pending_removal_tasks()!
	defer { pending.drop() }
	for i in 0 .. pending.values.len {
		result.values << native_task(&value.session().host, &pending.values[i])
	}
	result.values << value.flush_serialization()!
	return result.clone()
}

// This is the source's on_release closure. Detach before dropping the handles,
// so outstanding persistence writes survive the root entity's destruction.
pub fn (mut value Session) drop() {
	mut state := value.state.snapshot()
	defer { state.drop() }
	for i in 0 .. state.serialize_task.len {
		value.host.get().detach_task(&state.serialize_task[i], false) or {
			message := err.msg()
			value.host.get().release_error(value.host.get().resource.resource(), &message)
		}
	}
	for i in 0 .. state.pending_removal_tasks.len {
		value.host.get().detach_task(&state.pending_removal_tasks[i], false) or {
			message := err.msg()
			value.host.get().release_error(value.host.get().resource.resource(), &message)
		}
	}
	value.state.drop()
	value.active_workspace_id.drop()
	value.host.drop()
}
