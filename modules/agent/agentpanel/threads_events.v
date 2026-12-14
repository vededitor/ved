// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.acp.acpthread
import modules.agent.conversation

fn thread_view_from_context(view_id string, cx &PanelContext) ?&conversation.ConversationView {
	return cx.conv.thread_runtime.parents[view_id] or { return none }
}

fn (panel &AgentPanel) thread_callbacks_live(cx &PanelContext) bool {
	return cx.threads.panel_alive && !(cx.root.closed_panels[panel.id] or { false })
}

// Executes the observe_in closure in create_agent_thread_inner, plus the
// separately owned root-ready and active-view observers. The host supplies the
// event after updating the actual translated ConversationView.
pub fn (mut panel AgentPanel) on_panel_thread_conversation_changed(view_id string, mut window conversation.Window, mut cx PanelContext) {
	panel.process_thread_conversation_changed(view_id, 0, mut window, mut cx)
}

fn (mut panel AgentPanel) process_thread_conversation_changed(view_id string, observation_id u64, mut window conversation.Window, mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) { return }
	view := thread_view_from_context(view_id, &cx) or { return }
	if registered := panel.thread_state.conversation_observations[view_id] {
		if observation_id == 0 || registered.id == observation_id {
			mut active := false
			if current := panel.active_conversation_view() { active = current.entity_id == view_id }
			if active {
				cx.emit(AgentPanelEvent{ kind: .active_view_changed })
				panel.serialize(mut cx)
			} else {
				cx.emit(AgentPanelEvent{ kind: .entry_changed })
			}
			panel.ensure_sibling_host_installed(view, mut window, mut cx)
			cx.notify()
		}
	}
	if observation := panel.thread_state.draft_observation {
		if (observation_id == 0 || observation.id == observation_id) && observation.kind == .conversation && observation.view_id == view_id && view.root_thread(&cx.conv) != none {
			panel.observe_draft_editor(view, mut cx)
		}
	}
	if observation := panel.thread_state.retained_observations[view.thread_id] {
		if (observation_id == 0 || observation.id == observation_id) && observation.kind == .conversation && observation.view_id == view_id && view.root_thread(&cx.conv) != none {
			panel.observe_retained_thread(view.thread_id.clone(), view, mut cx)
		}
	}
	if observation := panel.thread_state.base_observation {
		if (observation_id == 0 || observation.id == observation_id) && observation.view_id == view_id {
			if previous := panel.thread_state.thread_view_subscription {
				cancel_thread_observation(&previous, mut cx)
			}
			panel.thread_state.thread_view_subscription = subscribe_to_active_thread_view(view, mut window, mut cx)
			panel.observe_active_draft_for_empty_editor(view, mut cx)
			cx.emit(AgentPanelEvent{ kind: .active_view_changed })
			panel.serialize(mut cx)
			cx.notify()
		}
	}
	panel.flush_cancelled_thread_observations(mut cx)
}

// RootThreadUpdated subscription from create_agent_thread_inner. Absence of a
// native thread keeps the subscription pending, and success applies once.
pub fn (mut panel AgentPanel) on_panel_root_thread_updated(view_id string, mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) { return }
	model := panel.thread_state.pending_model_overrides[view_id] or { return }
	view := thread_view_from_context(view_id, &cx) or { return }
	mut native := view.as_native_thread(&cx.conv) or { return }
	apply_native_model_override(mut native, model.clone(), mut cx)
	panel.thread_state.pending_model_overrides.delete(view_id)
}

// ACP callbacks from observe_draft_editor and observe_retained_thread.
pub fn (mut panel AgentPanel) on_panel_acp_thread_event(view_id string, event acpthread.AcpThreadEventKind, mut cx PanelContext) {
	panel.process_panel_acp_thread_event(view_id, 0, event, mut cx)
}

fn (mut panel AgentPanel) process_panel_acp_thread_event(view_id string, observation_id u64, event acpthread.AcpThreadEventKind, mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) { return }
	view := thread_view_from_context(view_id, &cx) or { return }
	root := view.root_thread(&cx.conv) or { return }
	if observation := panel.thread_state.draft_observation {
		if (observation_id == 0 || observation.id == observation_id) && observation.kind == .root_thread && observation.view_id == view_id && observation.session_id == root.session_id() {
			mut promoted := false
			if !root.is_draft_thread() {
				if draft := panel.draft_view() {
					if draft_root := draft.root_thread(&cx.conv) { promoted = draft_root == root }
				}
			}
			if promoted {
				panel.draft_thread = none
				panel.replace_draft_observation(none, mut cx)
				panel.serialize(mut cx)
			} else if event == .prompt_updated {
				panel.serialize(mut cx)
			}
		}
	}
	if observation := panel.thread_state.retained_observations[view.thread_id] {
		if (observation_id == 0 || observation.id == observation_id) && observation.kind == .root_thread && observation.view_id == view_id && observation.session_id == root.session_id()
			&& event in [.status_changed, .submission_updated, .tool_authorization_received,
				.elicitation_responded]
			&& root.is_idle_for_retention() {
			panel.cleanup_retained_threads(&cx)
		}
	}
	panel.flush_cancelled_thread_observations(mut cx)
}

