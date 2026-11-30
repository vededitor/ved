// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module terminalpanel

struct Trace implements IClone {
	op              Op
	ids             []u64
	texts           []string
	flag            bool
	second_flag     bool
	integer         i64
	direction       Direction
	factory         FactoryKind
	factory_command []string
	factory_args    []string
}

struct PendingReply implements IClone {
mut:
	remaining int
	reply     Reply
}

struct Fixture {
mut:
	next                  u64
	acquired              int
	released              int
	created_kinds         map[int]int
	released_kinds        map[int]int
	freed                 map[u64]bool
	workspaces            map[u64]WorkspaceSnapshot
	projects              map[u64]ProjectSnapshot
	panes                 map[u64]PaneSnapshot
	views                 map[u64]ItemSnapshot
	groups                map[u64]Natives
	pending               map[u64]PendingReply
	trace                 []Trace
	logs                  []string
	create_delay          int
	wait_delay            int
	timer_delay           int
	cleanup_delay         int
	write_delay           int
	create_error          string
	read_value            []string
	decode_error          bool
	deserialize_count     int
	deserialize_error     bool
	activate_result       bool = true
	lookup_pane           []Native
	clock                 u64
	last_created_terminal u64
	current_host          []WeakNative
	native_services       map[u64]u64
	search_extra          bool
	modal_on_view         bool
}

__global fixture Fixture

fn released_native(kind NativeKind, id u64) {
	assert id !in fixture.freed, 'duplicate native final release ${id}'
	if id in fixture.native_services {
		assert fixture.native_services[id] !in fixture.freed, 'native release ran after its service context was destroyed'
	}
	fixture.freed[id] = true
	fixture.released++
	fixture.released_kinds[int(kind)]++
	match kind {
		.workspace { fixture.workspaces.delete(id) }
		.project { fixture.projects.delete(id) }
		.pane { fixture.panes.delete(id) }
		.pane_group { fixture.groups.delete(id) }
		.terminal_view { fixture.views.delete(id) }
		.receiver { fixture.pending.delete(id) }
		else {}
	}
}

fn native(kind NativeKind) Native {
	fixture.next++
	fixture.acquired++
	fixture.created_kinds[int(kind)]++
	if kind != .host && fixture.current_host.len == 1 {
		owners := upgrade_native(&fixture.current_host[0])
		if owners.values.len == 1 {
			fixture.native_services[fixture.next] = owners.values[0].id
			return new_hosted_native(fixture.next, kind, released_native, &owners.values[0])
		}
	}
	return new_static_native(fixture.next, kind, released_native)
}

struct Session implements Owned {
	workspace Native
	host      Host
}

fn setup() Session {
	fixture.create_delay = 1
	fixture.wait_delay = 1
	fixture.timer_delay = 0
	fixture.cleanup_delay = 0
	fixture.write_delay = 0
	fixture.create_error = ''
	fixture.read_value.clear()
	fixture.decode_error = false
	fixture.deserialize_count = 0
	fixture.deserialize_error = false
	fixture.activate_result = true
	fixture.search_extra = false
	fixture.modal_on_view = false
	fixture.lookup_pane.clear()
	fixture.trace.clear()
	fixture.logs.clear()
	host_owner := native(.host)
	fixture.current_host = [downgrade_native(&host_owner)]
	project := native(.project)
	fs := native(.fs)
	workspace := native(.workspace)
	center := mock_pane()
	fixture.projects[project.id] = ProjectSnapshot{ supports_terminal: true }
	fixture.workspaces[workspace.id] = WorkspaceSnapshot{ database_id: i64(7), project: [clone_native(&project)], fs: [clone_native(&fs)], center_panes: [clone_native(&center)], active_pane: [clone_native(&center)], default_cwd: ['/work'], dock_open: true }
	host := Host{ owners: [clone_native(&host_owner)], context_id: host_owner.id, call: mock_call, poll: mock_poll, shell_build: mock_shell, rust_debug_string: mock_debug, log: mock_log, monotonic_ns: mock_time }
	return Session{ workspace: workspace, host: host }
}

fn mock_pane() Native {
	pane := native(.pane)
	focus := native(.focus)
	fixture.panes[pane.id] = PaneSnapshot{ focus: [clone_native(&focus)] }
	return pane
}

fn mock_log(value string) { fixture.logs << value }

fn mock_time() u64 {
	fixture.clock += 1234567
	return fixture.clock
}

fn mock_debug(_ u64, text &string) !string {
	mut value := '"'
	for ch in text.bytes() {
		value += match ch {
			`"` { '\\"' }
			`\\` { '\\\\' }
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			0 { '\\0' }
			else { ch.ascii_str() }
		}
	}
	return value + '"'
}

fn mock_shell(_ u64, task &SpawnTask, shell &Shell, windows bool) !ShellBuild {
	command := if task.command.len == 1 { task.command[0].clone() } else { '' }
	program := if shell.kind == .system {
		if windows { 'cmd.exe' } else { '/bin/sh' }
	} else {
		shell.program.clone()
	}
	mut args := shell.args.clone()
	args << if windows { '/C' } else { '-c' }
	args << command.clone()
	for arg in task.args { args << arg.clone() }
	return ShellBuild{ command_label: 'label:${command}', command: program, args: args }
}

fn record(request &Request) {
	mut ids := request.ids.clone()
	for handle in request.handles { ids << handle.id }
	fixture.trace << Trace{
		op:              request.op
		ids:             ids
		texts:           request.texts.clone()
		flag:            request.flag
		second_flag:     request.second_flag
		integer:         if request.ints.len > 0 {
			request.ints[0]
		} else {
			0
		}
		direction:       request.direction
		factory:         request.factory.kind
		factory_command: request.factory.task.command.clone()
		factory_args:    request.factory.task.args.clone()
	}
}

