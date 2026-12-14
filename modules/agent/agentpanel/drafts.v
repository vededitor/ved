// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.acp.acpthread
import modules.agent.conversation

// agent_panel.rs:1745
pub fn (panel &AgentPanel) selected_agent(_ &PanelContext) Agent {
	if panel.project.conversation_project().via_collab { return Agent{ kind: .native } }
	return panel.selected_agent.clone()
}

// agent_panel.rs:1753
pub fn (panel &AgentPanel) should_restore_agent(agent &Agent, cx &PanelContext) bool {
	return agent.is_native() || panel.project.conversation_project().via_remote_server
		|| agent.external_id in cx.threads.installed_agents
}

// agent_panel.rs:1763
pub fn (panel &AgentPanel) restorable_agent_selection(cx &PanelContext) Agent {
	agent := panel.selected_agent(cx)
	if panel.should_restore_agent(&agent, cx) { return agent }
	return Agent{ kind: .native }
}

pub fn (panel &AgentPanel) draft_view() ?&conversation.ConversationView {
	if view := panel.draft_thread { return view }
	return none
}

// agent_panel.rs:1853
pub fn (mut panel AgentPanel) clear_base_view(mut window conversation.Window, mut cx PanelContext) {
	old := panel.base_view
	panel.base_view = BaseView{}
	panel.retain_running_thread(old, mut cx)
	panel.activate_draft(false, .agent_panel, mut window, mut cx)
	panel.serialize(mut cx)
	cx.emit(AgentPanelEvent{ kind: .active_view_changed })
	cx.notify()
}

// agent_panel.rs:1862
pub fn (mut panel AgentPanel) new_thread(mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	panel.new_thread_with_workspace(none, mut window, mut cx)
}

// agent_panel.rs:1870
pub fn (mut panel AgentPanel) new_thread_with_workspace(workspace ?PanelWorkspace, mut window conversation.Window, mut cx PanelContext) {
	if panel.should_create_terminal_for_new_entry(&cx) {
		panel.new_terminal(workspace, .agent_panel, mut window, mut cx)
	} else {
		panel.activate_new_thread(true, .agent_panel, mut window, mut cx)
	}
}

// agent_panel.rs:1883
pub fn (mut panel AgentPanel) activate_new_thread(focus bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	panel.set_last_created_entry_kind_from_user_action(.thread, mut cx)
	if draft := panel.draft_view() { panel.reset_empty_thread_only_draft(draft, mut cx) }
	if draft := panel.draft_view() {
		if panel.active_thread_is_draft(&cx) && !panel.active_view_is_new_draft(&cx)
			&& draft.agent_key() == panel.selected_agent.connection_key() {
			panel.set_base_view(BaseView{ kind: .agent_thread, conversation: draft }, focus, mut window, mut cx)
			return
		}
	}
	if draft := panel.draft_view() {
		if panel.draft_has_content(draft, &cx) {
			panel.draft_thread = none
			panel.replace_draft_observation(none, mut cx)
			panel.insert_retained_thread(draft.thread_id.clone(), draft, mut cx)
		} else if draft.agent_key() != panel.selected_agent.connection_key() {
			delete_thread_metadata(draft.thread_id, mut cx)
			panel.draft_thread = none
			panel.replace_draft_observation(none, mut cx)
		}
	}
	panel.activate_draft(focus, source, mut window, mut cx)
}

// agent_panel.rs:1940. reset_to_defaults belongs to the external native agent
// module; its explicit request preserves asynchronous host ownership.
pub fn (panel &AgentPanel) reset_empty_thread_only_draft(view &conversation.ConversationView, mut cx PanelContext) {
	if panel.draft_has_content(view, &cx) { return }
	if mut native := view.as_native_thread(&cx.conv) {
		if defaults := cx.threads.native_defaults[native.session_id] {
			if model := defaults.model {
				native.profile = defaults.profile.clone()
				native.model = model.clone()
				native.downgraded = defaults.downgraded
				native.thread_only = false
				cx.notify()
			}
		}
		cx.effect(conversation.HostEffect{ kind: 'native_reset_to_defaults', session_id: native.session_id.clone() })
	}
}

// agent_panel.rs:1954
pub fn (panel &AgentPanel) draft_has_content(view &conversation.ConversationView, cx &PanelContext) bool {
	if view.has_pending_selections() || view.has_saved_input() { return true }
	if active := view.active_thread() {
		if !active.message_editor.is_empty() { return true }
	}
	if root := view.root_thread(&cx.conv) {
		if !root.is_draft_thread() { return true }
		if blocks := root.draft_prompt() { return blocks.len > 0 }
	}
	return false
}

