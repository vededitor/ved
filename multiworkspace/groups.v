// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

pub fn (value &MultiWorkspace) held_index(workspace &Native) ?int {
	mut state := value.snapshot()
	defer { state.drop() }
	return state.held_index(workspace)
}

fn (state &State) held_index(workspace &Native) ?int {
	for i in 0 .. state.held.len {
		if same_workspace(&state.held[i].workspace, workspace) { return i }
	}
	return none
}

pub fn (value &MultiWorkspace) is_workspace_retained(workspace &Native) bool {
	mut state := value.snapshot()
	defer { state.drop() }
	for i in 0 .. state.held.len {
		if state.held[i].pinned && same_workspace(&state.held[i].workspace, workspace) {
			return true
		}
	}
	return false
}

pub fn (value &MultiWorkspace) active_workspace_is_retained() bool {
	mut state := value.snapshot()
	defer { state.drop() }
	return state.held[state.displayed_index()].pinned
}

fn (state &State) displayed_index() int {
	assert state.held.len > 0, 'a window always holds at least one workspace'
	mut best := 0
	for i in 1 .. state.held.len {
		if candidate := state.held[i].activated_at {
			if previous := state.held[best].activated_at {
				if candidate >= previous { best = i }
			} else {
				best = i
			}
		} else if state.held[best].activated_at == none {
			best = i
		}
	}
	return best
}

pub fn (value &MultiWorkspace) displayed_index() int {
	mut state := value.snapshot()
	defer { state.drop() }
	return state.displayed_index()
}

pub fn (value &MultiWorkspace) workspace() Native {
	mut state := value.snapshot()
	defer { state.drop() }
	return state.held[state.displayed_index()].workspace.clone()
}

pub fn (value &MultiWorkspace) workspaces() NativeList {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := NativeList{}
	defer { result.drop() }
	for i in 0 .. state.held.len { result.values << state.held[i].workspace.clone() }
	return result.clone()
}

fn (mut state State) ensure_group(key &ProjectGroupKey) {
	if key.paths.paths.len == 0 { return }
	if _ := key_index(&state.project_groups, key) { return }
	state.project_groups.insert(0, ProjectGroupState{ key: key.clone(), expanded: true })
}