fn pending_reply(reply Reply, delay int) Reply {
	if delay == 0 { return reply.clone() }
	receiver := native(.receiver)
	fixture.pending[receiver.id] = PendingReply{ remaining: delay, reply: reply.clone() }
	return Reply{ state: .pending, handles: [receiver] }
}

fn mock_poll(_ u64, receiver &Native) !Reply {
	if receiver.id !in fixture.pending { return error('missing fixture receiver') }
	mut state := fixture.pending[receiver.id].clone()
	if state.remaining > 0 {
		state.remaining--
		fixture.pending[receiver.id] = state.clone()
		return Reply{ state: .pending }
	}
	return state.reply.clone()
}

fn mock_call(_ u64, request &Request) !Reply {
	record(request)
	match request.op {
		.workspace_snapshot {
			id := request.handles[0].id
			if id !in fixture.workspaces { return error('workspace expired') }
			return Reply{ workspace: fixture.workspaces[id].clone() }
		}
		.project_snapshot {
			return Reply{ project: fixture.projects[request.handles[0].id].clone() }
		}
		.pane_snapshot { return Reply{ pane: fixture.panes[request.handles[0].id].clone() } }
		.item_snapshot { return Reply{ item: fixture.views[request.handles[0].id].clone() } }
		.new_focus { return Reply{ handles: [native(.focus)] } }
		.new_pane { return Reply{ handles: [mock_pane()] } }
		.group_new {
			group := native(.pane_group)
			fixture.groups[group.id] = Natives{ values: request.handles.clone() }
			return Reply{ handles: [group] }
		}
		.group_panes {
			return Reply{ handles: fixture.groups[request.handles[0].id].values.clone() }
		}
		.group_first {
			group := fixture.groups[request.handles[0].id].clone()
			return Reply{ handles: [clone_native(&group.values[0])] }
		}
		.group_remove {
			id := request.handles[0].id
			mut group := fixture.groups[id].clone()
			if group.values.len > 1 {
				for i, pane in group.values {
					if pane.id == request.handles[1].id {
						group.values.delete(i)
						break
					}
				}
			}
			fixture.groups[id] = group.clone()
		}
		.group_split {
			id := request.handles[0].id
			mut group := fixture.groups[id].clone()
			group.values << clone_native(&request.handles[2])
			fixture.groups[id] = group.clone()
		}
		.group_find_direction { return Reply{ handles: fixture.lookup_pane.clone() } }
		.group_swap, .group_move_border { return Reply{ flag: true } }
		.pane_configure, .pane_set_zoom {
			id := request.handles[0].id
			mut pane := fixture.panes[id].clone()
			pane.zoomed = request.flag
			fixture.panes[id] = pane.clone()
		}
		.create_terminal {
			if fixture.create_error.len > 0 {
				return pending_reply(Reply{ state: .failed, error_text: fixture.create_error.clone() }, fixture.create_delay)
			}
			terminal := native(.terminal)
			fixture.last_created_terminal = terminal.id
			return pending_reply(Reply{ handles: [terminal] }, fixture.create_delay)
		}
		.create_terminal_view {
			view := native(.terminal_view)
			focus := native(.focus)
			if fixture.modal_on_view {
				id := request.weak[0].id
				mut workspace := fixture.workspaces[id].clone()
				workspace.has_modal = true
				fixture.workspaces[id] = workspace.clone()
			}
			fixture.views[view.id] = ItemSnapshot{ is_terminal: true, item_id: view.id, terminal: request.handles.clone(), focus: [focus] }
			return Reply{ handles: [view] }
		}
		.create_failed_view { return Reply{ handles: [native(.failed_view)] } }
		.pane_add_item {
			id := request.handles[0].id
			item := request.handles[1].id
			mut pane := fixture.panes[id].clone()
			mut value := ItemSnapshot{ item_id: item, view: [clone_native(&request.handles[1])] }
			if item in fixture.views {
				value = fixture.views[item].clone()
				value.view = [clone_native(&request.handles[1])]
			}
			pane.items << value.clone()
			pane.active_index = pane.items.len - 1
			fixture.panes[id] = pane.clone()
		}
		.pane_take_active {
			id := request.handles[0].id
			mut pane := fixture.panes[id].clone()
			if index := pane.active_index {
				if index >= 0 && index < pane.items.len {
					result := pane.items[index].view.clone()
					pane.items.delete(index)
					pane.active_index = none
					fixture.panes[id] = pane.clone()
					return Reply{ handles: result }
				}
			}
		}
		.set_terminal {
			id := request.handles[0].id
			mut value := fixture.views[id].clone()
			value.terminal = [clone_native(&request.handles[1])]
			fixture.views[id] = value.clone()
			for key in fixture.panes.keys() {
				mut pane := fixture.panes[key].clone()
				for mut item in pane.items {
					if item.item_id == id { item.terminal = [clone_native(&request.handles[1])] }
				}
				fixture.panes[key] = pane.clone()
			}
		}
		.read_kvp { return Reply{ texts: fixture.read_value.clone() } }
		.decode_serialized_panel {
			return if fixture.decode_error {
				Reply{ state: .failed, error_text: 'bad JSON' }
			} else {
				Reply{ texts: request.texts.clone() }
			}
		}
		.deserialize_panel {
			return if fixture.deserialize_error {
				Reply{ state: .failed, error_text: 'restore failure' }
			} else {
				Reply{ integer: fixture.deserialize_count }
			}
		}
		.cleanup_terminals { return pending_reply(Reply{}, fixture.cleanup_delay) }
		.timer { return pending_reply(Reply{}, fixture.timer_delay) }
		.serialize_pane_group { return Reply{ texts: ['serialized-split-group'] } }
		.encode_serialized_panel {
			return Reply{ texts: ['{"items":"splits","active_item_id":null}'] }
		}
		.write_kvp { return pending_reply(Reply{}, fixture.write_delay) }
		.wait_terminal_task {
			return pending_reply(Reply{ exit_status: ExitStatus{ raw: 23 } }, fixture.wait_delay)
		}
		.workspace_activate_item { return Reply{ flag: fixture.activate_result } }
		.toggle_panel_focus { return Reply{ flag: false } }
		.search_wrap {
			if fixture.search_extra {
				return Reply{ element: Element{ kind: 'search_div', id: 'search-wrapper', text: 'preserved', styles: ['search-style'], children: [Element{ kind: 'search-child' }], bindings: [UiBinding{ action: .open_settings }], captures: request.handles.clone() } }
			}
			return Reply{ element: Element{ kind: 'search_div' } }
		}
		.render_group { return Reply{ element: Element{ kind: 'pane_group' } } }
		else {}
	}
	return Reply{}
}

