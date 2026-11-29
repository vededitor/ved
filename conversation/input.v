// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// conversation_view.rs:2918
pub fn (view &ConversationView) has_user_submitted_prompt(_ &ViewContext) bool {
	if active := view.root_thread_view() {
		for entry in active.thread.entries {
			if entry.kind == .user_message { return true }
		}
	}
	return false
}

// conversation_view.rs:3521
pub fn (view &ConversationView) as_native_connection(cx &ViewContext) ?&AgentConnection {
	_ := view.root_thread(cx) or { return none }
	connected := view.as_connected() or { return none }
	if connected.connection.native { return connected.connection }
	return none
}

// conversation_view.rs:3532
pub fn (view &ConversationView) as_native_thread(cx &ViewContext) ?&NativeProfileThread {
	connection := view.as_native_connection(cx) or { return none }
	session_id := view.root_session_id or { return none }
	return connection.native_threads[session_id] or { return none }
}

// conversation_view.rs:3894
pub fn (view &ConversationView) insert_dragged_files(paths []string, added_worktrees []string, mut window Window, mut cx ViewContext) {
	if mut active := view.active_thread() {
		active.message_editor.dragged_files << paths.clone()
		cx.effect(HostEffect{ kind: 'message_editor.insert_dragged_files', session_id: active.session_id.clone(), paths: paths, added_worktrees: added_worktrees })
		window.focus(active.message_editor.focus_handle.clone(), mut cx)
	}
}

// conversation_view.rs:3911
pub fn (view &ConversationView) has_pending_selections() bool {
	return view.pending_selections.len > 0
}

// Inserts the selected text into the message editor or the message being
// edited, if any. Queues the selection until an editor is available.
pub fn (mut view ConversationView) insert_selection(selection AgentContextSelection, mut window Window, mut cx ViewContext) {
	if active := view.active_thread() {
		mut editor := active.active_editor()
		editor.selections << selection.clone()
		cx.effect(HostEffect{
			kind:       'message_editor.insert_selections'
			session_id: active.session_id.clone()
			selection:  selection
			payload:    {
				'editor_focus_handle': editor.focus_handle.clone()
				'window':              window.id.clone()
			}
		})
	} else {
		view.pending_selections << selection
		cx.notify()
	}
}

// conversation_view.rs:3935
pub fn (view &ConversationView) current_model_name(cx &ViewContext) string {
	// For native agent (Zed Agent), use the specific model name (e.g., "Claude 3.5 Sonnet")
	// For ACP agents, use the agent name (e.g., "Claude Agent", "Gemini CLI")
	// This provides better clarity about what refused the request
	if _ := view.as_native_connection(cx) {
		if active := view.root_thread_view() {
			if active.model_selector {
				if name := active.active_model_name { return name.clone() }
			}
		}
		return 'The model'
	}
	// ACP agent - use the agent name (e.g., "Claude Agent", "Gemini CLI")
	return view.agent.id.clone()
}

// conversation_view.rs:3951
pub fn (view &ConversationView) create_copy_button(message string) UiElement {
	return UiElement{ kind: 'copy_button', id: 'copy-error-message', text: message.clone(), tooltip: 'Copy Error Message', actions: [UiAction{ kind: 'copy_text', value: message }] }
}

// conversation_view.rs:3957
pub fn (mut view ConversationView) reauthenticate(mut window Window, mut cx ViewContext) {
	view.cancel_request_elicitations(mut cx)
	if mut active := view.root_thread_view() { active.clear_thread_error(mut cx) }
	connected := view.as_connected() or {
		cx.log_error('This should not be possible: reauthentication without a connected server')
		return
	}
	// The host invokes the deferred callback after the current foreground update.
	cx.effect(HostEffect{
		kind:    'window.defer_reauthenticate'
		payload: {
			'view_id':       view.entity_id.clone()
			'connection_id': connected.connection.id.clone()
			'window':        window.id.clone()
		}
	})
}

pub fn (mut view ConversationView) complete_deferred_reauthenticate(connection_id string, mut window Window, mut cx ViewContext) {
	connected := view.as_connected() or { return }
	if connected.connection.id != connection_id { return }
	view.handle_auth_required(ExternalError{ auth_required: true }, connected.connection, false, mut window, mut cx)
}

// conversation_view.rs:3972
pub fn (mut view ConversationView) logout(mut window Window, mut cx ViewContext) {
	if !view.supports_logout() { return }
	if mut active := view.root_thread_view() { active.clear_thread_error(mut cx) }
	connected := view.as_connected() or { return }
	view.cancel_auth_task(mut cx)
	task := new_view_task('logout')
	view.auth_task = task.clone()
	connection_effect(connected.connection, 'connection.logout', '', {
		'task_id': task.id.clone()
		'window':  window.id.clone()
	}, mut cx)
}

pub fn (mut view ConversationView) complete_logout(task_id string, failure ?ExternalError, mut window Window, mut cx ViewContext) {
	current := view.auth_task or { return }
	if current.id != task_id || current.kind != 'logout' || current.cancelled { return }
	if error := failure {
		if mut active := view.root_thread_view() {
			active.handle_thread_error(error.clone(), mut cx)
		}
	} else {
		view.cancel_request_elicitations(mut cx)
		if mut connected := view.as_connected_mut() {
			connection_effect(connected.connection, 'connection.refresh_auth_status', '', {}, mut cx)
			connected.auth_state = AuthState{ kind: .unauthenticated }
			cx.emit(ViewEvent{ kind: 'state_change' })
			if active := connected.active_view() {
				if window.is_focused(active.message_editor.focus_handle) {
					window.focus(view.focus_handle.clone(), mut cx)
				}
			}
			cx.notify()
		}
	}
	view.auth_task = none
}
