// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerpanel

import sync.arc

struct RecordedCommand implements IClone {
	action   NativeAction
	target   u64
	text     string
	index    ?int
	flag     bool
	item     PaneItem
	position Point
}

struct RecordedPersistence implements IClone {
	operation   PersistOperation
	path        string
	text        string
	row         u32
	column      u32
	worktree_id u64
}

struct Fixture {
mut:
	dock             DockPosition = .bottom
	history          bool         = true
	button           bool         = true
	worktrees        []Handle
	visible          []u64
	sessions         map[u64]SessionInfo
	running          map[u64]RunningInfo
	commands         []RecordedCommand
	subscriptions    []SubscriptionRequest
	jobs             []Job
	creations        []CreateSession
	boots            []BootSession
	persistence      []RecordedPersistence
	logs             []string
	sequence         []string
	next_id          u64  = 100
	adapter_found    bool = true
	last             OptionalScheduledScenario
	has_inventory    bool = true
	has_breakpoints  bool
	buffer_worktree  ?u64
	resolve_failure  bool
	boot_failure     bool
	redact_failure   bool
	prompt_answer    int
	prompt_failure   bool
	last_worktree    u64
	directory_exists bool
	file_exists      bool
	text             string
	pretty           string = '{\n"label": "Run"\n}'
	root             string = '/project'
	path_found       bool   = true
	root_found       bool   = true
	has_pane         bool   = true
	focused          bool
}

fn fx_release(id u64) {
	mut state := unsafe { &Fixture(voidptr(id)) }
	assert state.jobs.len == 0, 'fixture executor jobs must be drained explicitly'
	unsafe {
		state.worktrees.free()
		state.visible.free()
		state.sessions.free()
		state.running.free()
		state.commands.free()
		state.subscriptions.free()
		state.jobs.free()
		state.creations.free()
		state.boots.free()
		state.persistence.free()
		state.logs.free()
		state.sequence.free()
		state.text.free()
		state.pretty.free()
		state.root.free()
	}
	state.last = OptionalScheduledScenario{}
	unsafe { free(state) }
}

fn fx_handle(kind EntityKind, id u64) Handle { return native_handle(kind, id, NativeResource{}) }

fn fx_state(resource &NativeResource) &Fixture { return unsafe { &Fixture(voidptr(resource.id)) } }

fn fx_host() Host {
	state := &Fixture{ worktrees: [fx_handle(.worktree, 1), fx_handle(.worktree, 2)], visible: [u64(2)], text: '[\n  "label": "Run",\n  "label": "Run"\n]' }
	return Host{ resource: arc.new(NativeResource{ id: unsafe { u64(voidptr(state)) }, release: fx_release }), initialize: fx_initialize, settings: fx_settings, project_info: fx_project, session_info: fx_session, running_info: fx_running, adapter: fx_adapter, buffer_worktree: fx_buffer, last_scenario: fx_last, create_session: fx_create_session, create_debug_session: fx_create_debug, resolve: fx_resolve, boot: fx_boot, shutdown: fx_shutdown, wait: fx_wait, session_exists: fx_exists, command: fx_command, subscribe: fx_subscribe, schedule: fx_schedule, prompt: fx_prompt, persist: fx_persist, redact: fx_redact, widget: fx_widget, has_pane_at: fx_has_pane, contains_focus: fx_focus, join_path: fx_join, log: fx_log, create_menu: fx_menu }
}

fn fx_initialize(_ &NativeResource, _ &Handle) !PanelInit {
	return PanelInit{ project: fx_handle(.project, 10), filesystem: fx_handle(.filesystem, 11), focus: fx_handle(.focus, 12), breakpoint_list: fx_handle(.breakpoint_list, 13), thread_picker: fx_handle(.popover, 14), session_picker: fx_handle(.popover, 15) }
}

fn fx_settings(resource &NativeResource) !Settings {
	state := fx_state(resource)
	return Settings{ dock: state.dock, default_width: 300, default_height: 180, button: state.button, history_enabled: state.history, tab_height: 32, local_settings_folder: '.zed', local_debug_relative_path: '.zed/debug.json', initial_debug_content: '[]' }
}

