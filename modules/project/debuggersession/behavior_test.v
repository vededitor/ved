// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

import json2
import strconv

struct TestTrace implements IClone {
	op            NativeOp
	kind          CommandKind
	text          string
	value         string
	raw           string
	path          string
	frame_id      OptU64
	thread_id     i64
	reference     u64
	modified      OptBool
	single_thread OptBool
	granularity   []Granularity
	filter_names  []string
	ids           []u64
	numbers       []u64
	texts         []string
	flags         []bool
	command       string
	executor      ExecutorKind
}

struct TestPlan implements IClone {
	op    NativeOp
	kind  CommandKind
	reply Reply
	polls int
	never bool
}

struct TestPending implements IClone {
mut:
	reply  Reply
	polls  int
	never  bool
	stream u64
}

struct Fixture {
mut:
	next              u64
	service           u64
	created           map[u64]NativeKind
	released          map[u64]bool
	contexts          map[u64]u64
	acquired          int
	final_releases    int
	cases             int
	queue             []WeakTask
	detached          []Task
	plans             []TestPlan
	pending           map[u64]TestPending
	streams           map[u64][]Reply
	partners          map[u64]u64
	trace             []TestTrace
	events            []EventKind
	logs              []string
	unsupported       map[string]bool
	current_executor  ExecutorKind
	breakpoint_target []WeakNative
	paths             []BreakpointPath
	defaults          map[string]bool
	initial_caps      Capabilities
	initialized       bool = true
	shares_network    bool = true
	tcp_failures      int
	reconnect         bool
	versions          []VersionPath
	latest            string = '1.0.0'
	installed         string = '1.0.0'
	last_listener     u64
	last_temp         u64
	memory_next       []MemoryRequest
}

__global fixture Fixture

fn fixture_native(kind NativeKind) Native {
	fixture.next++
	id := fixture.next
	fixture.created[id] = kind
	fixture.contexts[id] = fixture.service
	fixture.acquired++
	if kind == .service {
		fixture.service = id
		fixture.contexts[id] = 0
	}
	return new_native(id, kind, fixture_release)
}

fn fixture_release(kind NativeKind, id u64) {
	assert id in fixture.created
	assert id !in fixture.released, 'duplicate native release ${id}'
	context := fixture.contexts[id]
	if context != 0 {
		assert context !in fixture.released, 'native ${id} lost callback context ${context}'
	}
	fixture.released[id] = true
	fixture.final_releases++
	if id in fixture.pending { fixture.pending.delete(id) }
	if kind == .sender && id in fixture.partners {
		fixture_push_stream(fixture.partners[id], Reply{ state: .end })
	}
	if kind == .stream { fixture.streams.delete(id) }
}

fn fixture_push_stream(id u64, reply Reply) {
	mut values := []Reply{}
	if id in fixture.streams { values = fixture.streams[id].clone() }
	values << reply.clone()
	fixture.streams[id] = values.clone()
}

fn fixture_host() Host {
	service := fixture_native(.service)
	return Host{ owners: [service.clone()], context_id: service.id, request: fixture_request, poll: fixture_poll, enqueue: fixture_enqueue, detach: fixture_detach, log: fixture_log }
}

fn fixture_enqueue(context u64, task WeakTask) {
	assert context !in fixture.released
	fixture.queue << task.clone()
}

fn fixture_detach(context u64, task Task) {
	assert context !in fixture.released
	fixture.detached << task.clone()
}

fn fixture_log(context u64, _ LogLevel, message string) {
	assert context !in fixture.released
	fixture.logs << message.clone()
}

fn fixture_pump(turns int) {
	for _ in 0 .. turns {
		queued := fixture.queue.clone()
		fixture.queue.clear()
		for weak in queued {
			tasks := upgrade_task(&weak)
			if tasks.values.len == 0 { continue }
			fixture.current_executor = task_executor(&tasks.values[0])
			result := poll_task(&tasks.values[0])
			if !result.ready { fixture.queue << weak.clone() }
		}
		fixture.current_executor = .foreground
		mut keep := []Task{}
		for task in fixture.detached {
			result := task_outcome(&task)
			if !result.ready { keep << task.clone() }
		}
		fixture.detached = keep.clone()
	}
}

fn fixture_complete(task &Task) Outcome {
	for _ in 0 .. 100 {
		fixture_pump(1)
		result := task_outcome(task)
		if result.ready { return result.clone() }
	}
	panic('task did not complete')
}

fn fixture_case_end() {
	fixture_pump(16)
	fixture.detached.clear()
	fixture.queue.clear()
	fixture.plans.clear()
	fixture.breakpoint_target.clear()
	fixture.streams.clear()
	fixture.pending.clear()
	for id, kind in fixture.created {
		if id !in fixture.released {
			eprintln('case ${fixture.cases + 1} live native ${id} ${kind} context ${fixture.contexts[id]}')
		}
	}
	for id, _ in fixture.created {
		assert id in fixture.released, 'native ${id} (${fixture.created[id]}) leaked'
	}
	assert fixture.acquired == fixture.final_releases
	fixture.cases++
	println('debuggersession case ${fixture.cases}: all native owners released')
	fixture.trace.clear()
	fixture.logs.clear()
	fixture.events.clear()
	fixture.unsupported.clear()
	fixture.paths.clear()
	fixture.defaults.clear()
	fixture.versions.clear()
	fixture.memory_next.clear()
	fixture.initial_caps = Capabilities{}
	fixture.initialized = true
	fixture.shares_network = true
	fixture.tcp_failures = 0
	fixture.reconnect = false
	fixture.latest = '1.0.0'
	fixture.installed = '1.0.0'
	fixture.service = 0
}

fn fixture_plan(kind CommandKind, reply Reply, polls int) {
	fixture.plans << TestPlan{ op: .client_request, kind: kind, reply: reply.clone(), polls: polls }
}

