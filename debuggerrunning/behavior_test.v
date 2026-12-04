module debuggerrunning

import sync.arc

struct Mock {
mut:
	entities          []arc.Arc[debuggerrunning.Resource]
	panes             []PaneSnapshot
	group             []arc.Arc[debuggerrunning.Resource]
	views             []SubView
	terminals         []DebugTerminal
	callbacks         []PaneCallbacks
	states            []RunningState
	split_jobs        []DropSplitJob
	serial_jobs       []SerializeJob
	panel_jobs        []ActivatePanelJob
	events            []string
	commands          []SessionCommand
	task_specs        []SpawnInTerminal
	terminal_views    []arc.Arc[debuggerrunning.Resource]
	native_terminals  []arc.Arc[debuggerrunning.Resource]
	saved             []SerializedLayout
	starts            []StartSession
	session           SessionSnapshot
	next_subscription u64 = 100
	pane_reads        int
	reading_forbidden u64 = 999
	create_count      int
	control_reads     int
	request_valid     bool = true
	adapter_found     bool = true
	process           ?i32 = i32(42)
	exit_success      bool = true
	missing_pid       bool
	remote_shell      OptionalText
	build_locator     OptionalText
	sent_pid          ?u32
	sent_error        OptionalText
}

__global (
	fixture  Mock
	released [512]int
)

fn released_native(id u64) { released[int(id)]++ }

fn reset_mock() {
	fixture.states = []RunningState{}
	fixture.split_jobs = []DropSplitJob{}
	fixture.serial_jobs = []SerializeJob{}
	fixture.panel_jobs = []ActivatePanelJob{}
	fixture.callbacks = []PaneCallbacks{}
	fixture.views = []SubView{}
	fixture.terminals = []DebugTerminal{}
	fixture.panes = []PaneSnapshot{}
	fixture.group = []arc.Arc[debuggerrunning.Resource]{}
	fixture.commands = []SessionCommand{}
	fixture.task_specs = []SpawnInTerminal{}
	fixture.terminal_views = []arc.Arc[debuggerrunning.Resource]{}
	fixture.native_terminals = []arc.Arc[debuggerrunning.Resource]{}
	fixture.saved = []SerializedLayout{}
	fixture.starts = []StartSession{}
	fixture.entities = []arc.Arc[debuggerrunning.Resource]{}
	fixture.events = []string{}
	fixture.next_subscription = 100
	fixture.pane_reads = 0
	fixture.reading_forbidden = 999
	fixture.create_count = 0
	fixture.control_reads = 0
	fixture.request_valid = true
	fixture.adapter_found = true
	fixture.process = i32(42)
	fixture.exit_success = true
	fixture.missing_pid = false
	fixture.remote_shell = OptionalText{}
	fixture.build_locator = OptionalText{}
	fixture.sent_pid = none
	fixture.sent_error = OptionalText{}
	released = [512]int{}
	for i in 0 .. 96 {
		fixture.entities << arc.new(Resource{ id: u64(i), release: released_native })
	}
	fixture.session = SessionSnapshot{
		session_id:     99
		adapter:        'mock'
		caps:           Capabilities{ modules: true, loaded_sources: true, read_memory: true }
		binary_present: true
		binary_cwd:     some_text('/project')
		project_env:    {
			'BASE': 'base'
		}
	}
}

fn resource(index int) arc.Arc[debuggerrunning.Resource] { return fixture.entities[index].clone() }

fn mock_owner() arc.Arc[debuggerrunning.Resource] { return resource(0) }

fn mock_focus() arc.Arc[debuggerrunning.Resource] { return resource(2) }

fn mock_focus_of(_ &Resource) arc.Arc[debuggerrunning.Resource] { return resource(2) }

fn mock_focus_set(_ &Resource, _ &Window) { fixture.events << 'focus' }

fn mock_contains(_ &Resource, _ &Window) bool { return true }

fn mock_child(child ChildInit, _ &Window) arc.Arc[debuggerrunning.Resource] {
	index := match child.kind {
		.frames { 6 }
		.variables { 5 }
		.memory { 12 }
		.modules { 9 }
		.loaded_sources { 7 }
		.console { 10 }
		.breakpoints { 11 }
		else { 8 }
	}
	drop_owned(child)
	return resource(index)
}

