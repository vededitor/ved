// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation
import modules.agent.acp.acpthread

pub struct SelectedPanelModel implements IClone {
pub mut:
	provider string
	model    string
}

// Rust apply_native_model_override, agent_panel.rs:4899.
pub fn apply_native_model_override(mut native conversation.NativeProfileThread, model_id string, mut cx PanelContext) {
	selected := parse_provider_slash_model(model_id) or {
		cx.log_error('create_thread: could not parse model override "${model_id}"; expected `provider/model-id`')
		return
	}
	key := selected.provider + '/' + selected.model
	model := cx.root.native_models[key] or {
		cx.log_error('create_thread: no model registered for "${model_id}"; using thread\'s default model')
		return
	}
	native.model = conversation.ProfileModel{ name: model.name.clone(), supports_tools: model.supports_tools }
	cx.effect(conversation.HostEffect{ kind: 'native_set_model', session_id: native.session_id.clone(), payload: {
		'provider': selected.provider.clone()
		'model':    selected.model.clone()
	} })
}

// Rust parse_provider_slash_model, agent_panel.rs:4926.
pub fn parse_provider_slash_model(input string) ?SelectedPanelModel {
	separator := input.index('/') or { return none }
	if separator == 0 || separator == input.len - 1 { return none }
	return SelectedPanelModel{ provider: input[..separator].clone(), model: input[separator + 1..].clone() }
}

pub struct AgentPanelSiblingHost implements IClone {
pub mut:
	panel_id string
	window   string
}

// Rust AgentPanelSiblingHost::new, agent_panel.rs:4946.
pub fn new_agent_panel_sibling_host(panel_id string, window string) AgentPanelSiblingHost {
	return AgentPanelSiblingHost{ panel_id: panel_id, window: window }
}

fn sibling_source_panel(host &AgentPanelSiblingHost, cx &PanelContext) !&AgentPanel {
	panel := cx.panels[host.panel_id] or { return error('Agent panel is no longer available') }
	if cx.root.closed_panels[host.panel_id] or { false } {
		return error('Agent panel is no longer available')
	}
	return panel
}

// Rust SiblingThreadHost::create_sibling_thread, agent_panel.rs:4952. Task IDs
// represent the actual continuation; no session ID or successful remote result
// is synthesized while a linked-worktree workspace is still being opened.
pub fn (host &AgentPanelSiblingHost) create_sibling_thread(request SiblingRequest, mut window conversation.Window, mut cx PanelContext) !u64 {
	if window.id != host.window { return error('sibling thread belongs to another window') }
	panel := sibling_source_panel(host, &cx)!
	if agent_id := request.agent_id {
		if agent_id != 'Zed Agent' && agent_id !in panel.project.agent_server_order {
			return error('Unknown agent id "${agent_id}". Call `list_agents_and_models` to see the agents available for `create_thread`.')
		}
	}
	id := cx.allocate_task_id()
	mut pending := request.clone()
	pending.task_id = id
	pending.panel_id = panel.id.clone()
	pending.window = host.window.clone()
	if request.use_new_worktree {
		workspace := cx.workspaces[panel.workspace] or { return error('Source workspace is no longer available') }
		if !workspace.available { return error('Source workspace is no longer available') }
		cx.root.worktree_requests[id] = pending.clone()
		cx.effect(conversation.HostEffect{ kind: 'worktree.create_workspace', task_id: id, payload: {
			'workspace':     workspace.id.clone()
			'window':        host.window.clone()
			'worktree_name': request.worktree_name or { '' }
			'branch_target': if request.base_ref != none {
				'existing_branch'
			} else {
				'current_branch'
			}
			'base_ref':      request.base_ref or { '' }
			'detached_head': 'true'
		} })
	} else {
		finish_sibling_thread(pending, panel, none, mut window, mut cx)!
	}
	return id
}

fn finish_sibling_thread(request SiblingRequest, target &AgentPanel, warning ?string, mut window conversation.Window, mut cx PanelContext) ! {
	if cx.root.closed_panels[target.id] or { false } {
		return error('Agent panel is no longer available')
	}
	mut agent_choice := ?Agent(none)
	if id := request.agent_id { agent_choice = agent_from_id(id) }
	title := request.title or { '' }
	options := CreateThreadOptions{ title: title.clone(), initial_content: conversation.AgentInitialContent{ kind: .content_block, content: [acpthread.acp_text(request.prompt.clone())], auto_submit: true }, agent: agent_choice, model: request.model }
	mut panel := target
	panel.create_thread_with_options(options, .agent_panel, mut window, mut cx)
	mut resolved := panel.selected_agent.clone()
	if agent_id := request.agent_id { resolved = agent_from_id(agent_id) }
	cx.root.completed_sibling_requests[request.task_id] = SiblingThreadInfo{ title: title, agent_id: resolved.id(), model: request.model, warning: warning }
}

pub fn (mut cx PanelContext) complete_sibling_worktree(task_id u64, new_workspace string, consolidated_worktrees bool, failure ?string, mut window conversation.Window) ! {
	request := cx.root.worktree_requests[task_id] or { return error('unknown sibling worktree request') }
	if window.id != request.window { return error('sibling worktree belongs to another window') }
	cx.root.worktree_requests.delete(task_id)
	if message := failure {
		failure_message := 'failed to create worktree workspace: ${message}'
		cx.root.sibling_errors[task_id] = failure_message.clone()
		return error(failure_message)
	}
	mut warning := ?string(none)
	if consolidated_worktrees {
		warning = "The project contained multiple worktrees backed by the same git repository, so they were consolidated into a single new worktree. The new thread's worktree is based on one of them and may not reflect the exact state of the others."
	}
	target := workspace_panel(new_workspace, &cx) or {
		cx.root.sibling_errors[task_id] = 'new workspace did not register an agent panel'
		return error('new workspace did not register an agent panel')
	}
	finish_sibling_thread(request, target, warning, mut window, mut cx)!
}

// Rust SiblingThreadHost::list_available_agents, agent_panel.rs:5103.
pub fn (host &AgentPanelSiblingHost) list_available_agents(cx &PanelContext) ![]AvailableSiblingAgent {
	panel := sibling_source_panel(host, cx)!
	mut native := cx.root.native_available_agent.clone()
	if native.id == '' {
		native.id = 'Zed Agent'
		native.name = 'Zed Agent'
		native.is_native = true
	}
	mut agents := [native]
	for agent_id in panel.project.agent_server_order {
		display := panel.project.agent_server_display_names[agent_id] or { agent_id.clone() }
		agents << AvailableSiblingAgent{ id: agent_id.clone(), name: display, is_native: false }
	}
	return agents
}
