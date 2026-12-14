// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2
import rand

pub fn (view &ConversationView) has_auth_methods() bool {
	connected := view.as_connected() or { return false }
	return connected.connection.auth_methods.any(it.supported)
}

pub fn (view &ConversationView) supports_logout() bool {
	connected := view.as_connected() or { return false }
	return connected.auth_state.is_ok() && connected.connection.supports_logout
}

pub fn (view &ConversationView) agent_auth_status() ?AuthStatusReceiver {
	connected := view.as_connected()?
	if !connected.connection.auth_status_supported { return none }
	return AuthStatusReceiver{ connection: connected.connection }
}

pub fn (view &ConversationView) active_thread() ?&ThreadView {
	connected := view.as_connected()?
	return connected.active_view()
}

pub fn (view &ConversationView) has_saved_input() bool {
	return view.recovery != none || view.saved_submissions.len > 0
}

pub fn (view &ConversationView) pending_tool_call(cx &ViewContext) ?PendingToolCall {
	active := view.active_thread()?
	connected := view.as_connected()?
	return connected.conversation.pending_tool_call(active.session_id, cx)
}

pub fn (view &ConversationView) root_thread_is_waiting_for_input(cx &ViewContext) bool {
	root := view.root_thread_view() or { return false }
	connected := view.as_connected() or { return false }
	return connected.conversation.pending_tool_call(root.thread.session_id(), cx) != none
		|| connected.conversation.elicitation_requests.len > 0
}

pub fn (view &ConversationView) root_thread(_ &ViewContext) ?&acpthread.AcpThread {
	root := view.root_thread_view()?
	return root.thread
}

pub fn (view &ConversationView) root_thread_view() ?&ThreadView {
	id := view.root_session_id?
	return view.thread_view(id)
}

pub fn (view &ConversationView) thread_view(session_id string) ?&ThreadView {
	connected := view.as_connected()?
	return connected.threads[session_id] or { return none }
}

pub fn (view &ConversationView) as_connected() ?&ConnectedServerState {
	if view.server_state.kind != .connected { return none }
	return view.server_state.connected
}

pub fn (mut view ConversationView) as_connected_mut() ?&ConnectedServerState {
	if view.server_state.kind != .connected { return none }
	return view.server_state.connected
}

pub fn (view &ConversationView) updated_at(_ &ViewContext) ?i64 {
	connected := view.as_connected()?
	return connected.conversation.updated_at
}

pub fn (mut view ConversationView) navigate_to_thread(session_id string, mut window Window, mut cx ViewContext) {
	mut connected := view.as_connected_mut() or { return }
	connected.navigate_to_thread(session_id)
	if active := view.active_thread() { window.focus(active.activation_focus.clone(), mut cx) }
	cx.emit(ViewEvent{ kind: 'active_thread_changed' })
	cx.notify()
}

pub fn (mut view ConversationView) set_work_dirs(work_dirs []string, mut cx ViewContext) {
	if mut connected := view.as_connected_mut() {
		connected.conversation.set_work_dirs(work_dirs, mut cx)
	}
}

pub fn (connected &ConnectedServerState) active_view() ?&ThreadView {
	id := connected.active_id?
	return connected.threads[id] or { return none }
}

pub fn (connected &ConnectedServerState) has_thread_error(_ &ViewContext) bool {
	active := connected.active_view() or { return false }
	return active.thread_error != none
}

pub fn (mut connected ConnectedServerState) navigate_to_thread(session_id string) {
	if session_id in connected.threads { connected.active_id = session_id }
}

pub fn (connected &ConnectedServerState) close_all_sessions(mut cx ViewContext) &SessionCloseTask {
	mut closing := &SessionCloseTask{ task: new_view_task('close_sessions') }
	if !connected.connection.supports_close_session {
		closing.task.pending = false
		return closing
	}
	// Initiate cleanup before a replacement can rebind the same session IDs.
	for _, active in connected.threads {
		id := active.thread.session_id()
		closing.remaining << id.clone()
		connection_effect(connected.connection, 'connection.close_session', id, {
			'task_id': closing.task.id.clone()
		}, mut cx)
	}
	if closing.remaining.len == 0 { closing.task.pending = false }
	if closing.task.pending {
		id := closing.task.id.clone()
		cx.session_close_tasks[id.clone()] = closing
		return cx.session_close_tasks[id] or { &SessionCloseTask{ task: ViewTask{ pending: false, error: 'Session close task registration failed' } } }
	}
	return closing
}

pub fn (connected &ConnectedServerState) release_sessions(mut cx ViewContext) &SessionCloseTask {
	if connected.connection.close_sessions_on_release {
		return connected.close_all_sessions(mut cx)
	}
	return &SessionCloseTask{ task: ViewTask{ kind: 'release_sessions', pending: false } }
}

pub fn new_conversation_view(options ConversationOptions, mut window Window, mut cx ViewContext) &ConversationView {
	id := rand.uuid_v4()
	subscriptions := ['settings.font_size', 'settings.mermaid_theme', 'agent_ui_font_size',
		'agent_buffer_font_size', 'agent_servers_updated', 'project_worktrees']
	for subscription in subscriptions {
		cx.effect(HostEffect{
			kind:    'subscribe'
			payload: {
				'view_id': id.clone()
				'source':  subscription.clone()
			}
		})
	}
	state := initial_state(&options, true, mut cx)
	mut created := &ConversationView{
		entity_id:          id.clone()
		agent:              options.agent.clone()
		connection_store:   options.connection_store
		connection_key:     options.connection_key.clone()
		agent_server_store: options.project.agent_server_store.clone()
		workspace:          options.workspace.clone()
		project:            options.project.clone()
		thread_store:       options.thread_store
		thread_id:          options.thread_id or { rand.uuid_v4() }
		root_session_id:    options.resume_session_id
		server_state:       state
		code_span_resolver: new_agent_code_span_resolver(cx.ui.code_span_project)
		last_theme_id:      cx.ui.theme.id.clone()
		focus_handle:       'conversation:${id}'
		subscriptions:      subscriptions
	}
	cx.thread_runtime.parents[created.entity_id.clone()] = created
	if created.workspace !in cx.thread_runtime.link_workspaces {
		cx.register_thread_link_workspace(created.workspace.clone(), 'project:${created.entity_id}', created.project.acp.path_style, &created.code_span_resolver, created.workspace != '', true)
	}
	return created
}