fn trace_count(op Op) int {
	mut total := 0
	for item in fixture.trace { if item.op == op { total++ } }
	return total
}

fn trace_last(op Op) Trace {
	for i := fixture.trace.len - 1; i >= 0; i-- {
		if fixture.trace[i].op == op { return fixture.trace[i].clone() }
	}
	panic('missing trace ${op}')
}

fn run(mut runtime Runtime, turns int) {
	for _ in 0 .. turns { poll_runtime(mut runtime) }
}

fn quiescent() {
	if fixture.acquired != fixture.released {
		eprintln('LIFETIME acquired=${fixture.acquired} released=${fixture.released} ws=${fixture.workspaces.keys()} group=${fixture.groups.keys()} panes=${fixture.panes.keys()} views=${fixture.views.keys()} kinds=${fixture.created_kinds} released_kinds=${fixture.released_kinds}')
	}
	assert fixture.pending.len == 0, 'pending native receivers retained'
	assert fixture.workspaces.len == 0 && fixture.groups.len == 0 && fixture.panes.len == 0 && fixture.views.len == 0
	assert fixture.acquired == fixture.released, 'native final releases ${fixture.released}/${fixture.acquired}'
	for kind, acquired in fixture.created_kinds {
		assert fixture.released_kinds[kind] == acquired
	}
	println('terminalpanel native final releases: ${fixture.released}/${fixture.acquired}')
}

fn task_kind(task &Task) OutcomeKind {
	result := task_outcome(task)
	return result.kind
}

fn pending_count(panel &TerminalPanel) u64 {
	state := panel_snapshot(panel)
	return state.pending_terminals_to_add
}

fn test_native_ownership_and_expired_weak() {
	ownership_scenario()
	quiescent()
}

fn ownership_scenario() {
	value := native(.terminal)
	assert native_strong_count(&value) == 1
	weak := downgrade_native(&value)
	copy := clone_native(&value)
	assert native_strong_count(&copy) == 2
	owners := upgrade_native(&weak)
	assert owners.values.len == 1
}

fn test_construction_settings_and_count() {
	construction_scenario()
	quiescent()
}

fn construction_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	assert has_no_terminals(&panel) or { panic(err) }
	assert activation_priority() == 2 && supports_flexible_size()
	assert position_is_valid(.left) && position_is_valid(.bottom) && position_is_valid(.right)
	assert default_size(Settings{ dock: .bottom, default_height: 111 }) == 111
	assert default_size(Settings{ dock: .right, default_width: 222 }) == 222
	assert icon_label(&panel, Settings{ show_count_badge: true }) or { panic(err) }.values.len == 0
	set_position(&panel, .right) or { panic(err) }
	set_flexible_size(&panel, true) or { panic(err) }
	set_assistant_enabled(&panel, true) or { panic(err) }
	assert assistant_enabled(&panel)
	assert trace_count(.pane_set_buttons) == 2
	assert panel_key() == persistent_name()
	assert toggle_action() == .toggle
}

fn test_debug_serialization_key_and_shell_preparation() {
	preparation_scenario()
	quiescent()
}

fn preparation_scenario() {
	session := setup()
	ws := WorkspaceSnapshot{ database_id: i64(-42), session_id: ['ignored'] }
	key := serialization_key(&ws, &session.host) or { panic(err) }
	assert key.values == ['"TerminalPanel"-"-42"']
	other := WorkspaceSnapshot{ session_id: ['a"b\\c\n'] }
	key2 := serialization_key(&other, &session.host) or { panic(err) }
	assert key2.values == ['"TerminalPanel"-"a\\"b\\\\c\\n"']
	none_ws := WorkspaceSnapshot{}
	assert (serialization_key(&none_ws, &session.host) or { panic(err) }).values.len == 0
	task := SpawnTask{
		id:           'id'
		full_label:   'build'
		command:      ['echo']
		args:         ['one']
		cwd:          ['/tmp']
		env:          {
			'A': 'B'
		}
		reveal:       .never
		hide:         .on_success
		save:         .current
		show_summary: true
		show_command: true
		show_rerun:   true
	}
	shell := Shell{ kind: .program_with_args, program: 'bash', args: ['--login'] }
	prepared := prepare_task_for_spawn(&task, &shell, false, &session.host) or { panic(err) }
	assert prepared.command == ['bash'] && prepared.args == ['--login', '-c', 'echo', 'one']
	assert prepared.command_label == 'label:echo' && prepared.id == task.id && prepared.env['A'] == 'B' && prepared.cwd == task.cwd
	assert prepared.hide == .on_success && prepared.save == .current && prepared.show_summary && prepared.show_command && prepared.show_rerun
	assert task.command == ['echo'] && task.args == ['one']
	assert duration_debug(1000) == '1µs'
	assert duration_debug(1234567) == '1.234567ms'
	assert duration_debug(1000000001) == '1.000000001s'
}