fn mock_terminal(terminal DebugTerminal) arc.Arc[debuggerrunning.Resource] {
	fixture.terminals << terminal
	return resource(8)
}

fn mock_subview(view SubView) arc.Arc[debuggerrunning.Resource] {
	index := 30 + fixture.views.len
	fixture.views << view
	return resource(index)
}

fn mock_subscription() Resource {
	id := fixture.next_subscription
	fixture.next_subscription++
	return Resource{ id: id, release: released_native }
}

fn mock_terminal_focus(_ &Resource, _ &Window) Resource { return mock_subscription() }

fn mock_observe(observer Observer, _ &Window) Resource {
	drop_owned(observer)
	return mock_subscription()
}

fn mock_subscribe_pane(_ &Resource, running arc.Weak[debuggerrunning.Resource], _ &Window) Resource {
	drop_owned(running)
	return mock_subscription()
}

fn mock_pane(options PaneOptions, _ &Window) arc.Arc[debuggerrunning.Resource] {
	drop_owned(options)
	index := 14 + fixture.panes.len
	fixture.panes << PaneSnapshot{}
	fixture.create_count++
	return resource(index)
}

fn mock_configure(_ &Resource, callbacks PaneCallbacks) { fixture.callbacks << callbacks }

fn mock_no_search() bool { return false }

fn mock_group(_ Axis, panes []arc.Arc[debuggerrunning.Resource]) arc.Arc[debuggerrunning.Resource] {
	fixture.group = panes
	return resource(13)
}

fn mock_panes(_ &Resource) []arc.Arc[debuggerrunning.Resource] { return fixture.group.clone() }

fn mock_pane_snapshot(pane &Resource) PaneSnapshot {
	assert pane.id != fixture.reading_forbidden, 'Read the currently updating source pane'
	fixture.pane_reads++
	return fixture.panes[int(pane.id) - 14].clone()
}

fn mock_add(pane &Resource, item arc.Arc[debuggerrunning.Resource], options AddItemOptions, _ &Window) {
	index := int(pane.id) - 14
	current := fixture.panes[index].clone()
	mut items := current.items.clone()
	kind := fixture.views[int(item.get().id) - 30].kind
	id := item.get().id
	items << PaneItem{ owner: item, id: id, is_subview: true, kind: kind, label: kind.label(), tooltip: some_text(kind.tooltip()) }
	active := if options.activate { ?int(items.len - 1) } else { current.active_index }
	fixture.panes[index] = PaneSnapshot{ items: items, active_index: active, zoomed: current.zoomed, has_focus: current.has_focus, drag_split_direction: current.drag_split_direction }
	drop_owned(current)
}

fn mock_activate(pane &Resource, index int, focus bool, history bool, _ &Window) {
	row := int(pane.id) - 14
	old := fixture.panes[row].clone()
	fixture.panes[row] = PaneSnapshot{ items: old.items.clone(), active_index: index, zoomed: old.zoomed, has_focus: old.has_focus, drag_split_direction: old.drag_split_direction }
	drop_owned(old)
	fixture.events << 'activate:${pane.id}:${index}:${focus}:${history}'
}

fn mock_remove(pane &Resource, id u64, _ bool, _ bool, _ &Window) {
	row := int(pane.id) - 14
	old := fixture.panes[row].clone()
	mut items := []PaneItem{}
	for i in 0 .. old.items.len { if old.items[i].id != id { items << old.items[i].clone() } }
	fixture.panes[row] = PaneSnapshot{ items: items, active_index: old.active_index }
	drop_owned(old)
}

fn mock_group_split(_ &Resource, _ &Resource, new_pane &Resource, _ Direction) {
	fixture.group << resource(int(new_pane.id))
	fixture.events << 'split'
}

fn mock_group_remove(_ &Resource, _ &Resource) bool {
	fixture.events << 'remove-pane'
	return true
}

fn mock_at_position(_ &Resource, point Point) []arc.Arc[debuggerrunning.Resource] {
	return if point.x < 0 { []arc.Arc[debuggerrunning.Resource]{} } else { [resource(14)] }
}

fn mock_direction(_ &Resource, _ &Resource, _ Direction) []arc.Arc[debuggerrunning.Resource] {
	return []arc.Arc[debuggerrunning.Resource]{}
}