fn fixture_planned(request &Request) Reply {
	mut kind := CommandKind.custom
	if request.commands.len > 0 { kind = command_kind(&request.commands[0]) }
	for index in 0 .. fixture.plans.len {
		if fixture.plans[index].op == request.op && fixture.plans[index].kind == kind {
			return fixture_take_plan(index)
		}
	}
	return Reply{ state: .end }
}

fn fixture_poll(context u64, receiver &Native) !Reply {
	assert context !in fixture.released
	assert receiver.id in fixture.pending
	mut pending := fixture.pending[receiver.id].clone()
	if pending.stream != 0 { return fixture_stream_value(pending.stream, false) }
	if pending.never { return Reply{ state: .pending } }
	if pending.polls > 0 {
		pending.polls--
		fixture.pending[receiver.id] = pending.clone()
		return Reply{ state: .pending }
	}
	return pending.reply.clone()
}

fn fixture_stream_value(id u64, allocate bool) Reply {
	if id in fixture.streams && fixture.streams[id].len > 0 { return fixture_ready_stream(id) }
	if !allocate { return Reply{ state: .pending } }
	receiver := fixture_native(.receiver)
	fixture.pending[receiver.id] = TestPending{ stream: id }
	return Reply{ state: .pending, handles: [receiver.clone()] }
}

fn fixture_trace(request &Request) {
	mut kind := CommandKind.custom
	mut args := request.args.clone()
	if request.commands.len > 0 {
		kind = command_kind(&request.commands[0])
		args = command_arguments(&request.commands[0])
	}
	mut names := []string{}
	for filter in args.exception_filters { names << filter.filter.clone() }
	mut ids := []u64{}
	for owner in request.handles { ids << owner.id }
	mut path := ''
	if args.source.len > 0 && args.source[0].path.len > 0 { path = args.source[0].path[0].clone() }
	mut command := ''
	if request.server_request.len > 0 { command = request.server_request[0].command.clone() }
	fixture.trace << TestTrace{ op: request.op, kind: kind, text: args.text.clone(), value: args.value.clone(), raw: args.raw.clone(), path: path.clone(), frame_id: args.frame_id, thread_id: args.thread_id, reference: args.reference, modified: args.source_modified, single_thread: args.single_thread, granularity: args.granularity.clone(), filter_names: names.clone(), ids: ids.clone(), numbers: request.numbers.clone(), texts: request.texts.clone(), flags: request.flags.clone(), command: command.clone(), executor: fixture.current_executor }
}

fn fixture_command_equal(a &Command, b &Command) bool {
	if command_type(a) != command_type(b) { return false }
	x := command_arguments(a)
	y := command_arguments(b)
	return x.text == y.text && x.value == y.value && x.raw == y.raw && optional_u64_equal(x.frame_id, y.frame_id) && x.thread_id == y.thread_id && x.reference == y.reference && x.count == y.count && x.start == y.start && x.offset == y.offset && x.single_thread == y.single_thread && x.query == y.query
}

