// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.acp.acpthread
import modules.agent.conversation
import rand

pub fn thread_metadata(id string, cx &PanelContext) ?ThreadMetadata {
	if !cx.threads.metadata_store_available { return none }
	if metadata := cx.threads.metadata[id] { return metadata.clone() }
	return none
}

pub fn thread_metadata_by_session(session_id string, cx &PanelContext) ?ThreadMetadata {
	if !cx.threads.metadata_store_available { return none }
	for _, metadata in cx.threads.metadata {
		if id := metadata.session_id {
			if id == session_id { return metadata.clone() }
		}
	}
	return none
}

fn delete_thread_metadata(id string, mut cx PanelContext) {
	cx.threads.metadata.delete(id)
	cx.effect(conversation.HostEffect{
		kind:    'thread_metadata.delete'
		payload: {
			'thread_id': id.clone()
		}
	})
}

// agent_panel.rs:1772
pub fn (mut panel AgentPanel) open_thread(session_id string, work_dirs ?[]string, title ?string, mut window conversation.Window, mut cx PanelContext) {
	if metadata := thread_metadata_by_session(session_id, &cx) {
		panel.load_agent_thread(Agent{}, metadata.thread_id, work_dirs, title, true, .agent_panel, mut window, mut cx)
	} else {
		panel.external_thread_by_session(Agent{}, session_id, work_dirs, title, true, .agent_panel, mut window, mut cx)
	}
}

// agent_panel.rs:1814
pub fn (mut panel AgentPanel) external_thread_by_session(agent Agent, session_id string, work_dirs ?[]string, title ?string, focus bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	created := panel.create_agent_thread_with_server_for_external_session(agent, none, session_id, work_dirs, title, none, source, mut window, mut cx)
	panel.set_base_view(base_view_from_thread(created), focus, mut window, mut cx)
}

// agent_panel.rs:1831
pub fn (panel &AgentPanel) context_server_registry() string {
	return panel.context_server_registry.clone()
}

// agent_panel.rs:1835
pub fn is_visible(workspace string, cx &PanelContext) bool {
	panel_id := cx.threads.workspace_panel_ids[workspace] or { return false }
	for visible_id in cx.threads.visible_dock_panel_ids[workspace] {
		if visible_id == panel_id { return true }
	}
	return false
}

// agent_panel.rs:3356
pub fn (mut panel AgentPanel) create_thread_with_options(options CreateThreadOptions, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) string {
	mut agent := panel.selected_agent.clone()
	mut override_used := false
	if panel.project.via_collab {
		agent = Agent{}
	} else if override_agent := options.agent {
		agent = override_agent.clone()
		override_used = true
	}
	mut saved_selected := ?Agent(none)
	if override_used { saved_selected = panel.selected_agent.clone() }
	created := panel.create_agent_thread_with_server(agent, none, none, options.work_dirs, options.title, options.initial_content, options.model, source, mut window, mut cx)
	if original := saved_selected { panel.set_selected_agent_and_persist(original, mut cx) }
	id := created.conversation_view.thread_id.clone()
	panel.insert_retained_thread(id.clone(), created.conversation_view, mut cx)
	return id
}

// agent_panel.rs:3399
pub fn (panel &AgentPanel) active_thread_id(_ &PanelContext) ?string {
	if panel.base_view.kind == .agent_thread {
		return panel.base_view.conversation.thread_id.clone()
	}
	return none
}

// agent_panel.rs:3408
pub fn (mut panel AgentPanel) remove_thread(id string, mut window conversation.Window, mut cx PanelContext) {
	panel.remove_thread_internal(id, true, mut window, mut cx)
}

// agent_panel.rs:3415
pub fn (mut panel AgentPanel) remove_thread_without_activating_draft(id string, mut window conversation.Window, mut cx PanelContext) {
	panel.remove_thread_internal(id, false, mut window, mut cx)
}

// agent_panel.rs:3424
pub fn (mut panel AgentPanel) remove_thread_internal(id string, activate_draft_after_remove bool, mut window conversation.Window, mut cx PanelContext) {
	panel.remove_retained_thread(id)
	panel.flush_cancelled_thread_observations(mut cx)
	delete_thread_metadata(id, mut cx)
	if draft := panel.draft_view() {
		if draft.thread_id == id {
			panel.draft_thread = none
			panel.replace_draft_observation(none, mut cx)
		}
	}
	if active_id := panel.active_thread_id(&cx) {
		if active_id == id {
			panel.base_view = BaseView{}
			if activate_draft_after_remove {
				panel.activate_draft(false, .agent_panel, mut window, mut cx)
			} else {
				panel.refresh_base_view_subscriptions(mut window, mut cx)
			}
			panel.serialize(mut cx)
			cx.emit(AgentPanelEvent{ kind: .active_view_changed })
			cx.notify()
		}
	}
}

// agent_panel.rs:3513
pub fn (panel &AgentPanel) editor_text(thread_id string, cx &PanelContext) ?string {
	snapshot := panel.editor_text_if_in_memory(thread_id, cx)?
	return snapshot.text
}