fn mock_group_invert(_ &Resource) { fixture.events << 'invert' }

fn mock_move(source &Resource, target &Resource, id u64, index int, active bool, _ &Window) {
	fixture.events << 'move:${source.id}:${target.id}:${id}:${index}:${active}'
}

fn mock_split_running(_ &arc.Weak[debuggerrunning.Resource], request SplitRequest, w &Window, h &Host) !arc.Arc[debuggerrunning.Resource] {
	return request.apply(mut fixture.states[0], w, h)
}

fn mock_defer_split(job DropSplitJob, _ &Window) { fixture.split_jobs << job }

fn mock_theme() Theme { return Theme{ ui_font: 'UI', tab_height: 28 } }

fn mock_notify() { fixture.events << 'notify' }

fn mock_log(message &string) { fixture.events << 'error:${*message}' }

fn mock_session(_ &Resource) SessionSnapshot { return fixture.session.clone() }

fn mock_thread_status(_ &Resource, _ i64) ThreadStatus { return .stopped }

fn mock_disable(_ &Resource, disabled bool) { fixture.events << 'disabled:${disabled}' }

fn mock_refresh(_ &Resource, open bool, _ &Window) { fixture.events << 'refresh:${open}' }

fn mock_opened(_ &Resource) ?i64 { return i64(5) }

fn mock_go(_ &Resource, _ i64, _ &Window) arc.Arc[debuggerrunning.Resource] { return resource(28) }

fn mock_detach(task arc.Arc[debuggerrunning.Resource], _ bool) {
	drop_owned(task)
	fixture.events << 'detach'
}

fn mock_menu(_ &Resource) bool { return false }

fn mock_granularity() string { return 'instruction' }

fn mock_command(_ &Resource, command SessionCommand) { fixture.commands << command }

fn mock_shutdown(_ &Resource) arc.Arc[debuggerrunning.Resource] {
	fixture.events << 'shutdown'
	return resource(28)
}

fn mock_await_shutdown(_ &Resource) { fixture.events << 'await-shutdown' }

fn mock_breakpoints(_ &Resource) arc.Arc[debuggerrunning.Resource] { return resource(28) }

fn mock_clear_position(_ &Resource, id u64) { fixture.events << 'clear:${id}' }

fn mock_open_panel(_ &Resource, _ &Window) []arc.Arc[debuggerrunning.Resource] {
	return [resource(29)]
}

fn mock_defer_panel(job ActivatePanelJob, _ &Window) { fixture.panel_jobs << job }

fn mock_activate_panel(_ &Resource, id u64, _ &Window) {
	fixture.events << 'activate-session:${id}'
}

fn mock_workspace_direction(_ &Resource, _ Direction, _ &Window) {
	fixture.events << 'workspace-direction'
}

fn mock_focus_active(_ &Resource, _ &Window) { fixture.events << 'focus-active' }

fn mock_render_pane(_ &Resource, _ &Window) Element {
	return Element{ kind: .native, text: 'pane' }
}

fn mock_render_group(_ &Resource, active arc.Arc[debuggerrunning.Resource], workspace arc.Weak[debuggerrunning.Resource], _ &Window) Element {
	drop_owned(active)
	drop_owned(workspace)
	return Element{ kind: .native, text: 'group' }
}

fn mock_control(_ &Resource) Element {
	fixture.control_reads++
	return Element{ kind: .label, text: 'controls' }
}

fn mock_indicator(_ &Resource) bool { return true }

fn mock_item_content(item &Resource, params TabContentParams, _ &Window) Element {
	host := mock_host()
	return fixture.views[int(item.id) - 30].tab_content(params, &host)
}

fn mock_item_snapshot(item &Resource) PaneItem {
	kind := fixture.views[int(item.id) - 30].kind
	return PaneItem{ owner: resource(int(item.id)), id: item.id, is_subview: true, kind: kind, label: kind.label() }
}

fn mock_actions(item &Resource, h &Host) Element {
	return fixture.views[int(item.id) - 30].render_actions(h)
}

fn mock_toolbar(_ &Resource) arc.Arc[debuggerrunning.Resource] { return resource(45) }

fn mock_toolbar_active(_ &Resource, item []arc.Arc[debuggerrunning.Resource], _ &Window) {
	drop_owned(item)
	fixture.events << 'toolbar'
}