fn fixture_request(context u64, request &Request) !Reply {
	assert context !in fixture.released
	fixture_trace(request)
	planned := fixture_planned(request)
	if planned.state != .end { return planned.clone() }
	match request.op {
		.memory_new { return Reply{ handles: [fixture_native(.memory_cache)] } }
		.background_executor { return Reply{ handles: [fixture_native(.executor)] } }
		.command_supported {
			kind := command_kind(&request.commands[0])
			if kind == .configuration_done {
				return Reply{ flags: [opt_false(request.capabilities[0].supports_configuration_done_request)] }
			}
			return Reply{ flags: [command_type(&request.commands[0]) !in fixture.unsupported] }
		}
		.command_equal {
			return Reply{ flags: [fixture_command_equal(&request.commands[0], &request.commands[1])] }
		}
		.command_to_dap {
			assert fixture.current_executor == .background
			return Reply{}
		}
		.command_from_dap { return request.replies[0].clone() }
		.client_request {
			assert fixture.current_executor == .background
			if command_kind(&request.commands[0]) == .initialize {
				return Reply{ capabilities: [fixture.initial_caps.clone()] }
			}
			return Reply{}
		}
		.emit {
			assert fixture.current_executor == .foreground
			fixture.events << request.event.kind
			return Reply{}
		}
		.notify {
			assert fixture.current_executor == .foreground
			return Reply{}
		}
		.channel_unbounded_messages, .channel_oneshot, .channel_console, .channel_terminal {
			return fixture_channel()
		}
		.stream_next { return fixture_stream_value(request.handles[0].id, true) }
		.send_initialized {
			fixture_push_stream(fixture.partners[request.handles[0].id], Reply{})
			return Reply{}
		}
		.send_console {
			fixture_push_stream(fixture.partners[request.handles[0].id], Reply{ texts: request.texts.clone() })
			return Reply{}
		}
		.start_client, .create_child_client { return fixture_client(request) }
		.reconnect_needed {
			value := fixture.reconnect
			fixture.reconnect = false
			return Reply{ flags: [value] }
		}
		.dap_store_options { return fixture_store_options() }
		.all_source_breakpoints { return Reply{ paths: fixture.paths.clone() } }
		.raw_breakpoints {
			if request.texts.len == 0 { return Reply{ paths: fixture.paths.clone() } }
			for path in fixture.paths {
				if path.path == request.texts[0] {
					return Reply{ raw_breakpoints: path.raw.clone() }
				}
			}
			return Reply{}
		}
		.source_breakpoints {
			for path in fixture.paths {
				if path.path == request.texts[0] { return Reply{ paths: [path.clone()] } }
			}
			return Reply{}
		}
		.mark_verified {
			assert fixture.current_executor == .foreground
			return Reply{}
		}
		.path_parts { return fixture_path_parts(request.texts[0]) }
		.path_equal { return Reply{ flags: [request.texts[0] == request.texts[1]] } }
		.path_join { return Reply{ result: request.texts.join('/') } }
		.path_strip_prefix {
			return Reply{ result: request.texts[0].trim_string_left(request.texts[1] + '/') }
		}
		.worktree_path { return Reply{ result: '/project' } }
		.error_map_order { return fixture_error_order(&request.replies[0]) }
		.string_map_order { return fixture_string_order(request) }
		.u64_set_order { return fixture_set_order(request) }
		.parse_u64 {
			number := strconv.parse_uint(request.texts[0], 10, 64) or { return Reply{} }
			return Reply{ numbers: [number] }
		}
		.rust_lowercase { return Reply{ result: request.texts[0].to_lower() } }
		.debug_format { return fixture_debug(request) }
		.value_equal { return Reply{ flags: [request.texts[1] == request.texts[2]] } }
		.data_context_equal {
			return Reply{ flags: [request.handles.len == request.args.context.len] }
		}
		.buffer_snapshot { return Reply{ handles: [fixture_native(.text_snapshot)] } }
		.anchor_to_utf16 {
			assert request.handles.len == 2 && request.handles[1].kind == .anchor
			return Reply{ numbers: [u64(7), u64(11)] }
		}
		.buffer_text { return Reply{ result: 'all buffer text' } }
		.memory_next_request {
			if fixture.memory_next.len == 0 { return Reply{} }
			next := fixture.memory_next[0]
			fixture.memory_next.delete(0)
			return Reply{ memory_requests: [next] }
		}
		.memory_build_page { return Reply{ handles: [fixture_native(.memory_builder)] } }
		.memory_page_range { return Reply{ numbers: [request.numbers[0]] } }
		.memory_iterator { return Reply{ handles: [fixture_native(.memory_iterator)] } }
		.json_decode { return Reply{ json_values: [fixture_json_decode(request.texts[0])!] } }
		.json_encode { return Reply{ result: fixture_json_encode(&request.json_values[0]) } }
		.json_pretty { return Reply{ result: request.texts[0].clone() } }
		.parse_start_debugging, .parse_run_terminal {
			if request.server_request[0].arguments.len == 0 || request.server_request[0].arguments[0] == 'bad' {
				return Reply{ state: .failed, error: 'parse error' }
			}
			return Reply{ result: request.server_request[0].arguments[0].clone() }
		}
		.error_response {
			return Reply{ texts: ['error:${request.numbers[0]}:${request.texts[0]}'] }
		}
		.terminal_response { return Reply{ texts: ['pid:${request.numbers[0]}'] } }
		.remote_shares_network { return Reply{ flags: [fixture.shares_network] } }
		.unused_port { return Reply{ numbers: [u64(4000)] } }
		.url_explicit_port {
			if request.texts[0].contains(':3000') { return Reply{ numbers: [u64(3000)] } }
			return Reply{}
		}
		.forward_command { return Reply{ handles: [fixture_native(.command)] } }
		.spawn_forward_process { return Reply{ handles: [fixture_native(.process)] } }
		.tcp_connect {
			if fixture.tcp_failures > 0 {
				fixture.tcp_failures--
				return Reply{ state: .failed, error: 'connect refused' }
			}
			return Reply{}
		}
		.http_post { return Reply{ numbers: [u64(204)] } }
		.node_binary_path { return Reply{ result: '/node' } }
		.debug_adapters_dir { return Reply{ result: '/adapters' } }
		.data_dir { return Reply{ result: '/data' } }
		.read_dir { return Reply{ handles: [fixture_native(.directory_stream)] } }
		.read_dir_entries { return Reply{ versions: fixture.versions.clone() } }
		.semver_parse {
			if request.texts[0] == 'invalid' {
				return Reply{ state: .failed, error: 'invalid semver' }
			}
			return Reply{ result: request.texts[0].clone() }
		}
		.semver_compare {
			mut comparison := i64(0)
			if request.texts[0] < request.texts[1] {
				comparison = -1
			} else if request.texts[0] > request.texts[1] {
				comparison = 1
			}
			return Reply{ signed: [comparison] }
		}
		.semver_equal { return Reply{ flags: [request.texts[0] == request.texts[1]] } }
		.latest_version { return Reply{ texts: [fixture.latest.clone()] } }
		.temp_dir { return fixture_temp_dir() }
		.installed_version {
			if fixture.installed == '' { return Reply{} }
			return Reply{ texts: [fixture.installed.clone()] }
		}
		.rename_path {
			assert fixture.last_temp !in fixture.released
			return Reply{}
		}
		.bind_listener { return fixture_listener() }
		.listener_port { return Reply{ numbers: [u64(5678)] } }
		.spawn_companion_process {
			assert fixture.last_listener in fixture.released
			assert request.flags == [true, true, true]
			return Reply{ handles: [fixture_native(.process)] }
		}
		.take_stderr { return Reply{} }
		.process_status { return Reply{ flags: [true] } }
		.read_line { return Reply{ state: .end } }
		.subscribe_breakpoints, .close_sender, .connect_client, .send_message, .client_kill,
		.clear_active_position, .update_session_breakpoint, .dap_store_notification, .memory_clear,
		.memory_known, .memory_unknown, .memory_build, .memory_insert, .timer, .create_dir_all,
		.install_latest, .hash_command, .hash_type, .hash_string, .hash_u64, .hash_i64,
		.hash_option_u64 {
			return Reply{}
		}
		else { return error('unimplemented fixture native operation ${request.op}') }
	}
}

fn fixture_debug(request &Request) Reply {
	if request.commands.len > 0 { return Reply{ result: command_type(&request.commands[0]) } }
	if request.replies.len > 0 {
		if request.texts[0] == 'String' {
			return Reply{ result: json2.encode(request.replies[0].result) }
		}
		return Reply{ result: 'fixture-debug' }
	}
	if request.texts.len > 1 { return Reply{ result: json2.encode(request.texts[1]) } }
	return Reply{ result: 'fixture-debug' }
}

fn fixture_json_decode(encoded string) !JsonValue {
	if encoded.starts_with('"') { return fixture_json_string(encoded) }
	if encoded == 'null' { return JsonValue{ kind: .null_value, encoded: 'null' } }
	if encoded == 'true' || encoded == 'false' {
		return JsonValue{ kind: .boolean, encoded: encoded.clone() }
	}
	number := strconv.parse_uint(encoded, 10, 64)!
	return JsonValue{ kind: .number, encoded: encoded.clone(), unsigned: OptU64{ present: true, value: number } }
}

