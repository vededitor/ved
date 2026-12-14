// vtest vflags: -ownership
module debuggeruicore

import sync.arc

struct RegisteredAction {
	action   Action
	callback fn (&Workspace, Action) bool = dispatch_workspace_action
}

// GPUI dispatch is serialized on its application thread. These adapter fixtures
// use the same serialized rule; Arc owns captured state without leaking it.
@[heap]
struct Recorder {
mut:
	events            []string
	registered        []RegisteredAction
	snapshot          SessionSnapshot
	panel_present     bool = true
	session_present   bool = true
	workspace_present bool = true
	toggle_result     bool
	position          ?BufferPosition = BufferPosition{ buffer_id: 9, row: 44, column: 3 }
	path              ?string         = '/src/main.v'
	selection         Utf16Range      = Utf16Range{2, 8}
	text              ?string         = 'answer'
}

fn record(log &arc.Arc[Recorder], event string) {
	mut state := unsafe { &Recorder(log.get()) }
	state.events << event
}

fn clear_events(log &arc.Arc[Recorder]) {
	mut state := unsafe { &Recorder(log.get()) }
	state.events.clear()
}

struct RecordingLease {
	log arc.Arc[Recorder]
}

fn (backend &RecordingLease) detach(id u64, errors bool) {
	record(&backend.log, 'detach:${id}:${errors}')
}

fn (backend &RecordingLease) cancel(id u64) { record(&backend.log, 'cancel:${id}') }

fn fixture_lease(log &arc.Arc[Recorder], id u64) NativeLease {
	return native_lease(id, RecordingLease{log.clone()})
}

struct RecordingSession {
	log arc.Arc[Recorder]
}

fn (backend &RecordingSession) snapshot(_ u64) SessionSnapshot {
	record(&backend.log, 'snapshot')
	return backend.log.get().snapshot.clone()
}

fn (backend &RecordingSession) command(id u64, command SessionCommand) {
	record(&backend.log, 'command:${id}:${command}')
}

fn (backend &RecordingSession) toggle_frame_filter(_ u64, status ?ThreadStatus) {
	value := if actual := status { actual.str() } else { 'none' }
	record(&backend.log, 'frame_filter:${value}')
}

fn (backend &RecordingSession) run_to_position(id u64, breakpoint SourceBreakpoint, thread_id i64) {
	assert breakpoint.message == none && breakpoint.condition == none && breakpoint.hit_condition == none
	assert breakpoint.state == .enabled
	record(&backend.log, 'run:${id}:${breakpoint.row}:${breakpoint.path}:${thread_id}')
}

fn (backend &RecordingSession) evaluate(id u64, request EvaluateRequest) NativeLease {
	assert request.context == .repl && request.format == none
	frame := request.stack_frame_id or { -1 }
	record(&backend.log, 'evaluate:${id}:${request.text}:${frame}')
	return fixture_lease(&backend.log, 80)
}

fn fixture_session(log &arc.Arc[Recorder]) arc.Arc[DebugSession] {
	return debug_session(7, RecordingSession{log.clone()})
}

struct RecordingWorkspace {
	log     arc.Arc[Recorder]
	session arc.Arc[DebugSession]
}

fn (backend &RecordingWorkspace) register_spawn(_ u64, _ fn (&Workspace, &SpawnRequest)) {
	record(&backend.log, 'register:spawn')
}

fn (backend &RecordingWorkspace) register_action(_ u64, action Action, callback fn (&Workspace, Action) bool) {
	record(&backend.log, 'register:${action}')
	mut state := unsafe { &Recorder(backend.log.get()) }
	state.registered << RegisteredAction{action, callback}
}

fn (backend &RecordingWorkspace) register_action_renderer(_ u64, _ fn (&Workspace) SessionBindings) {
	record(&backend.log, 'register:workspace_renderer')
}

fn (backend &RecordingWorkspace) toggle_panel_focus(_ u64) bool {
	record(&backend.log, 'toggle_focus')
	return backend.log.get().toggle_result
}

fn (backend &RecordingWorkspace) close_panel(_ u64) { record(&backend.log, 'close_panel') }

fn (backend &RecordingWorkspace) show_modal(_ u64, mode NewProcessMode, target ?RevealTarget) {
	value := if actual := target { actual.value.clone() } else { 'none' }
	record(&backend.log, 'modal:${mode}:${value}')
}

