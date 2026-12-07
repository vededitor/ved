// SPDX-License-Identifier: GPL-3.0-or-later
module debuggeruicore

import sync.arc

pub fn init(app &AppApi) {
	app.register_followable_view('DebugSession')
	app.observe_new_workspaces(register_workspace).detach(false)
	app.observe_new_editors(register_editor).detach(false)
}

pub struct WorkspaceBindings {
pub:
	actions []Action
}

pub fn workspace_bindings() WorkspaceBindings {
	return WorkspaceBindings{
		actions: [.spawn, .toggle_focus, .toggle_panel, .start, .rerun, .shutdown_debug_adapters]
	}
}

pub fn register_workspace(workspace &Workspace) {
	api := workspace.api.get()
	api.register_spawn(workspace.id, spawn_task_or_modal)
	for action in [Action.toggle_focus, .toggle_panel, .start, .rerun, .shutdown_debug_adapters] {
		api.register_action(workspace.id, action, dispatch_workspace_action)
	}
	api.register_action_renderer(workspace.id, render_workspace_actions)
}

pub fn register_editor(editor &Editor) {
	editor.entity.get().api.install_action_renderer(editor.entity.get().id, render_editor_actions).detach(false)
}

pub fn (bindings &WorkspaceBindings) dispatch(workspace &Workspace, action Action) bool {
	if action !in bindings.actions { return false }
	return dispatch_workspace_action(workspace, action)
}

pub fn dispatch_workspace_action(workspace &Workspace, action Action) bool {
	api := workspace.api.get()
	match action {
		.toggle_focus { api.toggle_panel_focus(workspace.id) }
		.toggle_panel {
			if !api.toggle_panel_focus(workspace.id) { api.close_panel(workspace.id) }
		}
		.start { api.show_modal(workspace.id, .debug, none) }
		.rerun {
			if api.debug_panel_present(workspace.id) { api.rerun_last_session(workspace.id) }
		}
		.shutdown_debug_adapters { api.shutdown_sessions(workspace.id).detach(false) }
		else { return false }
	}
	return true
}

pub fn (bindings &WorkspaceBindings) spawn(workspace &Workspace, request &SpawnRequest) {
	assert Action.spawn in bindings.actions
	spawn_task_or_modal(workspace, request)
}

pub fn spawn_task_or_modal(workspace &Workspace, action &SpawnRequest) {
	api := workspace.api.get()
	match action.kind {
		.by_name, .by_tag {
			mut overrides := ?TaskOverrides(none)
			if target := action.reveal_target {
				overrides = TaskOverrides{ reveal_target: target.clone() }
			}
			filter := if action.kind == .by_name {
				TaskFilter{ kind: .name, text: action.task_name.clone() }
			} else {
				TaskFilter{ kind: .tag, text: action.task_tag.clone() }
			}
			api.spawn_tasks_filtered(workspace.id, filter, overrides).detach(true)
		}
		.via_modal { api.show_modal(workspace.id, .task, action.reveal_target) }
	}
}

pub struct SessionActionHandler {
pub:
	action Action
mut:
	running arc.Weak[RunningState]
}

pub struct SessionBindings {
pub:
	handlers []SessionActionHandler
}

fn append_session_action(mut handlers []SessionActionHandler, running &arc.Arc[RunningState], action Action) {
	handlers << SessionActionHandler{ action: action, running: running.downgrade() }
}

pub fn render_workspace_actions(workspace &Workspace) SessionBindings {
	api := workspace.api.get()
	if !api.debug_panel_present(workspace.id) { return SessionBindings{} }
	mut session := api.active_session(workspace.id) or { return SessionBindings{} }
	defer { session.drop() }
	mut running := session.get().running_state.clone()
	defer { running.drop() }
	snapshot := running.get().api.snapshot(running.get().id)
	if snapshot.terminated { return SessionBindings{} }
	mut handlers := []SessionActionHandler{}
	if snapshot.thread_status == ?ThreadStatus(ThreadStatus.running) {
		append_session_action(mut handlers, &running, .pause)
	}
	if snapshot.thread_status == ?ThreadStatus(ThreadStatus.stopped) {
		append_session_action(mut handlers, &running, .step_into)
		append_session_action(mut handlers, &running, .step_over)
		append_session_action(mut handlers, &running, .step_out)
		if snapshot.supports_step_back or { false } {
			append_session_action(mut handlers, &running, .step_back)
		}
		append_session_action(mut handlers, &running, .continue_program)
		if snapshot.supports_single_thread_execution_requests or { false } {
			append_session_action(mut handlers, &running, .continue_thread)
		}
	}
	if snapshot.attached { append_session_action(mut handlers, &running, .detach) }
	for action in [Action.restart, .rerun_session, .stop, .toggle_ignore_breakpoints,
		.toggle_user_frames] {
		append_session_action(mut handlers, &running, action)
	}
	return SessionBindings{handlers}
}