fn test_startup_pending_modal_focus_and_persistence() {
	startup_scenario()
	quiescent()
}

fn startup_scenario() {
	session := setup()
	mut ws := fixture.workspaces[session.workspace.id].clone()
	ws.has_modal = true
	fixture.workspaces[session.workspace.id] = ws.clone()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	mut runtime := Runtime{}
	task := add_terminal_shell(&panel, false, Texts{ values: ['/tmp'] }, .always, mut runtime) or { panic(err) }
	assert pending_count(&panel) == 1
	assert !(has_no_terminals(&panel) or { panic(err) })
	placeholder := render_panel(&panel) or { panic(err) }
	assert placeholder.children[1].children[1].text == 'Starting terminal…'
	run(mut runtime, 12)
	assert task_kind(&task) == .terminal
	assert pending_count(&panel) == 0
	assert trace_count(.focus_panel) == 0 && trace_count(.open_panel) == 1
	added := trace_last(.pane_add_item)
	assert !added.second_flag
	assert trace_count(.write_kvp) == 1
	assert trace_last(.timer).integer == 50
}

fn test_cancelled_startup_decrements_once() {
	cancelled_scenario()
	quiescent()
}

fn cancelled_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	mut runtime := Runtime{}
	cancel_startup(&panel, mut runtime)
	assert pending_count(&panel) == 1
	run(mut runtime, 1)
	assert pending_count(&panel) == 0
	run(mut runtime, 8)
	assert pending_count(&panel) == 0
	assert trace_count(.write_kvp) == 0
	finish_pending_terminal(&panel) or { panic(err) }
	assert pending_count(&panel) == 0
}

fn cancel_startup(panel &TerminalPanel, mut runtime Runtime) {
	task := add_terminal_shell(panel, false, Texts{}, .always, mut runtime) or { panic(err) }
	poll_task(&task, mut runtime)
	assert task_kind(&task) == .pending
}

fn test_failed_shell_inserts_error_item_without_reveal() {
	failed_shell_scenario()
	quiescent()
}

fn failed_shell_scenario() {
	session := setup()
	fixture.create_error = 'shell not found'
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	mut pane := fixture.panes[state.active_pane[0].id].clone()
	pane.has_focus = true
	fixture.panes[state.active_pane[0].id] = pane.clone()
	mut runtime := Runtime{}
	task := add_terminal_shell(&panel, false, Texts{}, .always, mut runtime) or { panic(err) }
	run(mut runtime, 8)
	assert task_kind(&task) == .failed
	assert trace_count(.create_failed_view) == 1 && trace_count(.focus_panel) == 0
	assert trace_last(.pane_add_item).second_flag
	assert trace_count(.write_kvp) == 0
	assert pending_count(&panel) == 0
}

fn test_serialization_debounce_and_restore_guard() {
	serialize_scenario()
	quiescent()
}

fn serialize_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	mut runtime := Runtime{}
	serialize(&panel, mut runtime) or { panic(err) }
	serialize(&panel, mut runtime) or { panic(err) }
	serialize(&panel, mut runtime) or { panic(err) }
	run(mut runtime, 6)
	assert trace_count(.timer) == 1 && trace_count(.write_kvp) == 1
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].restoring = true
	}
	serialize(&panel, mut runtime) or { panic(err) }
	run(mut runtime, 5)
	assert trace_count(.write_kvp) == 1
}

fn install_terminal(pane &Native, label string, selection string) Native {
	terminal := native(.terminal)
	view := native(.terminal_view)
	focus := native(.focus)
	metadata := ItemSnapshot{ is_terminal: true, item_id: view.id, terminal: [clone_native(&terminal)], focus: [clone_native(&focus)], full_label: [label], selection: [selection], cwd: ['/terminal/cwd'] }
	fixture.views[view.id] = metadata.clone()
	mut snapshot := fixture.panes[pane.id].clone()
	mut item := metadata.clone()
	item.view = [clone_native(&view)]
	snapshot.items << item.clone()
	snapshot.active_index = snapshot.items.len - 1
	fixture.panes[pane.id] = snapshot.clone()
	return view
}

fn test_task_selection_waits_all_but_latest_and_replaces_latest() {
	task_selection_scenario()
	quiescent()
}

fn task_selection_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	first := install_terminal(&state.active_pane[0], 'build', '')
	second := install_terminal(&state.active_pane[0], 'build', '')
	ws := fixture.workspaces[session.workspace.id].clone()
	latest := install_terminal(&ws.active_pane[0], 'build', '')
	label := 'build'
	matches := terminals_for_task(&panel, &label) or { panic(err) }
	assert matches.values.len == 3
	assert matches.values[0].view.id == first.id && matches.values[1].view.id == second.id && matches.values[2].view.id == latest.id
	mut runtime := Runtime{}
	task := spawn_task(&panel, &SpawnTask{ id: 'build-id', full_label: 'build', command: ['make'], reveal: .never }, mut runtime) or { panic(err) }
	run(mut runtime, 2)
	assert trace_count(.wait_terminal_task) == 2 && trace_count(.create_terminal) == 0
	run(mut runtime, 15)
	assert task_kind(&task) == .terminal
	assert trace_count(.create_terminal) == 1
	assert trace_last(.set_terminal).ids[0] == latest.id
	assert trace_count(.workspace_activate_item) == 0
}

fn test_same_id_cancels_undelivered_oneshot() {
	same_id_cancel_scenario()
	quiescent()
}

