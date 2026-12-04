// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

pub fn (value &MultiWorkspace) workspace_for_paths(paths &PathList, remote &[]RemoteOptions) !NativeList {
	mut members := value.workspaces()
	defer { members.drop() }
	for i in 0 .. members.values.len {
		mut snapshot := value.host().workspace_snapshot(&members.values[i])!
		defer { snapshot.drop() }
		if remote_equal(&snapshot.remote, remote) && snapshot.root_paths.equal(paths) {
			return NativeList{ values: [members.values[i].clone()] }
		}
	}
	return NativeList{}
}

fn (value &MultiWorkspace) local_workspace_for_paths(paths &PathList) !NativeList {
	mut members := value.workspaces()
	defer { members.drop() }
	for i in 0 .. members.values.len {
		mut snapshot := value.host().workspace_snapshot(&members.values[i])!
		defer { snapshot.drop() }
		if snapshot.is_local && snapshot.root_paths.equal(paths) {
			return NativeList{ values: [members.values[i].clone()] }
		}
	}
	return NativeList{}
}

pub fn (value &MultiWorkspace) find_or_create_workspace(request FindRequest) !Task {
	mut incoming := request
	defer { incoming.drop() }
	mut existing := value.workspace_for_paths(&incoming.paths, &incoming.host)!
	defer { existing.drop() }
	if existing.values.len > 0 {
		value.activate(existing.values[0].clone(), incoming.source_workspace.clone())!
		return ready_task(false, &existing.values)
	}
	if incoming.host.len == 0 { return value.find_or_create_local_workspace(incoming.clone())! }
	mut active := value.workspace()
	defer { active.drop() }
	mut snapshot := value.host().workspace_snapshot(&active)!
	defer { snapshot.drop() }
	mut task := task_for(value, .find_remote)
	defer { task.drop() }
	task.request = incoming.clone()
	task.paths = incoming.paths.paths.clone()
	task.app_state = [snapshot.app_state.clone()]
	task.window_valid = value.host().flag(Call{ kind: .window_is_multi_workspace, window_id: value.session().window_id })!
	// The supplied FnOnce connection callback is invoked before spawning/awaiting.
	task.add_query(value.host().one_native(Call{ kind: .connect_remote, objects: incoming.connect_remote.clone(), remote: incoming.host.clone(), window_id: value.session().window_id })!)
	task.request.connect_remote.clear()
	task.request.init.clear()
	task.phase = 1
	return task.clone()
}

pub fn (value &MultiWorkspace) find_or_create_local_workspace(request FindRequest) !Task {
	mut incoming := request
	defer { incoming.drop() }
	mut existing := value.local_workspace_for_paths(&incoming.paths)!
	defer { existing.drop() }
	if existing.values.len > 0 {
		value.activate(existing.values[0].clone(), incoming.source_workspace.clone())!
		return ready_task(false, &existing.values)
	}
	mut active := value.workspace()
	defer { active.drop() }
	mut snapshot := value.host().workspace_snapshot(&active)!
	defer { snapshot.drop() }
	mut task := task_for(value, .find_local)
	defer { task.drop() }
	task.request = incoming.clone()
	task.request.host.clear()
	task.request.connect_remote.clear()
	task.paths = incoming.paths.paths.clone()
	task.app_state = [snapshot.app_state.clone()]
	task.window_valid = value.host().flag(Call{ kind: .window_is_multi_workspace, window_id: value.session().window_id })!
	task.fs = [value.host().one_native(Call{ kind: .global_fs })!]
	return task.clone()
}