fn mock_terminal_view(_ &Resource) []arc.Arc[debuggerrunning.Resource] {
	return fixture.terminal_views.clone()
}

fn mock_install(_ &Resource, terminal arc.Arc[debuggerrunning.Resource]) {
	fixture.terminal_views = [terminal]
	fixture.events << 'install'
}

fn mock_kill(_ &Resource) { fixture.events << 'kill' }

fn mock_schedule(job SerializeJob, _ &Window) Resource {
	fixture.serial_jobs << job
	return mock_subscription()
}

fn mock_read_serial(_ &arc.Weak[debuggerrunning.Resource], h &Host) !SerializationInput {
	if fixture.states.len == 0 { return error('closed') }
	return fixture.states[0].serialization_input(h)
}

fn mock_build_layout(_ &Resource, axis Axis) SerializedLayout {
	return SerializedLayout{ dock_axis: axis }
}

fn mock_kvp() []arc.Arc[debuggerrunning.Resource] { return [resource(46)] }

fn mock_write_layout(_ &string, layout SerializedLayout, _ &Resource) ! { fixture.saved << layout }

fn mock_wait(ms int) { fixture.events << 'wait:${ms}' }

fn mock_update(_ &arc.Weak[debuggerrunning.Resource], update RunningUpdate, w &Window, h &Host) ! {
	update.apply(mut fixture.states[0], w, h)
}

fn mock_project(_ &Resource) arc.Arc[debuggerrunning.Resource] { return resource(4) }

fn mock_project_snapshot(_ &Resource) ProjectSnapshot {
	return ProjectSnapshot{ dap_store: resource(20), task_store: resource(21), remote_shell: fixture.remote_shell.clone() }
}

fn mock_registry() arc.Arc[debuggerrunning.Resource] { return resource(22) }

fn mock_placeholder() string { return '$ZED_PROCESS_ID' }

fn mock_substitute(text &string, context &TaskContext) OptionalText {
	mut result := text.clone()
	mut changed := false
	for key, value in context.variables {
		if result.contains(key) {
			result = result.replace(key, value)
			changed = true
		}
	}
	return if changed { some_text(result) } else { OptionalText{} }
}

fn mock_resolve_path(path &string) string {
	return if path.starts_with('./') { '/project/' + path[2..] } else { path.clone() }
}

fn mock_pick(request ProcessPickerRequest, _ &Window) ?i32 {
	drop_owned(request)
	fixture.events << 'pick'
	return fixture.process
}

fn mock_adapter(_ &Resource, _ &string) []arc.Arc[debuggerrunning.Resource] {
	return if fixture.adapter_found {
		[resource(23)]
	} else {
		[]arc.Arc[debuggerrunning.Resource]{}
	}
}

fn mock_request_kind(_ &Resource, _ &JsonValue) !string {
	if !fixture.request_valid { return error('invalid configuration') }
	return 'launch'
}

fn mock_template(_ &arc.Weak[debuggerrunning.Resource], _ &[]arc.Arc[debuggerrunning.Resource], _ ?u64, _ &string) ![]TaskTemplate {
	return [TaskTemplate{ owner: resource(50) }]
}

fn mock_resolve_task(template &TaskTemplate, id &string, _ &TaskContext) []ResolvedTask {
	assert *id == 'debug-build-task'
	return [ResolvedTask{ original: template.clone(), resolved: SpawnInTerminal{ label: 'build', command: some_text('cc'), args: ['main.c'], shell: Shell{}, save: 'all' } }]
}

fn mock_scenario_build(_ &arc.Weak[debuggerrunning.Resource], task TaskTemplate, _ string, _ string) !LocatedBuild {
	drop_owned(task)
	return LocatedBuild{ found: true, scenario: DebugScenario{ config: JsonValue{ kind: .object, fields: [JsonField{ key: 'override', value: json_string('kept') }] }, build: [BuildDefinition{ kind: .template, locator: fixture.build_locator.clone() }] } }
}

fn mock_shell(shell &Shell, _ bool, command &OptionalText, args &[]string) ShellCommand {
	return ShellCommand{
		label:   command.text.clone()
		command: if shell.kind == .program {
			shell.program.clone()
		} else {
			'sh'
		}
		args:    args.clone()
	}
}