fn same_id_cancel_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	view := install_terminal(&state.active_pane[0], 'build', '')
	assert view.kind == .terminal_view
	mut runtime := Runtime{}
	spec := SpawnTask{ id: 'same-id', full_label: 'build', command: ['make'], reveal: .never }
	first := spawn_task(&panel, &spec, mut runtime) or { panic(err) }
	second := spawn_task(&panel, &spec, mut runtime) or { panic(err) }
	poll_task(&first, mut runtime)
	first_result := task_outcome(&first)
	assert first_result.kind == .failed && first_result.error_text.contains('cancelled')
	run(mut runtime, 15)
	assert task_kind(&second) == .terminal
}

fn drive_deferred(panel &TerminalPanel, key string, mut runtime Runtime) {
	state := panel_snapshot(panel)
	deferred := state.deferred_tasks[key].clone()
	poll_task(&deferred, mut runtime)
	poll_task(&deferred, mut runtime)
	child_state := task_snapshot(&deferred)
	for _ in 0 .. 6 { poll_task(&child_state.children[0], mut runtime) }
	poll_task(&deferred, mut runtime)
	assert task_kind(&deferred) == .terminal
}

fn test_delivered_oneshot_survives_sender_replacement() {
	delivered_scenario()
	quiescent()
}

fn delivered_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	view := install_terminal(&state.active_pane[0], 'build', '')
	assert view.kind == .terminal_view
	mut runtime := Runtime{}
	spec := SpawnTask{ id: 'same-id', full_label: 'build', command: ['make'], reveal: .never }
	first := spawn_task(&panel, &spec, mut runtime) or { panic(err) }
	drive_deferred(&panel, 'same-id', mut runtime)
	assert task_kind(&first) == .pending
	second := spawn_task(&panel, &spec, mut runtime) or { panic(err) }
	poll_task(&first, mut runtime)
	assert task_kind(&first) == .terminal
	run(mut runtime, 15)
	assert task_kind(&second) == .terminal
}

fn test_restore_cleanup_race_modal_and_elapsed_log() {
	restore_race_scenario()
	quiescent()
}

fn restore_race_scenario() {
	session := setup()
	fixture.read_value = ['serialized']
	fixture.deserialize_count = 2
	fixture.cleanup_delay = 2
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	weak := downgrade_native(&session.workspace)
	state := panel_snapshot(&panel)
	old_view := install_terminal(&state.active_pane[0], 'old', '')
	mut runtime := Runtime{}
	task := restore_serialized_state(&weak, &panel, mut runtime)
	run(mut runtime, 3)
	assert trace_count(.cleanup_terminals) == 1
	new_view := install_terminal(&state.active_pane[0], 'new', '')
	mut ws := fixture.workspaces[session.workspace.id].clone()
	ws.has_modal = true
	fixture.workspaces[session.workspace.id] = ws.clone()
	run(mut runtime, 8)
	result := task_outcome(&task)
	assert result.kind == .success && result.flag
	assert trace_count(.mark_needs_serialize) == 1
	assert trace_last(.mark_needs_serialize).ids == [new_view.id]
	assert trace_count(.focus_active_item) == 0
	assert old_view.id != new_view.id
	assert fixture.logs.any(it.contains('in 1.234567ms'))
}

fn test_standalone_restore_reports_error_and_load_finishes_false() {
	restoration_error_scenario()
	quiescent()
}

fn restoration_error_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	weak := downgrade_native(&session.workspace)
	ws := fixture.workspaces[session.workspace.id].clone()
	fixture.read_value = ['serialized']
	fixture.deserialize_count = 2
	mut runtime := Runtime{}
	task := restore_serialized_state(&weak, &panel, mut runtime)
	poll_task(&task, mut runtime)
	poll_task(&task, mut runtime)
	fixture.workspaces.delete(session.workspace.id)
	poll_task(&task, mut runtime)
	assert task_kind(&task) == .failed
	fixture.workspaces[session.workspace.id] = ws.clone()
	loaded := load(&weak, session.host.clone(), mut runtime) or { panic(err) }
	poll_restoration(&loaded, mut runtime)
	poll_restoration(&loaded, mut runtime)
	fixture.workspaces.delete(session.workspace.id)
	poll_restoration(&loaded, mut runtime)
	assert !panel_snapshot_restoring(&loaded)
	loaded_state := panel_snapshot(&loaded)
	result := task_outcome(&loaded_state.restoration[0])
	assert result.kind == .success && !result.flag
}

fn poll_restoration(panel &TerminalPanel, mut runtime Runtime) {
	state := panel_snapshot(panel)
	poll_task(&state.restoration[0], mut runtime)
}

fn panel_snapshot_restoring(panel &TerminalPanel) bool {
	state := panel_snapshot(panel)
	return state.restoring
}

fn test_load_restoration_and_active_default_terminal() {
	load_scenario()
	quiescent()
}

fn load_scenario() {
	session := setup()
	weak := downgrade_native(&session.workspace)
	mut runtime := Runtime{}
	panel := load(&weak, session.host.clone(), mut runtime) or { panic(err) }
	set_active(&panel, true, mut runtime) or { panic(err) }
	assert panel_snapshot_restoring(&panel)
	run(mut runtime, 15)
	assert !panel_snapshot_restoring(&panel)
	assert trace_count(.create_terminal) == 1
	assert trace_count(.focus_active_item) == 1
	assert !(has_no_terminals(&panel) or { panic(err) })
}

fn test_active_defer_and_navigation_wrap() {
	navigation_scenario()
	quiescent()
}