// agent_panel.rs:1980
pub fn (mut panel AgentPanel) restore_new_draft(thread_id string, mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	if active := panel.active_conversation_view() {
		if active.thread_id == thread_id {
			panel.observe_draft_editor(active, mut cx)
			panel.draft_thread = active
			return
		}
	}
	metadata := thread_metadata(thread_id, &cx) or { return }
	if !metadata.is_draft() { return }
	mut agent := Agent{ kind: .native }
	if !panel.project.conversation_project().via_collab {
		stored := agent_from_id(metadata.agent_id)
		agent = if panel.should_restore_agent(&stored, &cx) {
			stored
		} else {
			panel.restorable_agent_selection(&cx)
		}
	}
	mut initial := ?conversation.AgentInitialContent(none)
	if blocks := cx.threads.draft_prompts[thread_id] {
		initial = conversation.AgentInitialContent{ kind: .content_block, content: blocks.clone(), auto_submit: false }
	}
	created := panel.create_agent_thread_with_server(agent, none, thread_id.clone(), metadata.folder_paths.clone(), metadata.title, initial, none, .agent_panel, mut window, mut cx)
	panel.observe_draft_editor(created.conversation_view, mut cx)
	panel.draft_thread = created.conversation_view
}

// agent_panel.rs:2051
pub fn (mut panel AgentPanel) new_external_agent_thread(agent Agent, mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	panel.selected_agent = agent.clone()
	panel.activate_new_thread(true, .agent_panel, mut window, mut cx)
}

// agent_panel.rs:2065
pub fn (mut panel AgentPanel) set_selected_agent_and_persist(agent Agent, mut cx PanelContext) {
	if panel.selected_agent != agent {
		panel.selected_agent = agent.clone()
		panel.serialize(mut cx)
	}
	if panel.thread_state.persist_selected_agent_task != 0 {
		cx.root.write_requests.delete(panel.thread_state.persist_selected_agent_task)
		cx.effect(conversation.HostEffect{ kind: 'cancel_task', task_id: panel.thread_state.persist_selected_agent_task })
	}
	panel.thread_state.persist_selected_agent_task = write_global_last_used_agent(agent, mut cx)
}

// agent_panel.rs:2079
pub fn (mut panel AgentPanel) select_agent(agent Agent, mut window conversation.Window, mut cx PanelContext) {
	if panel.project.conversation_project().via_collab && !agent.is_native() { return }
	mut showing_new_draft := false
	if active := panel.active_conversation_view() {
		if draft := panel.draft_view() { showing_new_draft = active.entity_id == draft.entity_id }
		if showing_new_draft {
			panel.set_selected_agent_and_persist(agent, mut cx)
			panel.activate_draft(false, .agent_panel, mut window, mut cx)
			cx.notify()
		}
	}
}

// agent_panel.rs:3085
pub fn (panel &AgentPanel) ensure_native_agent_connection(mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	agent := Agent{ kind: .native }
	server := agent.server()
	cx.effect(conversation.HostEffect{
		kind:    'connection_store.request_connection'
		payload: {
			'connection_key': agent.connection_key()
			'server_id':      server.id.clone()
			'thread_store':   panel.thread_store.id.clone()
			'fs':             panel.fs.clone()
			'panel_id':       panel.id.clone()
		}
	})
	// request_connection installs an entry immediately; its connection future
	// remains pending until the host supplies the actual connection result.
	if cx.ui.native_connection_entry == none {
		cx.ui.native_connection_entry = UiNativeConnectionEntry{ key: agent.connection_key() }
	}
}

// agent_panel.rs:3101
pub fn (mut panel AgentPanel) activate_draft(focus bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	draft := panel.ensure_draft(source, mut window, mut cx)
	if active := panel.active_conversation_view() {
		if active.entity_id == draft.entity_id {
			if focus { window.focus(panel.activation_focus_handle(&cx), mut cx.conv) }
			return
		}
	}
	panel.set_base_view(BaseView{ kind: .agent_thread, conversation: draft }, focus, mut window, mut cx)
}

// agent_panel.rs:3131
pub fn (mut panel AgentPanel) ensure_draft(source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) &conversation.ConversationView {
	desired := panel.selected_agent(&cx)
	if draft := panel.draft_view() {
		agent_matches := draft.agent_key() == desired.connection_key()
		mut has_editor_content := false
		if root := draft.root_thread_view() {
			has_editor_content = !root.message_editor.is_empty()
		}
		mut draft_is_active := false
		if active := panel.active_conversation_view() {
			draft_is_active = active.entity_id == draft.entity_id
		}
		if agent_matches || has_editor_content || draft.has_pending_selections() || !draft_is_active {
			return draft
		}
		delete_thread_metadata(draft.thread_id, mut cx)
		panel.draft_thread = none
		panel.replace_draft_observation(none, mut cx)
	}
	created := panel.create_agent_thread_with_server(desired, none, none, none, none, none, none, source, mut window, mut cx)
	panel.draft_thread = created.conversation_view
	panel.observe_draft_editor(created.conversation_view, mut cx)
	return created.conversation_view
}