// observe_active_draft_for_empty_editor's editor callback. The active-view and
// ephemeral IDs are checked again at delivery time, matching the Rust closure.
pub fn (mut panel AgentPanel) on_panel_draft_editor_changed(view_id string, mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) { return }
	observation := panel.thread_state.active_draft_observation or { return }
	if observation.view_id != view_id { return }
	view := thread_view_from_context(view_id, &cx) or { return }
	if active := view.active_thread() {
		if !active.message_editor.is_empty() { return }
	}
	if ephemeral := panel.ephemeral_draft_thread_id(&cx) {
		if ephemeral == observation.thread_id { return }
	}
	active_id := panel.active_thread_id(&cx) or { return }
	if active_id != observation.thread_id { return }
	if panel.try_make_empty_draft_ephemeral(view, mut cx) {
		panel.replace_active_draft_observation(none, mut cx)
		cx.emit(AgentPanelEvent{ kind: .entry_changed })
		cx.notify()
	}
	panel.flush_cancelled_thread_observations(mut cx)
}

// subscribe_to_active_thread_view's Interacted callback.
pub fn (mut panel AgentPanel) on_panel_active_thread_interacted(mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) || panel.thread_state.thread_view_subscription == none {
		return
	}
	id := panel.active_thread_id(&cx) or { return }
	if draft := panel.draft_view() {
		if draft.thread_id == id {
			panel.draft_thread = none
			panel.replace_draft_observation(none, mut cx)
		}
	}
	panel.remove_retained_thread(id.clone())
	panel.flush_cancelled_thread_observations(mut cx)
	cx.emit(AgentPanelEvent{ kind: .thread_interacted, thread_id: id })
}

// Both focus-in closures in refresh_base_view_subscriptions.
pub fn (mut panel AgentPanel) on_panel_active_view_focused(mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) { return }
	observation := panel.thread_state.active_focus_subscription or { return }
	if observation.thread_id != '' {
		if mut terminal := panel.terminals[observation.thread_id] {
			terminal.has_notification = false
		}
	}
	cx.emit(AgentPanelEvent{ kind: .active_view_focused })
	cx.notify()
}

// A host may route by subscription token to reject events already queued when
// a Rust Subscription would have been dropped. Each branch checks the live
// owner before dispatching the corresponding translated closure.
pub fn (mut panel AgentPanel) deliver_thread_observation(observation_id u64, event string, acp_event acpthread.AcpThreadEventKind, mut window conversation.Window, mut cx PanelContext) {
	if !panel.thread_callbacks_live(&cx) { return }
	if observation := panel.thread_state.active_focus_subscription {
		if observation.id == observation_id && event == 'focus' {
			panel.on_panel_active_view_focused(mut cx)
			return
		}
	}
	if observation := panel.thread_state.thread_view_subscription {
		if observation.id == observation_id && event == 'interacted' {
			panel.on_panel_active_thread_interacted(mut cx)
			return
		}
	}
	if observation := panel.thread_state.active_draft_observation {
		if observation.id == observation_id && event == 'editor' {
			panel.on_panel_draft_editor_changed(observation.view_id.clone(), mut cx)
			return
		}
	}
	if observation := panel.thread_state.draft_observation {
		if observation.id == observation_id {
			if observation.kind == .root_thread {
				panel.process_panel_acp_thread_event(observation.view_id.clone(), observation_id, acp_event, mut cx)
			} else {
				panel.process_thread_conversation_changed(observation.view_id.clone(), observation_id, mut window, mut cx)
			}
			return
		}
	}
	for _, observation in panel.thread_state.retained_observations {
		if observation.id == observation_id {
			if observation.kind == .root_thread {
				panel.process_panel_acp_thread_event(observation.view_id.clone(), observation_id, acp_event, mut cx)
			} else {
				panel.process_thread_conversation_changed(observation.view_id.clone(), observation_id, mut window, mut cx)
			}
			return
		}
	}
	if observation := panel.thread_state.base_observation {
		if observation.id == observation_id {
			panel.process_thread_conversation_changed(observation.view_id.clone(), observation_id, mut window, mut cx)
			return
		}
	}
	for _, observation in panel.thread_state.conversation_observations {
		if observation.id == observation_id {
			panel.process_thread_conversation_changed(observation.view_id.clone(), observation_id, mut window, mut cx)
			return
		}
	}
}

// Rust drops owned subscriptions and tasks with the panel. The external host
// receives their cancellation handles explicitly before this state is released.
pub fn (mut panel AgentPanel) release_thread_observations(mut cx PanelContext) {
	if observation := panel.thread_state.draft_observation {
		cancel_thread_observation(&observation, mut cx)
	}
	if observation := panel.thread_state.active_draft_observation {
		cancel_thread_observation(&observation, mut cx)
	}
	if observation := panel.thread_state.base_observation {
		cancel_thread_observation(&observation, mut cx)
	}
	if observation := panel.thread_state.thread_view_subscription {
		cancel_thread_observation(&observation, mut cx)
	}
	if observation := panel.thread_state.active_focus_subscription {
		cancel_thread_observation(&observation, mut cx)
	}
	for _, observation in panel.thread_state.retained_observations {
		cancel_thread_observation(&observation, mut cx)
	}
	for _, observation in panel.thread_state.conversation_observations {
		cancel_thread_observation(&observation, mut cx)
	}
	for id, _ in panel.thread_state.pending_summary_opens {
		cx.effect(conversation.HostEffect{ kind: 'cancel_task', task_id: id })
	}
	for view_id, _ in panel.thread_state.pending_model_overrides {
		cx.effect(conversation.HostEffect{ kind: 'unsubscribe_root_thread_updated', payload: {
			'view_id':  view_id.clone()
			'panel_id': panel.id.clone()
		} })
	}
	if panel.thread_state.persist_selected_agent_task != 0 {
		cx.root.write_requests.delete(panel.thread_state.persist_selected_agent_task)
		cx.effect(conversation.HostEffect{ kind: 'cancel_task', task_id: panel.thread_state.persist_selected_agent_task })
	}
	panel.flush_cancelled_thread_observations(mut cx)
	panel.thread_state = PanelThreadState{}
}