fn (backend &RecordingWorkspace) debug_panel_present(_ u64) bool {
	return backend.log.get().panel_present
}

fn (backend &RecordingWorkspace) rerun_last_session(_ u64) { record(&backend.log, 'rerun_last') }

fn (backend &RecordingWorkspace) shutdown_sessions(_ u64) NativeLease {
	record(&backend.log, 'shutdown')
	return fixture_lease(&backend.log, 4)
}

fn (backend &RecordingWorkspace) active_session(_ u64) ?arc.Arc[DebugSession] {
	if !backend.log.get().session_present { return none }
	return backend.session.clone()
}

fn (backend &RecordingWorkspace) spawn_tasks_filtered(_ u64, filter TaskFilter, overrides ?TaskOverrides) NativeLease {
	tasks := [TaskSpec{ label: 'build', tags: ['debug'] },
		TaskSpec{ label: 'build-extra', tags: ['release'] },
		TaskSpec{ label: 'check', tags: ['debug', 'debugger'] }]
	for task in tasks { if filter.matches(&task) { record(&backend.log, 'task:${task.label}') } }
	if values := overrides {
		if target := values.reveal_target { record(&backend.log, 'override:${target.value}') }
	} else {
		record(&backend.log, 'override:none')
	}
	return fixture_lease(&backend.log, 70)
}

fn fixture_workspace(log &arc.Arc[Recorder], session &arc.Arc[DebugSession]) Workspace {
	return new_workspace(5, RecordingWorkspace{log.clone(), session.clone()})
}

struct RecordingEditor {
	log                arc.Arc[Recorder]
	retained_workspace Workspace
}

fn (backend &RecordingEditor) workspace(_ u64) ?Workspace {
	if !backend.log.get().workspace_present { return none }
	return backend.retained_workspace.clone()
}

fn (backend &RecordingEditor) install_action_renderer(_ u64, _ fn (&Editor) EditorBindings) NativeLease {
	record(&backend.log, 'register:editor_renderer')
	return fixture_lease(&backend.log, 3)
}

fn (backend &RecordingEditor) cursor_buffer_position(_ u64) ?BufferPosition {
	record(&backend.log, 'cursor')
	if position := backend.log.get().position { return position.clone() }
	return none
}

fn (backend &RecordingEditor) abs_path_from_buffer(id u64) ?string {
	record(&backend.log, 'path:${id}')
	if value := backend.log.get().path { return value.clone() }
	return none
}

fn (backend &RecordingEditor) newest_selection_utf16(_ u64) Utf16Range {
	record(&backend.log, 'selection')
	return backend.log.get().selection.clone()
}

fn (backend &RecordingEditor) text_for_range(_ u64, range Utf16Range) ?string {
	assert range.start == 2 && range.end == 8
	record(&backend.log, 'text:2:8')
	if value := backend.log.get().text { return value.clone() }
	return none
}

fn fixture_editor(log &arc.Arc[Recorder], workspace &Workspace) Editor {
	return new_editor(3, RecordingEditor{log.clone(), workspace.clone()})
}

struct RecordingApp {
	log       arc.Arc[Recorder]
	workspace Workspace
	editor    Editor
}

fn (backend &RecordingApp) register_followable_view(name string) {
	record(&backend.log, 'followable:${name}')
}

fn (backend &RecordingApp) observe_new_workspaces(observer fn (&Workspace)) NativeLease {
	record(&backend.log, 'observe:workspaces')
	observer(&backend.workspace)
	return fixture_lease(&backend.log, 1)
}

fn (backend &RecordingApp) observe_new_editors(observer fn (&Editor)) NativeLease {
	record(&backend.log, 'observe:editors')
	observer(&backend.editor)
	return fixture_lease(&backend.log, 2)
}

fn test_action_definitions_and_payload_defaults() {
	definitions := action_definitions()
	assert definitions.len == 28
	assert definitions[0].name == 'Start' && definitions[0].namespace == 'debugger'
	assert definitions[23].deprecated_aliases == ['debugger::RerunLastSession']
	assert definitions[26].deny_unknown_fields
	assert definitions[27].namespace == 'dev'
	assert ToggleDataBreakpoint{}.access_type == none
	assert workspace_bindings().actions == [Action.spawn, .toggle_focus, .toggle_panel, .start,
		.rerun, .shutdown_debug_adapters]
}