pub fn (mut view ConversationView) project_event(kind string, mut cx ViewContext) {
	if kind in ['worktree_added', 'worktree_removed', 'worktree_updated_entries'] {
		view.code_span_resolver.clear_cache()
		cx.notify()
	}
}

pub fn (mut view ConversationView) release(mut cx ViewContext) {
	cx.thread_runtime.parents.delete(view.entity_id)
	if connected := view.as_connected() {
		for _, active in connected.threads {
			active.release_thread_view(mut cx)
		}
	}
	view.request_elicitation_form_states.clear()
	if connected := view.as_connected() { connected.release_sessions(mut cx) }
	for notification in view.notifications {
		cx.effect(HostEffect{
			kind:    'remove_notification_window'
			payload: {
				'id': notification.id.clone()
			}
		})
	}
	view.notifications.clear()
	if mut loading := state_loading(&view.server_state) {
		loading.load_task.cancelled = true
		loading.startup.phase = .cancelled
		cx.effect(HostEffect{
			kind:    'cancel_task'
			payload: {
				'task_id': loading.load_task.id.clone()
			}
		})
	}
	view.cancel_auth_task(mut cx)
	if task := view.draft_prompt_persist_task {
		cx.effect(HostEffect{
			kind:    'cancel_task'
			payload: {
				'task_id': task.id.clone()
			}
		})
	}
	view.draft_prompt_persist_task = none
}

fn state_loading(state &ServerState) ?&LoadingView {
	if loading := state.loading { return loading }
	if connected := state.connected {
		if deferred := connected.deferred_start { return deferred.loading }
	}
	return none
}

pub fn (mut view ConversationView) set_server_state(state ServerState, mut cx ViewContext) {
	if state.kind == .load_error {
		if active := view.root_thread_view() {
			if recovery := active.snapshot_recovery() {
				if task := view.draft_prompt_persist_task {
					cx.effect(HostEffect{
						kind:    'cancel_task'
						payload: {
							'task_id': task.id.clone()
						}
					})
				}
				view.draft_prompt_persist_task = none
				view.recovery = recovery.clone()
			}
		}
	}
	previous := view.request_elicitation_connection()
	next := request_elicitation_connection_for_state(&state)
	if connected := view.as_connected() {
		for id, active in connected.threads {
			mut retained := false
			if next_connected := state.connected {
				if next_active := next_connected.threads[id] { retained = active == next_active }
			}
			if !retained { active.release_thread_view(mut cx) }
		}
	}
	if connected := view.as_connected() { connected.release_sessions(mut cx) }
	if connection := previous {
		mut same := false
		if next_connection := next { same = connection == next_connection }
		if !same { view.request_elicitation_form_states.clear() }
	}
	if mut loading := state_loading(&view.server_state) {
		mut retained := false
		if next_loading := state.loading { retained = loading == next_loading }
		if connected := state.connected {
			if deferred := connected.deferred_start {
				retained = retained || loading == deferred.loading
			}
		}
		if !retained && loading.load_task.pending {
			loading.load_task.cancelled = true
			loading.startup.phase = .cancelled
			cx.effect(HostEffect{
				kind:    'cancel_task'
				payload: {
					'task_id': loading.load_task.id.clone()
				}
			})
		}
	}
	view.server_state = state
	cx.emit(ViewEvent{ kind: 'state_change' })
	cx.emit(ViewEvent{ kind: 'active_thread_changed' })
	if view.server_state.kind == .connected { cx.emit(ViewEvent{ kind: 'root_thread_updated' }) }
	cx.notify()
}

pub fn request_elicitation_subscription(connection &AgentConnection, mut cx ViewContext) ?string {
	if connection.request_elicitations == none { return none }
	id := rand.uuid_v4()
	connection_effect(connection, 'observe_request_elicitations', '', {
		'subscription_id': id.clone()
	}, mut cx)
	return id
}

pub fn (view &ConversationView) request_elicitation_changed(mut cx ViewContext) {
	if _ := view.active_thread() { cx.notify() }
	cx.notify()
}

pub fn (view &ConversationView) request_elicitation_connection() ?&AgentConnection {
	return request_elicitation_connection_for_state(&view.server_state)
}

pub fn (view &ConversationView) active_thread_renders_request_elicitations() bool {
	connected := view.as_connected() or { return false }
	return connected.auth_state.is_ok() && connected.active_view() != none
}

pub fn request_elicitation_connection_for_state(state &ServerState) ?&AgentConnection {
	return match state.kind {
		.loading { state.connection }
		.connected {
			if connected := state.connected { connected.connection } else { none }
		}
		.load_error { none }
	}
}

pub fn (view &ConversationView) request_elicitation_store() ?&acpthread.ElicitationStore {
	connection := view.request_elicitation_connection()?
	return connection.request_elicitations
}

