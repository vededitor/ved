// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation
import modules.agent.acp.acpthread

// agent_panel.rs:5274
pub fn (mut panel AgentPanel) ensure_thread_initialized(mut window conversation.Window, mut cx PanelContext) {
	if panel.base_view.kind != .uninitialized { return }
	if panel.pending_terminal_spawn != none { return }
	if panel.should_create_terminal_for_new_entry(&cx) {
		terminal_id := new_terminal_id().str()
		panel.pending_terminal_spawn = terminal_id.clone()
		request_id := cx.allocate_task_id()
		panel.ui_state.pending_initial_terminals[request_id] = UiInitialTerminalRequest{ terminal_id: terminal_id.clone(), window: window.id.clone() }
		cx.ui_effect(PanelUiEffect{ kind: .defer_initial_terminal, task_id: request_id, window: window.id.clone(), value: terminal_id })
	} else {
		panel.activate_draft(false, .agent_panel, mut window, mut cx)
	}
}

pub fn (mut panel AgentPanel) complete_deferred_initial_terminal(request_id u64, mut window conversation.Window, mut cx PanelContext) ! {
	request := panel.ui_state.pending_initial_terminals[request_id] or { return error('Unknown initial terminal deferred action') }
	if request.window != window.id {
		return error('Initial terminal deferred action belongs to another window')
	}
	panel.ui_state.pending_initial_terminals.delete(request_id)
	pending := panel.pending_terminal_spawn or { return }
	if panel.base_view.kind == .uninitialized && pending == request.terminal_id && panel.should_create_terminal_for_new_entry(&cx) {
		panel.create_initial_terminal(request.terminal_id.clone(), .agent_panel, mut window, mut cx)
	} else if pending == request.terminal_id {
		panel.pending_terminal_spawn = none
	}
}

// agent_panel.rs:5303
pub fn (mut panel AgentPanel) create_initial_terminal(terminal_id string, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	if !panel.supports_terminal(&cx) {
		if pending := panel.pending_terminal_spawn {
			if pending == terminal_id { panel.pending_terminal_spawn = none }
		}
		return
	}
	working_directory := panel.terminal_working_directory(none, &cx)
	panel.spawn_initial_terminal(terminal_id, working_directory, source, mut window, mut cx)
}

// agent_panel.rs:5321; cfg(not(test)) production branch.
pub fn (mut panel AgentPanel) spawn_initial_terminal(terminal_id string, working_directory ?string, source AgentThreadSource, mut window conversation.Window, mut cx PanelContext) {
	panel.spawn_terminal(terminal_id, working_directory, none, none, none, true, false, true, source, mut window, mut cx)
}

// agent_panel.rs:5374
pub fn (panel &AgentPanel) destination_has_meaningful_state(cx &PanelContext) bool {
	if panel.retained_threads.len > 0 || panel.terminals.len > 0 { return true }
	match panel.base_view.kind {
		.uninitialized { return false }
		.terminal { return true }
		.agent_thread {
			thread_view := panel.base_view.conversation.root_thread_view() or { return false }
			if thread_view.thread.entries.len > 0 { return true }
			if draft := thread_view.thread.draft_prompt() {
				if draft.len > 0 { return true }
			}
			return !thread_view.message_editor.is_empty()
		}
	}
}

// agent_panel.rs:5412
pub fn (panel &AgentPanel) active_initial_content(cx &PanelContext) ?conversation.AgentInitialContent {
	thread_view := panel.active_thread_view(cx) or { return none }
	mut blocks := []acpthread.AcpContentBlock{}
	if saved := thread_view.thread.draft_prompt() {
		if saved.len > 0 { blocks = saved.clone() }
	}
	if blocks.len == 0 {
		blocks = thread_view.message_editor.draft.clone()
		if blocks.len == 0 && thread_view.message_editor.text != '' {
			blocks << acpthread.acp_text(thread_view.message_editor.text.clone())
		}
	}
	if blocks.len == 0 { return none }
	return conversation.AgentInitialContent{ kind: .content_block, content: blocks, auto_submit: false }
}

// agent_panel.rs:5436
pub fn source_panel_initialization(source_workspace string, cx &PanelContext) ?SourcePanelInitialization {
	if !cx.ui_workspace_live(source_workspace) { return none }
	if panel_id := cx.threads.workspace_panel_ids[source_workspace] {
		if source_panel := cx.panels[panel_id] {
			return SourcePanelInitialization{ agent: source_panel.restorable_agent_selection(cx), initial_content: source_panel.active_initial_content(cx) }
		}
	}
	for _, source_panel in cx.panels {
		if source_panel.workspace == source_workspace {
			return SourcePanelInitialization{ agent: source_panel.restorable_agent_selection(cx), initial_content: source_panel.active_initial_content(cx) }
		}
	}
	return none
}

// agent_panel.rs:5449
pub fn (mut panel AgentPanel) initialize_from_source_workspace_if_needed(source_workspace string, mut window conversation.Window, mut cx PanelContext) bool {
	if !panel.has_open_project(&cx) || panel.destination_has_meaningful_state(&cx) { return false }
	initialization := source_panel_initialization(source_workspace, &cx) or { return false }
	mut initialized := false
	if panel.selected_agent != initialization.agent {
		panel.selected_agent = initialization.agent.clone()
		panel.serialize(mut cx)
		initialized = true
	}
	if initial_content := initialization.initial_content {
		thread_view := panel.create_agent_thread_with_server(initialization.agent.clone(), none, none, none, none, initial_content.clone(), none, .agent_panel, mut window, mut cx)
		panel.draft_thread = thread_view.conversation_view
		panel.observe_draft_editor(thread_view.conversation_view, mut cx)
		panel.set_base_view(base_view_from_thread(thread_view), false, mut window, mut cx)
		return true
	}
	mut active_is_draft := false
	if panel.base_view.kind == .agent_thread {
		if draft := panel.draft_thread {
			active_is_draft = draft.entity_id == panel.base_view.conversation.entity_id
		}
	}
	if initialized && active_is_draft {
		panel.activate_draft(false, .agent_panel, mut window, mut cx)
	} else if initialized {
		cx.notify()
	}
	return initialized
}