fn (panel &AgentPanel) draft_or_open_conversation(thread_id string) ?&conversation.ConversationView {
	if retained := panel.retained_threads[thread_id] { return retained }
	if draft := panel.draft_view() {
		if draft.thread_id == thread_id { return draft }
	}
	if active := panel.active_conversation_view() {
		if active.thread_id == thread_id { return active }
	}
	return none
}

// agent_panel.rs:3517
pub fn (panel &AgentPanel) editor_text_if_in_memory(thread_id string, _ &PanelContext) ?EditorTextSnapshot {
	view := panel.draft_or_open_conversation(thread_id)?
	root := view.root_thread_view()?
	text := root.message_editor.contents_text()
	if root.message_editor.is_empty() { return EditorTextSnapshot{} }
	return EditorTextSnapshot{ text: text }
}

// agent_panel.rs:3543
pub fn (panel &AgentPanel) draft_prompt_blocks_if_in_memory(thread_id string, cx &PanelContext) ?[]acpthread.AcpContentBlock {
	view := panel.draft_or_open_conversation(thread_id)?
	return draft_blocks_for_view(view, cx)
}

// agent_panel.rs:3590. The spawn continuation is exposed by
// complete_summary_thread_open; hosts schedule it on the original window.
pub fn (mut panel AgentPanel) new_native_agent_thread_from_summary(session_id string, mut window conversation.Window, mut cx PanelContext) {
	initial := initial_content_for_thread_summary(session_id, &cx) or {
		cx.log_error('No session found for summarization with id ${session_id}')
		return
	}
	id := cx.allocate_task_id()
	panel.thread_state.pending_summary_opens[id] = SummaryOpenRequest{ task_id: id, initial_content: initial }
	cx.effect(conversation.HostEffect{
		kind:    'defer_summary_thread_open'
		task_id: id
		payload: {
			'panel_id': panel.id.clone()
			'window':   window.id.clone()
		}
	})
}

pub fn (mut panel AgentPanel) complete_summary_thread_open(task_id u64, failure ?string, mut window conversation.Window, mut cx PanelContext) {
	request := panel.thread_state.pending_summary_opens[task_id] or { return }
	panel.thread_state.pending_summary_opens.delete(task_id)
	if reason := failure {
		cx.log_error(reason.clone())
		return
	}
	if !panel.thread_callbacks_live(&cx) { return }
	panel.external_thread(Agent{}, none, none, none, request.initial_content, true, .agent_panel, mut window, mut cx)
}

// agent_panel.rs:3622
pub fn initial_content_for_thread_summary(session_id string, cx &PanelContext) ?conversation.AgentInitialContent {
	entry := cx.threads.native_entries[session_id] or { return none }
	mut title := entry.title.clone()
	if metadata := thread_metadata_by_session(session_id, cx) {
		if saved_title := metadata.title() { title = saved_title.clone() }
	}
	return conversation.AgentInitialContent{ kind: .thread_summary, session_id: entry.session_id.clone(), title: title }
}

// agent_panel.rs:3642
pub fn (mut panel AgentPanel) external_thread(agent_choice ?Agent, resume_thread_id ?string, work_dirs ?[]string, title ?string, initial_content ?conversation.AgentInitialContent, focus bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	if resume_thread_id == none && !panel.has_open_project(&cx) { return }
	agent := agent_choice or { panel.selected_agent(&cx) }
	created := panel.create_agent_thread_with_server(agent, none, resume_thread_id, work_dirs, title, initial_content, none, source, mut window, mut cx)
	panel.set_base_view(base_view_from_thread(created), focus, mut window, mut cx)
}

// agent_panel.rs:4575
pub fn (panel &AgentPanel) migrate_agent_server_from_extensions(id string, mut cx PanelContext) {
	cx.effect(conversation.HostEffect{
		kind:    'agent_server_store.migrate_agent_server_from_extensions'
		payload: {
			'agent_id':   id
			'project_id': panel.project.id.clone()
			'fs':         panel.fs.clone()
		}
	})
}

// agent_panel.rs:4583
pub fn (mut panel AgentPanel) new_agent_thread_with_external_source_prompt(prompt ?string, mut window conversation.Window, mut cx PanelContext) {
	mut initial := ?conversation.AgentInitialContent(none)
	if text := prompt {
		initial = conversation.AgentInitialContent{ kind: .from_external_source, external_source_prompt: text.clone() }
	}
	panel.external_thread(none, none, none, none, initial, true, .agent_panel, mut window, mut cx)
}