// Drops the cached connection for this agent (so the next request spawns a
// fresh server process) and rebuilds the thread state from scratch.
pub fn (mut view ConversationView) retry_connection(mut window Window, mut cx ViewContext) {
	view.connection_store.restarts << view.connection_key.clone()
	cx.effect(HostEffect{
		kind:    'connection_store.restart_connection'
		payload: {
			'key':      view.connection_key.clone()
			'agent_id': view.agent.id.clone()
		}
	})
	view.reset(mut window, mut cx)
}

pub fn (mut view ConversationView) reset(mut window Window, mut cx ViewContext) {
	mut resume := view.root_session_id
	mut work_dirs := ?[]string(none)
	mut title := ?string(none)
	if active := view.root_thread_view() {
		resume = active.thread.session_id()
		work_dirs = active.thread.work_dirs()
		title = active.thread.title()
	} else if recovery := view.recovery {
		resume = recovery.session_id.clone()
		work_dirs = recovery.work_dirs
		title = recovery.title
	} else if id := view.root_session_id {
		if metadata := view.metadata_by_session[id] {
			work_dirs = metadata.work_dirs.clone()
			title = metadata.title
		}
	}
	view.clear_resolved_request_elicitations(mut cx)
	view.loading_status = none
	options := ConversationOptions{
		agent:             view.agent.clone()
		connection_store:  view.connection_store
		connection_key:    view.connection_key.clone()
		resume_session_id: resume
		work_dirs:         work_dirs
		title:             title
		project:           view.project.clone()
		source:            'agent_panel'
	}
	// Explicit retries, including after a successful login, must reach the agent
	// even if its last reported snapshot still says signed out.
	state := initial_state(&options, false, mut cx)
	view.set_server_state(state, mut cx)
	if active := view.root_thread_view() {
		active.operation('message_editor.set_session_capabilities', {}, mut cx)
	}
}

pub fn initial_state(options &ConversationOptions, preflight_new_session bool, mut cx ViewContext) ServerState {
	if options.project.via_collab && !options.agent.native {
		return ServerState{ kind: .load_error, error: acpthread.LoadError{ kind: .other, message: 'External agents are not yet supported in shared projects.' } }
	}
	work_dirs := options.work_dirs or { options.project.default_work_dirs.clone() }
	load_task := new_view_task('session_startup')
	subscription := rand.uuid_v4()
	cx.effect(HostEffect{
		kind:    'connection_store.request_connection'
		payload: {
			'key':             options.connection_key.clone()
			'agent_id':        options.agent.id.clone()
			'task_id':         load_task.id.clone()
			'subscription_id': subscription.clone()
		}
	})
	return ServerState{
		kind:    .loading
		loading: &LoadingView{
			load_task: load_task
			startup:   StartupState{
				resume_session_id:             options.resume_session_id
				work_dirs:                     work_dirs
				title:                         options.title
				initial_content:               options.initial_content
				source:                        options.source.clone()
				preflight_new_session:         preflight_new_session
				connection_entry_subscription: subscription
			}
		}
	}
}

pub fn (mut view ConversationView) connection_entry_event(kind string, value ?string, mut cx ViewContext) {
	if kind == 'new_version_available' {
		if mut active := view.root_thread_view() {
			active.new_server_version_available = value
			cx.notify()
		}
	} else if kind == 'loading_status_changed' {
		view.loading_status = value
		cx.notify()
	}
}

fn (view &ConversationView) startup_loading(task_id string) ?&LoadingView {
	if loading := view.server_state.loading {
		if loading.load_task.id == task_id && !loading.load_task.cancelled { return loading }
	}
	if connected := view.as_connected() {
		if deferred := connected.deferred_start {
			if deferred.loading.load_task.id == task_id && !deferred.loading.load_task.cancelled {
				return deferred.loading
			}
		}
	}
	return none
}

pub fn (mut view ConversationView) complete_connection(task_id string, connection ?&AgentConnection, failure ?acpthread.LoadError, mut window Window, mut cx ViewContext) ! {
	mut loading := view.startup_loading(task_id) or { return error('Session startup was replaced') }
	if loading.startup.phase != .connecting { return error('Connection completion is stale') }
	if err := failure {
		view.handle_load_error(err.clone(), mut window, mut cx)
		cx.notify()
		return
	}
	connected := connection or { return error('Connection adapter supplied neither a connection nor an error') }
	view.server_state.connection = connected
	view.server_state.request_elicitation_subscription = request_elicitation_subscription(connected, mut cx)
	cx.notify()
	connection_effect(connected, 'telemetry.agent_thread_started', '', {
		'source':          loading.startup.source.clone()
		'side':            cx.ui.settings.sidebar_side.clone()
		'thread_location': 'current_worktree'
	}, mut cx)
	if loading.startup.preflight_new_session && loading.startup.resume_session_id == none {
		// The view or its pending startup was replaced.
		if !view.preflight_auth(task_id.clone(), connected, mut window, mut cx)! { return }
	}
	view.begin_session_request(task_id, connected, mut window, mut cx)!
}

pub fn (mut view ConversationView) preflight_auth(task_id string, connection &AgentConnection, mut window Window, mut cx ViewContext) !bool {
	if !connection.auth_status_supported || !connection.auth_methods.any(it.supported) {
		return true
	}
	mut loading := view.startup_loading(task_id) or { return error('Session startup was replaced') }
	if status := connection.auth_status {
		if status.state != .unauthenticated { return true }
		loading.startup.phase = .waiting_auth
		view.handle_auth_required(ExternalError{ auth_required: true }, connection, true, mut window, mut cx)
		return false
	}
	// The query is shared by all views. A slow agent must not hold up session/new.
	loading.startup.phase = .auth_status
	loading.startup.auth_deadline_ms = cx.now_ms + 200
	connection_effect(connection, 'wait_auth_status', '', {
		'task_id':    task_id.clone()
		'timeout_ms': '200'
	}, mut cx)
	return false
}

