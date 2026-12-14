// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// agent_panel.rs:5746
pub fn (panel &AgentPanel) render_panel_options_menu(mut window conversation.Window, mut cx PanelContext) conversation.UiElement {
	focus_handle := panel.focus_handle.clone()
	// Resolve menu shortcuts at the thread root; the active editor can
	// shadow panel-level commands such as ManageSkills.
	mut action_context := focus_handle.clone()
	mut view := ?&conversation.ConversationView(none)
	if panel.base_view.kind == .agent_thread {
		view = panel.base_view.conversation
		if thread_view := panel.base_view.conversation.active_thread() {
			action_context = thread_view.focus_handle.clone()
		}
	}
	showing_terminal := panel.visible_surface().kind == .terminal
	mut has_messages := false
	mut can_regenerate := false
	mut has_auth_methods := false
	mut supports_logout := false
	mut auth_status := ?conversation.AuthStatusReceiver(none)
	if current := view {
		has_messages = current.has_user_submitted_prompt(&cx.conv)
		has_auth_methods = current.has_auth_methods()
		supports_logout = current.supports_logout()
		auth_status = current.agent_auth_status()
		if native := current.as_native_thread(&cx.conv) {
			state := cx.threads.native_titles[native.session_id] or { NativeTitleSnapshot{} }
			can_regenerate = has_messages && !state.generating
		}
		cx.ui.callback_conversations[current.entity_id.clone()] = current
		cx.ui.callback_conversation_owners[current.entity_id.clone()] = panel.id.clone()
	}
	mut menu := conversation.UiElement{
		kind:  'context_menu'
		id:    'agent-options-menu-content'
		style: {
			'context': action_context
		}
	}
	if has_messages {
		menu.children << ui_menu_header('Current Thread')
		if current := view {
			if can_regenerate {
				menu.children << ui_menu_entry('Regenerate Thread Title', ui_action('regenerate_thread_title', {
					'conversation': current.entity_id.clone()
					'workspace':    panel.workspace.clone()
				}))
			}
			if thread_view := current.root_thread_view() {
				cx.ui.callback_threads[thread_view.session_id.clone()] = thread_view
				cx.ui.callback_thread_owners[thread_view.session_id.clone()] = panel.id.clone()
				menu.children << ui_menu_entry('Open Thread as Markdown', ui_action('open_captured_thread_as_markdown', {
					'session_id': thread_view.session_id.clone()
					'workspace':  panel.workspace.clone()
				}))
			}
			menu.children << ui_menu_separator()
		}
	}
	if !showing_terminal {
		menu.children << ui_menu_header('MCP Servers')
		menu.children << ui_menu_entry('Add Server…', ui_action('dispatch_window_action', {
			'action': 'OpenSettingsAt'
			'path':   'context_servers'
		}))
		menu.children << ui_menu_entry('Install New Servers…', ui_action('dispatch_window_action', {
			'action':          'Extensions'
			'category_filter': 'context_servers'
		}))
		menu.children << ui_menu_separator()
		menu.children << ui_menu_header('Context')
		menu.children << ui_menu_entry('Skills', ui_action('manage_skills', {}))
		if cx.ui.global_agents_md_loaded {
			menu.children << conversation.UiElement{
				kind:     'custom_menu_entry'
				children: [conversation.UiElement{
					kind:     'h_flex'
					style:    {
						'width': 'full'
						'gap':   '1'
					}
					children: [
						conversation.UiElement{ kind: 'label', text: 'Open Global Rules' },
						conversation.UiElement{
							kind:  'label'
							text:  '(AGENTS.md)'
							style: {
								'color': 'muted'
								'size':  'small'
							}
						},
					]
				}]
				actions:  [ui_action('open_global_rules', {
					'workspace': panel.workspace.clone()
				})]
			}
		}
		if project_agents_md_path(panel.project, true, &cx) != none {
			menu.children << conversation.UiElement{
				kind:     'custom_menu_entry'
				children: [conversation.UiElement{
					kind:     'h_flex'
					style:    {
						'width': 'full'
						'gap':   '1'
					}
					children: [
						conversation.UiElement{ kind: 'label', text: 'Open Project Rules' },
						conversation.UiElement{
							kind:  'label'
							text:  '(AGENTS.md)'
							style: {
								'color': 'muted'
								'size':  'small'
							}
						},
					]
				}]
				actions:  [ui_action('open_project_rules', {
					'workspace': panel.workspace.clone()
				})]
			}
		}
		menu.children << ui_menu_separator()
		menu.children << ui_menu_entry('Profiles', ui_action('dispatch_window_action', {
			'action': 'ManageProfiles'
		}))
	}
	menu.children << ui_menu_entry('Settings', ui_action('open_configuration', {}))
	menu.children << ui_menu_separator()
	menu.children << ui_menu_entry('Toggle Threads Sidebar', ui_action('dispatch_window_action', {
		'action': 'ToggleWorkspaceSidebar'
	}))
	if has_auth_methods || supports_logout || auth_status != none {
		menu.children << ui_menu_separator()
	}
	if receiver := auth_status {
		connection_id := receiver.connection.id.clone()
		mut labels := cx.ui.account_labels[connection_id] or {
			status := cx.ui.account_status[connection_id] or { AccountStatusSnapshot{} }
			created := new_agent_account_labels(status, mut cx)
			cx.effect(conversation.HostEffect{
				kind:    'attach_agent_account_status_receiver'
				task_id: created.watch_id
				payload: {
					'connection': connection_id.clone()
				}
			})
			created
		}
		if status := cx.ui.account_status[connection_id] { labels.status = status.clone() }
		menu.children << labels.render()
		cx.ui.account_labels[connection_id.clone()] = labels
		cx.ui.account_label_owners[connection_id.clone()] = panel.id.clone()
	}
	if has_auth_methods {
		menu.children << ui_menu_entry('Reauthenticate', ui_action('reauthenticate_agent', {}))
	}
	if supports_logout { menu.children << ui_menu_entry('Log Out', ui_action('logout_agent', {})) }
	if current := view {
		menu.children << ui_menu_entry('Reload Agent', ui_action('reload_captured_agent', {
			'conversation': current.entity_id.clone()
		}))
	}
	mut trigger := ui_button('agent-options-menu', '', 'ellipsis', ui_action('toggle_options_menu', {}))
	trigger.tooltip = 'Toggle Agent Menu'
	trigger.style['tooltip_action'] = 'ToggleOptionsMenu'
	trigger.style['tooltip_context'] = focus_handle
	return conversation.UiElement{
		kind:     'popover_menu'
		id:       'agent-options-menu'
		style:    {
			'anchor': 'top_right'
			'open':   panel.ui_state.options_menu_open.str()
		}
		children: [trigger, menu]
	}
}