fn fixture_json_encode(value &JsonValue) string {
	if value.kind == .object { return fixture_json_object(value) }
	if value.kind == .array { return fixture_json_array(value) }
	if value.kind == .string_value { return json2.encode(value.text) }
	return value.encoded.clone()
}

fn fixture_session(host &Host, running bool) Session {
	store := fixture_native(.breakpoint_store)
	fixture.breakpoint_target = [downgrade_native(&store)]
	session := new_session(SessionConfig{ id: 42, adapter: 'Debugpy', breakpoint_store: [store.clone()] }, host.clone()) or { panic(err) }
	if running {
		client := fixture_native(.client)
		executor := fixture_native(.executor)
		core := session.core.get()
		lock core.storage {
			core.storage.values[0].running = [RunningMode{ client: [retain_handle(&client, host)], executor: [retain_handle(&executor, host)], binary: DebugBinary{ configuration: '{}' } }]
		}
	}
	return session.clone()
}

fn trace_count(op NativeOp) int {
	mut count := 0
	for row in fixture.trace { if row.op == op { count++ } }
	return count
}

fn command_count(kind CommandKind) int {
	mut count := 0
	for row in fixture.trace { if row.op == .client_request && row.kind == kind { count++ } }
	return count
}

fn case_state_output_history() {
	host := fixture_host()
	session := fixture_session(&host, true)
	mut states := ThreadStates{}
	assert !thread_states_state(&states, ThreadId{ value: 9 }).present
	thread_states_stop_all(mut states)
	thread_states_process_continue(mut states, ThreadId{ value: 9 })
	assert thread_states_status(&states, ThreadId{ value: 9 }) == .running
	assert thread_states_any_stopped(&states)
	thread_states_exit_all(mut states)
	assert !thread_states_any_stopped(&states)
	for i in 0 .. 5003 { push_output(&session, OutputEvent{ output: i.str() }) }
	batch := output(&session, OutputToken{})
	assert batch.values.len == 5000 && batch.values[0].output == '3' && batch.token.value == 5003
	future := output(&session, OutputToken{ value: 9000 })
	assert future.values.len == 0
	assert !has_new_output(&session, OutputToken{ value: 5003 })
	for i in 0 .. 13 {
		handle_stopped_event(&session, DapEvent{ thread_id: OptI64{ present: true, value: i }, preserve_focus_hint: OptBool{ present: true, value: true } })
	}
	history := historic_snapshots(&session)
	assert history.values.len == 10
	assert active_snapshot_index(&session).present == false
	events_before := fixture.events.len
	select_history(&session, OptU64{ value: 999 })
	assert fixture.events.len == events_before
	add_child_session(&session, 3)
	add_child_session(&session, 1)
	add_child_session(&session, 3)
	assert child_session_ids(&session) == [u64(3), u64(1)]
}

fn case_cache_and_callbacks() {
	host := fixture_host()
	session := fixture_session(&host, true)
	fixture_plan(.threads, Reply{
		threads: [DapThread{ id: 2, name: 'old' }, DapThread{ id: 1, name: 'second' },
			DapThread{ id: 2, name: 'new' }]
	}, 1)
	first := threads(&session)
	second := threads(&session)
	assert first.values.len == 0 && second.values.len == 0
	fixture_pump(10)
	result := threads(&session)
	assert result.values.len == 2 && result.values[0].thread.dap.name == 'new' && result.values[1].thread.dap.id == 1
	assert command_count(.threads) == 1
	state := state_snapshot(&session)
	assert state.requests.len == 1 && state.request_types == ['threads']
	assert task_executor(&state.requests[0].task) == .background
	completed := task_outcome(&state.requests[0].task)
	assert completed.ready && !completed.present
	core := session.core.get()
	lock core.storage {
		thread_states_stop_all(mut core.storage.values[0].active_snapshot.thread_states)
	}
	fixture_plan(.stack_trace, Reply{
		frames: [
			DapStackFrame{ id: 0, presentation_label: true },
			DapStackFrame{ id: 8, line: 12, column: 1 },
		]
	}, 0)
	_ = stack_frames(&session, ThreadId{ value: 2 }) or { panic(err) }
	fixture_pump(8)
	frames := stack_frames(&session, ThreadId{ value: 2 }) or { panic(err) }
	assert frames.values.len == 2
	after := state_snapshot(&session)
	assert 0 !in after.active_snapshot.stack_frames && 8 in after.active_snapshot.stack_frames
	fixture_plan(.scopes, Reply{
		scopes: [Scope{ name: 'Locals', variables_reference: 7 },
			Scope{ name: 'Expensive', variables_reference: 9, expensive: true }]
	}, 0)
	fixture_plan(.variables, Reply{ variables: [Variable{ name: 's', value: 'α\\nβ\\q\\', type_name: ['str'] }] }, 0)
	_ = scopes(&session, 8)
	fixture_pump(12)
	vars := variables(&session, 7)
	assert vars.values.len == 1 && vars.values[0].value == 'α\nβ\\q'
	assert command_count(.variables) == 1
}

fn test_debugger_session_behaviors() {
	case_state_output_history()
	fixture_case_end()
	case_cache_and_callbacks()
	fixture_case_end()
	case_cancellation_and_capture_cleanup()
	fixture_case_end()
	case_completed_captures()
	fixture_case_end()
	case_outer_maps_and_expired_targets()
	fixture_case_end()
	case_boot_configuration_success()
	fixture_case_end()
	case_boot_try_join_failure()
	fixture_case_end()
	case_breakpoint_join_all()
	fixture_case_end()
	case_memory_failure_and_recursion()
	fixture_case_end()
	case_evaluate_and_controls()
	fixture_case_end()
	case_terminal_response_quirk()
	fixture_case_end()
	case_companion_installation()
	fixture_case_end()
	case_companion_retry_and_http()
	fixture_case_end()
	case_serde_and_derives()
	fixture_case_end()
	println('debuggersession: ${fixture.cases} behavior cases; native acquisitions ${fixture.acquired}; native final releases ${fixture.final_releases}')
}