pub fn (mut view ConversationView) complete_preflight_status(task_id string, snapshot ?AuthStatusSnapshot, timed_out bool, failed bool, mut window Window, mut cx ViewContext) ! {
	mut loading := view.startup_loading(task_id) or { return error('Session startup was replaced') }
	if loading.startup.phase != .auth_status {
		return error('Authentication preflight completion is stale')
	}
	mut connection := view.request_elicitation_connection() or { return error('Startup connection was replaced') }
	connection.auth_status = snapshot
	if !timed_out && !failed && connection.is_unauthenticated() {
		loading.startup.phase = .waiting_auth
		view.handle_auth_required(ExternalError{ auth_required: true }, connection, true, mut window, mut cx)
		return
	}
	view.begin_session_request(task_id, connection, mut window, mut cx)!
}

pub fn (mut view ConversationView) complete_preflight_auth(task_id string, signed_in bool, snapshot ?AuthStatusSnapshot, channel_error ?string, mut window Window, mut cx ViewContext) !bool {
	mut loading := view.startup_loading(task_id) or { return error('Session startup was replaced') }
	if loading.startup.phase != .waiting_auth {
		return error('Authentication preflight is not waiting for sign-in')
	}
	if !signed_in {
		if failure := channel_error {
			loading.startup.phase = .cancelled
			loading.load_task.cancelled = true
			return error(failure)
		}
	}
	mut connected := view.as_connected_mut() or { return error('Session startup was replaced') }
	if !signed_in {
		if status := snapshot {
			if status.state == .unauthenticated { return false }
		}
		if view.auth_task != none { return false }
	}
	deferred := connected.deferred_start or { return error('Session startup was replaced') }
	connected.deferred_start = none
	connection := connected.connection
	subscription := request_elicitation_subscription(connection, mut cx)
	view.set_server_state(ServerState{ kind: .loading, loading: deferred.loading, connection: connection, request_elicitation_subscription: subscription }, mut cx)
	view.begin_session_request(task_id, connection, mut window, mut cx)!
	return true
}

fn (mut view ConversationView) begin_session_request(task_id string, connection &AgentConnection, mut window Window, mut cx ViewContext) ! {
	mut loading := view.startup_loading(task_id) or { return error('Session startup was replaced') }
	mut operation := 'connection.new_session'
	mut session_id := ''
	if id := loading.startup.resume_session_id {
		session_id = id.clone()
		if connection.supports_load_session {
			operation = 'connection.load_session'
		} else if view.recovery != none {
			view.handle_load_error(acpthread.LoadError{ kind: .other, message: 'Reconnecting requires full history replay. Saved input has been kept.' }, mut window, mut cx)
			return
		} else if connection.supports_resume_session {
			operation = 'connection.resume_session'
			loading.startup.resumed_without_history = true
		} else {
			view.handle_load_error(acpthread.LoadError{ kind: .other, message: 'Loading or resuming sessions is not supported by this agent.' }, mut window, mut cx)
			return
		}
	}
	loading.startup.phase = .session
	mut payload := {
		'task_id':   task_id.clone()
		'work_dirs': json2.encode(loading.startup.work_dirs,
			escape_unicode: true
			time_as_unix:   true
		)
	}
	if title := loading.startup.title { payload['title'] = title.clone() }
	connection_effect(connection, operation, session_id, payload, mut cx)
}

pub fn (mut view ConversationView) complete_session_start(task_id string, session ?&acpthread.AcpThread, failure ?ExternalError, mut window Window, mut cx ViewContext) ! {
	mut loading := view.startup_loading(task_id) or { return error('Session startup was replaced') }
	if loading.startup.phase != .session { return error('Session startup completion is stale') }
	connection := view.request_elicitation_connection() or { return error('Startup connection was replaced') }
	loading.load_task.pending = false
	loading.startup.phase = .completed
	if err := failure {
		if err.auth_required {
			view.handle_auth_required(err.clone(), connection, false, mut window, mut cx)
		} else {
			view.handle_load_error(acpthread.LoadError{ kind: .other, message: err.message.clone() }, mut window, mut cx)
		}
		return
	}
	mut acp_session := session or { return error('Session adapter supplied neither a session nor an error') }
	if recovery := view.recovery {
		acp_session.set_draft_prompt(recovery.draft.clone(), mut cx.acp)
	}
	view.clear_resolved_request_elicitations_for_connection(connection, mut cx)
	id := acp_session.session_id()
	mut conv := &Conversation{}
	conv.register_thread(acp_session, mut cx)
	mut current := view.new_thread_view(acp_session, conv, loading.startup.resumed_without_history, loading.startup.initial_content, mut window, mut cx)
	if recovery := view.recovery { current.restore_recovery(&recovery, mut window, mut cx) }
	for selection in view.pending_selections {
		current.message_editor.selections << selection.clone()
	}
	if view.pending_selections.len > 0 {
		current.operation('message_editor.insert_pending_selections', {}, mut cx)
	}
	view.pending_selections.clear()
	if window.contains_focused(view.focus_handle) {
		window.focus(current.message_editor.focus_handle.clone(), mut cx)
	}
	view.root_session_id = id.clone()
	subscription := request_elicitation_subscription(connection, mut cx)
	view.set_server_state(ServerState{
		kind:      .connected
		connected: &ConnectedServerState{
			connection:                       connection
			active_id:                        id.clone()
			threads:                          {
				id: current
			}
			conversation:                     conv
			connection_entry_subscription:    loading.startup.connection_entry_subscription.clone()
			request_elicitation_subscription: subscription
		}
	}, mut cx)
	if recovery := view.recovery {
		view.saved_submissions << recovery.submissions.clone()
		view.recovery = none
	}
}