fn navigation_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	mut runtime := Runtime{}
	set_active(&panel, true, mut runtime) or { panic(err) }
	assert trace_count(.create_terminal) == 0
	run(mut runtime, 15)
	assert trace_count(.create_terminal) == 1
	set_active(&panel, true, mut runtime) or { panic(err) }
	run(mut runtime, 4)
	assert trace_count(.create_terminal) == 1
	state := panel_snapshot(&panel)
	other := mock_pane()
	effect(&session.host, Request{
		op:      .group_split
		handles: [
			clone_native(&state.center[0]),
			clone_native(&state.active_pane[0]),
			clone_native(&other),
		]
	}) or { panic(err) }
	previous := UiBinding{ action: .previous_pane }
	dispatch_panel_action(&panel, &previous, mut runtime) or { panic(err) }
	other_snapshot := fixture.panes[other.id].clone()
	assert trace_last(.focus).ids == [other_snapshot.focus[0].id]
	fixture.lookup_pane.clear()
	activate_pane_in_direction(&panel, .left) or { panic(err) }
	assert trace_count(.workspace_activate_direction) == 1
	fixture.lookup_pane = [clone_native(&other)]
	swap_pane_in_direction(&panel, .right) or { panic(err) }
	move_pane_to_border(&panel, .down) or { panic(err) }
	fixture.lookup_pane.clear()
	assert trace_count(.group_swap) == 1 && trace_count(.group_move_border) == 1
}

fn test_tab_bar_conditions_assistant_menus_and_search_wrapper() {
	render_scenario()
	quiescent()
}

fn render_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	view := install_terminal(&state.active_pane[0], 'build', 'selected')
	assert view.kind == .terminal_view
	hidden := render_tab_bar_buttons(&panel, &state.active_pane[0]) or { panic(err) }
	assert hidden.kind == 'none'
	mut pane := fixture.panes[state.active_pane[0].id].clone()
	pane.items[0].rename_focused = true
	pane.zoomed = true
	pane.new_item_menu = [native(.menu_handle)]
	pane.split_menu = [native(.menu_handle)]
	fixture.panes[state.active_pane[0].id] = pane.clone()
	set_assistant_enabled(&panel, true) or { panic(err) }
	rendered := render_tab_bar_buttons(&panel, &state.active_pane[0]) or { panic(err) }
	assert rendered.children.len == 4
	previous_callback := render_tab_bar_buttons_with_assistant(&session.host, &state.active_pane[0], false) or { panic(err) }
	assert previous_callback.children.len == 3
	assert rendered.children[0].captures[1].id == pane.new_item_menu[0].id
	assert rendered.children[1].id == 'terminal_inline_assistant'
	assert rendered.children[2].captures[1].id == pane.split_menu[0].id
	assert rendered.children[3].tooltip == 'Zoom Out'
	assert rendered.children[3].tooltip_bindings[0].action == .toggle_zoom
	dispatch_ui_binding(&session.host, &rendered.children[0].children[1].bindings[0]) or { panic(err) }
	assert fixture.trace[fixture.trace.len - 2].op == .focus && fixture.trace[fixture.trace.len - 1].op == .dispatch_action
	fixture.search_extra = true
	root := render_panel(&panel) or { panic(err) }
	assert root.id == 'search-wrapper' && root.text == 'preserved' && root.styles[0] == 'search-style'
	assert root.children[0].kind == 'search-child' && root.children[1].kind == 'pane_group'
	assert root.bindings.len == 18 && root.bindings[0].action == .open_settings
	assert root.captures[0].id == state.active_pane[0].id
	selections := terminal_selections(&panel) or { panic(err) }
	assert selections.values == ['selected']
	failed := FailedToSpawnTerminal{ error_text: 'permission denied', focus: state.focus.clone() }
	error_view := render_failed(&failed)
	assert error_view.children[0].children[1].text == 'permission denied'
}

struct Exported implements Owned {
	owners Natives
	panel  WeakPanel
	host   WeakNative
}

fn exported_focus_and_menus() Exported {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	mut pane := fixture.panes[state.active_pane[0].id].clone()
	pane.has_focus = true
	pane.new_item_menu = [native(.menu_handle)]
	pane.split_menu = [native(.menu_handle)]
	fixture.panes[state.active_pane[0].id] = pane.clone()
	buttons := render_tab_bar_buttons(&panel, &state.active_pane[0]) or { panic(err) }
	mut owners := panel_focus_handle(&panel)
	owners.values << clone_native(&buttons.children[0].captures[1])
	owners.values << clone_native(&buttons.children[1].captures[0])
	return Exported{ owners: owners, panel: downgrade_panel(&panel), host: downgrade_native(&session.host.owners[0]) }
}

fn test_exported_focus_and_menu_owners_keep_service_alive() {
	exported_scenario()
	quiescent()
}

fn exported_scenario() {
	value := exported_focus_and_menus()
	panels := upgrade_panel(&value.panel)
	assert panels.values.len == 0
	hosts := upgrade_native(&value.host)
	assert hosts.values.len == 1
	assert value.owners.values.len == 3
}

fn test_can_split_drag_restrictions_and_pane_events() {
	events_scenario()
	quiescent()
}

