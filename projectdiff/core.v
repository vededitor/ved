// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

// Source: ProjectDiff::register. Native action delivery calls handle_action.
pub fn register(mut workspace WorkspaceState, host &Host) ! {
	actions := [Action.diff, .diff_head, .toggle_diff_base, .view_uncommitted_changes,
		.view_unstaged_changes, .view_staged_changes, .add]
	host.register_actions(&workspace.identity, actions.clone())!
	workspace.registered_actions = actions
	kind := serialized_item_kind()
	host.register_serializable(&kind)!
	workspace.serializable_registered = true
}

pub fn handle_action(mut workspace WorkspaceState, action Action, host &Host) ! {
	match action {
		.diff { deploy(mut workspace, host)! }
		.diff_head, .view_uncommitted_changes, .add {
			deploy_at(mut workspace, []GitStatusEntry{}, host)!
		}
		.toggle_diff_base {
			host.update_diff_base_setting(&workspace.identity, toggle_setting)!
		}
		.view_unstaged_changes, .view_staged_changes {
			host.deploy_sibling(&workspace.identity, action)!
		}
		else { return error('action is not registered by ProjectDiff') }
	}
}

pub fn deploy(mut workspace WorkspaceState, host &Host) ! {
	if host.diff_base_setting(&workspace.project)! == .default_branch {
		host.deploy_sibling(&workspace.identity, .deploy_branch_diff)!
		return
	}
	deploy_at(mut workspace, []GitStatusEntry{}, host)!
}

// Zero or one entry implements Option<GitStatusEntry>; the entry is moved.
pub fn deploy_at(mut workspace WorkspaceState, entry []GitStatusEntry, host &Host) ! {
	assert entry.len <= 1
	event := 'Git Diff Opened'
	source := if entry.len == 1 { 'Git Panel' } else { 'Action' }
	host.telemetry(&event, &source)!
	intended := host.active_repository(&workspace.project)!
	assert intended.len <= 1
	if workspace.items.len > 0 {
		move_to_beginning(&workspace.items[0], host)!
		host.activate_item(&workspace.identity, &workspace.items[0].identity, true, true)!
	} else {
		item := new_project_diff(workspace.project.clone(), workspace.identity.clone(), host)!
		host.add_item(&workspace.identity, &item.identity, true)!
		workspace.items << item
	}
	if intended.len == 1 {
		current := repo(&workspace.items[0], host)!
		needs_switch := if current.len == 0 {
			true
		} else {
			host.repository_id(&current[0])! != host.repository_id(&intended[0])!
		}
		if needs_switch {
			set_repo(&workspace.items[0], [intended[0].clone()], host)!
		}
	}
	if entry.len == 1 {
		move_to_entry(&workspace.items[0], entry[0].clone(), host)!
	}
}

pub fn new_project_diff(project NativeHandle, workspace NativeHandle, host &Host) !ProjectDiff {
	branch_diff := host.create_diff_buffer_list(&project, DiffBase{ kind: .head })!
	return new_impl(branch_diff, project, workspace, host)
}

pub fn new_impl(branch_diff NativeHandle, project NativeHandle, workspace NativeHandle, host &Host) !ProjectDiff {
	spec := CreateDiffSpec{
		branch_diff: branch_diff
		project: project.clone()
		workspace: workspace.clone()
		addon_workspace: workspace.downgrade()
		read_write: true
		empty_message: 'No uncommitted changes'
		default_diff_hunk_renderer: true
		rhs_read_only: false
	}
	diff := host.create_diff(spec)!
	return from_diff(diff, project, workspace, host)
}

pub fn from_diff(diff NativeHandle, project NativeHandle, workspace NativeHandle, host &Host) !ProjectDiff {
	identity := host.create_item(&project, &workspace, &diff)!
	weak := identity.downgrade()
	event_subscription := host.subscribe(&diff, &weak, .editor_event)!
	observation := host.subscribe(&diff, &weak, .observation)!
	return ProjectDiff{
		identity: identity
		project: project
		workspace: workspace.downgrade()
		diff: diff
		event_subscription: event_subscription
		observation: observation
	}
}