pub fn (view &ConversationView) new_thread_view(session &acpthread.AcpThread, conv &Conversation, resumed_without_history bool, initial_content ?AgentInitialContent, mut window Window, mut cx ViewContext) &ThreadView {
	connection := view.request_elicitation_connection() or { &AgentConnection{} }
	id := session.session_id()
	skills := if connection.native {
		connection.available_skills[id] or { []AvailableSkill{} }
	} else {
		[]AvailableSkill{}
	}
	capabilities := SessionCapabilities{ description_format: connection.description_format.clone(), prompt_capabilities: session.prompt_capabilities.clone(), available_commands: session.available_commands.clone(), available_skills: skills.clone() }
	count := session.entries.len
	mut list_state := ListState{ count: count, focusable_items: []?string{len: count, init: none} }
	cx.effect(HostEffect{
		kind:       'list_state.set_item_measurement_readiness'
		session_id: id.clone()
		payload:    {
			'predicate': 'thread_view.item_measurement_ready'
		}
	})
	if offset := session.ui_scroll_position() {
		if offset.item_ix >= 0 && offset.item_ix < count {
			list_state.scroll_position = offset
			list_state.follow_tail = false
		}
	}
	if list_state.scroll_position == none {
		list_state.scroll_position = acpthread.ListOffset{ item_ix: count }
	}
	entry_id := rand.uuid_v4()
	for index in 0 .. count {
		cx.effect(HostEffect{
			kind:       'entry_view_state.sync_entry_initial'
			session_id: id.clone()
			payload:    {
				'index':               index.str()
				'entry_view_state_id': entry_id.clone()
			}
		})
	}
	// A subagent's edits are also recorded in its parent's action log, so reviewing the
	// root thread covers the whole conversation.
	if session.parent_session_id == none {
		cx.effect(HostEffect{
			kind:       'agent_diff.set_active_thread'
			session_id: id.clone()
			payload:    {
				'workspace': view.workspace.clone()
			}
		})
	}
	// Check for config options first.
	// Config options take precedence over legacy mode/model selectors.
	config_options := connection.config_options_sessions[id]
	mut model_selector := false
	mut mode_selector := false
	if config_options {
		// Use config options - don't create mode_selector or model_selector.
		cx.effect(HostEffect{ kind: 'config_options_view.new', session_id: id.clone() })
	} else {
		// Fall back to dedicated mode/model selectors.
		model_selector = connection.model_selector_sessions[id]
		mode_selector = connection.mode_selector_sessions[id]
	}
	// Deferred because this view is only added to `threads` after it is built.
	if session.subagents.len > 0 || subagent_sessions_referenced_by_tool_calls(session).len > 0 {
		cx.effect(HostEffect{ kind: 'defer_subagent_thread_views', session_id: id.clone() })
	}
	display_name := view.agent_server_store.display_names[view.agent.id] or { view.agent.id.clone() }
	mut icon := ?string(none)
	if known := view.agent_server_store.icons[view.agent.id] {
		icon = known.clone()
	} else if known := view.agent_server_store.registry_icons[view.agent.id] {
		icon = known.clone()
	}
	current := ThreadView.new(&ThreadViewOptions{
		root_thread_id:               view.thread_id.clone()
		thread:                       session
		conversation:                 conv
		connection:                   connection
		server_view_id:               view.entity_id.clone()
		workspace:                    view.workspace.clone()
		project_id:                   'project:${view.entity_id}'
		project_available:            true
		project_local:                !view.project.via_collab && !view.project.via_remote_server
		workspace_available:          view.workspace != ''
		entry_view_state_id:          entry_id
		list_state:                   list_state
		session_capabilities:         capabilities
		config_options_view:          config_options
		mode_selector:                mode_selector
		model_selector:               model_selector
		profile_selector:             connection.native && id in connection.native_threads
		agent_display_name:           display_name.clone()
		agent_id:                     view.agent.id.clone()
		agent_icon:                   view.agent.logo.clone()
		agent_icon_from_external_svg: icon
		resumed_without_history:      resumed_without_history
		code_span_resolver:           view.code_span_resolver
		thread_store:                 view.thread_store
		initial_content:              initial_content
		subscriptions:                ['thread_events', 'action_log']
		active_model_name:            connection.active_model_names[id] or { none }
	}, mut window, mut cx)
	return current
}

pub fn (mut view ConversationView) handle_auth_required(err ExternalError, connection &AgentConnection, resume_start bool, mut window Window, mut cx ViewContext) {
	auth_state := AuthState{ kind: .unauthenticated, description: err.auth_description }
	if mut connected := view.as_connected_mut() {
		connected.auth_state = auth_state
		if mut active := connected.active_view() {
			active.message_queue.pause()
			cx.notify()
		}
		cx.emit(ViewEvent{ kind: 'state_change' })
		if active := connected.active_view() {
			if window.focus_handle == active.message_editor.focus_handle {
				window.focus(view.focus_handle.clone(), mut cx)
			}
		}
	} else {
		subscription := request_elicitation_subscription(connection, mut cx)
		mut deferred := ?DeferredSessionStart(none)
		if loading := view.server_state.loading {
			if resume_start {
				deferred = DeferredSessionStart{ loading: loading, signed_in_pending: true }
			}
		}
		view.set_server_state(ServerState{ kind: .connected, connected: &ConnectedServerState{ auth_state: auth_state, deferred_start: deferred, connection: connection, request_elicitation_subscription: subscription } }, mut cx)
	}
	cx.notify()
}