// agent_panel.rs:4602
pub fn (mut panel AgentPanel) load_agent_thread(agent Agent, thread_id string, work_dirs ?[]string, title ?string, focus bool, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	if cx.threads.metadata_store_available {
		if mut metadata := cx.threads.metadata[thread_id] { metadata.archived = false }
		cx.effect(conversation.HostEffect{
			kind:    'thread_metadata.unarchive'
			payload: {
				'thread_id': thread_id.clone()
			}
		})
	}
	if active := panel.active_conversation_view() {
		if active.thread_id == thread_id {
			cx.emit(AgentPanelEvent{ kind: .active_view_changed })
			return
		}
	}
	if draft := panel.draft_view() {
		if draft.thread_id == thread_id {
			panel.set_base_view(BaseView{ kind: .agent_thread, conversation: draft }, focus, mut window, mut cx)
			return
		}
	}
	if retained := panel.remove_retained_thread(thread_id.clone()) {
		panel.try_make_empty_draft_ephemeral(retained, mut cx)
		panel.set_base_view(BaseView{ kind: .agent_thread, conversation: retained }, focus, mut window, mut cx)
		return
	}
	mut restored_title := title
	mut is_draft := false
	if metadata := thread_metadata(thread_id.clone(), &cx) {
		is_draft = metadata.is_draft()
		if saved := metadata.title { restored_title = saved.clone() }
	}
	mut initial := ?conversation.AgentInitialContent(none)
	if is_draft {
		if blocks := cx.threads.draft_prompts[thread_id] {
			initial = conversation.AgentInitialContent{ kind: .content_block, content: blocks.clone(), auto_submit: false }
		}
	}
	panel.external_thread(agent, thread_id, work_dirs, restored_title, initial, focus, source, mut window, mut cx)
}

// agent_panel.rs:4691
pub fn (mut panel AgentPanel) create_agent_thread_with_server(agent Agent, server_override ?conversation.AgentServer, resume_thread_id ?string, work_dirs ?[]string, title ?string, initial_content ?conversation.AgentInitialContent, model_override ?string, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) AgentThread {
	mut resume_session_id := ?string(none)
	if id := resume_thread_id {
		if metadata := thread_metadata(id, &cx) { resume_session_id = metadata.session_id }
	}
	return panel.create_agent_thread_inner(agent, server_override, resume_thread_id, resume_session_id, work_dirs, title, initial_content, model_override, source, mut window, mut cx)
}

// agent_panel.rs:4723
pub fn (mut panel AgentPanel) create_agent_thread_with_server_for_external_session(agent Agent, server_override ?conversation.AgentServer, resume_session_id string, work_dirs ?[]string, title ?string, initial_content ?conversation.AgentInitialContent, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) AgentThread {
	return panel.create_agent_thread_inner(agent, server_override, none, resume_session_id, work_dirs, title, initial_content, none, source, mut window, mut cx)
}

// agent_panel.rs:4758
pub fn (mut panel AgentPanel) create_agent_thread_inner(agent Agent, server_override ?conversation.AgentServer, resume_thread_id ?string, resume_session_id ?string, work_dirs ?[]string, title ?string, initial_content ?conversation.AgentInitialContent, model_override ?string, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) AgentThread {
	id := resume_thread_id or { rand.uuid_v4() }
	panel.set_selected_agent_and_persist(agent.clone(), mut cx)
	server := server_override or { agent.server() }
	mut store := ?conversation.ThreadStore(none)
	if server.native { store = panel.thread_store.clone() }
	created := conversation.new_conversation_view(conversation.ConversationOptions{
		agent:             server
		connection_store:  panel.connection_store
		connection_key:    agent.connection_key()
		resume_session_id: resume_session_id
		thread_id:         id
		work_dirs:         work_dirs
		title:             title
		initial_content:   initial_content
		workspace:         panel.workspace.clone()
		project:           panel.project.conversation_project()
		thread_store:      store
		source:            source.as_str()
	}, mut window, mut cx.conv)
	observation := ThreadObservation{ id: cx.allocate_task_id(), kind: .conversation, view_id: created.entity_id.clone(), thread_id: created.thread_id.clone() }
	panel.thread_state.conversation_observations[created.entity_id.clone()] = observation.clone()
	request_thread_observation(&observation, 'conversation_entry', mut cx)
	panel.ensure_sibling_host_installed(created, mut window, mut cx)
	if model := model_override {
		panel.thread_state.pending_model_overrides[created.entity_id.clone()] = model.clone()
		cx.effect(conversation.HostEffect{
			kind:    'subscribe_root_thread_updated'
			payload: {
				'view_id':  created.entity_id.clone()
				'panel_id': panel.id.clone()
			}
		})
	}
	return AgentThread{ conversation_view: created }
}

// agent_panel.rs:4854
pub fn (panel &AgentPanel) ensure_sibling_host_installed(view &conversation.ConversationView, mut window conversation.Window, mut cx PanelContext) {
	if !cx.settings.create_thread_tool_enabled { return }
	connection := view.as_native_connection(&cx.conv) or { return }
	cx.threads.sibling_hosts[connection.id.clone()] = panel.id.clone()
	cx.effect(conversation.HostEffect{
		kind:    'native_set_sibling_thread_host'
		payload: {
			'connection_id': connection.id.clone()
			'panel_id':      panel.id.clone()
			'window':        window.id.clone()
		}
	})
}

// agent_panel.rs:4875
pub fn (panel &AgentPanel) active_thread_has_messages(cx &PanelContext) bool {
	root := panel.active_agent_thread(cx) or { return false }
	return root.entries.len > 0
}
