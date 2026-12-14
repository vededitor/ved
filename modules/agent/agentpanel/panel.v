// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation
import modules.agent.acp.acpthread
import net.urllib

pub enum PanelProjectEvent {
	worktree_added
	worktree_removed
	worktree_order_changed
	worktree_paths_changed
	other
}

// Rust AgentPanel::new, agent_panel.rs:1571.
pub fn new_agent_panel(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) &AgentPanel {
	identity := cx.allocate_task_id()
	mut panel := &AgentPanel{
		id:                                   'agent-panel-${identity}'
		workspace:                            workspace.id.clone()
		workspace_id:                         workspace.database_id
		project:                              workspace.project
		user_store:                           workspace.user_store.clone()
		fs:                                   workspace.fs.clone()
		language_registry:                    workspace.language_registry.clone()
		thread_store:                         cx.root.thread_store.clone()
		connection_store:                     &conversation.ConnectionStore{}
		context_server_registry:              'agent-panel-context-servers-${identity}'
		focus_handle:                         'agent-panel-focus-${identity}'
		new_user_onboarding_upsell_dismissed: cx.root.onboarding_upsell_dismissed
		root_state:                           PanelRootState{ onboarding_id: 'agent-panel-onboarding-${identity}' }
	}
	cx.workspaces[workspace.id] = workspace
	cx.panels[panel.id] = panel
	cx.threads.workspace_panel_ids[workspace.id] = panel.id.clone()
	if cx.root.extension_store_available {
		panel.root_state.extension_subscription = cx.allocate_task_id()
		cx.effect(conversation.HostEffect{
			kind:    'subscribe.extension_store'
			task_id: panel.root_state.extension_subscription or { 0 }
			payload: {
				'panel': panel.id.clone()
			}
		})
	}
	panel.root_state.project_subscription = cx.allocate_task_id()
	panel.root_state.metadata_subscription = cx.allocate_task_id()
	panel.root_state.settings_subscription = cx.allocate_task_id()
	cx.effect(conversation.HostEffect{
		kind:    'create_context_server_registry'
		payload: {
			'project':  workspace.project.id.clone()
			'registry': panel.context_server_registry.clone()
		}
	})
	cx.effect(conversation.HostEffect{
		kind:    'create_agent_onboarding'
		payload: {
			'workspace':  workspace.id.clone()
			'panel':      panel.id.clone()
			'onboarding': panel.root_state.onboarding_id.clone()
		}
	})
	cx.effect(conversation.HostEffect{
		kind:    'subscribe.project'
		task_id: panel.root_state.project_subscription
		payload: {
			'panel':   panel.id.clone()
			'project': workspace.project.id.clone()
		}
	})
	cx.effect(conversation.HostEffect{
		kind:    'subscribe.thread_metadata'
		task_id: panel.root_state.metadata_subscription
		payload: {
			'panel': panel.id.clone()
		}
	})
	cx.effect(conversation.HostEffect{
		kind:    'observe.settings'
		task_id: panel.root_state.settings_subscription
		payload: {
			'panel': panel.id.clone()
		}
	})
	panel.ensure_native_agent_connection(mut cx)
	return panel
}

// Bodies of subscriptions and the on_release handler installed by new.
pub fn (mut panel AgentPanel) on_extension_uninstalled(id string, mut cx PanelContext) {
	panel.migrate_agent_server_from_extensions(id, mut cx)
}

pub fn (mut panel AgentPanel) on_project_event(event PanelProjectEvent, mut cx PanelContext) {
	if event == .other { return }
	panel.ensure_native_agent_connection(mut cx)
	panel.update_thread_work_dirs(mut cx)
	panel.persist_all_terminal_metadata(mut cx)
	cx.notify()
}

pub fn (mut panel AgentPanel) on_thread_archived(thread_id string, mut cx PanelContext) {
	if panel.remove_retained_thread(thread_id) != none { cx.notify() }
	panel.flush_cancelled_thread_observations(mut cx)
}

pub fn (mut panel AgentPanel) on_settings_changed(mut cx PanelContext) {
	panel.cleanup_retained_threads(&cx)
	panel.flush_cancelled_thread_observations(mut cx)
}

pub fn (mut panel AgentPanel) on_onboarding_dismissed(mut cx PanelContext) {
	panel.dismiss_ai_onboarding(mut cx)
}