fn cancel_local_lease(log &arc.Arc[Recorder]) {
	mut lease := fixture_lease(log, 10)
	defer { lease.drop() }
	assert lease.id == 10
}

fn test_native_lease_detach_cancel_and_backend_release() {
	log := arc.new(Recorder{})
	cancel_local_lease(&log)
	assert log.get().events == ['cancel:10']
	assert log.strong_count() == 1
	fixture_lease(&log, 11).detach(false)
	fixture_lease(&log, 12).detach(true)
	assert log.get().events == ['cancel:10', 'detach:11:false', 'detach:12:true']
	assert log.strong_count() == 1
}

fn test_init_registration_and_workspace_action_order() {
	log := arc.new(Recorder{})
	session := fixture_session(&log)
	workspace := fixture_workspace(&log, &session)
	editor := fixture_editor(&log, &workspace)
	app := AppApi(RecordingApp{log.clone(), workspace.clone(), editor.clone()})
	init(&app)
	assert log.get().events == ['followable:DebugSession', 'observe:workspaces', 'register:spawn',
		'register:toggle_focus', 'register:toggle_panel', 'register:start', 'register:rerun',
		'register:shutdown_debug_adapters', 'register:workspace_renderer', 'detach:1:false',
		'observe:editors', 'register:editor_renderer', 'detach:3:false', 'detach:2:false']
	clear_events(&log)
	for registration in log.get().registered {
		assert registration.callback(&workspace, registration.action)
	}
	assert log.get().events == ['toggle_focus', 'toggle_focus', 'close_panel', 'modal:debug:none',
		'rerun_last', 'shutdown', 'detach:4:false']
	mut state := unsafe { &Recorder(log.get()) }
	state.panel_present = false
	clear_events(&log)
	assert dispatch_workspace_action(&workspace, .rerun)
	assert log.get().events.len == 0
}

fn test_spawn_filters_overrides_and_modal() {
	log := arc.new(Recorder{})
	session := fixture_session(&log)
	workspace := fixture_workspace(&log, &session)
	request := SpawnRequest{ kind: .by_name, task_name: 'build'.to_owned() }
	spawn_task_or_modal(&workspace, &request)
	assert request.task_name == 'build'
	assert log.get().events == ['task:build', 'override:none', 'detach:70:true']
	clear_events(&log)
	spawn_task_or_modal(&workspace, &SpawnRequest{ kind: .by_tag, task_tag: 'debug', reveal_target: RevealTarget{'center'} })
	assert log.get().events == ['task:build', 'task:check', 'override:center', 'detach:70:true']
	clear_events(&log)
	spawn_task_or_modal(&workspace, &SpawnRequest{ kind: .via_modal, reveal_target: RevealTarget{'dock'} })
	assert log.get().events == ['modal:task:dock']
}

fn expired_workspace_handlers(log &arc.Arc[Recorder]) SessionBindings {
	session := fixture_session(log)
	workspace := fixture_workspace(log, &session)
	return render_workspace_actions(&workspace)
}

fn test_workspace_render_guards_capabilities_and_weak_capture() {
	log := arc.new(Recorder{
		snapshot: SessionSnapshot{
			thread_status:                             .stopped
			supports_step_back:                        true
			supports_single_thread_execution_requests: true
			attached:                                  true
		}
	})
	session := fixture_session(&log)
	workspace := fixture_workspace(&log, &session)
	bindings := render_workspace_actions(&workspace)
	assert bindings.actions() == [Action.step_into, .step_over, .step_out, .step_back,
		.continue_program, .continue_thread, .detach, .restart, .rerun_session, .stop,
		.toggle_ignore_breakpoints, .toggle_user_frames]
	clear_events(&log)
	for action in bindings.actions() {
		assert bindings.dispatch(action)
	}
	assert log.get().events == ['command:7:step_in', 'command:7:step_over', 'command:7:step_out',
		'command:7:step_back', 'command:7:continue_program', 'command:7:continue_thread',
		'command:7:detach_client', 'command:7:restart_session', 'command:7:rerun_session',
		'command:7:stop_thread', 'command:7:toggle_ignore_breakpoints', 'snapshot',
		'frame_filter:stopped']
	mut state := unsafe { &Recorder(log.get()) }
	state.snapshot = SessionSnapshot{ thread_status: .running }
	assert render_workspace_actions(&workspace).actions() == [Action.pause, .restart, .rerun_session,
		.stop, .toggle_ignore_breakpoints, .toggle_user_frames]
	clear_events(&log)
	assert bindings.dispatch(.toggle_user_frames)
	assert log.get().events == ['snapshot', 'frame_filter:running']
	state.snapshot = SessionSnapshot{ thread_status: .stopped }
	assert render_workspace_actions(&workspace).handlers.len == 9
	state.snapshot = SessionSnapshot{ terminated: true }
	assert render_workspace_actions(&workspace).handlers.len == 0
	state.snapshot = SessionSnapshot{}
	state.session_present = false
	assert render_workspace_actions(&workspace).handlers.len == 0
	state.panel_present = false
	assert render_workspace_actions(&workspace).handlers.len == 0
	state.panel_present = true
	state.session_present = true
	dead := expired_workspace_handlers(&log)
	assert !dead.dispatch(.restart)
}