fn fx_project(resource &NativeResource, _ &Handle) !ProjectInfo {
	state := fx_state(resource)
	return ProjectInfo{ worktrees: state.worktrees.clone(), visible_worktree_ids: state.visible.clone(), has_task_inventory: state.has_inventory, has_breakpoints: state.has_breakpoints }
}

fn fx_session(resource &NativeResource, handle &Handle) !SessionInfo {
	state := fx_state(resource)
	if handle.id in state.sessions { return state.sessions[handle.id].clone() }
	return error('fixture session missing ${handle.id}')
}

fn fx_running(resource &NativeResource, handle &Handle) !RunningInfo {
	state := fx_state(resource)
	if handle.id in state.running { return state.running[handle.id].clone() }
	return error('fixture running state missing ${handle.id}')
}

fn fx_adapter(resource &NativeResource, _ &string, request &StartRequest) !AdapterInfo {
	state := fx_state(resource)
	return AdapterInfo{ found: state.adapter_found, has_child_label: request.request == 'child', child_label: 'Child' }
}

fn fx_buffer(resource &NativeResource, _ &Handle) !OptionalWorktree {
	state := fx_state(resource)
	return OptionalWorktree{ value: state.buffer_worktree }
}

fn fx_last(resource &NativeResource, _ &Handle) !OptionalScheduledScenario {
	state := fx_state(resource)
	return state.last.clone()
}

fn fx_create_session(resource &NativeResource, request &CreateSession) !Handle {
	mut state := fx_state(resource)
	state.next_id++
	id := state.next_id
	state.creations << request.clone()
	state.sequence << 'create:${id}'
	mut parent := ?Handle(none)
	parent = request.parent_clone()
	state.sessions[id] = session_info(parent, none, none, SessionInfo{ session_id: id, label: request.label.clone(), has_label: request.has_label, adapter: request.adapter.clone(), task_context: request.task_context.clone(), quirks: request.quirks, booting: true })
	return fx_handle(.session, id)
}

fn fx_create_debug(resource &NativeResource, request &CreateDebugSession) !DebugSession {
	mut state := fx_state(resource)
	id := request.session.id
	running := fx_handle(.running, id + 1000)
	state.running[running.id] = RunningInfo{
		session:      request.session.clone()
		active_pane:  fx_handle(.pane, id + 2000)
		terminal:     fx_handle(.terminal, id + 3000)
		status:       .stopped
		thread_id:    i64(7)
		capabilities: Capabilities{ single_thread_execution: true, terminate_threads: true }
		pane_items:   [
			PaneVisibility{ item: .console, visible: true },
			PaneVisibility{ item: .variables, visible: false },
		]
		threads:      [ThreadInfo{ id: 7, name: 'Main', status: .stopped }]
	}
	state.sequence << 'register:${id}'
	return debug_session(fx_handle(.session, id + 10000), request.session.clone(), running, fx_handle(.focus, id + 4000))
}

fn fx_resolve(resource &NativeResource, request &ResolveScenario) !Definition {
	mut state := fx_state(resource)
	state.sequence << 'resolve'
	if state.resolve_failure { return error('command secret') }
	return Definition{ payload: request.scenario.payload.clone() }
}

fn fx_boot(resource &NativeResource, request &BootSession) !Handle {
	mut state := fx_state(resource)
	state.boots << request.clone()
	state.last_worktree = request.worktree.id
	state.sequence << 'boot:${request.session.id}'
	return fx_handle(.task, 20000 + request.session.id)
}

fn fx_shutdown(resource &NativeResource, session &Handle, via_store bool) !Handle {
	mut state := fx_state(resource)
	state.sequence << 'shutdown:${session.id}:${via_store}'
	return fx_handle(.task, 30000 + session.id)
}

fn fx_wait(resource &NativeResource, task &Handle) ! {
	mut state := fx_state(resource)
	state.sequence << 'wait:${task.id}'
	if state.boot_failure && task.id >= 20000 && task.id < 30000 { return error('boot failed') }
}

fn fx_exists(resource &NativeResource, _ &Handle, id u64) !bool {
	state := fx_state(resource)
	return id in state.sessions
}

