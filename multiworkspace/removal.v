// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

pub fn (value &MultiWorkspace) remove_project_group(key &ProjectGroupKey) !Task {
	mut active := value.workspace()
	defer { active.drop() }
	mut active_key := value.project_group_key_for_workspace(&active)!
	defer { active_key.drop() }
	if active_key.equal(key) && !value.is_workspace_retained(&active) {
		index := value.hold(active.clone())!
		value.pin(index, key.clone())!
	}
	mut workspaces := value.workspaces_for_project_group(key)!
	defer { workspaces.drop() }
	if workspaces.values.len == 0 {
		mut state := value.snapshot()
		defer { state.drop() }
		if i := key_index(&state.project_groups, key) {
			state.project_groups.delete(i)
			value.session().state.replace(state.clone())
			value.emit(.project_groups_changed, []Native{}, []WeakNative{}, 0)!
			value.serialize()!
			value.notify()!
			return ready_task(true, []Native{})
		}
		return ready_task(false, []Native{})
	}
	return value.remove(workspaces.values.clone(), .close_project)!
}

pub fn (value &MultiWorkspace) remove(workspaces []Native, intent RemovalIntent) !Task {
	mut incoming := NativeList{ values: workspaces }
	defer { incoming.drop() }
	if incoming.values.len == 0 { return ready_task(false, []Native{}) }
	mut task := task_for(value, .remove)
	defer { task.drop() }
	task.workspaces = incoming.values.clone()
	task.original = [value.workspace()]
	task.original_key = [value.project_group_key_for_workspace(&task.original[0])!]
	task.intent = intent
	mut state := value.snapshot()
	defer { state.drop() }
	index := key_index(&state.project_groups, &task.original_key[0])
	mut neighbors := value.neighbor_group_keys(index)
	defer { neighbors.drop() }
	task.neighbors = neighbors.values.clone()
	if i := index {
		if i + 1 < state.project_groups.len {
			task.adjacent = [state.project_groups[i + 1].key.clone()]
		} else if i > 0 {
			task.adjacent = [state.project_groups[i - 1].key.clone()]
		}
	}
	return task.clone()
}

fn (mut task Task) poll_remove() !bool {
	if task.phase == 0 {
		// Ask every workspace sequentially. A rejected prompt leaves all rows and
		// group state untouched, including when an earlier prompt consented.
		for task.index < task.workspaces.len {
			if task.queries.len <= task.index {
				task.add_query(task.host.get().one_native(Call{ kind: .prepare_workspace_close, objects: [task.workspaces[task.index].clone()], window_id: task.window_id, close_intent: .replace_window })!)
			}
			mut consent := task.query(task.index)!
			defer { consent.drop() }
			if consent.status == .pending { return false }
			require_query(&consent)!
			if !consent.flag {
				task.result_flag = false
				return true
			}
			task.index++
		}
		task.edit_removal()!
		task.phase = 1
		if task.reopen.len > 0 {
			mut owner := task.session_owner()!
			defer { owner.drop() }
			task.children = [owner.find_or_create_local_workspace(FindRequest{ paths: task.reopen[0].paths.clone(), provisional: task.reopen.clone(), open_mode: .activate })!]
		}
	}
	if task.children.len > 0 && !task.children[0].poll()! { return false }
	return true
}