fn mock_save(_ &arc.Weak[debuggerrunning.Resource], save &string) {
	fixture.events << 'save:${*save}'
}

fn mock_create_terminal(_ &Resource, task SpawnInTerminal) arc.Arc[debuggerrunning.Resource] {
	fixture.task_specs << task
	return resource(24)
}

fn mock_await_terminal(_ &Resource) !arc.Arc[debuggerrunning.Resource] { return resource(25) }

fn mock_new_terminal_view(terminal arc.Arc[debuggerrunning.Resource], workspace arc.Weak[debuggerrunning.Resource], project arc.Weak[debuggerrunning.Resource], _ &Window) !arc.Arc[debuggerrunning.Resource] {
	fixture.native_terminals << terminal
	drop_owned(workspace)
	drop_owned(project)
	return resource(26)
}

fn mock_exit(_ &Resource) !bool { return fixture.exit_success }

fn mock_locator(_ &arc.Weak[debuggerrunning.Resource], name &string, task SpawnInTerminal) !JsonValue {
	fixture.events << 'locator:${*name}:${task.shell.program}'
	drop_owned(task)
	return JsonValue{}
}

fn mock_from_zed(_ &Resource, config ZedDebugConfig) !DebugScenario {
	assert config.stop_on_entry == none
	return DebugScenario{ adapter: config.adapter.clone(), label: config.label.clone(), config: JsonValue{ kind: .object, fields: [JsonField{ key: 'program', value: json_string('$BIN') }] } }
}

fn mock_merge(extra JsonValue, target JsonValue) JsonValue {
	mut result := target
	result.fields << extra.fields.clone()
	drop_owned(extra)
	return result
}

fn mock_terminal_shell(_ &Resource, _ &OptionalText) Shell {
	return Shell{ kind: .program, program: 'bash' }
}

fn mock_pid(_ &Resource) ?u32 { return if fixture.missing_pid { none } else { u32(1234) } }

fn mock_send(_ &Resource, pid ?u32, failure OptionalText) ! {
	fixture.sent_pid = pid
	fixture.sent_error = failure
}

fn mock_start(_ &Resource, request StartSession, _ &Window) { fixture.starts << request }

fn mock_host() Host {
	return Host{ new_owner: mock_owner, new_focus: mock_focus, focus_handle: mock_focus_of, focus: mock_focus_set, contains_focus: mock_contains, new_child: mock_child, new_subview: mock_subview, new_terminal: mock_terminal, subscribe_terminal_focus: mock_terminal_focus, subscribe: mock_observe, subscribe_pane: mock_subscribe_pane, new_pane: mock_pane, configure_pane: mock_configure, has_search_callbacks: mock_no_search, new_group: mock_group, group_panes: mock_panes, group_split: mock_group_split, group_remove: mock_group_remove, group_at_position: mock_at_position, group_in_direction: mock_direction, group_invert: mock_group_invert, pane_snapshot: mock_pane_snapshot, add_item: mock_add, remove_item: mock_remove, activate_item: mock_activate, focus_active_item: mock_focus_active, move_item: mock_move, item_tab_content: mock_item_content, item_snapshot: mock_item_snapshot, render_subview_actions: mock_actions, console_indicator: mock_indicator, control_strip: mock_control, terminal_view: mock_terminal_view, set_terminal_view: mock_install, kill_terminal_task: mock_kill, pane_toolbar: mock_toolbar, set_toolbar_active: mock_toolbar_active, render_pane: mock_render_pane, render_group: mock_render_group, theme: mock_theme, notify: mock_notify, log_error: mock_log, session_snapshot: mock_session, thread_status: mock_thread_status, disable_variables: mock_disable, refresh_stack: mock_refresh, opened_stack_frame: mock_opened, go_to_stack_frame: mock_go, detach_task: mock_detach, has_variable_menu: mock_menu, stepping_granularity: mock_granularity, session_command: mock_command, shutdown_session: mock_shutdown, quit_session: mock_shutdown, await_shutdown: mock_await_shutdown, toggle_breakpoints: mock_breakpoints, remove_active_position: mock_clear_position, open_debug_panel: mock_open_panel, defer_panel: mock_defer_panel, activate_debug_session: mock_activate_panel, defer_split: mock_defer_split, split_running: mock_split_running, schedule_serialization: mock_schedule, read_serialization: mock_read_serial, write_layout: mock_write_layout, global_kvp: mock_kvp, wait_millis: mock_wait, running_update: mock_update, build_layout: mock_build_layout, workspace_direction: mock_workspace_direction, workspace_project: mock_project, project_snapshot: mock_project_snapshot, dap_registry: mock_registry, process_id_placeholder: mock_placeholder, substitute_variables: mock_substitute, resolve_path: mock_resolve_path, pick_process: mock_pick, find_adapter: mock_adapter, request_kind: mock_request_kind, find_task_template: mock_template, resolve_task: mock_resolve_task, scenario_for_build: mock_scenario_build, shell_command: mock_shell, save_for_task: mock_save, create_terminal_task: mock_create_terminal, await_terminal: mock_await_terminal, new_terminal_view: mock_new_terminal_view, await_terminal_exit: mock_exit, run_locator: mock_locator, config_from_zed: mock_from_zed, merge_non_null: mock_merge, terminal_shell: mock_terminal_shell, terminal_pid: mock_pid, send_pid: mock_send, start_session: mock_start }
}