fn fixture_fetch_capture(session &Session, kind CommandKind) u64 {
	owner := fixture_native(.memory_builder)
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		fetch_state(mut core.storage.values[0], new_command(kind, Arguments{ reference: 19 }, true), .identity, &core.host, &target, Natives{ values: [owner.clone()] })
	}
	return owner.id
}

fn case_cancellation_and_capture_cleanup() {
	host := fixture_host()
	session := fixture_session(&host, true)
	early := fixture_fetch_capture(&session, .modules)
	assert early in fixture.released
	core := session.core.get()
	lock core.storage {
		thread_states_stop_all(mut core.storage.values[0].active_snapshot.thread_states)
	}
	fixture.plans << TestPlan{ op: .client_request, kind: .read_memory, never: true }
	first := fixture_fetch_capture(&session, .read_memory)
	hit := fixture_fetch_capture(&session, .read_memory)
	assert hit in fixture.released && first !in fixture.released
	fixture_pump(2)
	assert command_count(.read_memory) == 1 && fixture.pending.len == 1
	invalidate_command_type(&session, 'read_memory')
	assert first in fixture.released && fixture.pending.len == 0
	fixture_pump(3)
	assert command_count(.read_memory) == 1
}

fn fixture_task_with_captures(host &Host) Task {
	parent := fixture_session(host, true)
	owner := fixture_native(.process)
	retained := retain_handle(&owner, host)
	return new_task(TaskState{ kind: .ready, outcome: Outcome{ ready: true }, parents: [parent.clone()], handles: [retained.clone()], captures: [retained.clone()], running: [RunningMode{ client: [retained.clone()] }], args: Arguments{ opaque: [retained.clone()] }, result: Reply{ handles: [retained.clone()] }, forward_process: [retained.clone()], companion_process: [retained.clone()], background: [ready_task(host, Outcome{ ready: true, reply: Reply{ handles: [retained.clone()] } })] }, host)
}

fn case_completed_captures() {
	host := fixture_host()
	task := fixture_task_with_captures(&host)
	copy := task.clone()
	result := fixture_complete(&task)
	assert result.ready
	for id, kind in fixture.created {
		if fixture.contexts[id] == host.context_id && kind != .service {
			assert id in fixture.released
		}
	}
	core := copy.core.get()
	rlock core.storage {
		state := &core.storage.values[0]
		assert state.done && state.handles.len == 0 && state.captures.len == 0 && state.running.len == 0 && state.parents.len == 0
		assert state.args.opaque.len == 0 && state.result.handles.len == 0 && state.background.len == 0
	}
	assert host.context_id !in fixture.released
}

fn fixture_expired_completion(host &Host) Task {
	session := fixture_session(host, true)
	fixture_plan(.completions, Reply{ completions: ['target'] }, 0)
	return completions(&session, CompletionsQuery{ query: 'x', column: 1 })
}

fn fixture_expired_watcher(host &Host) Task {
	session := fixture_session(host, true)
	fixture_plan(.evaluate, Reply{ state: .failed, error: 'original evaluation error' }, 0)
	return add_watcher(&session, 'x', 3)
}

fn fixture_expired_stream_task(host &Host, kind TaskKind) Task {
	session := fixture_session(host, false)
	stream := fixture_native(.stream)
	fixture_push_stream(stream.id, Reply{
		texts:    ['late output']
		messages: [DapMessage{ kind: .event, event: DapEvent{ kind: .stopped } }]
	})
	return new_task(TaskState{
		kind:     kind
		sessions: [downgrade_session(&session)]
		handles:  [retain_handle(&stream, host)]
	}, host)
}

fn case_outer_maps_and_expired_targets() {
	host := fixture_host()
	completion := fixture_expired_completion(&host)
	result := fixture_complete(&completion)
	assert !result.ok && result.error == 'failed to fetch completions'
	watcher := fixture_expired_watcher(&host)
	failed := fixture_complete(&watcher)
	assert !failed.ok && failed.error == 'original evaluation error'
	console := fixture_expired_stream_task(&host, .console)
	console_result := fixture_complete(&console)
	assert !console_result.ok && console_result.error == 'session was released'
	messages := fixture_expired_stream_task(&host, .messages)
	message_result := fixture_complete(&messages)
	assert message_result.ok
	session := fixture_session(&host, true)
	fixture_plan(.evaluate, Reply{ result: 'answer' }, 0)
	value_task := evaluate_variable_value(&session, OptU64{}, 'value')
	value := fixture_complete(&value_task)
	assert value.present && value.reply.result == 'answer'
	mut absent := false
	for row in fixture.trace {
		if row.op == .client_request && row.text == 'value' { absent = !row.frame_id.present }
	}
	assert absent
	fixture_plan(.evaluate, Reply{ result: '18446744073709551615' }, 0)
	size_task := data_access_size(&session, OptU64{}, 'ptr')
	size := fixture_complete(&size_task)
	assert size.present && size.reply.numbers == [u64(0xffffffffffffffff)]
	mut expression := false
	for row in fixture.trace {
		if row.op == .client_request && row.text == '?\${sizeof(ptr)}' { expression = true }
	}
	assert expression
}

