// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.acp.acpthread
import modules.agent.conversation

// agent_panel.rs:4138
pub fn (panel &AgentPanel) workspace_id() ?i64 { return panel.workspace_id }

// agent_panel.rs:4142
pub fn (panel &AgentPanel) retained_threads() &map[string]&conversation.ConversationView {
	return &panel.retained_threads
}

// agent_panel.rs:4146
pub fn (panel &AgentPanel) active_conversation_view() ?&conversation.ConversationView {
	if panel.base_view.kind == .agent_thread { return panel.base_view.conversation }
	return none
}

// agent_panel.rs:4153
pub fn (panel &AgentPanel) visible_conversation_view() ?&conversation.ConversationView {
	surface := panel.visible_surface()
	if surface.kind == .agent_thread { return surface.conversation }
	return none
}

// agent_panel.rs:4160
pub fn (panel &AgentPanel) visible_terminal_view() ?&TerminalView {
	surface := panel.visible_surface()
	if surface.kind == .terminal { return surface.terminal }
	return none
}

// agent_panel.rs:4167
pub fn (mut panel AgentPanel) toggle_terminal_thread_search(mut window conversation.Window, mut cx PanelContext) {
	id := panel.active_terminal_id() or {
		cx.effect(conversation.HostEffect{ kind: 'propagate_action' })
		return
	}
	mut terminal := panel.terminals[id] or {
		cx.effect(conversation.HostEffect{ kind: 'propagate_action' })
		return
	}
	mut search := terminal.search_bar or { TerminalSearchBar{ id: 'terminal-search:${cx.allocate_task_id()}', focus_handle: 'terminal-search-focus:${id}' } }
	search.active_terminal_view_id = terminal.view.id.clone()
	terminal.search_bar = search.clone()
	task_id := cx.allocate_task_id()
	request := ThreadSearchRequest{ task_id: task_id, terminal_id: id.clone(), view_id: terminal.view.id.clone(), search_bar_id: search.id.clone(), window_id: window.id.clone() }
	cx.threads.search_requests[task_id] = request.clone()
	cx.effect(conversation.HostEffect{
		kind:    'terminal_search.set_active_pane_item_and_deploy'
		task_id: task_id
		payload: {
			'terminal_view': request.view_id.clone()
			'search_bar':    request.search_bar_id.clone()
			'window':        request.window_id.clone()
			'action':        'find'
		}
	})
}

pub fn (mut panel AgentPanel) complete_terminal_thread_search(task_id u64, deployed bool, mut cx PanelContext) {
	request := cx.threads.search_requests[task_id] or { return }
	cx.threads.search_requests.delete(task_id)
	if mut terminal := panel.terminals[request.terminal_id] {
		if mut search := terminal.search_bar {
			if search.id == request.search_bar_id {
				search.deployed = deployed
				if deployed { search.visible = true }
				terminal.search_bar = search.clone()
			}
		}
	}
	cx.effect(conversation.HostEffect{
		kind: if deployed {
			'stop_action_propagation'
		} else {
			'propagate_action'
		}
	})
}

// agent_panel.rs:4198
pub fn (panel &AgentPanel) conversation_view_for_id(thread_id string, _ &PanelContext) ?&conversation.ConversationView {
	if retained := panel.retained_threads[thread_id] { return retained }
	if active := panel.active_conversation_view() {
		if active.thread_id == thread_id { return active }
	}
	return none
}

// agent_panel.rs:4214
pub fn (mut panel AgentPanel) regenerate_thread_title(thread_id string, mut cx PanelContext) ThreadTitleRegenerationResult {
	view := panel.conversation_view_for_id(thread_id, &cx) or { return .not_open }
	return regenerate_conversation_thread_title(view, mut cx)
}

// agent_panel.rs:4225
pub fn regenerate_conversation_thread_title(view &conversation.ConversationView, mut cx PanelContext) ThreadTitleRegenerationResult {
	native := view.as_native_thread(&cx.conv) or { return .not_open }
	mut snapshot := cx.threads.native_titles[native.session_id] or { NativeTitleSnapshot{} }
	if snapshot.generating { return .already_generating }
	if !snapshot.has_summarization_model { return .no_model }
	if !snapshot.regeneration_accepts { return .already_generating }
	snapshot.generating = true
	snapshot.error = none
	cx.threads.native_titles[native.session_id.clone()] = snapshot
	task_id := cx.allocate_task_id()
	request := ThreadTitleRequest{ task_id: task_id, thread_id: view.parent_id(), session_id: native.session_id.clone() }
	cx.threads.title_requests[task_id] = request.clone()
	cx.effect(conversation.HostEffect{
		kind:       'native_regenerate_title'
		session_id: request.session_id.clone()
		task_id:    task_id
		payload:    {
			'thread_id': request.thread_id.clone()
		}
	})
	return .started
}