fn make_running(h &Host) RunningState {
	return new_running(resource(1), resource(4), fixture.entities[3].downgrade(), []arc.Arc[debuggerrunning.Resource]{}, []SerializedLayout{}, .horizontal, &Window{}, h)
}

fn task_context() arc.Arc[debuggerrunning.TaskContext] {
	return arc.new(TaskContext{
		variables: {
			'$BIN':     'main'
			'$ZED_DIR': '/project'
		}
	})
}

fn test_nested_configuration_paths_and_process_replacement() {
	reset_mock()
	h := mock_host()
	context := TaskContext{
		variables: {
			'$ZED_DIR': '/project'
		}
	}
	mut value := JsonValue{
		kind:   .object
		fields: [
			JsonField{ key: 'program', value: json_string('"$ZED_DIR/main"') },
			JsonField{
				key:   'nested'
				value: JsonValue{
					kind:  .array
					items: [
						json_string('./untouched'),
						JsonValue{ kind: .object, fields: [JsonField{ key: 'cwd', value: json_string('./target') }] },
					]
				}
			},
			JsonField{ key: 'pid', value: json_string('$ZED_PROCESS_ID:$ZED_PROCESS_ID') },
		]
	}
	empty := ''
	relativize_paths(&empty, mut value, &context, &h)
	assert value.fields[0].value.text == '/project/main' && value.fields[1].value.items[0].text == './untouched'
	assert value.fields[1].value.items[1].fields[0].value.text == '/project/target'
	substitute_process_id_in_config(mut value, 72, &h)
	assert value.fields[2].value.text == '72:72'
	needle := '72'
	assert contains_substring(&value, &needle)
	mut array := JsonValue{ kind: .array, items: [json_string('"$ZED_DIR"')] }
	substitute_variables_in_config(mut array, &context, &h)
	assert array.items[0].text == '/project'
}

fn test_node_terminal_environment_command_and_title_branches() {
	reset_mock()
	session := SessionSnapshot{
		binary_present: true
		binary_cwd:     some_text('/fallback')
		project_env:    {
			'BASE': 'old'
		}
	}
	env := JsonValue{
		kind:   .object
		fields: [
			JsonField{ key: 'VSCODE_INSPECTOR_OPTIONS', value: json_string('inspect') },
			JsonField{ key: 'BASE', value: json_string('new') },
			JsonField{ key: 'IGNORED', value: JsonValue{ kind: .number, text: '2' } },
		]
	}
	bare := terminal_spec(&TerminalRequest{ args: ['node', '--experimental-network-inspection'], env: env.clone() }, &session, Shell{})
	assert !bare.command.present && bare.args.len == 2 && bare.label == 'Debug terminal' && bare.cwd.text == '/fallback'
	assert bare.env['BASE'] == 'new' && 'IGNORED' !in bare.env
	program := terminal_spec(&TerminalRequest{ cwd: '/chosen', args: ['node', 'test.js'], env: env, title: some_text('Run JS') }, &session, Shell{})
	assert program.command.text == 'node' && program.args == ['test.js'] && program.label == 'Run JS' && program.cwd.text == '/chosen'
	assert program.use_new_terminal && program.allow_concurrent_runs && program.reveal_no_focus && !program.show_command
}

