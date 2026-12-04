// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

pub fn new_toolbar(workspace &NativeHandle) ProjectDiffToolbar {
	return ProjectDiffToolbar{ workspace: workspace.downgrade() }
}

pub fn toolbar_project_diff(toolbar &ProjectDiffToolbar) ?NativeHandle {
	if toolbar.project_diff.len == 0 { return none }
	return toolbar.project_diff[0].upgrade()
}

// The caller resolves the upgraded identity in WorkspaceState.items. Passing
// the matching view as a borrow cannot extend its lifetime past the owner.
fn check_toolbar_view(toolbar &ProjectDiffToolbar, view &ProjectDiff) bool {
	if active := toolbar_project_diff(toolbar) {
		return active.id == view.identity.id
	}
	return false
}

pub fn dispatch_action(toolbar &ProjectDiffToolbar, view &ProjectDiff, action Action, host &Host) ! {
	if check_toolbar_view(toolbar, view) {
		focus := focus_handle(view, host)!
		host.focus(&focus)!
	}
	// Focus is synchronous; actual dispatch must be deferred to the next turn.
	host.defer_action(action)!
}

pub fn stage_all(toolbar &ProjectDiffToolbar, host &Host) {
	if workspace := toolbar.workspace.upgrade() {
		panel := host.panel_state(&workspace) or { return }
		if panel.present {
			host.panel_action(&workspace, .stage_all) or { return }
		}
	}
}

pub fn unstage_all(toolbar &ProjectDiffToolbar, host &Host) {
	if workspace := toolbar.workspace.upgrade() {
		panel := host.panel_state(&workspace) or { return }
		if !panel.present { return }
		host.panel_action(&workspace, .unstage_all) or { return }
	}
}

// active is the result of ItemHandle::act_as<ProjectDiff>; [] represents None.
pub fn set_active_pane_item(mut toolbar ProjectDiffToolbar, active []NativeHandle) ToolbarItemLocation {
	assert active.len <= 1
	toolbar.project_diff.clear()
	if active.len == 1 {
		assert active[0].kind == .project_diff
		toolbar.project_diff << active[0].downgrade()
		return .primary_right
	}
	return .hidden
}

pub fn pane_focus_update(_ bool) {}

pub fn toolbar_render(toolbar &ProjectDiffToolbar, view &ProjectDiff, host &Host) !ToolbarRender {
	if !check_toolbar_view(toolbar, view) { return ToolbarRender{} }
	focus := focus_handle(view, host)!
	snapshot := host.diff_snapshot(&view.diff)!
	mut panel := PanelState{}
	if workspace := view.workspace.upgrade() {
		panel = host.panel_state(&workspace) or { PanelState{} }
	}
	states := button_states_from_snapshot(&snapshot, panel)
	return render_toolbar_snapshot(&snapshot, states, focus)
}

pub fn render_toolbar_snapshot(snapshot &DiffSnapshot, states ButtonStates, focus NativeHandle) ToolbarRender {
	mut elements := []ToolbarElement{}
	if !snapshot.multibuffer_empty {
		elements << ToolbarElement{ id: 'project-diff-stat', kind: .diff_stat, additions: snapshot.additions, deletions: snapshot.deletions }
		elements << ToolbarElement{ kind: .divider, margin_left_rem: 0.25 }
	}
	// n.b. the only reason these arrows are here is because we don't
	// support "undo" for staging so we need a way to go back.
	elements << ToolbarElement{ kind: .button, group: 1, button: Button{
		focus: [focus.clone()]
		id: 'up', icon: 'ArrowUp', icon_small: true, disabled: !states.prev_next,
		tooltip: 'Go to Previous Hunk', action: .go_to_previous_hunk
	} }
	elements << ToolbarElement{ kind: .button, group: 1, button: Button{
		focus: [focus.clone()]
		id: 'down', icon: 'ArrowDown', icon_small: true, disabled: !states.prev_next,
		tooltip: 'Go to Next Hunk', action: .go_to_hunk
	} }
	elements << ToolbarElement{ kind: .divider }
	if states.selection {
		elements << ToolbarElement{ kind: .button, group: 2, button: Button{
		focus: [focus.clone()]
			id: 'stage', label: 'Toggle Staged', disabled: !states.stage && !states.unstage,
			tooltip: 'Toggle Staged', action: .toggle_staged
		} }
	} else {
		elements << ToolbarElement{ kind: .button, group: 2, button: Button{
		focus: [focus.clone()]
			id: 'stage', label: 'Stage', disabled: !states.stage,
			tooltip: 'Stage and Go to Next Hunk', action: .stage_and_next
		} }
		elements << ToolbarElement{ kind: .button, group: 2, button: Button{
		focus: [focus.clone()]
			id: 'unstage', label: 'Unstage', disabled: !states.unstage,
			tooltip: 'Unstage and Go to Next Hunk', action: .unstage_and_next
		} }
	}
	elements << ToolbarElement{ kind: .divider }
	if states.unstage_all && !states.stage_all {
		elements << ToolbarElement{ kind: .button, button: Button{
		focus: [focus.clone()]
			id: 'unstage-all', label: 'Unstage All', width_rems: 5.0,
			tooltip: 'Unstage All Changes', action: .unstage_all
		} }
	} else {
		elements << ToolbarElement{ kind: .button, button: Button{
		focus: [focus.clone()]
			id: 'stage-all', label: 'Stage All', width_rems: 5.0,
			disabled: !states.stage_all, tooltip: 'Stage All Changes', action: .stage_all
		} }
	}
	elements << ToolbarElement{ kind: .divider }
	elements << ToolbarElement{ kind: .button, button: Button{
		focus: [focus.clone()]
		id: 'commit', label: 'Commit', tooltip: 'Commit', action: .commit
	} }
	if snapshot.review_count > 0 {
		elements << ToolbarElement{ kind: .divider }
		elements << ToolbarElement{ kind: .button, button: render_send_review_to_agent_button(snapshot.review_count, &focus) }
	}
	return ToolbarRender{ visible: true, focus: [focus], elements: elements }
}

pub fn render_send_review_to_agent_button(review_count u64, focus &NativeHandle) Button {
	return Button{
		focus: [focus.clone()]
		id: 'send-review'
		label: 'Send Review to Agent (${review_count})'
		icon: 'ZedAssistant'
		icon_small: true
		icon_muted: true
		tooltip: 'Send all review comments to the Agent panel'
		action: .send_review_to_agent
	}
}

// Click routing preserves the two GitPanel-specific listeners.
pub fn click_toolbar_button(toolbar &ProjectDiffToolbar, view &ProjectDiff, button &Button, host &Host) ! {
	if button.disabled { return }
	match button.action {
		.stage_all { stage_all(toolbar, host) }
		.unstage_all { unstage_all(toolbar, host) }
		else { dispatch_action(toolbar, view, button.action, host)! }
	}
}