// Completes the source's generated-title callback without applying failed
// generations or writing to the title override selected by a user.
pub fn complete_thread_title_regeneration(task_id u64, title ?string, failure ?string, mut cx PanelContext) {
	request := cx.threads.title_requests[task_id] or { return }
	cx.threads.title_requests.delete(task_id)
	mut snapshot := cx.threads.native_titles[request.session_id] or { NativeTitleSnapshot{} }
	snapshot.generating = false
	snapshot.error = failure
	cx.threads.native_titles[request.session_id.clone()] = snapshot
	if reason := failure {
		cx.log_error(reason.clone())
		return
	}
	if generated := title {
		if mut metadata := cx.threads.metadata[request.thread_id] {
			metadata.title = generated.clone()
		}
		cx.effect(conversation.HostEffect{
			kind:    'thread_metadata.set_generated_title'
			payload: {
				'thread_id': request.thread_id.clone()
				'title':     generated.clone()
			}
		})
	}
}

// agent_panel.rs:4250
pub fn (panel &AgentPanel) conversation_views() []&conversation.ConversationView {
	mut views := []&conversation.ConversationView{}
	if active := panel.active_conversation_view() { views << active }
	for _, retained in panel.retained_threads { views << retained }
	return views
}

// agent_panel.rs:4258
pub fn (panel &AgentPanel) active_thread_view(_ &PanelContext) ?&conversation.ThreadView {
	view := panel.active_conversation_view()?
	return view.root_thread_view()
}

// agent_panel.rs:4263
pub fn (panel &AgentPanel) active_agent_thread(cx &PanelContext) ?&acpthread.AcpThread {
	view := panel.active_conversation_view()?
	return view.root_thread(&cx.conv)
}

// agent_panel.rs:4272
pub fn (panel &AgentPanel) is_retained_thread(id string) bool {
	return id in panel.retained_threads
}

// agent_panel.rs:4276
pub fn (mut panel AgentPanel) cancel_thread(thread_id string, mut cx PanelContext) bool {
	for view in panel.conversation_views() {
		if view.thread_id == thread_id {
			if mut root := view.root_thread_view() {
				root.cancel_generation(mut cx.conv)
				return true
			}
		}
	}
	return false
}

// agent_panel.rs:4293
pub fn (panel &AgentPanel) update_thread_work_dirs(mut cx PanelContext) {
	paths := panel.project.default_path_list.clone()
	for mut view in panel.conversation_views() { view.set_work_dirs(paths.clone(), mut cx.conv) }
	if panel.project.via_collab { return }
	mut ids := panel.retained_threads.keys()
	if id := panel.active_thread_id(&cx) { ids << id }
	if ids.len == 0 { return }
	for id in ids {
		if mut metadata := cx.threads.metadata[id] {
			if metadata.archived { continue }
			metadata.worktree_paths = panel.project.worktree_paths.clone()
			metadata.folder_paths = panel.project.worktree_paths.clone()
			metadata.main_worktree_paths = panel.project.main_worktree_paths.clone()
			metadata.delta_clones = panel.project.delta_clones.clone()
			if debug := panel.project.worktree_paths_debug {
				metadata.worktree_paths_debug = debug.clone()
			} else {
				metadata.worktree_paths_debug = none
			}
		}
	}
	cx.effect(conversation.HostEffect{
		kind:    'thread_metadata.update_worktree_paths'
		paths:   panel.project.worktree_paths.clone()
		payload: {
			'thread_ids': ids.join('\n')
			'project_id': panel.project.id.clone()
		}
	})
}