fn test_default_layout_thread_selection_commands_and_borrowed_handles() {
	reset_mock()
	h := mock_host()
	mut state := make_running(&h)
	assert fixture.panes.len == 3 && fixture.panes[0].items[0].kind == .frames && fixture.panes[0].items[1].kind == .breakpoints
	assert fixture.panes[1].items[0].kind == .console && fixture.panes[1].items[1].kind == .variables && fixture.panes[2].items[0].kind == .terminal
	assert state.active_pane().get().id == 14 && state.session().get().id == 1 && state.stack_frame_list().get().id == 6
	state.continue_program(&h)
	assert fixture.commands.len == 0
	state.select_current_thread(&[Thread{ id: 4 }, Thread{ id: 8 }], &Window{}, &h)
	state.select_current_thread(&[Thread{ id: 8 }, Thread{ id: 4 }], &Window{}, &h)
	assert state.selected_thread_id() == ?i64(4)
	state.step_over(&h)
	state.continue_thread(&h)
	assert fixture.commands[0].kind == .step_over && fixture.commands[0].thread_id == ?i64(4) && fixture.commands[0].granularity == 'instruction'
	state.activate_pane_in_direction(.left, &Window{}, &h)
	assert 'workspace-direction' in fixture.events
	weak := state.owner.downgrade()
	count := fixture.entities[0].strong_count()
	drop_owned(state)
	assert fixture.entities[0].strong_count() == count - 1
	drop_owned(weak)
}

fn test_deferred_tab_split_never_reads_the_updating_source_and_releases_captures() {
	reset_mock()
	h := mock_host()
	fixture.states << make_running(&h)
	view := new_subview(resource(2), resource(6), .frames, fixture.entities[0].downgrade(), fixture.entities[14].downgrade())
	tab := DraggedTab{ item: resource(30), pane: resource(14), item_id: 30, is_subview: true, index: 0 }
	dropped := Dropped{ tabs: [tab] }
	snapshot := PaneSnapshot{ drag_split_direction: .right }
	fixture.reading_forbidden = 14
	fixture.pane_reads = 0
	before := fixture.entities[14].strong_count()
	assert view.handle_drop(&snapshot, &dropped, &Window{}, &h)
	assert fixture.pane_reads == 0 && fixture.split_jobs.len == 1 && fixture.entities[14].strong_count() == before + 2
	fixture.reading_forbidden = 999
	job := fixture.split_jobs.pop()
	job.run(&Window{}, &h)
	assert 'split' in fixture.events && fixture.events.any(it.starts_with('move:14:17:30:'))
	assert fixture.entities[14].strong_count() == before
}

fn test_serialization_coalesces_and_releases_the_scheduled_handle() {
	reset_mock()
	h := mock_host()
	fixture.states << make_running(&h)
	next := fixture.next_subscription
	fixture.states[0].serialize_layout(&Window{}, &h)
	fixture.states[0].serialize_layout(&Window{}, &h)
	assert fixture.serial_jobs.len == 1 && fixture.states[0].scheduled_serialization.len == 1
	job := fixture.serial_jobs.pop()
	job.run(&Window{}, &h)
	assert fixture.saved.len == 1 && 'wait:100' in fixture.events && fixture.states[0].scheduled_serialization.len == 0
	assert released[int(next)] == 1 && fixture.entities[46].strong_count() == 1
}

