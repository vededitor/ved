// SPDX-License-Identifier: GPL-3.0-or-later
module sidebarrecentprojects

import sync.arc

pub struct DelegateState implements Drop {
	workspace             arc.Weak[Workspace]
	window_project_groups []arc.Arc[GroupIdentity]
mut:
	workspaces                 []RecentWorkspace
	filtered_workspaces        []StringMatch
	selected_index             uint
	has_any_non_local_projects bool
	focus                      arc.Arc[FocusHandle]
}

pub fn (mut state DelegateState) drop() {
	state.workspace.drop()
	state.focus.drop()
	for state.window_project_groups.len > 0 {
		mut key := state.window_project_groups.pop()
		key.drop()
	}
	for state.workspaces.len > 0 { drop_owned(state.workspaces.pop()) }
	for state.filtered_workspaces.len > 0 { drop_owned(state.filtered_workspaces.pop()) }
	unsafe {
		state.window_project_groups.free()
		state.workspaces.free()
		state.filtered_workspaces.free()
	}
}

pub struct SidebarRecentProjectsDelegate implements Drop {
	core arc.Arc[DelegateState]
}

pub fn (mut delegate SidebarRecentProjectsDelegate) drop() { delegate.core.drop() }

pub fn new_delegate(workspace arc.Weak[Workspace], window_project_groups []arc.Arc[GroupIdentity], focus arc.Arc[FocusHandle]) SidebarRecentProjectsDelegate {
	return SidebarRecentProjectsDelegate{ core: arc.new(DelegateState{ workspace: workspace, window_project_groups: window_project_groups, focus: focus }) }
}

pub fn (delegate &SidebarRecentProjectsDelegate) set_workspaces(workspaces []RecentWorkspace) {
	mut nonlocal := false
	for i in 0 .. workspaces.len {
		if workspaces[i].location.kind != .local {
			nonlocal = true
			break
		}
	}
	mut state := unsafe { delegate.core.get() }
	for state.workspaces.len > 0 { drop_owned(state.workspaces.pop()) }
	unsafe { state.workspaces.free() }
	state.has_any_non_local_projects = nonlocal
	state.workspaces = workspaces
}

pub fn name() string { return 'sidebar recent projects' }

pub fn (_ &SidebarRecentProjectsDelegate) placeholder_text() arc.Arc[string] {
	return arc.new('Search projects…'.to_owned())
}

pub fn (delegate &SidebarRecentProjectsDelegate) match_count() uint {
	return uint(delegate.core.get().filtered_workspaces.len)
}

pub fn (delegate &SidebarRecentProjectsDelegate) selected_index() uint {
	return delegate.core.get().selected_index
}

pub fn (delegate &SidebarRecentProjectsDelegate) set_selected_index(index uint) {
	mut state := unsafe { delegate.core.get() }
	state.selected_index = index
}

pub fn (delegate &'a SidebarRecentProjectsDelegate) matches['a]() &'a []StringMatch {
	return &delegate.core.get().filtered_workspaces
}

fn current_workspace_id(workspace &arc.Weak[Workspace]) ?i64 {
	mut owner := workspace.upgrade() or { return none }
	defer { owner.drop() }
	id := owner.get().database_id or { return none }
	return i64(id)
}

fn trim_start_whitespace(query string) string {
	mut offset := 0
	for character in query.runes() {
		code := u32(character)
		whitespace := code == 0x20 || (code >= 0x09 && code <= 0x0d) || code == 0x85 || code == 0xa0 || code == 0x1680 || (code >= 0x2000 && code <= 0x200a) || code == 0x2028 || code == 0x2029 || code == 0x202f || code == 0x205f || code == 0x3000
		if !whitespace { break }
		offset += character.str().len
	}
	return query[offset..].clone()
}

fn compact_text(value &Path, host &Host) !string {
	mut compact := host.compact_path(value)!
	defer { compact.drop() }
	return host.lossy_path_text(&compact)!
}

fn highlight_path(value &Path, style PathStyle, positions &[]uint, offset uint, host &Host) !HighlightResult {
	mut compact := host.compact_path(value)!
	defer { compact.drop() }
	return host.highlights_for_path(&compact, style, positions, offset)!
}

pub fn (delegate &SidebarRecentProjectsDelegate) update_matches(query string, host &Host) !ReadyTask {
	trimmed := trim_start_whitespace(query)
	state := delegate.core.get()
	current_id := current_workspace_id(&state.workspace)
	mut candidates := []Candidate{}
	for i in 0 .. state.workspaces.len {
		recent := &state.workspaces[i]
		if id := current_id {
			if recent.workspace_id == id { continue }
		}
		mut present := false
		for j in 0 .. state.window_project_groups.len {
			if state.window_project_groups[j].get().matches_identity(recent.group_key.get()) {
				present = true
				break
			}
		}
		if present { continue }
		mut components := []string{}
		for j in 0 .. recent.identity_paths.len {
			components << compact_text(&recent.identity_paths[j], host)!
		}
		candidates << Candidate{ id: uint(i), string: components.join('') }
	}
	mut matches := []StringMatch{}
	if trimmed.len == 0 {
		for i in 0 .. candidates.len {
			matches << StringMatch{ candidate_id: candidates[i].id, string: candidates[i].string.clone() }
		}
	} else {
		matches = host.fuzzy_match(&candidates, trimmed, 100)!
	}
	mut current := unsafe { delegate.core.get() }
	for current.filtered_workspaces.len > 0 { drop_owned(current.filtered_workspaces.pop()) }
	unsafe { current.filtered_workspaces.free() }
	current.filtered_workspaces = matches
	current.selected_index = 0
	return ReadyTask{}
}