fn case_boot_configuration_success() {
	host := fixture_host()
	session := fixture_session(&host, false)
	worktree := fixture_native(.worktree)
	store := fixture_native(.dap_store)
	fixture.initial_caps = Capabilities{
		supports_configuration_done_request: OptBool{ present: true, value: true }
		supports_exception_filter_options:   OptBool{ present: true, value: true }
		exception_filters_present:           true
		exception_breakpoint_filters:        [
			ExceptionFilter{ filter: 'all', default_enabled: OptBool{ present: true, value: true } },
			ExceptionFilter{ filter: 'uncaught' },
		]
	}
	fixture.defaults['all'] = false
	fixture.defaults['uncaught'] = true
	fixture_plan(.launch, Reply{}, 4)
	task := boot(&session, DebugBinary{ configuration: '{"launch":true}' }, worktree.clone(), downgrade_native(&store))
	result := fixture_complete(&task)
	assert result.ok && is_started(&session)
	assert command_count(.initialize) == 1 && command_count(.launch) == 1 && command_count(.configuration_done) == 1
	mut commands := []CommandKind{}
	for row in fixture.trace {
		if row.op == .client_request {
			commands << row.kind
			if row.kind == .set_exception_breakpoints {
				assert row.filter_names == ['uncaught']
			}
		}
	}
	assert commands == [.initialize, .launch, .set_exception_breakpoints, .configuration_done]
	assert fixture.events[0] == .state_running && EventKind.capabilities_loaded in fixture.events
	exceptions := exception_breakpoints(&session)
	assert exceptions.values.len == 2 && !exceptions.values[0].enabled && exceptions.values[1].enabled
}

fn case_boot_try_join_failure() {
	host := fixture_host()
	session := fixture_session(&host, false)
	worktree := fixture_native(.worktree)
	store := fixture_native(.dap_store)
	fixture.initialized = false
	fixture.initial_caps = Capabilities{ supports_configuration_done_request: OptBool{ present: true, value: true } }
	fixture_plan(.launch, Reply{ state: .failed, error: 'launch failed' }, 0)
	task := boot(&session, DebugBinary{ configuration: 'configuration' }, worktree.clone(), downgrade_native(&store))
	result := fixture_complete(&task)
	assert !result.ok && result.error == 'launch failed' && is_started(&session)
	fixture_pump(5)
	assert command_count(.configuration_done) == 0
	batch := output(&session, OutputToken{})
	assert batch.values.len == 1 && batch.values[0].output == 'Tried to launch debugger with: configuration'
	// Only the live message loop remains; try_join canceled configuration's receiver.
	assert fixture.pending.len == 1
}

fn case_breakpoint_join_all() {
	host := fixture_host()
	session := fixture_session(&host, true)
	fixture.paths = [
		BreakpointPath{ path: '/project/a', breakpoints: [SourceBreakpoint{ path: '/project/a', enabled: true }], raw: [RawBreakpoint{ identity: 'a', enabled: true }] },
		BreakpointPath{ path: '/project/b', breakpoints: [SourceBreakpoint{ path: '/project/b', enabled: false }], raw: [RawBreakpoint{ identity: 'b', enabled: false }] },
	]
	fixture_plan(.set_breakpoints, Reply{ state: .failed, error: 'first' }, 3)
	fixture_plan(.set_breakpoints, Reply{ state: .failed, error: 'second' }, 0)
	state := state_snapshot(&session)
	task := running_send_source_breakpoints(&state.running[0], false, &state.breakpoint_store[0], state.id, &host)
	fixture_pump(2)
	assert !task_outcome(&task).ready
	result := fixture_complete(&task)
	assert result.ok && result.reply.errors.len == 2 && result.reply.errors[0].path == '/project/b'
	for row in fixture.trace {
		if row.op == .client_request && row.kind == .set_breakpoints {
			assert row.modified.present && !row.modified.value
		}
	}
	fixture_plan(.set_breakpoints, Reply{ breakpoints: [DapBreakpoint{ id: OptI64{ present: true, value: 12 }, verified: true }] }, 0)
	path_task := running_send_breakpoints_from_path(&state.running[0], '/project/a', .file_saved, &state.breakpoint_store[0], state.id, &host)
	assert task_executor(&path_task) == .foreground
	verified := fixture_complete(&path_task)
	assert verified.ok && trace_count(.mark_verified) == 1
	first_context := fixture_data_breakpoint(&session, 'watched')
	assert first_context !in fixture.released
	unused_context := fixture_data_breakpoint(&session, 'watched')
	assert first_context in fixture.released && unused_context in fixture.released
	fixture_pump(8)
	assert command_count(.set_data_breakpoints) == 2
	orders_before_unset := trace_count(.error_map_order)
	fixture_plan(.set_breakpoints, Reply{ state: .failed, error: 'unset failed' }, 2)
	fixture_plan(.set_breakpoints, Reply{}, 0)
	unset := running_unset_breakpoints_from_paths(&state.running[0], ['/project/a', '/project/b'], &host)
	unset_result := fixture_complete(&unset)
	assert unset_result.ok && fixture.logs.contains('Set breakpoints request failed: unset failed')
	assert trace_count(.error_map_order) == orders_before_unset
}

fn case_memory_failure_and_recursion() {
	host := fixture_host()
	session := fixture_session(&host, true)
	core := session.core.get()
	lock core.storage {
		thread_states_stop_all(mut core.storage.values[0].active_snapshot.thread_states)
	}
	fixture.memory_next = [MemoryRequest{ address: 4096, size: 16 },
		MemoryRequest{ address: 4112, size: 4 }]
	fixture_plan(.read_memory, Reply{ state: .failed, error: 'unreadable' }, 0)
	read_single_page_memory(&session, 4096)
	fixture_pump(8)
	assert fixture.memory_next.len == 1 && trace_count(.memory_unknown) == 1 && trace_count(.memory_insert) == 0
	invalidate_command_type(&session, 'read_memory')
	fixture.memory_next = [MemoryRequest{ address: 8192, size: 16 },
		MemoryRequest{ address: 8208, size: 4 }]
	fixture_plan(.read_memory, Reply{ bytes: [u8(1), 2], unreadable_bytes: OptU64{ present: true, value: 14 } }, 0)
	fixture_plan(.read_memory, Reply{ bytes: [u8(3), 4, 5, 6] }, 0)
	read_single_page_memory(&session, 8192)
	fixture_pump(16)
	assert fixture.memory_next.len == 0 && trace_count(.memory_known) == 2 && trace_count(.memory_insert) == 1
}

fn fixture_cancel_evaluate(session &Session) {
	task := evaluate(session, OptU64{}, 'cancelled', []EvalContext{}, []Source{})
	consume_task(task)
}