fn test_scenario_process_selection_invalid_config_and_locator_build() {
	reset_mock()
	h := mock_host()
	fixture.states << make_running(&h)
	context := task_context()
	baseline := context.strong_count()
	job := fixture.states[0].resolve_scenario(DebugScenario{ adapter: 'mock', label: 'Attach $ZED_PROCESS_ID', config: json_string('$ZED_PROCESS_ID') }, context.clone(), []arc.Arc[debuggerrunning.Resource]{}, none, &h)
	result := job.run(&Window{}, &h) or { panic(err) }
	assert result.config.text == '42' && result.label == 'Attach $ZED_PROCESS_ID' && context.strong_count() == baseline
	assert fixture.entities[4].strong_count() == 1 && fixture.entities[22].strong_count() == 1
	fixture.request_valid = false
	invalid := fixture.states[0].resolve_scenario(DebugScenario{ adapter: 'mock' }, context.clone(), []arc.Arc[debuggerrunning.Resource]{}, none, &h)
	invalid.run(&Window{}, &h) or { assert err.msg().contains('`build` field was not provided') }
	fixture.remote_shell = some_text('/bin/zsh')
	fixture.build_locator = some_text('native')
	build := fixture.states[0].resolve_scenario(DebugScenario{ adapter: 'mock', label: 'Build', build: [BuildDefinition{ kind: .by_name, label: 'compile', debug_text: 'ByName("compile")' }] }, context.clone(), []arc.Arc[debuggerrunning.Resource]{}, none, &h)
	built := build.run(&Window{}, &h) or { panic(err) }
	assert built.config.fields[0].value.text == 'main' && built.config.fields[1].key == 'override'
	assert fixture.task_specs[0].command.text == '/bin/zsh' && 'locator:native:/bin/zsh' in fixture.events
	assert context.strong_count() == baseline && fixture.entities[50].strong_count() == 1 && fixture.entities[24].strong_count() == 1
}

fn test_run_in_terminal_sends_success_or_error_and_drops_strong_running_capture() {
	reset_mock()
	h := mock_host()
	fixture.states << make_running(&h)
	before := fixture.entities[0].strong_count()
	job := fixture.states[0].handle_run_in_terminal(&TerminalRequest{ args: ['echo', 'hello'] }, resource(27), &Window{}, &h)
	assert fixture.entities[0].strong_count() == before + 1
	job.run(&Window{}, &h) or { panic(err) }
	assert fixture.sent_pid == ?u32(1234) && !fixture.sent_error.present && fixture.entities[0].strong_count() == before
	assert fixture.entities[24].strong_count() == 1 && fixture.entities[27].strong_count() == 1
	fixture.missing_pid = true
	failed := fixture.states[0].handle_run_in_terminal(&TerminalRequest{}, resource(27), &Window{}, &h)
	failed.run(&Window{}, &h) or { panic(err) }
	assert fixture.sent_pid == none && fixture.sent_error.text == 'Terminal was spawned but PID was not available'
}

fn test_rendered_tabs_indicators_controls_and_capture_owners() {
	reset_mock()
	h := mock_host()
	state := make_running(&h)
	base := fixture.entities[30].strong_count()
	focus_base := fixture.entities[2].strong_count()
	pane := resource(14)
	focus := resource(2)
	rendered := render_debugger_tab_bar(&pane, &focus, &Window{}, &h)
	assert rendered.children[0].children.len == 3 && rendered.actions[0].kind == .stop_drag
	assert fixture.entities[30].strong_count() > base
	drop_owned(rendered)
	drop_owned(pane)
	drop_owned(focus)
	assert fixture.entities[30].strong_count() == base && fixture.entities[2].strong_count() == focus_base
	console := console_subview(resource(10), fixture.entities[0].downgrade(), fixture.entities[15].downgrade(), &h)
	tab := console.tab_content(TabContentParams{}, &h)
	assert tab.children[0].kind == .indicator
	plan := state.render(&Window{}, &h)
	assert plan.key_context == 'DebugSessionItem' && 'disabled:true' in fixture.events
	drop_owned(plan)
}

fn test_rerun_takes_both_options_and_shutdown_preserves_terminal_until_quit() {
	reset_mock()
	h := mock_host()
	mut state := make_running(&h)
	state.scenario = [DebugScenario{ adapter: 'mock' }]
	state.rerun_session(&Window{}, &h)
	assert state.scenario.len == 0 && state.scenario_context.len == 0 && fixture.commands.last().kind == .restart
	state.scenario = [DebugScenario{ adapter: 'mock', build: [BuildDefinition{ kind: .by_name, label: 'build' }] }]
	state.scenario_context = [DebugScenarioContext{ task_context: task_context() }]
	state.rerun_session(&Window{}, &h)
	assert fixture.starts.len == 1 && state.scenario.len == 0 && state.scenario_context.len == 0
	before := fixture.entities[8].strong_count()
	job := state.on_app_quit(&h)
	assert fixture.entities[8].strong_count() == before + 1
	job.run(&h)
	assert fixture.entities[8].strong_count() == before && 'await-shutdown' in fixture.events
}