fn fx_command(resource &NativeResource, command &Command) ! {
	mut state := fx_state(resource)
	mut target := u64(0)
	if handle := command.target_clone() {
		target = handle.id
		drop_owned(handle)
	}
	state.commands << RecordedCommand{ action: command.action, target: target, text: command.text.clone(), index: command.index, flag: command.flag, item: command.item, position: command.position }
	state.sequence << 'command:${command.action}'
	if command.action == .record_scheduled {
		if scenario := command.scenario_clone() {
			defer { drop_owned(scenario) }
			if context := command.context_clone() {
				defer { drop_owned(context) }
				state.last = optional_scheduled_scenario(ScheduledScenario{ scenario: scenario.clone(), context: context.clone() })
			}
		}
	}
	if command.action == .set_dock { state.dock = command.dock }
}

fn fx_subscribe(resource &NativeResource, request &SubscriptionRequest) !Handle {
	mut state := fx_state(resource)
	state.subscriptions << request.clone()
	return fx_handle(.subscription, u64(state.subscriptions.len) + 50000)
}

fn fx_schedule(resource &NativeResource, job Job) !Handle {
	mut state := fx_state(resource)
	state.sequence << 'schedule:${job.kind}'
	state.jobs << job
	return fx_handle(.task, u64(state.jobs.len) + 40000)
}

fn fx_prompt(resource &NativeResource, message &string, choices &[]string) !int {
	state := fx_state(resource)
	assert message.contains('still running')
	assert *choices == ['Yes', 'No']
	if state.prompt_failure { return error('dismissed') }
	return state.prompt_answer
}

fn fx_persist(resource &NativeResource, request &PersistRequest) !PersistReply {
	mut state := fx_state(resource)
	mut path := request.path.clone()
	mut worktree_id := request.worktree_id
	if project_path := request.project_path_clone() {
		defer { drop_owned(project_path) }
		path = project_path.path.clone()
		worktree_id = project_path.worktree_id
	}
	state.persistence << RecordedPersistence{ operation: request.operation, path: path, text: request.text.clone(), row: request.row, column: request.column, worktree_id: worktree_id }
	return match request.operation {
		.get_layout { PersistReply{ found: true, text: 'saved-layout' } }
		.worktree_absolute_path {
			PersistReply{ found: state.root_found, text: state.root.clone() }
		}
		.path_for_absolute {
			if state.path_found {
				PersistReply{ project_path: ProjectPath{ worktree_id: 1, path: request.path.clone() } }
			} else {
				PersistReply{}
			}
		}
		.is_dir { PersistReply{ flag: state.directory_exists } }
		.is_file { PersistReply{ flag: state.file_exists } }
		.open_editor { PersistReply{ handle: fx_handle(.editor, 70000) } }
		.editor_text { PersistReply{ text: state.text.clone() } }
		.serialize_scenario { PersistReply{ text: state.pretty.clone() } }
		.serialize_binary { PersistReply{ text: '{"request":"launch"}' } }
		else { PersistReply{} }
	}
}

fn fx_redact(resource &NativeResource, _ &string) !string {
	state := fx_state(resource)
	if state.redact_failure { return error('fixture unavailable') }
	return '[redacted]'
}

fn fx_widget(_ &NativeResource, request &WidgetRequest) ![]Node {
	return [Node{ kind: .external, id: request.widget.str() }]
}

fn fx_has_pane(resource &NativeResource, _ &Handle, _ Point) !bool {
	return fx_state(resource).has_pane
}

fn fx_focus(resource &NativeResource, _ &Handle) !bool { return fx_state(resource).focused }

fn fx_join(_ &NativeResource, left &string, right &string) !string {
	return left.trim_right('/') + '/' + *right
}

fn fx_log(resource &NativeResource, message &string) {
	mut state := fx_state(resource)
	state.logs << message.clone()
}

fn fx_menu(_ &NativeResource, _ &Node) !Handle { return fx_handle(.context_menu, 80000) }

fn fx_drain(host &Host) ! {
	mut state := fx_state(host.resource.get())
	for state.jobs.len > 0 {
		mut job := state.jobs.pop_left()
		job.run() or {
			drop_owned(job)
			return err
		}
		drop_owned(job)
	}
}

