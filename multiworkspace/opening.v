// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

pub fn (value &MultiWorkspace) open_project(paths []Path, open_mode OpenMode) !Task {
	mut incoming := PathBatch{ values: paths }
	defer { incoming.drop() }
	enabled := value.multi_workspace_enabled()!
	mut workspace := value.workspace()
	defer { workspace.drop() }
	mut snapshot := value.host().workspace_snapshot(&workspace)!
	defer { snapshot.drop() }
	if enabled {
		mut task := task_for(value, .open_enabled)
		defer { task.drop() }
		task.paths = incoming.values.clone()
		if snapshot.visible_worktree_count == 0 { task.original = [workspace.clone()] }
		return task.clone()
	}
	mut task := task_for(value, .open_disabled)
	defer { task.drop() }
	task.paths = incoming.values.clone()
	task.original = [workspace.clone()]
	task.open_mode = open_mode
	task.reuse = open_mode != .new_window && snapshot.is_local && value.host().flag(Call{ kind: .visibility_for_paths, objects: [snapshot.project.clone()], paths: incoming.values.clone(), flag: true })!
	return task.clone()
}

fn (mut task Task) poll_open_enabled() !bool {
	if task.phase == 0 {
		if task.original.len > 0 {
			task.add_query(task.host.get().one_native(Call{ kind: .prepare_workspace_close, objects: task.original.clone(), window_id: task.window_id, close_intent: .replace_window })!)
			task.phase = 1
		} else {
			task.phase = 2
		}
	}
	if task.phase == 1 {
		mut consent := task.query(0)!
		defer { consent.drop() }
		if consent.status == .pending { return false }
		require_query(&consent)!
		if !consent.flag {
			task.result_workspace = task.original.clone()
			return true
		}
		task.phase = 2
	}
	if task.phase == 2 {
		mut owner := task.session_owner()!
		defer { owner.drop() }
		task.children = [owner.find_or_create_local_workspace(FindRequest{ paths: task.host.get().make_path_list(&task.paths)!, open_mode: .activate })!]
		task.phase = 3
	}
	if !task.children[0].poll()! { return false }
	mut created := task.children[0].workspace_result()!
	defer { created.drop() }
	if created.values.len != 1 { return error('workspace creation returned no unique workspace') }
	if task.original.len > 0 && !same_workspace(&task.original[0], &created.values[0]) {
		mut owner := task.session_owner()!
		defer { owner.drop() }
		if owner.is_workspace_retained(&task.original[0]) {
			owner.detach_workspace(&task.original[0])!
		}
	}
	task.result_workspace = created.values.clone()
	return true
}

fn (mut task Task) poll_open_disabled() !bool {
	if task.phase == 0 {
		if task.reuse {
			task.add_query(task.host.get().one_native(Call{ kind: .open_paths, objects: task.original.clone(), paths: task.paths.clone(), flag: true, window_id: task.window_id })!)
			task.phase = 1
		} else {
			task.add_query(task.host.get().one_native(Call{ kind: .prepare_workspace_close, objects: task.original.clone(), window_id: task.window_id, close_intent: .replace_window })!)
			task.phase = 2
		}
	}
	if task.phase == 1 {
		mut opened := task.query(0)!
		defer { opened.drop() }
		if opened.status == .pending { return false }
		require_query(&opened)!
		for i in 0 .. opened.errors.len {
			task.host.get().perform(Call{ kind: .show_error, objects: task.original.clone(), text: opened.errors[i].clone() })!
		}
		task.result_workspace = task.original.clone()
		return true
	}
	if task.phase == 2 {
		mut consent := task.query(0)!
		defer { consent.drop() }
		if consent.status == .pending { return false }
		require_query(&consent)!
		if !consent.flag {
			task.result_workspace = task.original.clone()
			return true
		}
		mut snapshot := task.host.get().workspace_snapshot(&task.original[0])!
		defer { snapshot.drop() }
		valid := task.host.get().flag(Call{ kind: .window_is_multi_workspace, window_id: task.window_id })!
		task.add_query(task.host.get().one_native(Call{ kind: .new_local_workspace, objects: [snapshot.app_state.clone()], paths: task.paths.clone(), flag: valid, window_id: task.window_id, open_mode: task.open_mode })!)
		task.phase = 3
	}
	mut created := task.query(1)!
	defer { created.drop() }
	if created.status == .pending { return false }
	require_query(&created)!
	task.result_workspace = [one_result(&created)!]
	return true
}