pub fn (mut view ConversationView) handle_load_error(err acpthread.LoadError, mut window Window, mut cx ViewContext) {
	if active := view.root_thread_view() {
		if window.focus_handle == active.message_editor.focus_handle {
			window.focus(view.focus_handle.clone(), mut cx)
		}
	}
	view.emit_load_error_telemetry(&err, mut cx)
	view.set_server_state(ServerState{ kind: .load_error, error: err }, mut cx)
}

pub fn (mut view ConversationView) handle_agent_servers_updated(mut window Window, mut cx ViewContext) {
	// Reattachment after observation loss must not reuse the cached, closed connection.
	if view.recovery != none { return }
	// If we're in a LoadError state OR have a thread_error set (which can happen
	// when agent.connect() fails during loading), retry loading the thread.
	// This handles the case where a thread is restored before authentication completes.
	mut should_retry := view.server_state.kind == .load_error
	if connected := view.as_connected() {
		should_retry = connected.auth_state.is_ok() && connected.has_thread_error(&cx)
	}
	if should_retry {
		if mut active := view.root_thread_view() { active.clear_thread_error(mut cx) }
		view.reset(mut window, mut cx)
	}
}

pub fn (mut view ConversationView) authenticate(method string, mut window Window, mut cx ViewContext) {
	if !cx.ui.workspace.available { return }
	mut connected := view.as_connected_mut() or { return }
	connection := connected.connection
	mut selected := ?AuthMethod(none)
	for advertised in connection.auth_methods {
		if advertised.id == method && advertised.supported {
			selected = advertised.clone()
			break
		}
	}
	advertised := selected or { return }
	if connected.auth_state.kind != .unauthenticated { return }
	connected.auth_state.pending_auth_method = method.clone()
	view.cancel_auth_task(mut cx)
	terminal_auth := advertised.terminal_auth || advertised.terminal_login != none
	task := new_view_task(if terminal_auth { 'terminal_auth' } else { 'authenticate' })
	view.auth_task = task.clone()
	view.auth_connection = connection
	view.auth_method = method.clone()
	view.auth_login = none
	cx.emit(ViewEvent{ kind: 'state_change' })
	cx.notify()
	connection_effect(connection, if terminal_auth {
		'connection.terminal_auth_task'
	} else {
		'connection.authenticate'
	}, '', {
		'task_id': task.id.clone()
		'method':  method
		'window':  window.id.clone()
	}, mut cx)
}

pub fn (mut view ConversationView) complete_terminal_auth_descriptor(task_id string, login ?TerminalLogin, failure ?ExternalError, mut window Window, mut cx ViewContext) ! {
	task := view.auth_task or { return error('Authentication was replaced') }
	if task.id != task_id || task.kind != 'terminal_auth' || task.cancelled {
		return error('Authentication completion is stale')
	}
	if err := failure {
		view.complete_authentication(task_id, err.clone(), mut window, mut cx)!
		return
	}
	descriptor := login or { return error('Terminal authentication adapter supplied neither a command nor an error') }
	method := view.auth_method or { return error('Authentication method was replaced') }
	view.auth_login = spawn_external_agent_login(descriptor.clone(), view.workspace, &view.project, method, false, mut window, mut cx)
	if running := view.auth_login {
		if !running.task.pending { view.complete_login_result(task_id, mut window, mut cx)! }
	}
}

pub fn (mut view ConversationView) complete_login_result(task_id string, mut window Window, mut cx ViewContext) ! {
	running := view.auth_login or { return error('Terminal authentication task was replaced') }
	if running.task.pending { return error('Terminal authentication is still pending') }
	if failure := running.task.error {
		view.complete_authentication(task_id, ExternalError{ message: failure.clone() }, mut window, mut cx)!
	} else {
		view.complete_authentication(task_id, none, mut window, mut cx)!
	}
}

pub fn (mut view ConversationView) complete_authentication(task_id string, failure ?ExternalError, mut window Window, mut cx ViewContext) ! {
	task := view.auth_task or { return error('Authentication was replaced') }
	if task.id != task_id || task.cancelled || task.kind !in ['authenticate', 'terminal_auth'] {
		return error('Authentication completion is stale')
	}
	connection := view.auth_connection or { return error('Authentication connection was replaced') }
	if err := failure {
		connection_effect(connection, 'telemetry.authenticate_agent_failed', '', {}, mut cx)
		view.authentication_failed(err.clone(), mut cx)
	} else {
		connection_effect(connection, 'telemetry.authenticate_agent_succeeded', '', {}, mut cx)
		view.authentication_succeeded(mut window, mut cx)
	}
	view.auth_task = none
	view.auth_login = none
	view.auth_connection = none
	view.auth_method = none
}

pub fn (mut view ConversationView) cancel_auth_task(mut cx ViewContext) {
	if task := view.auth_task {
		cx.effect(HostEffect{
			kind:    'cancel_task'
			payload: {
				'task_id': task.id.clone()
			}
		})
	}
	if mut login := view.auth_login {
		if login.task.pending {
			login.task.cancelled = true
			login.task.pending = false
			cx.effect(HostEffect{
				kind:    'cancel_task'
				payload: {
					'task_id': login.task.id.clone()
				}
			})
		}
	}
	view.auth_task = none
	view.auth_login = none
	view.auth_connection = none
	view.auth_method = none
}