pub fn (delegate &SidebarRecentProjectsDelegate) confirm(_secondary bool, host &Host) !bool {
	state := delegate.core.get()
	if state.selected_index >= uint(state.filtered_workspaces.len) { return false }
	hit := &state.filtered_workspaces[state.selected_index]
	if hit.candidate_id >= uint(state.workspaces.len) { return false }
	recent := &state.workspaces[hit.candidate_id]
	mut workspace := state.workspace.upgrade() or { return false }
	defer { workspace.drop() }
	mut window := host.multi_workspace_window()!
	defer { window.drop() }
	if recent.location.kind == .local {
		if window.values.len > 0 {
			host.defer_local_open(LocalOpenTask{ window: window.values[0].clone(), paths: clone_paths(&recent.paths) })!
		}
	} else {
		if recent.location.connections.len == 0 {
			return error('remote workspace is missing connection options')
		}
		original := &recent.location.connections[0]
		connection := if original.is_ssh() {
			host.fill_ssh_settings(original.clone())!
		} else {
			original.clone()
		}
		mut requesting := []arc.Arc[MultiWorkspaceWindow]{}
		if window.values.len > 0 { requesting << window.values[0].clone() }
		host.spawn_remote(RemoteOpenTask{ connection: connection, paths: clone_paths(&recent.paths), app_state: workspace.get().app_state.clone(), options: OpenOptions{ requesting_window: requesting } }, 'Failed to open project')!
	}
	host.dismiss_picker(&delegate.core)!
	return true
}

pub fn (_ &SidebarRecentProjectsDelegate) dismissed() {}

pub fn (delegate &SidebarRecentProjectsDelegate) no_matches_text() ?string {
	return if delegate.core.get().workspaces.len == 0 {
		'Recently opened projects will show up here'
	} else {
		'No matches'
	}
}

pub fn (delegate &SidebarRecentProjectsDelegate) render_match(index uint, selected bool, host &Host) !MatchRowOption {
	state := delegate.core.get()
	if index >= uint(state.filtered_workspaces.len) { return MatchRowOption{} }
	hit := &state.filtered_workspaces[index]
	if hit.candidate_id >= uint(state.workspaces.len) { return MatchRowOption{} }
	workspace := &state.workspaces[hit.candidate_id]
	mut paths := []string{}
	for i in 0 .. workspace.identity_paths.len {
		paths << compact_text(&workspace.identity_paths[i], host)!
	}
	mut tooltip := paths.clone().join('\n')
	mut prefixes := []arc.Arc[string]{}
	if workspace.location.kind == .remote {
		if workspace.location.connections.len == 0 {
			return error('remote workspace is missing connection options')
		}
		remote_name := workspace.location.connections[0].display_name()
		tooltip = if paths.len == 1 {
			'${paths[0]} (${remote_name})'
		} else {
			'${paths.join('\n')}\n(${remote_name})'
		}
		prefixes << arc.new(remote_name)
	}
	mut offset := uint(0)
	mut labels := []arc.Arc[HighlightValue]{}
	for i in 0 .. workspace.identity_paths.len {
		mut result := highlight_path(&workspace.identity_paths[i], workspace.path_style, &hit.positions, offset, host)!
		offset += uint(result.matched_text.len)
		labels << result.label.clone()
		result.drop()
	}
	highlighted := host.join_highlights(labels, ', ')!
	icon := host.icon_for_connection(&workspace.location)!
	return MatchRowOption{ values: [MatchRow{ id: index, selected: selected, show_icon: state.has_any_non_local_projects, icon: icon, prefix: prefixes, highlighted: highlighted, tooltip_path: arc.new(tooltip) }] }
}

pub fn (delegate &SidebarRecentProjectsDelegate) render_footer() Footer {
	local := OpenAction{ kind: .open_local, create_new_window: false }
	remote := OpenAction{ kind: .open_remote, from_existing_connection: false, create_new_window: false }
	return Footer{
		buttons: [
			FooterButton{ id: 'open_local_folder', label: 'Open Local Folders', keybinding_action: local.clone(), keybinding_focus: [delegate.core.get().focus.clone()], binding: FooterBinding{ owner: delegate.core.downgrade(), action: local } },
			FooterButton{ id: 'open_remote_folder', label: 'Open Remote Folder', keybinding_action: remote.clone(), binding: FooterBinding{ owner: delegate.core.downgrade(), action: remote } },
		]
	}
}

pub struct FooterBinding implements Drop {
	owner  arc.Weak[DelegateState]
	action OpenAction
}

pub fn (mut binding FooterBinding) drop() { binding.owner.drop() }

pub fn (binding &FooterBinding) invoke(host &Host) !bool {
	mut owner := binding.owner.upgrade() or { return false }
	defer { owner.drop() }
	host.dispatch_action(binding.action.clone())!
	host.dismiss_picker(&owner)!
	return true
}