fn case_evaluate_and_controls() {
	host := fixture_host()
	booting := fixture_session(&host, false)
	write_memory(&booting, 10, [u8(1), 2])
	fixture_pump(4)
	assert trace_count(.memory_clear) == 1
	fixture_cancel_evaluate(&booting)
	fixture_pump(4)
	assert trace_count(.memory_clear) == 1
	task := evaluate(&booting, OptU64{}, 'x', []EvalContext{}, []Source{})
	result := fixture_complete(&task)
	assert result.ok && trace_count(.memory_clear) == 2
	session := fixture_session(&host, true)
	fixture_plan(.next, Reply{ state: .failed, error: 'cannot step' }, 0)
	step_over(&session, ThreadId{ value: 8 }, .instruction)
	assert thread_status(&session, ThreadId{ value: 8 }) == .stepping
	fixture_pump(8)
	assert thread_status(&session, ThreadId{ value: 8 }) == .stopped
	continue_program(&session, ThreadId{ value: 8 })
	fixture_pump(8)
	assert thread_status(&session, ThreadId{ value: 99 }) == .running
	restart(&session, []string{})
	assert EventKind.restart !in fixture.events
	fixture_pump(5)
	assert EventKind.restart in fixture.events
	core := session.core.get()
	lock core.storage {
		core.storage.values[0].capabilities.support_terminate_debuggee = OptBool{ present: true, value: true }
	}
	quit := on_app_quit(&session)
	_ = fixture_complete(&quit)
	assert command_count(.terminate) == 1
	shutdown_task := shutdown(&session)
	_ = fixture_complete(&shutdown_task)
	assert command_count(.disconnect) == 1 && trace_count(.client_kill) == 1 && is_terminated(&session)
}

fn case_terminal_response_quirk() {
	host := fixture_host()
	session := fixture_session(&host, true)
	bad := handle_run_in_terminal_request(&session, ServerRequest{ seq: 9, arguments: ['bad'] })
	result := fixture_complete(&bad)
	assert !result.ok && result.error == 'Failed to parse RunInTerminalRequestArguments'
	mut found := false
	for row in fixture.trace {
		if row.op == .send_message {
			assert row.command == 'startDebugging' && row.numbers == [u64(10), u64(9)] && row.flags == [false]
			found = true
		}
	}
	assert found
	start := handle_start_debugging_request(&session, ServerRequest{ seq: 20, arguments: ['valid'] })
	assert EventKind.spawn_child_session in fixture.events
	_ = fixture_complete(&start)
}

fn case_companion_installation() {
	host := fixture_host()
	node := fixture_native(.node_runtime)
	fixture.versions = [VersionPath{ path: '/old', version: '1.0.0', valid: true },
		VersionPath{ path: '/first', version: '2.0.0', valid: true },
		VersionPath{ path: '/last', version: '2.0.0', valid: true },
		VersionPath{ path: '/bad', version: 'invalid', valid: true },
		VersionPath{ path: '/not_utf8', version: '9.0.0', valid: false }]
	fixture.latest = '1.0.0'
	fixture.plans << TestPlan{ op: .install_latest, never: true }
	task := get_or_install_companion(node.clone(), &host)
	result := fixture_complete(&task)
	assert result.ok && result.reply.result == '/last/node_modules/@zed-industries/js-debug-companion-cli/out/cli.js'
	fixture_pump(2)
	assert trace_count(.install_latest) == 1 && fixture.last_temp !in fixture.released
	fixture.detached.clear()
	fixture_pump(1)
	assert fixture.last_temp in fixture.released
	fixture.latest = '2.0.0'
	spawned := spawn_companion(node.clone(), &host)
	spawn_result := fixture_complete(&spawned)
	assert spawn_result.ok && spawn_result.reply.numbers == [u64(5678)] && fixture.last_listener in fixture.released
}

fn fixture_remote_session(host &Host) Session {
	session := fixture_session(host, true)
	remote := fixture_native(.remote_client)
	http := fixture_native(.http_client)
	node := fixture_native(.node_runtime)
	core := session.core.get()
	lock core.storage {
		core.storage.values[0].remote_client = [retain_handle(&remote, host)]
		core.storage.values[0].http_client = [retain_handle(&http, host)]
		core.storage.values[0].node_runtime = [retain_handle(&node, host)]
		core.storage.values[0].companion_port = OptU64{ present: true, value: 7777 }
	}
	return session.clone()
}

fn case_companion_retry_and_http() {
	host := fixture_host()
	session := fixture_remote_session(&host)
	fixture.tcp_failures = 10
	launch_browser_for_remote_server(&session, LaunchBrowserParams{ server_port: 8000 })
	fixture_pump(24)
	assert trace_count(.tcp_connect) == 10 && trace_count(.timer) == 10 && trace_count(.http_post) == 0
	batch := output(&session, OutputToken{})
	assert batch.values.len == 1 && batch.values[0].output == 'Browser companion failed to start'
	assert fixture.logs.contains('Browser companion failed to start')
	fixture.shares_network = false
	launch_browser_for_remote_server(&session, LaunchBrowserParams{
		server_port: 8000
		params:      {
			'url': '"http://localhost:3000"'
		}
	})
	fixture_pump(20)
	assert trace_count(.spawn_forward_process) == 1 && trace_count(.http_post) == 1
	mut request_ok := false
	for row in fixture.trace {
		if row.op == .http_post {
			assert row.texts[0] == 'http://127.0.0.1:7777/launch-and-attach'
			assert row.texts[1].contains('"proxyUri":"127.0.0.1:4000"')
			request_ok = true
		}
	}
	assert request_ok
	fixture.plans << TestPlan{ op: .http_post, reply: Reply{ numbers: [u64(500)] } }
	kill_browser(&session, KillBrowserParams{ launch_id: 5 })
	fixture_pump(6)
	assert !fixture.logs.contains('launch request failed')
}