pub fn (bindings &SessionBindings) actions() []Action {
	mut actions := []Action{cap: bindings.handlers.len}
	for index in 0 .. bindings.handlers.len { actions << bindings.handlers[index].action }
	return actions
}

pub fn (bindings &SessionBindings) dispatch(action Action) bool {
	for index in 0 .. bindings.handlers.len {
		handler := &bindings.handlers[index]
		if handler.action == action { return handler.invoke() }
	}
	return false
}

fn (handler &SessionActionHandler) invoke() bool {
	mut running := handler.running.upgrade() or { return false }
	defer { running.drop() }
	state := running.get()
	if handler.action == .toggle_user_frames {
		state.api.toggle_frame_filter(state.id, state.api.snapshot(state.id).thread_status)
		return true
	}
	command := match handler.action {
		.pause { SessionCommand.pause_thread }
		.step_into { .step_in }
		.step_over { .step_over }
		.step_out { .step_out }
		.step_back { .step_back }
		.continue_program { .continue_program }
		.continue_thread { .continue_thread }
		.detach { .detach_client }
		.restart { .restart_session }
		.rerun_session { .rerun_session }
		.stop { .stop_thread }
		.toggle_ignore_breakpoints { .toggle_ignore_breakpoints }
		else { return false }
	}
	state.api.command(state.id, command)
	return true
}

pub struct EditorActionHandler {
pub:
	action  Action
	enabled bool
mut:
	editor  arc.Weak[EditorEntity]
	session arc.Arc[DebugSession]
}

pub struct EditorBindings {
pub:
	handlers []EditorActionHandler
}

pub struct DispatchContext {
pub mut:
	propagation_stopped bool
}

pub fn render_editor_actions(editor &Editor) EditorBindings {
	entity := editor.entity.get()
	mut workspace := entity.api.workspace(entity.id) or { return EditorBindings{} }
	defer { workspace.drop() }
	api := workspace.api.get()
	if !api.debug_panel_present(workspace.id) { return EditorBindings{} }
	mut session := api.active_session(workspace.id) or { return EditorBindings{} }
	defer { session.drop() }
	running := session.get().running_state.get()
	snapshot := running.api.snapshot(running.id)
	if snapshot.terminated { return EditorBindings{} }
	return EditorBindings{
		handlers: [
			EditorActionHandler{
				action:  .run_to_cursor
				enabled: snapshot.any_stopped_thread
				editor:  editor.entity.downgrade()
				session: session.clone()
			},
			EditorActionHandler{
				action:  .evaluate_selected_text
				enabled: true
				editor:  editor.entity.downgrade()
				session: session.clone()
			},
		]
	}
}

pub fn (bindings &EditorBindings) dispatch(action Action, phase DispatchPhase, mut cx DispatchContext) bool {
	for index in 0 .. bindings.handlers.len {
		handler := &bindings.handlers[index]
		if handler.action == action && handler.enabled { return handler.invoke(phase, mut cx) }
	}
	return false
}

fn (handler &EditorActionHandler) invoke(phase DispatchPhase, mut cx DispatchContext) bool {
	if handler.action == .run_to_cursor && phase != .bubble { return false }
	mut editor := handler.editor.upgrade() or { return false }
	defer { editor.drop() }
	entity := editor.get()
	running := handler.session.get().running_state.get()
	if handler.action == .run_to_cursor {
		position := entity.api.cursor_buffer_position(entity.id) or { return false }
		path := entity.api.abs_path_from_buffer(position.buffer_id) or { return false }
		breakpoint := SourceBreakpoint{ row: position.row, path: path, state: .enabled }
		if thread_id := running.api.snapshot(running.id).selected_thread_id {
			running.api.run_to_position(running.id, breakpoint, thread_id)
		}
		return true
	}
	if handler.action == .evaluate_selected_text {
		range := entity.api.newest_selection_utf16(entity.id)
		text := entity.api.text_for_range(entity.id, range) or { return false }
		stack_id := running.api.snapshot(running.id).selected_stack_frame_id
		running.api.evaluate(running.id, EvaluateRequest{
			text:           text
			context:        .repl
			stack_frame_id: stack_id
			format:         none
		}).detach(false)
		cx.propagation_stopped = true
		return true
	}
	return false
}