fn (mut task Task) edit_removal() ! {
	mut owner := task.session_owner()!
	defer { owner.drop() }
	mut displayed := owner.workspace()
	defer { displayed.drop() }
	if task.intent == .close_project {
		mut deleted := KeyList{}
		defer { deleted.drop() }
		for i in 0 .. task.workspaces.len {
			deleted.values << owner.project_group_key_for_workspace(&task.workspaces[i])!
		}
		mut state := owner.snapshot()
		defer { state.drop() }
		mut retained := KeyList{}
		defer { retained.drop() }
		for i in 0 .. state.held.len {
			if state.held[i].pinned && !contains_workspace(&task.workspaces, &state.held[i].workspace) {
				retained.values << owner.project_group_key_for_workspace(&state.held[i].workspace)!
			}
		}
		mut kept := State{}
		defer { kept.drop() }
		for i in 0 .. state.project_groups.len {
			if !keys_contain(&deleted.values, &state.project_groups[i].key) || keys_contain(&retained.values, &state.project_groups[i].key) {
				kept.project_groups << state.project_groups[i].clone()
			}
		}
		state.project_groups = kept.project_groups.clone()
		owner.session().state.replace(state.clone())
		owner.emit(.project_groups_changed, []Native{}, []WeakNative{}, 0)!
	}
	mut removed := false
	for i in 0 .. task.workspaces.len {
		if same_workspace(&task.workspaces[i], &displayed) { continue }
		if _ := owner.held_index(&task.workspaces[i]) {
			owner.detach_workspace(&task.workspaces[i])!
			removed = true
		}
	}
	if contains_workspace(&task.workspaces, &displayed) {
		mut replacement := NativeList{}
		defer { replacement.drop() }
		mut state := owner.snapshot()
		defer { state.drop() }
		for i in 0 .. state.held.len {
			if !state.held[i].pinned || same_workspace(&state.held[i].workspace, &displayed) {
				continue
			}
			mut key := owner.project_group_key_for_workspace(&state.held[i].workspace)!
			defer { key.drop() }
			if key.equal(&task.original_key[0]) {
				replacement.values = [state.held[i].workspace.clone()]
				break
			}
		}
		if task.intent == .keep_project && replacement.values.len == 0 && task.original_key[0].host.len == 0 && task.original_key[0].paths.paths.len > 0 {
			task.reopen = task.original_key.clone()
		}
		if replacement.values.len == 0 {
			mut doomed := NativeList{ values: [displayed.clone()] }
			defer { doomed.drop() }
			for i in 0 .. task.neighbors.len {
				mut member := owner.live_member_for_group(&task.neighbors[i], &doomed.values)!
				defer { member.drop() }
				if member.values.len > 0 {
					replacement.values = member.values.clone()
					break
				}
			}
		}
		if replacement.values.len == 0 {
			if task.reopen.len == 0 && task.adjacent.len > 0 && task.adjacent[0].host.len == 0 && task.adjacent[0].paths.paths.len > 0 {
				task.reopen = task.adjacent.clone()
			}
			mut snapshot := owner.host().workspace_snapshot(&displayed)!
			defer { snapshot.drop() }
			mut project := owner.host().one_native(Call{ kind: .new_local_project, objects: [snapshot.app_state.clone()] })!
			defer { project.drop() }
			replacement.values = [owner.host().one_native(Call{
				kind:      .new_workspace
				objects:   [
					project.clone(),
					snapshot.app_state.clone(),
				]
				window_id: task.window_id
			})!]
		}
		owner.activate(replacement.values[0].clone(), []WeakNative{})!
		owner.detach_workspace(&displayed)!
		removed = true
	} else {
		mut current := owner.workspace()
		defer { current.drop() }
		if !same_workspace(&current, &task.original[0]) && !contains_workspace(&task.workspaces, &task.original[0]) {
			owner.activate(task.original[0].clone(), []WeakNative{})!
		}
	}
	if removed {
		owner.serialize()!
		owner.notify()!
	}
	task.result_flag = removed
}

pub fn (value &MultiWorkspace) open_project_group_in_new_window(key &ProjectGroupKey) !Task {
	mut paths := PathBatch{ values: key.paths.ordered_paths() }
	defer { paths.drop() }
	if paths.values.len == 0 { return ready_task(false, []Native{}) }
	mut active := value.workspace()
	defer { active.drop() }
	mut snapshot := value.host().workspace_snapshot(&active)!
	defer { snapshot.drop() }
	mut task := task_for(value, .open_group)
	defer { task.drop() }
	task.paths = paths.values.clone()
	task.app_state = [snapshot.app_state.clone()]
	mut members := value.workspaces_for_project_group(key)!
	defer { members.drop() }
	for i in 0 .. members.values.len {
		task.add_query(value.host().one_native(Call{ kind: .flush_workspace_serialization, objects: [members.values[i].clone()], window_id: value.session().window_id })!)
	}
	task.join_count = task.queries.len
	// Spawn removal now, before awaiting the already-started serialization tasks.
	task.add_query(value.host().start(value.remove_project_group(key)!)!)
	return task.clone()
}

fn (mut task Task) poll_open_group() !bool {
	if task.phase == 0 {
		if !task.join_queries(task.join_count, true)! { return false }
		mut removed := task.query(task.join_count)!
		defer { removed.drop() }
		if removed.status == .pending { return false }
		require_query(&removed)!
		if !removed.flag { return true }
		task.add_query(task.host.get().one_native(Call{ kind: .new_local_workspace, objects: task.app_state.clone(), paths: task.paths.clone(), open_mode: .new_window })!)
		task.index = task.queries.len - 1
		task.phase = 1
	}
	mut opened := task.query(task.index)!
	defer { opened.drop() }
	if opened.status == .pending { return false }
	require_query(&opened)!
	return true
}