fn events_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	weak := downgrade_panel(&panel)
	first := install_terminal(&state.active_pane[0], 'a', '')
	assert !can_split(&weak, &state.active_pane[0], &state.active_pane[0], 0, true)
	second := install_terminal(&state.active_pane[0], 'b', '')
	assert can_split(&weak, &state.active_pane[0], &state.active_pane[0], 0, true)
	assert !can_split(&weak, &state.active_pane[0], &state.active_pane[0], 2, true)
	assert !can_split(&weak, &state.active_pane[0], &state.active_pane[0], 0, false)
	mut runtime := Runtime{}
	removed := PaneEvent{ kind: .removed_item, item_id: first.id }
	handle_pane_event(&panel, &state.active_pane[0], &removed, mut runtime) or { panic(err) }
	assert trace_last(.workspace_item_removed).ids[0] == first.id
	zoom := PaneEvent{ kind: .zoom_in }
	handle_pane_event(&panel, &state.active_pane[0], &zoom, mut runtime) or { panic(err) }
	assert is_zoomed(&panel) or { panic(err) }
	assert trace_last(.panel_event).texts == ['zoom_in']
	remove := PaneEvent{ kind: .remove }
	handle_pane_event(&panel, &state.active_pane[0], &remove, mut runtime) or { panic(err) }
	assert trace_last(.panel_event).texts == ['close']
	assert !(is_zoomed(&panel) or { panic(err) })
	assert second.id != first.id
	run(mut runtime, 6)
}

fn test_split_clone_uses_current_view_terminal_and_inherits_zoom() {
	split_scenario()
	quiescent()
}

fn split_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	view := install_terminal(&state.active_pane[0], 'original', '')
	set_zoomed(&panel, true) or { panic(err) }
	mut runtime := Runtime{}
	task := new_pane_with_active_terminal(&panel, true, mut runtime) or { panic(err) }
	new_terminal := native(.terminal)
	effect(&session.host, Request{
		op:      .set_terminal
		handles: [clone_native(&view), clone_native(&new_terminal)]
	}) or { panic(err) }
	run(mut runtime, 8)
	assert task_kind(&task) == .pane
	assert trace_count(.item_snapshot) == 1
	assert trace_last(.create_terminal).factory == .clone_terminal
	result := task_outcome(&task)
	cloned := pane_snapshot(&session.host, &result.panes[0]) or { panic(err) }
	assert cloned.zoomed && cloned.items.len == 1
	activate := UiBinding{ action: .activate_pane, index: 99 }
	dispatch_panel_action(&panel, &activate, mut runtime) or { panic(err) }
	run(mut runtime, 10)
	assert trace_count(.group_split) == 1 && trace_last(.group_split).direction == .right
}

struct ProviderProof implements Owned {
	task  Task
	panel WeakPanel
}

fn provider_with_private_panel(session &Session, mut runtime Runtime) ProviderProof {
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	provider := TerminalProvider{ panel: clone_panel(&panel) }
	task := provider_spawn(&provider, SpawnTask{ id: 'task', full_label: 'task', command: ['run'], allow_concurrent_runs: true, use_new_terminal: true }, mut runtime)
	return ProviderProof{ task: task, panel: downgrade_panel(&panel) }
}

fn test_provider_retains_panel_through_task_exit() {
	provider_scenario()
	quiescent()
}

fn provider_scenario() {
	session := setup()
	mut runtime := Runtime{}
	proof := provider_with_private_panel(&session, mut runtime)
	assert_panel_alive(&proof.panel, true)
	run(mut runtime, 20)
	result := task_outcome(&proof.task)
	assert result.kind == .success
	status := result.exit_status or { panic('missing task exit status') }
	assert status.raw == 23 && status.platform == .unix
	assert_panel_alive(&proof.panel, false)
}

fn assert_panel_alive(weak &WeakPanel, alive bool) {
	panels := upgrade_panel(weak)
	assert (panels.values.len == 1) == alive
}

fn test_center_creation_without_panel_and_modal_guard() {
	center_scenario()
	quiescent()
}

fn center_scenario() {
	session := setup()
	weak := downgrade_native(&session.workspace)
	mut ws := fixture.workspaces[session.workspace.id].clone()
	view := install_terminal(&ws.active_pane[0], 'shell', '')
	assert view.kind == .terminal_view
	mut pane := fixture.panes[ws.active_pane[0].id].clone()
	pane.has_focus = true
	fixture.panes[ws.active_pane[0].id] = pane.clone()
	ws.has_modal = false
	fixture.workspaces[session.workspace.id] = ws.clone()
	mut runtime := Runtime{}
	missing_panel := Panels{}
	fixture.modal_on_view = true
	workspace_new_terminal(&weak, &session.host, &missing_panel, true, mut runtime) or { panic(err) }
	run(mut runtime, 8)
	assert trace_count(.create_terminal) == 1 && trace_last(.create_terminal).factory == .local
	assert !trace_last(.pane_add_item).second_flag
}

fn test_replacement_reveal_preserves_source_modal_difference() {
	replacement_reveal_scenario()
	quiescent()
}

fn replacement_reveal_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	view := install_terminal(&state.active_pane[0], 'build', '')
	mut ws := fixture.workspaces[session.workspace.id].clone()
	ws.has_modal = true
	fixture.workspaces[session.workspace.id] = ws.clone()
	mut runtime := Runtime{}
	task := replace_terminal(&panel, SpawnTask{ reveal: .always }, &state.active_pane[0], 0, &view, mut runtime) or { panic(err) }
	run(mut runtime, 8)
	assert task_kind(&task) == .terminal
	assert trace_last(.pane_activate).second_flag
	assert trace_count(.focus_panel) == 1
	center_view := install_terminal(&ws.active_pane[0], 'center', '')
	other := replace_terminal(&panel, SpawnTask{ reveal: .no_focus }, &ws.active_pane[0], 0, &center_view, mut runtime) or { panic(err) }
	run(mut runtime, 8)
	assert task_kind(&other) == .terminal
	assert trace_count(.focus) == 1
}

fn test_guest_rejection_remote_shell_and_concurrent_new_terminal() {
	concurrency_scenario()
	quiescent()
}