fn test_editor_action_phase_guards_ranges_and_propagation() {
	log := arc.new(Recorder{
		snapshot: SessionSnapshot{
			any_stopped_thread:      true
			selected_thread_id:      i64(11)
			selected_stack_frame_id: i64(22)
		}
	})
	session := fixture_session(&log)
	workspace := fixture_workspace(&log, &session)
	editor := fixture_editor(&log, &workspace)
	bindings := render_editor_actions(&editor)
	assert bindings.handlers.len == 2 && bindings.handlers[0].enabled
	clear_events(&log)
	mut cx := DispatchContext{}
	assert !bindings.dispatch(.run_to_cursor, .capture, mut cx)
	assert log.get().events.len == 0
	assert bindings.dispatch(.run_to_cursor, .bubble, mut cx)
	assert !cx.propagation_stopped
	assert log.get().events == ['cursor', 'path:9', 'snapshot', 'run:7:44:/src/main.v:11']
	clear_events(&log)
	assert bindings.dispatch(.evaluate_selected_text, .capture, mut cx)
	assert cx.propagation_stopped
	assert log.get().events == ['selection', 'text:2:8', 'snapshot', 'evaluate:7:answer:22',
		'detach:80:false']
	mut state := unsafe { &Recorder(log.get()) }
	state.path = none
	clear_events(&log)
	assert !bindings.dispatch(.run_to_cursor, .bubble, mut cx)
	assert log.get().events == ['cursor', 'path:9']
	state.text = none
	cx.propagation_stopped = false
	assert !bindings.dispatch(.evaluate_selected_text, .bubble, mut cx)
	assert !cx.propagation_stopped
	state.snapshot = SessionSnapshot{}
	assert !render_editor_actions(&editor).handlers[0].enabled
	state.workspace_present = false
	assert render_editor_actions(&editor).handlers.len == 0
	state.workspace_present = true
	state.panel_present = false
	assert render_editor_actions(&editor).handlers.len == 0
	state.panel_present = true
	state.session_present = false
	assert render_editor_actions(&editor).handlers.len == 0
	state.session_present = true
	state.snapshot = SessionSnapshot{ terminated: true }
	assert render_editor_actions(&editor).handlers.len == 0
}

struct RetainedHandlers {
	bindings EditorBindings
	session  arc.Weak[DebugSession]
}

fn editor_handlers_after_scope(log &arc.Arc[Recorder]) RetainedHandlers {
	session := fixture_session(log)
	workspace := fixture_workspace(log, &session)
	editor := fixture_editor(log, &workspace)
	return RetainedHandlers{render_editor_actions(&editor), session.downgrade()}
}

fn consume_editor_bindings(retained RetainedHandlers) arc.Weak[DebugSession] {
	assert retained.bindings.handlers.len == 2
	return retained.session.clone()
}

fn test_editor_handlers_keep_session_and_release_after_final_drop() {
	log := arc.new(Recorder{})
	mut retained := editor_handlers_after_scope(&log)
	if mut session := retained.session.upgrade() {
		assert session.strong_count() == 3
		session.drop()
	} else {
		assert false
	}
	mut cx := DispatchContext{}
	assert !retained.bindings.dispatch(.evaluate_selected_text, .bubble, mut cx)
	assert !cx.propagation_stopped
	if mut session := retained.session.upgrade() {
		assert session.strong_count() == 3
		session.drop()
	} else {
		assert false
	}
	released := consume_editor_bindings(retained)
	assert released.upgrade() == none
}