// agent_panel.rs:4328
pub fn (mut panel AgentPanel) retain_running_thread(old_view BaseView, mut cx PanelContext) {
	if old_view.kind != .agent_thread { return }
	view := old_view.conversation
	if draft := panel.draft_view() {
		if draft.entity_id == view.entity_id {
			if panel.draft_has_content(view, &cx) {
				panel.draft_thread = none
				panel.replace_draft_observation(none, mut cx)
				panel.insert_retained_thread(view.thread_id.clone(), view, mut cx)
				panel.cleanup_retained_threads(&cx)
				panel.flush_cancelled_thread_observations(mut cx)
			}
			return
		}
	}
	if view.thread_id in panel.retained_threads { return }
	panel.insert_retained_thread(view.thread_id.clone(), view, mut cx)
	panel.cleanup_retained_threads(&cx)
	panel.flush_cancelled_thread_observations(mut cx)
}

// agent_panel.rs:4358
pub fn (mut panel AgentPanel) insert_retained_thread(thread_id string, view &conversation.ConversationView, mut cx PanelContext) {
	panel.retained_threads[thread_id.clone()] = view
	panel.observe_retained_thread(thread_id, view, mut cx)
}

// agent_panel.rs:4369
pub fn (mut panel AgentPanel) observe_retained_thread(thread_id string, view &conversation.ConversationView, mut cx PanelContext) {
	if previous := panel.thread_state.retained_observations[thread_id] {
		cancel_thread_observation(&previous, mut cx)
	}
	mut observation := ThreadObservation{ id: cx.allocate_task_id(), kind: .conversation, view_id: view.entity_id.clone(), thread_id: thread_id.clone() }
	if root := view.root_thread(&cx.conv) {
		observation.kind = .root_thread
		observation.session_id = root.session_id()
	}
	panel.thread_state.retained_observations[thread_id.clone()] = observation.clone()
	request_thread_observation(&observation, 'retained', mut cx)
}

// agent_panel.rs:4400
pub fn (mut panel AgentPanel) remove_retained_thread(thread_id string) ?&conversation.ConversationView {
	if observation := panel.thread_state.retained_observations[thread_id] {
		panel.thread_state.cancelled_observation_ids << observation.id
		panel.thread_state.retained_observations.delete(thread_id)
	}
	view := panel.retained_threads[thread_id] or { return none }
	panel.retained_threads.delete(thread_id)
	return view
}

struct IdleRetainedThread {
	id         string
	updated_at ?i64
}

fn idle_retained_thread_compare(a &IdleRetainedThread, b &IdleRetainedThread) int {
	if at := a.updated_at {
		if bt := b.updated_at {
			return if at < bt {
				-1
			} else if at > bt {
				1
			} else {
				0
			}
		}
		return 1
	}
	return if b.updated_at == none { 0 } else { -1 }
}

// agent_panel.rs:4405
pub fn (mut panel AgentPanel) cleanup_retained_threads(cx &PanelContext) {
	mut removable := []IdleRetainedThread{}
	for id, view in panel.retained_threads {
		if view.has_pending_selections() || view.has_saved_input() { continue }
		mut eligible := true
		if root := view.root_thread_view() {
			connection := view.as_connected() or { continue }
			eligible = connection.connection.supports_load_session && root.thread.is_idle_for_retention()
		}
		if eligible {
			removable << IdleRetainedThread{ id: id.clone(), updated_at: view.updated_at(&cx.conv) }
		}
	}
	removable.sort_with_compare(idle_retained_thread_compare)
	max_idle := if cx.settings.max_idle_retained_threads < 0 {
		0
	} else {
		cx.settings.max_idle_retained_threads
	}
	count := removable.len - max_idle
	if count <= 0 { return }
	for index in 0 .. count { panel.remove_retained_thread(removable[index].id) }
}

// agent_panel.rs:4436
pub fn (panel &AgentPanel) active_native_agent_thread(cx &PanelContext) ?&conversation.NativeProfileThread {
	view := panel.active_conversation_view()?
	return view.as_native_thread(&cx.conv)
}

// agent_panel.rs:4445
pub fn (mut panel AgentPanel) set_base_view(new_view BaseView, focus bool, mut window conversation.Window, mut cx PanelContext) {
	old := panel.base_view
	panel.base_view = new_view
	panel.retain_running_thread(old, mut cx)
	if active := panel.active_conversation_view() {
		agent := agent_from_id(active.agent_key())
		if panel.selected_agent != agent {
			panel.selected_agent = agent
			panel.serialize(mut cx)
		}
	}
	panel.refresh_base_view_subscriptions(mut window, mut cx)
	if focus { window.focus(panel.activation_focus_handle(&cx), mut cx.conv) }
	cx.emit(AgentPanelEvent{ kind: .active_view_changed })
}