// The host invokes these handlers for the two subscriptions installed above.
pub fn on_diff_event(view &ProjectDiff, event &EditorEvent, host &Host) ! {
	if event.kind == .selections_changed && event.local {
		host.emit_editor_event(&view.identity, event.clone())!
	}
}

pub fn on_diff_observation(view &ProjectDiff, host &Host) ! {
	host.notify(&view.identity)!
}

pub fn diff_base(view &ProjectDiff, host &Host) !DiffBaseLease {
	value := host.diff_base(&view.diff)!
	return DiffBaseLease{ owner: view.diff.clone(), value: value }
}

pub fn repo(view &ProjectDiff, host &Host) ![]NativeHandle {
	result := host.diff_repo(&view.diff)!
	assert result.len <= 1
	return result
}

pub fn set_repo(view &ProjectDiff, repository []NativeHandle, host &Host) ! {
	assert repository.len <= 1
	host.set_diff_repo(&view.diff, repository)!
}

pub fn autoscroll(view &ProjectDiff, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{ kind: .autoscroll })!
}

pub fn move_to_entry(view &ProjectDiff, entry GitStatusEntry, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{ kind: .move_to_entry, entries: [entry] })!
}

pub fn move_to_project_path(view &ProjectDiff, path &ProjectPath, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{ kind: .move_to_project_path, paths: [path.clone()] })!
}

pub fn move_to_beginning(view &ProjectDiff, host &Host) ! {
	host.diff_operation(&view.diff, DiffOperation{ kind: .move_to_beginning })!
}

pub fn calculate_changed_lines(view &ProjectDiff, host &Host) !(u32, u32) {
	snapshot := host.diff_snapshot(&view.diff)!
	return snapshot.additions, snapshot.deletions
}

// Returns the total count of review comments across all hunks/files.
pub fn total_review_comment_count(view &ProjectDiff, host &Host) !u64 {
	snapshot := host.diff_snapshot(&view.diff)!
	return snapshot.review_count
}

// Returns the splittable editor of the currently-shown diff view.
pub fn editor(view &ProjectDiff, host &Host) !NativeHandle {
	return host.diff_resource(&view.diff, .splittable_editor)
}

// Returns the multibuffer of the currently-shown diff view.
pub fn multibuffer(view &ProjectDiff, host &Host) !NativeHandle {
	return host.diff_resource(&view.diff, .multibuffer)
}

// Keep the state reduction pure; the snapshot adapter must filter selected hunks
// with the upstream selected_ranges/diff_hunks_in_ranges contract.
pub fn button_states_from_snapshot(snapshot &DiffSnapshot, panel PanelState) ButtonStates {
	mut has_staged := false
	mut has_unstaged := false
	for status in snapshot.selected_hunks {
		match status {
			.has_secondary_hunk, .secondary_hunk_addition_pending { has_unstaged = true }
			.overlaps_with_secondary_hunk {
				has_staged = true
				has_unstaged = true
			}
			.no_secondary_hunk, .secondary_hunk_removal_pending { has_staged = true }
		}
	}
	return ButtonStates{
		stage: has_unstaged
		unstage: has_staged
		prev_next: snapshot.has_hunks
		selection: snapshot.selection
		stage_all: panel.present && panel.can_stage_all
		unstage_all: panel.present && panel.can_unstage_all
	}
}

pub fn button_states(view &ProjectDiff, host &Host) !ButtonStates {
	snapshot := host.diff_snapshot(&view.diff)!
	mut panel := PanelState{}
	if workspace := view.workspace.upgrade() {
		panel = host.panel_state(&workspace) or { PanelState{} }
	}
	return button_states_from_snapshot(&snapshot, panel)
}

// The settings-file adapter runs this reducer while editing current settings;
// an absent Git section or diff_base field supplies the default Head value.
pub fn toggle_setting(current DiffBaseSetting) DiffBaseSetting {
	return if current == .head { DiffBaseSetting.default_branch } else { DiffBaseSetting.head }
}