pub fn (mut view ConversationView) authentication_failed(err ExternalError, mut cx ViewContext) {
	view.cancel_request_elicitations(mut cx)
	message := err.protocol_message or { err.message.clone() }
	if mut connected := view.as_connected_mut() {
		if connected.auth_state.kind == .unauthenticated {
			connected.auth_state.pending_auth_method = none
			connected.auth_state.description = 'Sign-in did not complete: ${message}'
			cx.emit(ViewEvent{ kind: 'state_change' })
		}
	}
	if mut active := view.root_thread_view() { active.handle_thread_error(err, mut cx) }
	cx.notify()
}

pub fn (mut view ConversationView) authentication_succeeded(mut window Window, mut cx ViewContext) {
	if mut connected := view.as_connected_mut() {
		connection_effect(connected.connection, 'connection.refresh_auth_status', '', {}, mut cx)
		if mut deferred := connected.deferred_start {
			if deferred.signed_in_pending {
				deferred.signed_in_pending = false
				deferred.signed_in_received = true
				connected.deferred_start = deferred.clone()
				cx.effect(HostEffect{
					kind:    'resume_preflight_auth'
					payload: {
						'task_id':   deferred.loading.load_task.id.clone()
						'signed_in': 'true'
					}
				})
			}
			return
		}
	}
	// Rebuilding the view can drop receipt records and unsent input.
	// Refreshing credentials must not act as a retry.
	if mut active := view.root_thread_view() {
		if active.thread.uses_reported_activity() {
			if mut connected := view.as_connected_mut() {
				connected.auth_state = AuthState{ kind: .ok }
			}
			active.clear_thread_error(mut cx)
			cx.emit(ViewEvent{ kind: 'state_change' })
			cx.notify()
			return
		}
	}
	view.reset(mut window, mut cx)
}

pub fn (mut view ConversationView) add_subagent_thread_views(parent_session_id string, mut window Window, mut cx ViewContext) {
	parent := view.thread_view(parent_session_id) or { return }
	for subagent in parent.thread.subagents() {
		view.add_subagent_thread_view(subagent, mut window, mut cx)
	}
	for subagent_id in subagent_sessions_referenced_by_tool_calls(parent.thread) {
		view.load_subagent_session(subagent_id, parent_session_id.clone(), mut cx)
	}
}

pub fn (mut view ConversationView) add_subagent_thread_view(subagent &acpthread.AcpThread, mut window Window, mut cx ViewContext) {
	mut connected := view.as_connected_mut() or { return }
	id := subagent.session_id()
	if id in connected.threads { return }
	mut conv := connected.conversation
	conv.register_thread(subagent, mut cx)
	current := view.new_thread_view(subagent, conv, false, none, mut window, mut cx)
	if mut current_connection := view.as_connected_mut() {
		current_connection.threads[id] = current
	}
}

// Restores a child session that a tool call references but its parent does not
// own, such as a native subagent from a thread loaded from the database. Children
// the parent already owns are never loaded: ACP forbids loading subagent sessions.
// Neither is any session where the subagents RFD applies, since a child referenced
// there may still be announced, and loading it first would reject the announcement.
pub fn (mut view ConversationView) load_subagent_session(subagent_id string, parent_session_id string, mut cx ViewContext) {
	connected := view.as_connected() or { return }
	if subagent_id in connected.threads || !connected.connection.supports_load_session || connected.connection.announces_subagents {
		return
	}
	parent := connected.threads[parent_session_id] or { return }
	if parent.thread.subagent(subagent_id.clone()) != none { return }
	work_dirs := parent.thread.work_dirs() or { view.project.default_work_dirs.clone() }
	task := new_view_task('load_subagent_session')
	view.pending_subagent_loads[task.id] = SubagentLoadRequest{ task: task.clone(), session_id: subagent_id.clone(), parent_session_id: parent_session_id.clone(), parent: parent.thread }
	connection_effect(connected.connection, 'connection.load_session', subagent_id, {
		'task_id':           task.id.clone()
		'parent_session_id': parent_session_id
		'work_dirs':         json2.encode(work_dirs, escape_unicode: true, time_as_unix: true)
	}, mut cx)
}

pub fn (mut view ConversationView) complete_subagent_session(task_id string, subagent ?&acpthread.AcpThread, failure ?ExternalError, mut cx ViewContext) ! {
	request := view.pending_subagent_loads[task_id] or { return error('Subagent load completion is stale') }
	view.pending_subagent_loads.delete(task_id.clone())
	if err := failure {
		cx.log_error(err.message)
		return
	}
	session := subagent or { return error('Subagent adapter supplied neither a session nor an error') }
	if parent := view.thread_view(request.parent_session_id) {
		if parent.thread == request.parent {
			mut parent_session := parent.thread
			parent_session.register_subagent(session, mut cx.acp)
			return
		}
	}
	cx.effect(HostEffect{
		kind:    'log.debug'
		payload: {
			'message': 'Subagent parent was released while its session loaded'
		}
	})
}

pub fn spawn_external_agent_login(login TerminalLogin, workspace string, project &Project, method string, previous_attempt bool, mut window Window, mut cx ViewContext) &TerminalLoginTask {
	mut task := &TerminalLoginTask{
		task:                   new_view_task('external_agent_login')
		login:                  login.clone()
		original_login:         login
		method:                 method
		previous_attempt:       previous_attempt
		remote_project:         project.via_remote_server
		node_runtime_available: project.node_runtime != none
		workspace:              workspace.clone()
		window_id:              window.id.clone()
	}
	if !cx.ui.workspace.terminal_panel_available {
		task.task.pending = false
		task.task.error = 'Terminal panel is unavailable'
		task.phase = .completed
		return task
	}
	command := task.login.command or { '' }
	if command == 'node' && project.node_runtime != none {
		// Have "node" command use Zed's managed Node runtime by default.
		task.phase = .resolving_node
		cx.effect(HostEffect{
			kind:    'resolve_managed_node_runtime'
			payload: {
				'task_id':   task.task.id.clone()
				'workspace': workspace
				'window':    window.id.clone()
			}
		})
	} else {
		task.prepare_terminal_login(mut cx)
	}
	return task
}