fn (mut task Task) poll_find_local() !bool {
	if task.phase == 0 {
		if task.request.provisional.len > 0 {
			for i in 0 .. task.paths.len {
				task.add_query(task.host.get().one_native(Call{ kind: .metadata, objects: task.fs.clone(), paths: [task.paths[i].clone()] })!)
			}
			task.join_count = task.queries.len
			task.phase = 1
		} else {
			task.effective = task.host.get().make_path_list(&task.paths)!
			task.phase = 2
		}
	}
	if task.phase == 1 {
		if !task.join_queries(task.join_count, false)! { return false }
		mut all_missing := task.paths.len > 0
		for i in 0 .. task.join_count {
			reply := &task.queries[i].reply[0]
			if reply.status != .ready || reply.present { all_missing = false }
		}
		if all_missing {
			task.effective = task.request.provisional[0].paths.clone()
		} else {
			task.effective = task.host.get().make_path_list(&task.paths)!
		}
		task.phase = 2
	}
	if task.phase == 2 {
		if task.window_valid && task.host.get().flag(Call{ kind: .window_available, window_id: task.window_id })! && task.owner.len > 0 {
			if acquired := task.owner[0].upgrade() {
				mut owner := acquired
				defer { owner.drop() }
				mut existing := owner.local_workspace_for_paths(&task.effective)!
				defer { existing.drop() }
				if existing.values.len > 0 {
					owner.activate(existing.values[0].clone(), task.request.source_workspace.clone())!
					task.result_workspace = existing.values.clone()
					return true
				}
			}
		}
		mut objects := NativeList{ values: task.app_state.clone() }
		defer { objects.drop() }
		objects.values << task.request.init.clone()
		task.add_query(task.host.get().one_native(Call{ kind: .new_local_workspace, objects: objects.values.clone(), paths: task.effective.paths.clone(), window_id: task.window_id, flag: task.window_valid, open_mode: task.request.open_mode })!)
		task.index = task.queries.len - 1
		task.phase = 3
	}
	mut reply := task.query(task.index)!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	require_query(&reply)!
	task.result_workspace = [one_result(&reply)!]
	return true
}

fn (mut task Task) poll_find_remote() !bool {
	if task.phase == 1 {
		mut connected := task.query(0)!
		defer { connected.drop() }
		if connected.status == .pending { return false }
		require_query(&connected)!
		if !connected.present { return error('Remote connection was cancelled') }
		mut objects := NativeList{ values: [one_result(&connected)!] }
		defer { objects.drop() }
		objects.values << task.app_state.clone()
		task.project = [task.host.get().one_native(Call{ kind: .new_remote_project, objects: objects.values.clone(), flag: true })!]
		if task.request.provisional.len > 0 {
			for i in 0 .. task.paths.len {
				task.add_query(task.host.get().one_native(Call{ kind: .resolve_abs_path, objects: task.project.clone(), text: task.paths[i].display.clone() })!)
			}
			task.join_count = task.paths.len
			task.phase = 2
		} else {
			task.effective = task.request.paths.clone()
			task.phase = 3
		}
	}
	if task.phase == 2 {
		// Join all resolution tasks before applying the fallback, including empty inputs.
		mut ready := true
		for i in 0 .. task.join_count {
			mut reply := task.query(i + 1)!
			defer { reply.drop() }
			if reply.status == .pending { ready = false }
		}
		if !ready { return false }
		mut all_missing := task.paths.len > 0
		for i in 0 .. task.join_count {
			reply := &task.queries[i + 1].reply[0]
			require_query(reply)!
			if reply.present { all_missing = false }
		}
		if all_missing {
			task.effective = task.request.provisional[0].paths.clone()
		} else {
			task.effective = task.request.paths.clone()
		}
		task.phase = 3
	}
	if task.phase == 3 {
		if !task.window_valid { return error('Window is not a MultiWorkspace') }
		mut objects := NativeList{ values: task.project.clone() }
		defer { objects.drop() }
		objects.values << task.app_state.clone()
		task.add_query(task.host.get().one_native(Call{ kind: .open_remote_project, objects: objects.values.clone(), paths: task.effective.paths.clone(), remote: task.request.host.clone(), groups: task.request.provisional.clone(), weak_workspaces: task.request.source_workspace.clone(), window_id: task.window_id })!)
		task.index = task.queries.len - 1
		task.phase = 4
	}
	mut opened := task.query(task.index)!
	defer { opened.drop() }
	if opened.status == .pending { return false }
	require_query(&opened)!
	mut workspace := one_result(&opened)!
	defer { workspace.drop() }
	mut owner := task.session_owner()!
	defer { owner.drop() }
	owner.add(workspace.clone())!
	task.result_workspace = [workspace.clone()]
	return true
}