// agent_panel.rs:4472
pub fn (mut panel AgentPanel) refresh_base_view_subscriptions(mut window conversation.Window, mut cx PanelContext) {
	if previous := panel.thread_state.base_observation {
		cancel_thread_observation(&previous, mut cx)
	}
	if previous := panel.thread_state.thread_view_subscription {
		cancel_thread_observation(&previous, mut cx)
	}
	if previous := panel.thread_state.active_focus_subscription {
		cancel_thread_observation(&previous, mut cx)
	}
	panel.thread_state.base_observation = none
	panel.thread_state.thread_view_subscription = none
	panel.thread_state.active_focus_subscription = none
	match panel.base_view.kind {
		.agent_thread {
			view := panel.base_view.conversation
			panel.thread_state.thread_view_subscription = subscribe_to_active_thread_view(view, mut window, mut cx)
			focus := ThreadObservation{ id: cx.allocate_task_id(), kind: .focus, view_id: view.entity_id.clone(), focus_handle: view.focus_handle(&cx.conv) }
			panel.thread_state.active_focus_subscription = focus.clone()
			request_thread_observation(&focus, 'active_focus', mut cx)
			panel.observe_active_draft_for_empty_editor(view, mut cx)
			observation := ThreadObservation{ id: cx.allocate_task_id(), kind: .conversation, view_id: view.entity_id.clone(), thread_id: view.thread_id.clone() }
			panel.thread_state.base_observation = observation.clone()
			request_thread_observation(&observation, 'base_view', mut cx)
		}
		.terminal {
			if terminal := panel.terminals[panel.base_view.terminal_id] {
				focus := ThreadObservation{ id: cx.allocate_task_id(), kind: .focus, thread_id: panel.base_view.terminal_id.clone(), view_id: terminal.view.id.clone(), focus_handle: terminal.view.focus_handle.clone() }
				panel.thread_state.active_focus_subscription = focus.clone()
				request_thread_observation(&focus, 'active_terminal_focus', mut cx)
			}
		}
		.uninitialized {}
	}
	panel.flush_cancelled_thread_observations(mut cx)
	panel.serialize(mut cx)
}

// agent_panel.rs:4523
pub fn (panel &AgentPanel) visible_surface() VisibleSurface {
	match panel.base_view.kind {
		.agent_thread {
			return VisibleSurface{ kind: .agent_thread, conversation: panel.base_view.conversation }
		}
		.terminal {
			if terminal := panel.terminals[panel.base_view.terminal_id] {
				return VisibleSurface{ kind: .terminal, terminal: terminal.view }
			}
		}
		.uninitialized {}
	}
	return VisibleSurface{}
}

// agent_panel.rs:4537
pub fn (panel &AgentPanel) visible_font_size() WhichFontSize {
	return panel.base_view.which_font_size()
}

// agent_panel.rs:4541
pub fn subscribe_to_active_thread_view(view &conversation.ConversationView, mut window conversation.Window, mut cx PanelContext) ?ThreadObservation {
	root := view.root_thread_view()?
	observation := ThreadObservation{ id: cx.allocate_task_id(), kind: .thread_interaction, view_id: view.entity_id.clone(), session_id: root.session_id.clone(), thread_id: view.thread_id.clone() }
	request_thread_observation(&observation, 'thread_interaction', mut cx)
	return observation
}

pub fn (mut panel AgentPanel) flush_cancelled_thread_observations(mut cx PanelContext) {
	for id in panel.thread_state.cancelled_observation_ids {
		cx.effect(conversation.HostEffect{ kind: 'unsubscribe', task_id: id })
	}
	panel.thread_state.cancelled_observation_ids.clear()
}

fn request_thread_observation(observation &ThreadObservation, purpose string, mut cx PanelContext) {
	cx.effect(conversation.HostEffect{
		kind:    'subscribe_panel_thread'
		task_id: observation.id
		payload: {
			'kind':         observation.kind.str()
			'purpose':      purpose
			'view_id':      observation.view_id.clone()
			'thread_id':    observation.thread_id.clone()
			'session_id':   observation.session_id.clone()
			'focus_handle': observation.focus_handle.clone()
		}
	})
}

fn cancel_thread_observation(observation &ThreadObservation, mut cx PanelContext) {
	cx.effect(conversation.HostEffect{ kind: 'unsubscribe', task_id: observation.id })
}