pub fn (mut panel AgentPanel) release(mut cx PanelContext) {
	panel.dismiss_all_terminal_notifications(mut cx)
	panel.release_thread_observations(mut cx)
	panel.release_ui_resources(mut cx)
	mut subscriptions := [panel.root_state.project_subscription,
		panel.root_state.metadata_subscription, panel.root_state.settings_subscription]
	if subscription := panel.root_state.extension_subscription { subscriptions << subscription }
	for subscription in subscriptions {
		if subscription != 0 {
			cx.effect(conversation.HostEffect{ kind: 'cancel_subscription', task_id: subscription })
		}
	}
	if serialization := panel.pending_serialization {
		if serialization in cx.root.write_requests {
			cx.root.write_requests.delete(serialization)
			cx.effect(conversation.HostEffect{ kind: 'cancel_task', task_id: serialization })
		}
	}
	panel.root_state.pending_selection.clear()
	cx.root.closed_panels[panel.id] = true
	cx.panels.delete(panel.id)
	if cx.threads.workspace_panel_ids[panel.workspace] == panel.id {
		cx.threads.workspace_panel_ids.delete(panel.workspace)
	}
}

fn workspace_panel(workspace string, cx &PanelContext) ?&AgentPanel {
	if panel_id := cx.threads.workspace_panel_ids[workspace] {
		if panel := cx.panels[panel_id] {
			if !(cx.root.closed_panels[panel_id] or { false }) { return panel }
		}
	}
	return none
}

fn focus_workspace_panel(workspace &PanelWorkspace, panel &AgentPanel, mut window conversation.Window, mut cx PanelContext) {
	cx.effect(conversation.HostEffect{
		kind:    'workspace.focus_panel'
		payload: {
			'workspace': workspace.id.clone()
			'panel':     panel.id.clone()
			'window':    window.id.clone()
		}
	})
	window.focus(panel.activation_focus_handle(&cx), mut cx.conv)
}

fn toggle_workspace_panel_focus(workspace &PanelWorkspace, panel &AgentPanel, mut window conversation.Window, mut cx PanelContext) bool {
	was_focused := window.contains_focused(panel.focus_handle(&cx))
	cx.effect(conversation.HostEffect{
		kind:    'workspace.toggle_panel_focus'
		payload: {
			'workspace': workspace.id.clone()
			'panel':     panel.id.clone()
			'window':    window.id.clone()
		}
	})
	if was_focused {
		window.focus(workspace.focus_handle.clone(), mut cx.conv)
	} else {
		window.focus(panel.activation_focus_handle(&cx), mut cx.conv)
	}
	return !was_focused
}

// Rust AgentPanel::toggle_focus, agent_panel.rs:1693.
pub fn toggle_focus(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	if panel := workspace_panel(workspace.id, &cx) {
		if panel.enabled(&cx) { toggle_workspace_panel_focus(workspace, panel, mut window, mut cx) }
	}
}

// Rust AgentPanel::focus, agent_panel.rs:1707.
pub fn focus(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	if panel := workspace_panel(workspace.id, &cx) {
		if panel.enabled(&cx) { focus_workspace_panel(workspace, panel, mut window, mut cx) }
	}
}

// Rust AgentPanel::toggle, agent_panel.rs:1721.
pub fn toggle(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	if panel := workspace_panel(workspace.id, &cx) {
		if panel.enabled(&cx) && !toggle_workspace_panel_focus(workspace, panel, mut window, mut cx) {
			cx.effect(conversation.HostEffect{
				kind:    'workspace.close_panel'
				payload: {
					'workspace': workspace.id.clone()
					'panel':     panel.id.clone()
				}
			})
		}
	}
}

// Rust AgentPanel::thread_store, agent_panel.rs:1737.
pub fn (panel &AgentPanel) thread_store() &conversation.ThreadStore { return &panel.thread_store }

// Rust AgentPanel::connection_store, agent_panel.rs:1741.
pub fn (panel &AgentPanel) connection_store() &conversation.ConnectionStore {
	return panel.connection_store
}

pub struct PanelAction implements IClone {
pub mut:
	kind                  string
	agent                 string
	session_id            string
	base_ref              string
	diff_text             string
	conflicts             []ConflictContent
	conflicted_file_paths []string
}

pub struct DeferredPanelSelection implements IClone {
pub mut:
	selection       PanelSelection
	conversation_id ?string
}

pub const registered_panel_actions = ['new_thread', 'new_terminal_thread',
	'new_native_agent_thread_from_summary', 'expand_message_editor', 'open_settings',
	'new_external_agent_thread', 'select_agent', 'manage_skills', 'open_global_agents_md_rules',
	'open_project_agents_md_rules', 'follow', 'open_agent_diff', 'toggle_options_menu',
	'toggle_new_thread_menu', 'reset_onboarding', 'reset_trial_upsell', 'reset_trial_end_upsell',
	'reset_fast_mode_warnings', 'reset_agent_zoom', 'copy_thread_to_clipboard',
	'load_thread_from_clipboard', 'show_thread_metadata', 'show_all_sidebar_thread_metadata',
	'review_branch_diff', 'resolve_conflicts_with_agent', 'resolve_conflicted_files_with_agent',
	'add_selection_to_thread', 'cancel']