fn fx_add_session(host &Host, parent ?Handle, terminated bool) !Handle {
	mut state := fx_state(host.resource.get())
	state.next_id++
	id := state.next_id
	state.sessions[id] = session_info(parent, state.worktrees[0].clone(), Binary{ payload: 'binary', request_args: StartRequest{ request: 'launch' } }, SessionInfo{
		session_id:     id
		label:          'Parent'
		has_label:      true
		adapter:        'adapter'
		task_context:   empty_task_context()
		booting:        true
		started:        true
		terminated:     terminated
		history_length: 3
		thread_states:  {
			i64(7): ThreadStatus.stopped
		}
	})
	return fx_handle(.session, id)
}

fn fx_register(panel &DebugPanel, session Handle, focus bool) !DebugSession {
	weak := panel.downgrade()
	result := register_session(&weak, session, focus) or {
		drop_owned(weak)
		return err
	}
	drop_owned(weak)
	return result
}

fn fx_last_command(host &Host) RecordedCommand {
	state := fx_state(host.resource.get())
	return state.commands.last().clone()
}

fn fx_find(node &Node, id string) ?Node {
	defer { drop_owned(id) }
	if node.id == id { return node.clone() }
	for index in 0 .. node.children.len {
		if value := fx_find(&node.children[index], id.clone()) { return value }
	}
	return none
}