// agent_panel.rs:5981
pub fn (panel &AgentPanel) render_no_project_state(cx &PanelContext) conversation.UiElement {
	return conversation.UiElement{
		kind:    'project_empty_state'
		text:    'Agent Panel'
		style:   {
			'focus_handle':        panel.focus_handle.clone()
			'key_binding_action':  'workspace.Open'
			'key_binding_context': panel.focus_handle.clone()
		}
		actions: [ui_action('empty_state_open_project', {}), ui_action('empty_state_clone_repo', {})]
	}
}

fn ui_external_agent_items(panel &AgentPanel, cx &PanelContext) []UiAgentSnapshot {
	mut items := cx.ui.external_agents.clone()
	for id in panel.project.agent_server_order {
		mut exists := false
		for item in items {
			if item.id == id {
				exists = true
				break
			}
		}
		if !exists && id != 'zed' {
			items << UiAgentSnapshot{ id: id.clone() }
		}
	}
	for mut item in items {
		if name := panel.project.model.agent_server_store.display_names[item.id] {
			item.display_name = name.clone()
		}
		if name := panel.project.agent_server_display_names[item.id] {
			item.display_name = name.clone()
		}
		if icon := panel.project.model.agent_server_store.icons[item.id] {
			item.icon_path = icon.clone()
		}
		if icon := panel.project.model.agent_server_store.registry_icons[item.id] {
			item.registry_icon_path = icon.clone()
		}
	}
	items.sort_with_compare(fn (a &UiAgentSnapshot, b &UiAgentSnapshot) int {
		aname := (a.display_name or { a.registry_display_name or { a.id } }).to_lower()
		bname := (b.display_name or { b.registry_display_name or { b.id } }).to_lower()
		return if aname < bname {
			-1
		} else if aname > bname {
			1
		} else {
			0
		}
	})
	return items
}

