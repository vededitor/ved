// SPDX-License-Identifier: GPL-3.0-or-later
module agentdiff

import sync.arc

pub fn new_toolbar(host arc.Arc[Backend], mut runtime Runtime) AgentDiffToolbar {
	subscription := observe(&host, Observation{ kind: 'toolbar_settings' }, mut runtime)
	return AgentDiffToolbar{ backend: host, settings_subscription: subscription }
}

pub fn (toolbar &AgentDiffToolbar) dispatch_action(action &string, mut runtime Runtime) {
	if toolbar.active.kind == .none { return }
	if toolbar.active.kind == .pane {
		if owner := upgrade_pane(&toolbar.active.pane) {
			effect(&toolbar.backend, Operation{ kind: .focus, target: owner.get().focus_handle() }, mut runtime)
		}
	} else if toolbar.active.kind == .editor {
		if owner := upgrade_editor(&toolbar.active.editor) {
			effect(&toolbar.backend, Operation{ kind: .focus, target: owner.get().state.snapshot().focus_id }, mut runtime)
		}
	}
	runtime.deferred << Deferred{ operation: Operation{ kind: .deferred_action, text: action.clone() } }
}

pub fn (mut toolbar AgentDiffToolbar) handle_diff_notify(controller &AgentDiff, mut runtime Runtime) {
	if toolbar.active.kind != .editor { return }
	mut active := toolbar.active.clone()
	active.state = controller.editor_state(active.editor_id)
	toolbar.active = active
	toolbar.update_location(mut runtime)
	notify(&toolbar.backend, mut runtime)
}

pub fn (toolbar &AgentDiffToolbar) update_location(mut runtime Runtime) {
	location := toolbar.location(&runtime)
	runtime.emitted << location.str()
	effect(&toolbar.backend, Operation{ kind: .change_location, text: location.str() }, mut runtime)
}

pub fn (toolbar &AgentDiffToolbar) location(runtime &Runtime) Location {
	if !runtime.toolbar_agent_review { return .hidden }
	return match toolbar.active.kind {
		.none { .hidden }
		.pane { .primary_right }
		.editor {
			if toolbar.active.state == .reviewing { .primary_right } else { .hidden }
		}
	}
}

pub fn (mut toolbar AgentDiffToolbar) set_active_pane_item(panes &[]arc.Arc[AgentDiffPane], editors &[]arc.Arc[Editor], controller &AgentDiff, mut runtime Runtime) Location {
	if panes.len > 0 {
		toolbar.active = ToolbarActive{ kind: .pane, pane: [panes[0].downgrade()] }
		return toolbar.location(&runtime)
	}
	if editors.len > 0 && editors[0].get().state.snapshot().full {
		subscriptions := observe(&toolbar.backend, Observation{ kind: 'toolbar_agent_diff' }, mut runtime)
		toolbar.active = ToolbarActive{ kind: .editor, editor_id: editors[0].get().id, editor: [editors[0].downgrade()], state: controller.editor_state(editors[0].get().id), subscription: subscriptions }
		return toolbar.location(&runtime)
	}
	toolbar.active = ToolbarActive{}
	return toolbar.location(&runtime)
}

pub fn (_ &AgentDiffToolbar) pane_focus_update(_ bool) {}

fn review_buttons(focus_id u64) []ButtonView {
	return [
		ButtonView{ id: 'reject-all', title: 'Reject All', action: 'RejectAll', focus_id: focus_id },
		ButtonView{ id: 'keep-all', title: 'Keep All', action: 'KeepAll', focus_id: focus_id },
	]
}

pub fn (toolbar &AgentDiffToolbar) render() ToolbarRender {
	match toolbar.active.kind {
		.none { return ToolbarRender{ empty: true } }
		.editor {
			owner := upgrade_editor(&toolbar.active.editor) or { return ToolbarRender{ empty: true } }
			if toolbar.active.state == .idle { return ToolbarRender{ empty: true } }
			data := owner.get().state.snapshot()
			mut buttons := [
				ButtonView{ id: 'hunk-up', icon: 'ArrowUp', action: 'GoToPreviousHunk', tooltip: 'Previous Hunk', focus_id: data.focus_id },
				ButtonView{ id: 'hunk-down', icon: 'ArrowDown', action: 'GoToHunk', tooltip: 'Next Hunk', focus_id: data.focus_id },
			]
			buttons << review_buttons(data.focus_id)
			if workspace_owner := upgrade_workspace(&data.workspace) {
				_ = workspace_owner.get().id
				buttons << ButtonView{ id: 'review', icon: 'ListTodo', action: 'OpenAgentDiff', tooltip: 'Review All Files', focus_id: data.focus_id }
			}
			return ToolbarRender{ focus_id: data.focus_id, buttons: buttons, review_action: true }
		}
		.pane {
			owner := upgrade_pane(&toolbar.active.pane) or { return ToolbarRender{ empty: true } }
			if owner.get().thread.get().state.snapshot().pending_edit_tools {
				return ToolbarRender{ spinner: true, tooltip: 'Generating Changes…' }
			}
			if owner.get().state.snapshot().excerpts.len == 0 {
				return ToolbarRender{ empty: true }
			}
			focus_id := owner.get().focus_handle()
			return ToolbarRender{ focus_id: focus_id, buttons: review_buttons(focus_id) }
		}
	}
}

pub fn (toolbar &AgentDiffToolbar) activate_button(action &string, mut runtime Runtime) {
	if *action in ['GoToHunk', 'GoToPreviousHunk'] && toolbar.active.kind == .editor {
		if owner := upgrade_editor(&toolbar.active.editor) {
			effect(&toolbar.backend, Operation{ kind: .dispatch_action, target: owner.get().state.snapshot().focus_id, text: action.clone() }, mut runtime)
		}
	} else {
		toolbar.dispatch_action(action, mut runtime)
	}
}

pub fn (toolbar &AgentDiffToolbar) handle_open_agent_diff(controller &AgentDiff, mut runtime Runtime) {
	if toolbar.active.kind == .editor {
		if owner := upgrade_editor(&toolbar.active.editor) {
			controller.deploy_pane_from_editor(&owner, mut runtime)
		}
	}
}