// agent_panel.rs:3199
pub fn (mut panel AgentPanel) observe_draft_editor(view &conversation.ConversationView, mut cx PanelContext) {
	mut observation := ThreadObservation{ id: cx.allocate_task_id(), kind: .conversation, view_id: view.entity_id.clone(), thread_id: view.thread_id.clone() }
	if root := view.root_thread(&cx.conv) {
		observation.kind = .root_thread
		observation.session_id = root.session_id()
	}
	panel.replace_draft_observation(observation, mut cx)
}

fn (mut panel AgentPanel) replace_draft_observation(observation ?ThreadObservation, mut cx PanelContext) {
	if old := panel.thread_state.draft_observation { cancel_thread_observation(&old, mut cx) }
	panel.thread_state.draft_observation = observation
	if current := panel.thread_state.draft_observation {
		request_thread_observation(&current, 'draft', mut cx)
	}
}

// agent_panel.rs:3237
pub fn (mut panel AgentPanel) observe_active_draft_for_empty_editor(view &conversation.ConversationView, mut cx PanelContext) {
	if draft := panel.draft_view() {
		if view.thread_id == draft.thread_id {
			panel.replace_active_draft_observation(none, mut cx)
			return
		}
	}
	root := view.root_thread(&cx.conv) or {
		panel.replace_active_draft_observation(none, mut cx)
		return
	}
	if !root.is_draft_thread() {
		panel.replace_active_draft_observation(none, mut cx)
		return
	}
	active := view.active_thread() or {
		panel.replace_active_draft_observation(none, mut cx)
		return
	}
	observation := ThreadObservation{ id: cx.allocate_task_id(), kind: .editor, view_id: view.entity_id.clone(), session_id: active.session_id.clone(), thread_id: view.thread_id.clone(), focus_handle: active.message_editor.focus_handle.clone() }
	panel.replace_active_draft_observation(observation, mut cx)
}

fn (mut panel AgentPanel) replace_active_draft_observation(observation ?ThreadObservation, mut cx PanelContext) {
	if old := panel.thread_state.active_draft_observation {
		cancel_thread_observation(&old, mut cx)
	}
	panel.thread_state.active_draft_observation = observation
	if current := panel.thread_state.active_draft_observation {
		request_thread_observation(&current, 'active_draft_editor', mut cx)
	}
}

// agent_panel.rs:3298
pub fn (mut panel AgentPanel) try_make_empty_draft_ephemeral(view &conversation.ConversationView, mut cx PanelContext) bool {
	root := view.root_thread(&cx.conv) or { return false }
	if !root.is_draft_thread() { return false }
	mut is_empty := false
	if active := view.active_thread() {
		is_empty = active.message_editor.is_empty()
	} else {
		is_empty = !panel.draft_has_content(view, &cx)
	}
	if !is_empty { return false }
	panel.remove_retained_thread(view.thread_id)
	panel.flush_cancelled_thread_observations(mut cx)
	panel.set_ephemeral_draft(view, mut cx)
	return true
}

// agent_panel.rs:3333
pub fn (mut panel AgentPanel) set_ephemeral_draft(view &conversation.ConversationView, mut cx PanelContext) {
	if old := panel.draft_view() {
		if old.thread_id != view.thread_id { delete_thread_metadata(old.thread_id, mut cx) }
		panel.draft_thread = none
		panel.replace_draft_observation(none, mut cx)
	}
	panel.draft_thread = view
	panel.observe_draft_editor(view, mut cx)
	panel.serialize(mut cx)
}

// agent_panel.rs:3459
pub fn (panel &AgentPanel) ephemeral_draft_thread_id(cx &PanelContext) ?string {
	draft := panel.draft_view()?
	root := draft.root_thread(&cx.conv)?
	if root.is_draft_thread() { return draft.thread_id.clone() }
	return none
}

// agent_panel.rs:4880
pub fn (panel &AgentPanel) active_view_is_new_draft(cx &PanelContext) bool {
	draft := panel.draft_view() or { return false }
	root := draft.root_thread(&cx.conv) or { return false }
	active := panel.active_conversation_view() or { return false }
	return root.is_draft_thread() && active.entity_id == draft.entity_id
}

// agent_panel.rs:4892
pub fn (panel &AgentPanel) active_thread_is_draft(cx &PanelContext) bool {
	root := panel.active_agent_thread(cx) or { return false }
	return root.is_draft_thread()
}

// Retains the exact ACP blocks even when the editor displays a read-only
// substitute for a prompt with unsupported media.
fn draft_blocks_for_view(view &conversation.ConversationView, cx &PanelContext) ?[]acpthread.AcpContentBlock {
	root := view.root_thread_view()?
	if root.message_editor.read_only {
		return root.thread.draft_prompt() or { []acpthread.AcpContentBlock{} }
	}
	if root.message_editor.draft.len == 0 && root.message_editor.contents_text() != '' {
		return [acpthread.acp_text(root.message_editor.contents_text())]
	}
	return root.message_editor.draft.clone()
}