// The new-thread menu's closures capture the selected agent and workspace.
fn (panel &AgentPanel) render_new_thread_menu(showing_terminal bool, supports_terminal bool, mut cx PanelContext) conversation.UiElement {
	mut native_entry := ui_menu_entry('Zed Agent', ui_action('select_native_agent', {
		'workspace': panel.workspace.clone()
	}))
	native_entry.style['icon'] = 'zed_agent'
	native_entry.style['icon_color'] = 'muted'
	if !showing_terminal && panel.selected_agent.is_native() {
		native_entry.style['shortcut_action'] = 'NewThread'
	}
	mut menu := conversation.UiElement{
		kind:     'context_menu'
		style:    {
			'context': panel.focus_handle.clone()
		}
		children: [native_entry]
	}
	if supports_terminal {
		mut terminal := ui_menu_entry('Terminal', ui_action('new_terminal_for_workspace', {
			'workspace': panel.workspace.clone()
		}))
		terminal.style['icon'] = 'terminal'
		terminal.style['icon_color'] = 'muted'
		terminal.style['shortcut_action'] = if showing_terminal {
			'NewThread'
		} else {
			'NewTerminalThread'
		}
		menu.children << terminal
	}
	items := ui_external_agent_items(panel, &cx)
	if items.len > 0 {
		menu.children << ui_menu_separator()
		menu.children << ui_menu_header('External Agents')
	}
	mut via_collab := false
	if workspace := cx.workspaces[panel.workspace] {
		if workspace.available { via_collab = workspace.project.via_collab }
	}
	for item in items {
		label := item.display_name or { item.registry_display_name or { item.id.clone() } }
		mut entry := ui_menu_entry(label, ui_action('new_external_agent_thread', {
			'workspace': panel.workspace.clone()
			'agent':     item.id.clone()
		}))
		if icon := item.icon_path {
			entry.style['custom_icon_svg'] = icon.clone()
		} else if icon := item.registry_icon_path {
			entry.style['custom_icon_svg'] = icon.clone()
		} else {
			entry.style['icon'] = 'sparkle'
		}
		entry.style['icon_color'] = 'muted'
		entry.style['disabled'] = via_collab.str()
		if !showing_terminal && panel.selected_agent.kind == .external && panel.selected_agent.external_id == item.id {
			entry.style['shortcut_action'] = 'NewThread'
		}
		menu.children << entry
	}
	menu.children << ui_menu_separator()
	mut add := ui_menu_entry('Add More Agents', ui_action('dispatch_window_action', {
		'action': 'AcpRegistry'
	}))
	add.style['icon'] = 'plus'
	add.style['icon_color'] = 'muted'
	menu.children << add
	mut trigger := ui_button('new_thread_menu_btn', '', 'plus', ui_action('toggle_new_thread_menu', {}))
	trigger.tooltip = 'New Thread…'
	trigger.style['tooltip_action'] = 'ToggleNewThreadMenu'
	trigger.style['tooltip_context'] = panel.focus_handle.clone()
	return conversation.UiElement{
		kind:     'popover_menu'
		id:       'new_thread_menu'
		style:    {
			'anchor': 'top_right'
			'open':   panel.ui_state.new_thread_menu_open.str()
		}
		children: [trigger, menu]
	}
}