fn concurrency_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	ws := fixture.workspaces[session.workspace.id].clone()
	mut project := fixture.projects[ws.project[0].id].clone()
	project.via_collab = true
	fixture.projects[ws.project[0].id] = project.clone()
	mut runtime := Runtime{}
	spec := SpawnTask{ id: 'id', full_label: 'build', command: ['make'], allow_concurrent_runs: true, use_new_terminal: true }
	guest := spawn_task(&panel, &spec, mut runtime) or { panic(err) }
	assert task_kind(&guest) == .failed && trace_count(.create_terminal) == 0
	project.via_collab = false
	project.remote_shell = ['/remote/bash']
	fixture.projects[ws.project[0].id] = project.clone()
	state := panel_snapshot(&panel)
	existing := install_terminal(&state.active_pane[0], 'build', '')
	task := spawn_task(&panel, &spec, mut runtime) or { panic(err) }
	run(mut runtime, 15)
	assert task_kind(&task) == .terminal
	assert trace_count(.set_terminal) == 0 && trace_count(.wait_terminal_task) == 0
	assert trace_last(.create_terminal).factory_command == ['/remote/bash']
	assert existing.kind == .terminal_view
	assert trace_last(.pane_add_item).second_flag
}

fn test_unsupported_creation_and_missing_adapters_report_failure() {
	unsupported_scenario()
	quiescent()
}

fn unsupported_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	ws := fixture.workspaces[session.workspace.id].clone()
	fixture.projects[ws.project[0].id] = ProjectSnapshot{ supports_terminal: false }
	weak := downgrade_native(&session.workspace)
	mut runtime := Runtime{}
	center := add_center_terminal(&weak, &session.host, Factory{}, mut runtime) or { panic(err) }
	assert task_kind(&center) == .failed
	dock := add_terminal_shell(&panel, false, Texts{}, .always, mut runtime) or { panic(err) }
	run(mut runtime, 5)
	assert task_kind(&dock) == .failed && pending_count(&panel) == 0
	assert trace_count(.create_terminal) == 0 && trace_count(.create_failed_view) == 0
	assert !is_enabled(&panel)
	empty := Host{}
	assert prepare_task_for_spawn(&SpawnTask{}, &Shell{}, false, &empty) == none
}

fn test_move_split_and_move_item_actions() {
	move_scenario()
	quiescent()
}

fn move_scenario() {
	session := setup()
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	state := panel_snapshot(&panel)
	view := install_terminal(&state.active_pane[0], 'shell', '')
	assert view.kind == .terminal_view
	mut runtime := Runtime{}
	event := PaneEvent{ kind: .split, mode: .move_pane, direction: .down }
	handle_pane_event(&panel, &state.active_pane[0], &event, mut runtime) or { panic(err) }
	assert trace_count(.create_terminal) == 0 && trace_count(.pane_take_active) == 1
	assert trace_last(.group_split).direction == .down
	all := panes(&panel) or { panic(err) }
	assert all.values.len == 2
	move_item := UiBinding{ action: .move_item, index: 1, focus: false }
	dispatch_panel_action(&panel, &move_item, mut runtime) or { panic(err) }
	assert !trace_last(.move_active_item).flag && trace_last(.move_active_item).second_flag
	fixture.lookup_pane = [clone_native(&all.values[1])]
	directional := UiBinding{ action: .move_item_direction, direction: .right, focus: true }
	dispatch_panel_action(&panel, &directional, mut runtime) or { panic(err) }
	assert trace_last(.move_active_item).flag
	fixture.lookup_pane.clear()
	focus := PaneEvent{ kind: .focus }
	handle_pane_event(&panel, &all.values[1], &focus, mut runtime) or { panic(err) }
	selected := panel_pane(&panel)
	assert selected.values[0].id == all.values[1].id
}

fn test_action_macro_unit_build_and_metadata() {
	actions := action_descriptors()
	assert actions.values.len == 2
	assert default_toggle() == .toggle && default_toggle_focus() == .toggle_focus
	assert action_eq(clone_action(.toggle), .toggle) && !action_eq(.toggle, .toggle_focus)
	json_value := '{"arbitrary":"unit actions ignore their JSON value"}'
	assert build_action(.toggle, &json_value) == .toggle
	assert !action_has_json_schema()
	assert action_name(.toggle_focus) == 'terminal_panel::ToggleFocus'
	assert action_debug(.toggle) == 'Toggle'
	assert action_documentation(.toggle) == actions.values[0].description
	mut settings := Settings{ button: true }
	hide_button_apply(mut settings)
	assert !settings.button
	quiescent()
}

fn pending_write_panel(session &Session, mut runtime Runtime) WeakPanel {
	fixture.write_delay = 100
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	serialize(&panel, mut runtime) or { panic(err) }
	run(mut runtime, 2)
	assert trace_count(.write_kvp) == 1
	return downgrade_panel(&panel)
}

fn stopped_executor() WeakPanel {
	session := setup()
	mut runtime := Runtime{}
	weak := pending_write_panel(&session, mut runtime)
	assert_panel_alive(&weak, true)
	return weak
}

fn test_executor_shutdown_cancels_pending_write_and_breaks_retention() {
	weak := stopped_executor()
	assert_panel_alive(&weak, false)
	quiescent()
}

fn startup_without_panel(session &Session, mut runtime Runtime) Task {
	panel := panel_new(&session.workspace, session.host.clone()) or { panic(err) }
	return add_terminal_shell(&panel, false, Texts{}, .always, mut runtime) or { panic(err) }
}

fn test_pending_creation_safely_observes_released_panel() {
	lost_panel_scenario()
	quiescent()
}

fn lost_panel_scenario() {
	session := setup()
	mut runtime := Runtime{}
	task := startup_without_panel(&session, mut runtime)
	run(mut runtime, 8)
	assert task_kind(&task) == .failed
	assert trace_count(.create_terminal) == 1
	assert trace_count(.pane_add_item) == 0
}