fn test_panel_arc_weak_callbacks_and_traits() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone()) or { panic(err) }
	assert panel.strong_count() == 1
	project_owner := panel.project().clone()
	weak := panel.downgrade()
	second := panel.clone()
	assert panel.strong_count() == 2
	drop_owned(second)
	assert panel.strong_count() == 1
	assert panel.position()! == .bottom
	assert panel.default_size()! == 180
	assert panel.icon()!.text == 'Debug'
	assert panel.icon_tooltip()!.text == 'Debug Panel'
	assert activation_priority() == 7
	assert pane() == none
	panel.toggle_zoom()!
	assert fx_last_command(&host).action == .emit_zoom_in
	panel.set_zoomed(true)!
	panel.toggle_zoom()!
	assert fx_last_command(&host).action == .emit_zoom_out
	provider := DebuggerProvider{ panel: panel.clone() }
	assert provider.debug_scenario_scheduled_last()
	provider.task_scheduled()
	assert !provider.debug_scenario_scheduled_last()
	provider.debug_scenario_scheduled()
	assert provider.debug_scenario_scheduled_last()
	drop_owned(provider)
	tree := panel.render()!
	assert panel.strong_count() == 1
	assert tree.bindings.len == 16
	drop_owned(panel)
	assert weak.upgrade() == none
	tree.bindings[0].invoke(Point{})!
	drop_owned(tree)
	assert project_owner.owner.strong_count() == 1
	drop_owned(project_owner)
	drop_owned(weak)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_registration_topological_order_activation_and_children() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone())!
	project_owner := panel.project().clone()
	parent := fx_add_session(&host, none, false)!
	child := fx_add_session(&host, parent.clone(), false)!
	other := fx_add_session(&host, none, false)!
	first := fx_register(&panel, parent.clone(), true)!
	last := fx_register(&panel, other.clone(), false)!
	middle := fx_register(&panel, child.clone(), false)!
	entries := panel.entries()
	assert entries.len == 3
	assert entries[0].session.id() == first.id()
	assert entries[1].session.id() == middle.id()
	assert entries[2].session.id() == last.id()
	assert entries[0].children.len == 1
	drop_owned(entries)
	panel.activate_session_by_id(child.id)!
	active := panel.active_session() or { panic('no active') }
	assert active.id() == middle.id()
	drop_owned(active)
	panel.focus_active_item()!
	assert fx_last_command(&host).action == .focus_active_item
	panel.set_position(.left)!
	assert panel.default_size()! == 300
	provider := DebuggerProvider{ panel: panel.clone() }
	assert provider.active_thread_state()!.value == ?ThreadStatus(.stopped)
	drop_owned(provider)
	drop_owned(first)
	drop_owned(middle)
	drop_owned(last)
	drop_owned(parent)
	drop_owned(child)
	drop_owned(other)
	drop_owned(panel)
	assert project_owner.owner.strong_count() == 1
	drop_owned(project_owner)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_start_resolution_and_failure_shutdown() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone())!
	mut state := fx_state(host.resource.get())
	state.buffer_worktree = 1
	panel.start_session(Scenario{ label: 'Run', adapter: 'adapter', has_build: true, payload: 'config' }, empty_task_context(), fx_handle(.buffer, 90), none)!
	assert state.jobs.len == 1
	assert state.creations.len == 1
	last := state.last.get_clone() or { panic('no scheduled') }
	assert last.context.worktree_id == none
	drop_owned(last)
	fx_drain(&host)!
	assert state.last_worktree == 1
	assert state.boots.len == 1
	assert state.boots[0].via_store
	state.resolve_failure = true
	panel.start_session(Scenario{ label: 'Bad', adapter: 'adapter' }, empty_task_context(), none, 999)!
	fx_drain(&host)!
	assert state.logs == ['[redacted]']
	mut found := false
	for index in 0 .. state.commands.len {
		if state.commands[index].action == .console_output {
			assert state.commands[index].text == 'error: [redacted]'
			found = true
		}
	}
	assert found
	assert state.sequence[state.sequence.len - 2].starts_with('shutdown:')
	assert state.sequence.last().starts_with('wait:30')
	state.adapter_found = false
	before := state.creations.len
	panel.start_session(Scenario{ adapter: 'absent' }, empty_task_context(), none, none)!
	assert state.creations.len == before
	drop_owned(panel)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_restart_child_order_and_focus_policy() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone())!
	mut state := fx_state(host.resource.get())
	parent := fx_add_session(&host, none, false)!
	first := fx_register(&panel, parent.clone(), true)!
	panel.handle_start_debugging_request(&StartRequest{ request: 'child', configuration: 'new' }, parent.clone())!
	fx_drain(&host)!
	assert state.creations.last().label == 'Child'
	assert state.boots.last().binary != none
	active := panel.active_session() or { panic('missing child') }
	assert active.id() != first.id()
	child := active.data.get().session.clone()
	drop_owned(active)
	panel.handle_restart_request(child)!
	fx_drain(&host)!
	assert state.creations.last().has_label
	assert state.creations.last().label == 'Parent'
	assert state.creations.last().parent == none
	mut child_boot_index := -1
	mut child_register_index := -1
	for index in 0 .. state.sequence.len {
		if state.sequence[index] == 'boot:102' { child_boot_index = index }
		if state.sequence[index] == 'register:102' { child_register_index = index }
	}
	assert child_boot_index >= 0 && child_register_index > child_boot_index
	drop_owned(first)
	drop_owned(parent)
	drop_owned(panel)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_close_confirmation_selection_and_context_callbacks() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone())!
	mut state := fx_state(host.resource.get())
	parent := fx_add_session(&host, none, false)!
	other := fx_add_session(&host, none, false)!
	first := fx_register(&panel, parent.clone(), true)!
	second := fx_register(&panel, other.clone(), false)!
	panel.deploy_context_menu(Point{ x: 4, y: 5 })!
	context := panel.context_clone() or { panic('menu') }
	assert context.node.children.len == 2
	context.node.children[1].bindings[0].invoke(Point{})!
	assert fx_last_command(&host).action == .add_pane_item
	assert fx_last_command(&host).position == Point{ x: 4, y: 5 }
	drop_owned(context)
	state.prompt_answer = 1
	panel.close_session(first.id())!
	fx_drain(&host)!
	entries := panel.entries()
	assert entries.len == 2
	drop_owned(entries)
	state.prompt_failure = true
	panel.close_session(first.id())!
	fx_drain(&host)!
	kept := panel.entries()
	assert kept.len == 1
	assert kept[0].session.id() == second.id()
	drop_owned(kept)
	active := panel.active_session() or { panic('remaining') }
	assert active.id() == second.id()
	drop_owned(active)
	drop_owned(first)
	drop_owned(second)
	drop_owned(parent)
	drop_owned(other)
	drop_owned(panel)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_controls_history_and_lazy_running_ownership() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone())!
	session := fx_add_session(&host, none, false)!
	debug := fx_register(&panel, session.clone(), true)!
	tree := panel.top_controls_strip()!
	step := fx_find(&tree, 'step-over') or { panic('step') }
	assert !step.disabled
	step.bindings[0].invoke(Point{})!
	assert fx_last_command(&host).action == .step_over
	drop_owned(step)
	toggle := fx_find(&tree, 'debug-back-in-history-menu') or { panic('history') }
	menu := toggle.bindings[0].menu()!
	assert menu.children.len == 5
	assert menu.children[2].text == 'history-3'
	assert menu.children[4].text == 'history-1'
	menu.children[2].bindings[0].invoke(Point{})!
	assert fx_last_command(&host).index == ?int(2)
	back := fx_find(&tree, 'debug-back-in-history') or { panic('back') }
	back.bindings[0].invoke(Point{})!
	assert fx_last_command(&host).index == ?int(2)
	drop_owned(back)
	drop_owned(menu)
	drop_owned(toggle)
	drop_owned(tree)
	drop_owned(debug)
	drop_owned(session)
	drop_owned(panel)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_scenario_paths_save_order_and_first_label_match() {
	host := fx_host()
	workspace := fx_handle(.workspace, 1)
	panel := new_panel(&workspace, host.clone())!
	mut state := fx_state(host.resource.get())
	job := panel.go_to_scenario_definition(TaskSource{ kind: .worktree, worktree_id: 2, directory: 'nested/.vscode' }, Scenario{ label: 'Run' }, 1)
	job.run()!
	drop_owned(job)
	assert state.persistence[0].path == 'nested/.vscode/launch.json'
	assert state.persistence[0].worktree_id == 2
	assert state.persistence.last().operation == .go_to_point
	assert state.persistence.last().row == 1
	assert state.persistence.last().column == 4
	state.persistence.clear()
	save := panel.save_scenario(Scenario{ label: 'Run' }, 1)
	save.run()!
	drop_owned(save)
	expected := [PersistOperation.worktree_absolute_path, .serialize_scenario, .is_dir, .create_dir,
		.is_file, .create_file, .write_file, .path_for_absolute, .open_editor, .insert_task,
		.save_editor]
	assert state.persistence.len == expected.len
	for index in 0 .. expected.len {
		assert state.persistence[index].operation == expected[index]
	}
	assert state.persistence[3].path == '/project/.zed'
	assert state.persistence[6].text == '[]'
	assert state.persistence[9].text == '  {\n  "label": "Run"\n  }'
	state.path_found = false
	bad := panel.go_to_scenario_definition(TaskSource{ kind: .absolute, absolute_path: '/missing' }, Scenario{}, 1)
	bad.run() or { assert err.msg() == 'no abs path' }
	drop_owned(bad)
	drop_owned(panel)
	drop_owned(workspace)
	assert host.resource.strong_count() == 1
	drop_owned(host)
}