pub fn (value &MultiWorkspace) ensure_project_group_state(key ProjectGroupKey) {
	mut incoming := key
	defer { incoming.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	state.ensure_group(&incoming)
	value.session().state.replace(state.clone())
}

pub fn (value &MultiWorkspace) project_group_key_for_workspace(workspace &Native) !ProjectGroupKey {
	mut snapshot := value.host().workspace_snapshot(workspace)!
	defer { snapshot.drop() }
	return snapshot.key.clone()
}

pub fn (value &MultiWorkspace) handle_project_group_key_change(workspace &Native, old_key &ProjectGroupKey, old_paths &WorktreePaths) ! {
	if !value.is_workspace_retained(workspace) { return }
	mut snapshot := value.host().workspace_snapshot(workspace)!
	defer { snapshot.drop() }
	if snapshot.key.paths.paths.len == 0 { return }
	mut state := value.snapshot()
	defer { state.drop() }
	retains := snapshot.is_local && state.sidebar.len > 0 && state.sidebar[0].retains_project_group(old_paths, &snapshot.git_paths)!
	value.rekey_project_group(old_key, &snapshot.key, retains)!
	value.serialize()!
	value.notify()!
}

pub fn (value &MultiWorkspace) rekey_project_group(old_key &ProjectGroupKey, new_key &ProjectGroupKey, sidebar_retains_old_key bool) ! {
	if old_key.equal(new_key) || new_key.paths.paths.len == 0 { return }
	mut state := value.snapshot()
	defer { state.drop() }
	old_index := key_index(&state.project_groups, old_key) or {
		state.ensure_group(new_key)
		value.session().state.replace(state.clone())
		return
	}
	new_exists := key_index(&state.project_groups, new_key) != none
	mut other_needs_old := false
	for i in 0 .. state.held.len {
		if !state.held[i].pinned { continue }
		mut key := value.project_group_key_for_workspace(&state.held[i].workspace)!
		defer { key.drop() }
		if key.equal(old_key) {
			other_needs_old = true
			break
		}
	}
	if sidebar_retains_old_key && !other_needs_old {
		if !new_exists {
			expanded := state.project_groups[old_index].expanded
			state.project_groups.insert(old_index, ProjectGroupState{ key: new_key.clone(), expanded: expanded })
			value.session().state.replace(state.clone())
		}
		return
	}
	if new_exists {
		mut active := value.workspace()
		defer { active.drop() }
		mut active_key := value.project_group_key_for_workspace(&active)!
		defer { active_key.drop() }
		if active_key.equal(new_key) {
			state.project_groups.delete(old_index)
		} else {
			if i := key_index(&state.project_groups, new_key) { state.project_groups.delete(i) }
			if i := key_index(&state.project_groups, old_key) {
				state.project_groups[i].key = new_key.clone()
			}
		}
	} else {
		state.project_groups[old_index].key = new_key.clone()
	}
	if other_needs_old { state.ensure_group(old_key) }
	value.session().state.replace(state.clone())
}

pub fn (value &MultiWorkspace) register_workspace(workspace &Native) ! {
	value.subscribe_to_workspace(workspace)!
	value.set_parent(workspace)!
	mut deferred := Deferred{ kind: .sync_sidebar, owners: [value.clone()], workspaces: [workspace.clone()] }
	defer { deferred.drop() }
	value.host().defer_call(value.host().resource.resource(), &deferred)!
}

pub fn (value &MultiWorkspace) hold(workspace Native) !int {
	mut incoming := workspace
	defer { incoming.drop() }
	if i := value.held_index(&incoming) { return i }
	value.register_workspace(&incoming)!
	mut state := value.snapshot()
	defer { state.drop() }
	index := state.held.len
	state.held << HeldWorkspace{ workspace: incoming.clone() }
	value.session().state.replace(state.clone())
	return index
}

pub fn (value &MultiWorkspace) pin(index int, key ProjectGroupKey) ! {
	mut group := key
	defer { group.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	if index < 0 || index >= state.held.len { return error('held workspace index out of bounds') }
	if state.held[index].pinned { return }
	state.held[index].pinned = true
	state.ensure_group(&group)
	value.session().state.replace(state.clone())
	value.emit(.workspace_added, [state.held[index].workspace.clone()], []WeakNative{}, 0)!
}

pub fn (value &MultiWorkspace) activate_provisional_workspace(workspace Native, key ProjectGroupKey) ! {
	mut incoming := workspace
	defer { incoming.drop() }
	index := value.hold(incoming.clone())!
	value.pin(index, key)!
	value.activate(incoming.clone(), []WeakNative{})!
}

pub fn (value &MultiWorkspace) restore_project_groups(groups []SerializedProjectGroupState) {
	mut incoming := SerializedState{ project_groups: groups }
	defer { incoming.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	mut restored := State{}
	defer { restored.drop() }
	for i in 0 .. incoming.project_groups.len {
		group := &incoming.project_groups[i]
		if group.key.paths.paths.len == 0 || key_index(&restored.project_groups, &group.key) != none {
			continue
		}
		restored.project_groups << ProjectGroupState{ key: group.key.clone(), expanded: group.expanded }
	}
	for i in 0 .. state.project_groups.len {
		if key_index(&restored.project_groups, &state.project_groups[i].key) == none {
			restored.project_groups << state.project_groups[i].clone()
		}
	}
	state.project_groups = restored.project_groups.clone()
	value.session().state.replace(state.clone())
}

pub fn (value &MultiWorkspace) replace_project_group(old_key &ProjectGroupKey, new_keys []ProjectGroupKey) ! {
	mut incoming := KeyList{ values: new_keys }
	defer { incoming.drop() }
	mut state := value.snapshot()
	defer { state.drop() }
	mut index := key_index(&state.project_groups, old_key) or { return }
	expanded := state.project_groups[index].expanded
	state.project_groups.delete(index)
	for i in 0 .. incoming.values.len {
		if key_index(&state.project_groups, &incoming.values[i]) != none { continue }
		state.project_groups.insert(index, ProjectGroupState{ key: incoming.values[i].clone(), expanded: expanded })
		index++
	}
	value.session().state.replace(state.clone())
	value.serialize()!
	value.notify()!
}

pub fn (value &MultiWorkspace) project_group_keys() KeyList {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := KeyList{}
	defer { result.drop() }
	for i in 0 .. state.project_groups.len { result.values << state.project_groups[i].key.clone() }
	return result.clone()
}

pub fn (value &MultiWorkspace) project_groups() ![]ProjectGroup {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := []ProjectGroup{}
	for i in 0 .. state.project_groups.len {
		mut workspaces := value.workspaces_for_project_group(&state.project_groups[i].key)!
		defer { workspaces.drop() }
		result << ProjectGroup{ key: state.project_groups[i].key.clone(), expanded: state.project_groups[i].expanded, workspaces: workspaces.values.clone() }
	}
	return result
}

pub fn (value &MultiWorkspace) last_active_workspace_for_group(key &ProjectGroupKey) !NativeList {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := NativeList{}
	defer { result.drop() }
	mut best := ?u64(none)
	for i in 0 .. state.held.len {
		stamp := state.held[i].activated_at or { continue }
		mut candidate := value.project_group_key_for_workspace(&state.held[i].workspace)!
		defer { candidate.drop() }
		if !candidate.equal(key) { continue }
		if previous := best {
			if stamp < previous { continue }
		}
		best = stamp
		result.values = [state.held[i].workspace.clone()]
	}
	return result.clone()
}

pub fn (value &MultiWorkspace) group_state_by_key(key &ProjectGroupKey) ?ProjectGroupState {
	mut state := value.snapshot()
	defer { state.drop() }
	index := key_index(&state.project_groups, key) or { return none }
	return state.project_groups[index].clone()
}

// The exclusive Rust projection is expressed as a bounded mutation callback;
// neither a lock nor a reference to temporary aggregate storage can escape.
pub fn (value &MultiWorkspace) group_state_by_key_mut(key &ProjectGroupKey, update fn (mut ProjectGroupState)) bool {
	mut state := value.snapshot()
	defer { state.drop() }
	index := key_index(&state.project_groups, key) or { return false }
	update(mut state.project_groups[index])
	value.session().state.replace(state.clone())
	return true
}

pub fn (value &MultiWorkspace) set_all_groups_expanded(expanded bool) {
	mut state := value.snapshot()
	defer { state.drop() }
	for i in 0 .. state.project_groups.len { state.project_groups[i].expanded = expanded }
	value.session().state.replace(state.clone())
}

pub fn (value &MultiWorkspace) move_project_group_up(key &ProjectGroupKey) !bool {
	return value.move_group(key, -1)!
}

pub fn (value &MultiWorkspace) move_project_group_down(key &ProjectGroupKey) !bool {
	return value.move_group(key, 1)!
}

fn (value &MultiWorkspace) move_group(key &ProjectGroupKey, delta int) !bool {
	mut state := value.snapshot()
	defer { state.drop() }
	index := key_index(&state.project_groups, key) or { return false }
	next := index + delta
	if next < 0 || next >= state.project_groups.len { return false }
	state.project_groups[index], state.project_groups[next] = state.project_groups[next], state.project_groups[index]
	value.session().state.replace(state.clone())
	value.emit(.project_groups_changed, []Native{}, []WeakNative{}, 0)!
	value.serialize()!
	value.notify()!
	return true
}

pub fn (value &MultiWorkspace) workspaces_for_project_group(key &ProjectGroupKey) !NativeList {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := NativeList{}
	defer { result.drop() }
	for i in 0 .. state.held.len {
		if !state.held[i].pinned { continue }
		mut candidate := value.project_group_key_for_workspace(&state.held[i].workspace)!
		defer { candidate.drop() }
		if candidate.equal(key) { result.values << state.held[i].workspace.clone() }
	}
	return result.clone()
}

pub fn (value &MultiWorkspace) neighbor_group_keys(index ?int) KeyList {
	mut state := value.snapshot()
	defer { state.drop() }
	mut result := KeyList{}
	defer { result.drop() }
	if origin := index {
		for distance in 1 .. state.project_groups.len {
			if origin + distance < state.project_groups.len {
				result.values << state.project_groups[origin + distance].key.clone()
			}
			if origin >= distance {
				result.values << state.project_groups[origin - distance].key.clone()
			}
		}
	} else {
		for i in 0 .. state.project_groups.len {
			result.values << state.project_groups[i].key.clone()
		}
	}
	return result.clone()
}

pub fn (value &MultiWorkspace) live_member_for_group(key &ProjectGroupKey, excluded &[]Native) !NativeList {
	mut recent := value.last_active_workspace_for_group(key)!
	defer { recent.drop() }
	if recent.values.len > 0 && value.available_member(&recent.values[0], excluded)! {
		return recent.clone()
	}
	mut members := value.workspaces_for_project_group(key)!
	defer { members.drop() }
	for i in 0 .. members.values.len {
		if value.available_member(&members.values[i], excluded)! {
			return NativeList{ values: [members.values[i].clone()] }
		}
	}
	return NativeList{}
}

fn (value &MultiWorkspace) available_member(workspace &Native, excluded &[]Native) !bool {
	if contains_workspace(excluded, workspace) { return false }
	mut snapshot := value.host().workspace_snapshot(workspace)!
	defer { snapshot.drop() }
	return !snapshot.disconnected
}