pub fn (mut task TerminalLoginTask) complete_node_runtime(binary_path ?string, mut cx ViewContext) ! {
	if task.phase != .resolving_node || !task.task.pending {
		return error('Node runtime completion is stale')
	}
	if path := binary_path { task.login.command = path.clone() }
	task.prepare_terminal_login(mut cx)
}

fn (mut task TerminalLoginTask) prepare_terminal_login(mut cx ViewContext) {
	command := task.login.command or {
		task.task.pending = false
		task.task.error = 'login command should be set'
		task.phase = .completed
		return
	}
	task.login.shell_program = command.clone()
	task.login.command = none
	task.login.shell_args = task.login.args.clone()
	task.login.args.clear()
	task.phase = .spawning
	cx.effect(HostEffect{
		kind:    'terminal_panel.spawn_login'
		payload: {
			'task_id':     task.task.id.clone()
			'program':     task.login.shell_program.clone()
			'args':        json2.encode(task.login.shell_args,
				escape_unicode: true
				time_as_unix:   true
			)
			'env':         json2.encode(task.login.env, escape_unicode: true, time_as_unix: true)
			'cwd':         json2.encode(task.login.cwd, escape_unicode: true, time_as_unix: true)
			'method':      task.method.clone()
			'passthrough': task.login.passthrough_payload.clone()
		}
	})
}

pub fn (mut task TerminalLoginTask) complete_spawn(terminal_id ?string, failure ?string, mut cx ViewContext) ! {
	if task.phase != .spawning || !task.task.pending {
		return error('Terminal login spawn completion is stale')
	}
	if err := failure {
		task.task.pending = false
		task.task.error = err.clone()
		task.phase = .completed
		return
	}
	task.terminal_id = terminal_id or { return error('Terminal adapter supplied neither a terminal nor an error') }
	task.success_patterns = if task.method in ['claude-login', 'spawn-gemini-cli'] {
		['Login successful', 'Type your message']
	} else {
		[]string{}
	}
	task.phase = .watching
	cx.effect(HostEffect{
		kind:    'terminal.wait_for_completed_task'
		payload: {
			'task_id':     task.task.id.clone()
			'terminal_id': task.terminal_id.clone()
		}
	})
	if task.success_patterns.len > 0 {
		task.next_poll_ms = cx.now_ms + 1000
		cx.effect(HostEffect{
			kind:    'terminal.poll_content'
			payload: {
				'task_id':     task.task.id.clone()
				'terminal_id': task.terminal_id.clone()
				'delay_ms':    '1000'
			}
		})
	}
}

pub fn (mut task TerminalLoginTask) observe_content(content string, failure ?string, mut cx ViewContext) ! {
	if task.phase != .watching || !task.task.pending {
		return error('Terminal output completion is stale')
	}
	// Look for specific output patterns to detect successful login.
	if err := failure {
		cx.log_error(err)
		task.task.pending = false
		task.task.error = 'exited before logging in'
		task.phase = .completed
		return
	}
	for pattern in task.success_patterns {
		if content.contains(pattern) {
			cx.effect(HostEffect{
				kind:    'terminal.kill_active_task'
				payload: {
					'terminal_id': task.terminal_id.clone()
					'task_id':     task.task.id.clone()
				}
			})
			task.task.pending = false
			task.phase = .completed
			return
		}
	}
	task.next_poll_ms = cx.now_ms + 1000
	cx.effect(HostEffect{
		kind:    'terminal.poll_content'
		payload: {
			'task_id':     task.task.id.clone()
			'terminal_id': task.terminal_id.clone()
			'delay_ms':    '1000'
		}
	})
}

pub fn (mut task TerminalLoginTask) observe_exit(exit_code ?int, mut cx ViewContext) ! {
	if task.phase != .watching || !task.task.pending {
		return error('Terminal exit completion is stale')
	}
	if task.success_patterns.len == 0 {
		// No success patterns specified: wait for the process to exit and check exit code.
		if code := exit_code {
			if code != 0 { task.task.error = 'Login command failed with exit code: Some(${code})' }
		} else {
			task.task.error = 'Login command terminated without exit status'
		}
		task.task.pending = false
		task.phase = .completed
		return
	}
	if !task.previous_attempt && task.remote_project && task.method == 'spawn-gemini-cli' {
		task.previous_attempt = true
		task.login = task.original_login.clone()
		command := task.login.command or { '' }
		if command == 'node' && task.node_runtime_available {
			task.phase = .resolving_node
			cx.effect(HostEffect{
				kind:    'resolve_managed_node_runtime'
				payload: {
					'task_id':   task.task.id.clone()
					'workspace': task.workspace.clone()
					'window':    task.window_id.clone()
				}
			})
		} else {
			task.prepare_terminal_login(mut cx)
		}
		return
	}
	task.task.pending = false
	task.task.error = 'exited before logging in'
	task.phase = .completed
}

pub fn (mut task TerminalLoginTask) observe_ready_events(content ?string, content_failure ?string, exited bool, exit_code ?int, mut cx ViewContext) ! {
	// The source select_biased! chooses successful output observation before an exit.
	if failure := content_failure {
		task.observe_content('', failure.clone(), mut cx)!
	} else if text := content {
		task.observe_content(text.clone(), none, mut cx)!
	}
	if task.task.pending && exited { task.observe_exit(exit_code, mut cx)! }
}