fn case_serde_and_derives() {
	host := fixture_host()
	fixture.plans << TestPlan{
		op:    .json_decode
		reply: Reply{
			json_values: [JsonValue{
				kind:   .object
				fields: [
					JsonField{ name: 'serverPort', value: json_unsigned_value(65535) },
					JsonField{
						name:  'params'
						value: JsonValue{
							kind:   .object
							fields: [
								JsonField{ name: 'a', value: JsonValue{ kind: .string_value, encoded: '"A"', text: 'A' } },
								JsonField{ name: 'b', value: json_unsigned_value(2) },
							]
						}
					},
					JsonField{ name: 'extra', value: json_unsigned_value(7) },
				]
			}]
		}
	}
	parsed := parse_launch_browser('typed fixture value', &host) or { panic(err) }
	assert parsed.server_port == 65535 && parsed.other['extra'] == '7'
	encoded := serialize_launch_browser(&parsed, &host) or { panic(err) }
	assert encoded == '{"serverPort":65535,"params":{"b":2,"a":"A"},"extra":7}'
	fixture.plans << TestPlan{ op: .json_decode, reply: Reply{ json_values: [JsonValue{ kind: .array, elements: [json_unsigned_value(u64(0xffffffffffffffff))] }] } }
	kill := parse_kill_browser('typed fixture value', &host) or { panic(err) }
	assert kill.launch_id == u64(0xffffffffffffffff)
	assert serialize_kill_browser(kill, &host) or { panic(err) } == '{"launchId":18446744073709551615}'
	assert thread_id_debug(ThreadId{ value: -2 }, false) == 'ThreadId(-2)'
	assert output_token_compare(OutputToken{ value: 0 }, OutputToken{ value: 1 }) == -1
	assert session_quirks_debug(SessionQuirks{ compact: true }, false) == 'SessionQuirks { compact: true, prefer_thread_name: false }'
	buffer := fixture_native(.buffer)
	anchor := fixture_native(.anchor)
	query := completions_query_from_buffer(buffer.clone(), anchor.clone(), OptU64{}, &host)
	assert query.query == 'all buffer text' && query.column == 11 && query.line.value == 7 && !query.frame_id.present
	hasher := fixture_native(.hasher)
	completions_query_hash(&query, &hasher, &host)
	mut hash_ops := []NativeOp{}
	for row in fixture.trace {
		if row.op in [.hash_string, .hash_u64, .hash_option_u64] { hash_ops << row.op }
	}
	assert hash_ops == [.hash_string, .hash_u64, .hash_option_u64, .hash_option_u64]
}

fn fixture_temp_dir() Reply {
	native := fixture_native(.temporary_directory)
	fixture.last_temp = native.id
	return Reply{ handles: [native.clone()], result: '/temporary' }
}

fn fixture_listener() Reply {
	native := fixture_native(.listener)
	fixture.last_listener = native.id
	return Reply{ handles: [native.clone()] }
}

fn fixture_pending_plan(plan &TestPlan) Reply {
	receiver := fixture_native(.receiver)
	fixture.pending[receiver.id] = TestPending{ reply: plan.reply.clone(), polls: plan.polls, never: plan.never }
	return Reply{ state: .pending, handles: [receiver.clone()] }
}

fn fixture_take_plan(index int) Reply {
	plan := fixture.plans[index].clone()
	fixture.plans.delete(index)
	if plan.polls > 0 || plan.never { return fixture_pending_plan(&plan) }
	return plan.reply.clone()
}

fn fixture_channel() Reply {
	sender := fixture_native(.sender)
	receiver := fixture_native(.stream)
	fixture.partners[sender.id] = receiver.id
	fixture.streams[receiver.id] = []Reply{}
	return Reply{ handles: [sender.clone(), receiver.clone()] }
}

fn fixture_client(request &Request) Reply {
	client := fixture_native(.client)
	if request.args.opaque.len > 0 { fixture_client_sender(&client, &request.args.opaque[0]) }
	return Reply{ handles: [client.clone()] }
}

fn fixture_client_sender(client &Native, sender &Native) {
	retained := retain_native(client, sender)
	assert retained.id == client.id
	if fixture.initialized {
		fixture_push_stream(fixture.partners[sender.id], Reply{ messages: [DapMessage{ kind: .event, event: DapEvent{ kind: .initialized } }] })
	}
}

fn fixture_store_options() Reply {
	owners := upgrade_native(&fixture.breakpoint_target[0])
	return Reply{ handles: owners.values.clone(), filter_defaults: fixture.defaults.clone() }
}

fn fixture_path_parts(path string) Reply {
	return Reply{ result: path.clone(), texts: [path.all_after_last('/')] }
}

fn fixture_error_order(request &Reply) Reply {
	mut errors := request.errors.clone()
	errors.reverse_in_place()
	return Reply{ errors: errors.clone() }
}

fn fixture_string_order(request &Request) Reply {
	mut keys := request.texts.clone()
	keys.sort()
	keys.reverse_in_place()
	return Reply{ texts: keys.clone() }
}

fn fixture_set_order(request &Request) Reply {
	mut ids := request.numbers.clone()
	ids.sort()
	ids.reverse_in_place()
	return Reply{ numbers: ids.clone() }
}

fn fixture_ready_stream(id u64) Reply {
	mut values := fixture.streams[id].clone()
	reply := values[0].clone()
	values.delete(0)
	fixture.streams[id] = values.clone()
	return reply.clone()
}

fn fixture_json_string(encoded string) !JsonValue {
	text := json2.decode[string](encoded, strict: true)!
	return JsonValue{ kind: .string_value, encoded: encoded.clone(), text: text.clone() }
}

fn fixture_json_object(value &JsonValue) string {
	mut fields := []string{}
	for field in value.fields {
		fields << json2.encode(field.name) + ':' + fixture_json_encode(&field.value)
	}
	return '{' + fields.join(',') + '}'
}

fn fixture_json_array(value &JsonValue) string {
	mut items := []string{}
	for item in value.elements { items << fixture_json_encode(&item) }
	return '[' + items.join(',') + ']'
}

fn fixture_data_breakpoint(session &Session, data_id string) u64 {
	context := fixture_native(.task_context)
	create_data_breakpoint(session, context.clone(), data_id, DataBreakpoint{ opaque: 'watched' })
	return context.id
}