// Rust init, agent_panel.rs:471. GPUI calls on_new_workspace for subsequent
// workspaces; each action's source closure is implemented by dispatch below.
pub fn init(mut cx PanelContext) {
	cx.root.observe_new_workspaces = true
	cx.effect(conversation.HostEffect{
		kind:    'observe_new.workspace'
		payload: {
			'observer': 'agent_panel'
		}
	})
}

pub fn on_new_workspace(workspace &PanelWorkspace, mut cx PanelContext) {
	if !cx.root.observe_new_workspaces { return }
	cx.workspaces[workspace.id] = workspace
	cx.root.registered_actions[workspace.id] = registered_panel_actions.clone()
	cx.effect(conversation.HostEffect{
		kind:    'workspace.register_actions'
		payload: {
			'workspace': workspace.id.clone()
		}
		paths:   registered_panel_actions.clone()
	})
}

pub fn dispatch_workspace_action(workspace_id string, action PanelAction, mut window conversation.Window, mut cx PanelContext) !bool {
	workspace := cx.workspaces[workspace_id] or { return error('workspace is no longer available') }
	if !workspace.available { return error('workspace is no longer available') }
	if action.kind !in registered_panel_actions { return false }
	match action.kind {
		'open_global_agents_md_rules' {
			open_global_rules(workspace, mut window, mut cx)
			return true
		}
		'open_project_agents_md_rules' {
			open_project_rules(workspace, mut window, mut cx)
			return true
		}
		'follow' {
			cx.effect(conversation.HostEffect{
				kind:    'workspace.follow'
				payload: {
					'workspace':    workspace_id.clone()
					'collaborator': 'agent'
					'window':       window.id.clone()
				}
			})
			return true
		}
		'reset_onboarding' {
			cx.effect(conversation.HostEffect{
				kind:    'window.dispatch_action'
				payload: {
					'window': window.id.clone()
					'action': 'workspace.restore_banner'
				}
			})
			cx.effect(conversation.HostEffect{
				kind:    'window.refresh'
				payload: {
					'window': window.id.clone()
				}
			})
			return true
		}
		'reset_trial_upsell' {
			if mut panel := workspace_panel(workspace_id, &cx) {
				panel.new_user_onboarding_upsell_dismissed = false
			}
			cx.root.onboarding_upsell_dismissed = false
			cx.ui.onboarding_persisted_dismissed = false
			cx.ui_effect(PanelUiEffect{
				kind:    .set_dismissed
				value:   'onboarding_upsell'
				payload: {
					'dismissed': 'false'
				}
			})
			return true
		}
		'reset_trial_end_upsell' {
			cx.ui.trial_end_dismissed = false
			cx.ui_effect(PanelUiEffect{
				kind:    .set_dismissed
				value:   'trial_end_upsell'
				payload: {
					'dismissed': 'false'
				}
			})
			return true
		}
		'reset_fast_mode_warnings' {
			cx.effect(conversation.HostEffect{ kind: 'native.reset_fast_mode_warnings' })
			return true
		}
		'cancel' {
			if mut panel := workspace_panel(workspace_id, &cx) {
				if panel.dismiss_all_notifications(mut cx) { return true }
			}
			cx.effect(conversation.HostEffect{ kind: 'propagate_action' })
			return true
		}
		else {}
	}
	mut panel := workspace_panel(workspace_id, &cx) or { return true }
	match action.kind {
		'new_thread' {
			panel.new_thread_with_workspace(*workspace, mut window, mut cx)
			focus_workspace_panel(workspace, panel, mut window, mut cx)
		}
		'new_terminal_thread' {
			panel.new_terminal(*workspace, .agent_panel, mut window, mut cx)
			focus_workspace_panel(workspace, panel, mut window, mut cx)
		}
		'new_native_agent_thread_from_summary' {
			panel.new_native_agent_thread_from_summary(action.session_id, mut window, mut cx)
			focus_workspace_panel(workspace, panel, mut window, mut cx)
		}
		'expand_message_editor' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.expand_message_editor(mut window, mut cx)
		}
		'open_settings' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.open_configuration(mut window, mut cx)
		}
		'new_external_agent_thread' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.new_external_agent_thread(agent_from_id(action.agent), mut window, mut cx)
		}
		'select_agent' { panel.select_agent(agent_from_id(action.agent), mut window, mut cx) }
		'manage_skills' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.manage_skills(mut window, mut cx)
		}
		'open_agent_diff' {
			if view := panel.active_conversation_view() {
				if active_view := view.root_thread_view() {
					cx.effect(conversation.HostEffect{
						kind:       'agent_diff.deploy_in_workspace'
						session_id: active_view.thread.session_id()
						payload:    {
							'workspace': workspace_id.clone()
							'window':    window.id.clone()
						}
					})
				}
			}
		}
		'toggle_options_menu' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.toggle_options_menu(mut window, mut cx)
		}
		'toggle_new_thread_menu' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.toggle_new_thread_menu(mut window, mut cx)
		}
		'reset_agent_zoom' { panel.reset_agent_zoom(mut cx) }
		'copy_thread_to_clipboard' { panel.copy_thread_to_clipboard(mut window, mut cx) }
		'load_thread_from_clipboard' {
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.load_thread_from_clipboard(mut window, mut cx)
		}
		'show_thread_metadata' { panel.show_thread_metadata(mut window, mut cx) }
		'show_all_sidebar_thread_metadata' {
			panel.show_all_sidebar_thread_metadata(mut window, mut cx)
		}
		'review_branch_diff', 'resolve_conflicts_with_agent', 'resolve_conflicted_files_with_agent' {
			mut blocks := []acpthread.AcpContentBlock{}
			if action.kind == 'review_branch_diff' {
				blocks << acpthread.acp_text('Please review this branch diff carefully. Point out any issues, potential bugs, or improvement opportunities you find.\n\n')
				blocks << text_resource('zed:///agent/git-diff?base=' + urllib.query_escape(action.base_ref), action.diff_text)
			} else if action.kind == 'resolve_conflicts_with_agent' {
				blocks = build_conflict_resolution_prompt(action.conflicts)
			} else {
				blocks = build_conflicted_files_resolution_prompt(action.conflicted_file_paths)
			}
			focus_workspace_panel(workspace, panel, mut window, mut cx)
			panel.external_thread(none, none, none, none, conversation.AgentInitialContent{ kind: .content_block, content: blocks, auto_submit: true }, true, .git_panel, mut window, mut cx)
		}
		'add_selection_to_thread' { panel.add_selection_to_thread(workspace, mut window, mut cx) }
		else {}
	}
	return true
}