fn test_unavailable_host_and_weak_deferred_work() {
	workspace := fx_handle(.workspace, 1)
	new_panel(&workspace, placeholder_host()) or { assert err.msg().contains('connect workspace') }
	host := fx_host()
	panel := new_panel(&workspace, host.clone())!
	provider := DebuggerProvider{ panel: panel.clone() }
	provider.start_session(Scenario{ label: 'Deferred', adapter: 'adapter' }, empty_task_context(), none, none)!
	drop_owned(provider)
	weak := panel.downgrade()
	drop_owned(panel)
	assert weak.upgrade() == none
	fx_drain(&host)!
	drop_owned(weak)
	drop_owned(host)
	drop_owned(workspace)
}

struct DropCounterPayload {
mut:
	count arc.Atomic[u32]
}

fn release_counted_handle(id u64) {
	mut payload := unsafe { &DropCounterPayload(voidptr(id)) }
	payload.count.add(1)
	payload.count.drop()
	unsafe { free(payload) }
}

fn test_optional_payload_clones_release_exactly_once() {
	count := arc.new_atomic(u32(0))
	payload := &DropCounterPayload{ count: count.clone() }
	handle := native_handle(.session, 91, NativeResource{ id: unsafe { u64(voidptr(payload)) }, release: release_counted_handle })
	assert handle.owner.strong_count() == 1
	command := Command{ target: handle.clone() }
	assert handle.owner.strong_count() == 2
	first := command.target_clone() or { panic('target') }
	second := command.target_clone() or { panic('target') }
	assert handle.owner.strong_count() == 4
	drop_owned(command)
	assert handle.owner.strong_count() == 3
	drop_owned(handle)
	assert first.owner.strong_count() == 2
	drop_owned(first)
	assert count.load() == 0
	assert second.owner.strong_count() == 1
	drop_owned(second)
	assert count.load() == 1
	drop_owned(count)
}