pub fn (mut panel AgentPanel) add_selection_to_thread(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	mut source := workspace.focused_context
	if source == none {
		if cached := panel.last_context_source {
			if cached.available { source = cached.clone() }
		}
	}
	if source == none { source = workspace.active_context }
	selected_source := source or { return }
	selection := selected_source.selection or { return }
	if !window.contains_focused(panel.focus_handle(&cx)) {
		toggle_workspace_panel_focus(workspace, panel, mut window, mut cx)
	}
	panel.last_context_source = selected_source.clone()
	if mut view := panel.active_conversation_view() {
		if view.active_thread() == none {
			view.insert_selection(selection.conversation_selection.clone(), mut window, mut cx.conv)
			return
		}
		task_id := cx.allocate_task_id()
		panel.root_state.pending_selection[task_id] = DeferredPanelSelection{ selection: selection.clone(), conversation_id: view.entity_id.clone() }
		cx.effect(conversation.HostEffect{
			kind:    'defer.selection_to_conversation'
			task_id: task_id
			payload: {
				'panel': panel.id.clone()
				'view':  view.entity_id.clone()
			}
		})
		return
	}
	task_id := cx.allocate_task_id()
	panel.root_state.pending_selection[task_id] = DeferredPanelSelection{ selection: selection.clone() }
	cx.effect(conversation.HostEffect{
		kind:    'defer.selection_to_terminal'
		task_id: task_id
		payload: {
			'panel': panel.id.clone()
		}
	})
}

pub fn (mut panel AgentPanel) complete_deferred_selection(task_id u64, mut window conversation.Window, mut cx PanelContext) ! {
	request := panel.root_state.pending_selection[task_id] or { return error('unknown deferred selection') }
	panel.root_state.pending_selection.delete(task_id)
	if view_id := request.conversation_id {
		for mut view in panel.conversation_views() {
			if view.entity_id == view_id {
				view.insert_selection(request.selection.conversation_selection.clone(), mut window, mut cx.conv)
				return
			}
		}
		return
	}
	terminal_id := panel.active_terminal_id() or { return }
	terminal := panel.terminals[terminal_id] or { return }
	mut directory := terminal.view.terminal.working_directory
	if directory == none { directory = terminal.working_directory }
	text := format_selection_for_terminal(&request.selection, panel.project, directory, &cx)
	if text == '' { return }
	cx.effect(conversation.HostEffect{
		kind:    'terminal.paste'
		payload: {
			'terminal': terminal.view.terminal.id.clone()
			'text':     text
		}
	})
	window.focus(terminal.view.focus_handle.clone(), mut cx.conv)
}
