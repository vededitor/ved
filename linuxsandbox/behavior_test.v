module linuxsandbox

import sync.arc

struct TestCounter {
	label string
mut:
	released int
}

struct Observed implements Owned {
	op            NativeOperation
	resource      u64
	path          string
	args          []string
	mode          u32
	data          []u8
	fds           []int
	port          u16
	loopback      bool
	stdin_null    bool
	stdout_null   bool
	stderr_piped  bool
	no_signal     bool
	close_on_exec bool
	max_fds       uint
	shutdown      Shutdown
}

struct TestState {
mut:
	counters               []arc.Arc[linuxsandbox.TestCounter]
	jobs                   []ThreadJob
	thread_names           []string
	thread_stacks          []?uint
	calls                  []Observed
	messages               []string
	backend_releases       int
	path                   []string = ['/bin']
	argv                   []string
	files                  map[string]Metadata
	existing               map[string]bool
	mounted                map[string]Identity
	failing                []NativeOperation
	fail_occurrence        int = 1
	operation_count        map[int]int
	spawn_failure          ?ThreadKind
	command_spawn_failure  bool
	filter_apply_failure   bool
	filter_apply_count     int
	filter_in_child        bool
	inside_child           bool
	probe_success          bool = true
	probe_stderr           []u8
	architecture_supported bool   = true
	architecture_name      string = 'x86_64'
	filter_specs_checked   int
	received_count         int
	control_truncated      bool
	control_error          []string
	extra_control          bool
	accepts                []int
	accept_at              int
	tcp_chunks             [][]u8
	unix_chunks            [][]u8
	tcp_at                 int
	unix_at                int
	join_panics            bool
	child_code             ?int = 0
	child_signal           ?int
	exit_codes             []int
}

fn fixture_release(id u64, _ int) {
	mut counter := unsafe { &TestCounter(voidptr(id)) }
	counter.released++
	assert counter.released == 1, counter.label
}

fn fixture_backend_release(id u64, _ int) {
	mut state := unsafe { &TestState(voidptr(id)) }
	state.backend_releases++
	assert state.backend_releases == 1
}

fn fixture_state(resource &NativeResource) &TestState {
	return unsafe { &TestState(voidptr(resource.id)) }
}

fn fixture_native(mut state TestState, label string, raw_fd int) NativeResource {
	counter := arc.new(TestCounter{ label: label })
	state.counters << counter.clone()
	id := u64(voidptr(counter.get()))
	drop_owned(counter)
	return NativeResource{ id: id, raw_fd: raw_fd, release: fixture_release }
}

fn resource_label['a](resource &'a NativeResource) &'a string {
	assert resource.id != 0
	return unsafe { &(&TestCounter(voidptr(resource.id))).label }
}

fn fixture_call(context &NativeResource, call &NativeCall, object &NativeResource) !NativeReply {
	mut state := unsafe { fixture_state(context) }
	state.calls << Observed{ op: call.op, resource: object.id, path: call.path.clone(), args: clone_strings(&call.args), mode: call.mode, data: call.data.clone(), fds: call.fd_numbers.clone(), port: call.port, loopback: call.loopback, stdin_null: call.stdin_null, stdout_null: call.stdout_null, stderr_piped: call.stderr_piped, no_signal: call.no_signal, close_on_exec: call.close_on_exec, max_fds: call.max_fds, shutdown: call.shutdown }
	state.operation_count[int(call.op)] = state.operation_count[int(call.op)] + 1
	if call.op in state.failing && state.operation_count[int(call.op)] >= state.fail_occurrence {
		return error('injected ${call.op} failure')
	}
	match call.op {
		.path_env { return NativeReply{ strings: clone_strings(&state.path) } }
		.args_env { return NativeReply{ strings: clone_strings(&state.argv) } }
		.process_id { return NativeReply{ number: 1234 } }
		.temporary_directory { return NativeReply{ strings: ['/tmp'.to_owned()] } }
		.is_file { return NativeReply{ flag: call.path in state.files } }
		.exists { return NativeReply{ flag: state.existing[call.path] } }
		.metadata {
			if metadata := state.files[call.path] { return NativeReply{ metadata: metadata } }
			return error('missing metadata')
		}
		.remove_directory, .create_directory, .chmod, .remove_file { return NativeReply{} }
		.unix_bind {
			return NativeReply{ resources: [fixture_native(mut state, 'validation_listener', 20)] }
		}
		.unix_connect {
			return NativeReply{ resources: [fixture_native(mut state, 'unix_stream', 21)] }
		}
		.tcp_bind {
			assert call.loopback
			return NativeReply{ resources: [fixture_native(mut state, 'tcp_listener', 22)] }
		}
		.socket_accept {
			label := resource_label(object)
			if *label == 'validation_listener' {
				return NativeReply{ resources: [fixture_native(mut state, 'validation_client', 23)] }
			}
			if state.accept_at >= state.accepts.len { return NativeReply{ incoming_end: true } }
			step := state.accepts[state.accept_at]
			state.accept_at++
			if step < 0 { return error('accept failed') }
			if step == 0 { return NativeReply{ incoming_end: true } }
			return NativeReply{ resources: [fixture_native(mut state, 'tcp_stream', 24)] }
		}
		.send_fds {
			assert call.data == [u8(0)] && call.no_signal
			return NativeReply{}
		}
		.recv_fds {
			assert call.close_on_exec && call.max_fds == max_validated_binds && call.data == [u8(0)]
			mut descriptors := []NativeResource{}
			for i in 0 .. state.received_count {
				descriptors << fixture_native(mut state, 'received_${i}', 100 + i)
			}
			mut controls := []ControlMessage{}
			if state.extra_control { controls << ControlMessage{ kind: .other } }
			controls << ControlMessage{ kind: .rights, fds: descriptors }
			return NativeReply{ control_truncated: state.control_truncated, control_error: clone_strings(&state.control_error), controls: controls }
		}
		.fd_stat { return NativeReply{ identity: Identity{ device: 7, inode: u64(object.raw_fd) } } }
		.path_lstat {
			if identity := state.mounted[call.path] { return NativeReply{ identity: identity } }
			return error('mounted path missing')
		}
		.probe_command {
			return NativeReply{ status: ExitStatus{ success: state.probe_success, display: 'exit status: 1' }, data: state.probe_stderr.clone() }
		}
		.architecture {
			return NativeReply{ architecture: Architecture{ name: state.architecture_name.clone(), supported: state.architecture_supported, syscalls: [
				i64(41),
				53,
				425,
				426,
				427,
				101,
				310,
				311,
			]! } }
		}
		.build_filter {
			assert call.filters.len == 1
			spec := &call.filters[0]
			assert spec.default_allow && spec.match_errno == 1 && spec.architecture == state.architecture_name
			assert spec.rules.len == 8
			mut previous := i64(-1)
			for i := 0; i < spec.rules.len; i++ {
				rule := &spec.rules[i]
				assert rule.number > previous
				previous = rule.number
				if rule.number == 41 {
					assert rule.rules.len == 1 && rule.rules[0].conditions == [
						Condition{ argument: 0, bits: 32, not_equal: 2 },
						Condition{ argument: 0, bits: 32, not_equal: 10 },
						Condition{ argument: 0, bits: 32, not_equal: 16 },
					]
				} else if rule.number == 53 {
					assert rule.rules.len == 1 && rule.rules[0].conditions == [Condition{ argument: 0, bits: 32, not_equal: 1 }]
				} else {
					assert rule.rules.len == 0
				}
			}
			state.filter_specs_checked++
			return NativeReply{ resources: [fixture_native(mut state, 'filter', -1)] }
		}
		.compile_filter {
			return NativeReply{ resources: [fixture_native(mut state, 'program', -1)] }
		}
		.exec_command { return NativeReply{} }
		.wait_child {
			return NativeReply{ status: ExitStatus{ code: state.child_code, signal: state.child_signal } }
		}
		.stream_clone {
			label := resource_label(object)
			return NativeReply{ resources: [fixture_native(mut state, if label.starts_with('tcp') {
				'tcp_read'
			} else {
				'unix_read'
			}, object.raw_fd + 10)] }
		}
		.read {
			assert call.buffer_capacity == pump_buffer_size
			label := resource_label(object)
			if label.starts_with('tcp') {
				if state.tcp_at >= state.tcp_chunks.len { return NativeReply{} }
				chunk := state.tcp_chunks[state.tcp_at].clone()
				state.tcp_at++
				return NativeReply{ data: chunk }
			}
			if state.unix_at >= state.unix_chunks.len { return NativeReply{} }
			chunk := state.unix_chunks[state.unix_at].clone()
			state.unix_at++
			return NativeReply{ data: chunk }
		}
		.write_all, .shutdown_tcp, .shutdown_unix { return NativeReply{} }
		.thread_join {
			if state.jobs.len > 0 { run_thread_job(pop_job(mut state.jobs)) }
			return NativeReply{ flag: !state.join_panics }
		}
	}
}

fn pop_job(mut jobs []ThreadJob) ThreadJob { return jobs.pop_left() }

fn fixture_spawn(context &NativeResource, spec &ThreadSpec, job ThreadJob) !NativeResource {
	mut state := unsafe { fixture_state(context) }
	state.thread_names << spec.name.clone()
	state.thread_stacks << spec.stack_size
	if kind := state.spawn_failure {
		if kind == job.kind {
			drop_owned(job)
			return error('thread spawn failed')
		}
	}
	state.jobs << job
	return fixture_native(mut state, 'thread_handle', -1)
}

fn fixture_spawn_command(context &NativeResource, command &CommandLine, hook PreExec) !NativeResource {
	defer { drop_owned(hook) }
	mut state := unsafe { fixture_state(context) }
	assert command.program.len > 0
	if state.command_spawn_failure { return error('command spawn failed') }
	state.inside_child = true
	hook.apply() or {
		state.inside_child = false
		return err
	}
	state.inside_child = false
	return fixture_native(mut state, 'child', -1)
}

fn fixture_apply(context &NativeResource, program &NativeResource) ! {
	mut state := unsafe { fixture_state(context) }
	assert program.id != 0
	state.filter_apply_count++
	state.filter_in_child = state.inside_child
	if state.filter_apply_failure { return error('apply failed') }
}

fn fixture_log(context &NativeResource, level string, message string) {
	drop_owned(level)
	mut state := unsafe { fixture_state(context) }
	state.messages << message
}

fn fixture_exit(context &NativeResource, code int) {
	mut state := unsafe { fixture_state(context) }
	state.exit_codes << code
}

fn new_fixture() arc.Arc[linuxsandbox.TestState] {
	return arc.new(TestState{ files: {
		'/bin/bwrap': Metadata{ mode: 0o755, uid: 0 }
	} })
}

fn fixture_host(fixture &arc.Arc[linuxsandbox.TestState]) Host {
	return new_host(NativeBackend{ resource: NativeResource{ id: u64(voidptr(fixture.get())), release: fixture_backend_release }, call: fixture_call, spawn_thread: fixture_spawn, spawn_command: fixture_spawn_command, apply_filter: fixture_apply, log: fixture_log, exit: fixture_exit })
}

fn op_count(state &TestState, op NativeOperation) int { return state.operation_count[int(op)] }

fn run_queued(mut state TestState) {
	for state.jobs.len > 0 { run_thread_job(pop_job(mut state.jobs)) }
}

fn cancel_queued(mut state TestState) {
	for state.jobs.len > 0 {
		job := pop_job(mut state.jobs)
		drop_owned(job)
	}
}

fn finish_fixture(fixture arc.Arc[linuxsandbox.TestState], host Host) {
	drop_owned(host)
	mut state := unsafe { fixture.get() }
	cancel_queued(mut state)
	assert state.backend_releases == 1, 'backend retained ${state.backend_releases}'
	for i := 0; i < state.counters.len; i++ {
		counter := state.counters[i].get()
		assert counter.released == 1, '${counter.label}: ${counter.released}'
	}
	drop_owned(fixture)
}

fn expect_decode_error(values []string, message string) {
	defer { drop_owned(values) }
	defer { drop_owned(message) }
	if result := decode_launcher_args(&values) {
		drop_owned(result)
		assert false
	} else {
		assert err.msg().contains(message), err.msg()
	}
}

fn test_bind_arguments_preserve_paths_order_and_network_policy() {
	println('CASE bind_arguments_preserve_paths_order_and_network_policy')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.existing = {
		'/project//file': true
		'/project/.git':  true
		'/missing':       false
	}
	writable := ['/project//file'.to_owned(), '/missing'.to_owned()]
	protected := ['/project/.git'.to_owned(), '/missing'.to_owned()]
	cwd := '/project'
	proxy := '/host/proxy'
	destination := '/tmp/proxy'
	validator := '/host/validation'
	validated := '/tmp/validation'
	args := build_bwrap_args_with_sandbox_paths(&host, &writable, &protected, SandboxPermissions{ network: NetworkAccess{ kind: .localhost_port, port: 4000 } }, &cwd, &proxy, &destination, &validator, &validated)
	assert args == ['--ro-bind', '/', '/', '--dev', '/dev', '--proc', '/proc', '--tmpfs', '/tmp',
		'--bind', '/project//file', '/project//file', '--ro-bind', '/project/.git', '/project/.git',
		'--unshare-user', '--unshare-ipc', '--unshare-uts', '--unshare-pid', '--unshare-cgroup-try',
		'--die-with-parent', '--unshare-net', '--bind', '/host/proxy', '/tmp/proxy', '--bind',
		'/host/validation', '/tmp/validation', '--chdir', '/project']
	drop_owned(args)
	all := build_bwrap_args(&host, &writable, &protected, SandboxPermissions{ allow_fs_write: true, network: NetworkAccess{ kind: .all } }, none, &proxy)
	assert all[..3] == ['--bind', '/', '/'] && '--tmpfs' !in all && '--unshare-net' !in all
	assert '/project/.git' in all && '/project//file' !in all && '/host/proxy' !in all
	drop_owned(all)
	blocked := build_bwrap_args(&host, &[]string{}, &[]string{}, SandboxPermissions{}, none, none)
	assert '--unshare-net' in blocked
	drop_owned(blocked)
	drop_owned(writable)
	drop_owned(protected)
	finish_fixture(fixture, host)
}

fn test_binary_discovery_setuid_and_representative_probe() {
	println('CASE binary_discovery_setuid_and_representative_probe')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.path = ['/bad:/good']
	state.files = {
		'/bad/bwrap':  Metadata{ mode: 0o4755, uid: 0 }
		'/good/bwrap': Metadata{ mode: 0o755, uid: 0 }
	}
	location := locate_bwrap(&host)
	assert location.kind == .only_setuid
	drop_owned(location)
	if value := resolve_bwrap(&host) {
		drop_owned(value)
		assert false
	} else {
		assert err.msg() == LauncherStatus.setuid_rejected.describe()
	}
	state.files['/bad/bwrap'] = Metadata{ mode: 0o4755, uid: 1000 }
	prepared := prepare_sandbox(&host, SandboxPermissions{ network: NetworkAccess{ kind: .localhost_port, port: 6000 } }) or { panic(err) }
	assert prepared.bwrap == '/bad/bwrap' && '--unshare-net' in prepared.args && '--chdir' !in prepared.args
	drop_owned(prepared)
	for i := 0; i < state.calls.len; i++ {
		call := &state.calls[i]
		if call.op == .probe_command {
			assert call.stdin_null && call.stdout_null && call.stderr_piped && call.args[call.args.len - 2..] == [
				'--',
				'true',
			]
		}
	}
	state.probe_success = false
	state.probe_stderr = [u8(0xe2), 0x82]
	check_can_create_sandbox(&host, SandboxPermissions{}) or { assert err.msg() == LauncherStatus.sandbox_probe_failed.describe() }
	assert state.messages.last().contains('�')
	state.probe_stderr = '\u00a0\tblocked\u3000'.bytes()
	check_can_create_sandbox(&host, SandboxPermissions{}) or { assert err.msg() == LauncherStatus.sandbox_probe_failed.describe() }
	assert state.messages.last().ends_with('bwrap stderr: blocked')
	state.path = []string{}
	if result := resolve_bwrap(&host) {
		drop_owned(result)
		assert false
	} else {
		assert err.msg() == LauncherStatus.bwrap_not_found.describe()
	}
	finish_fixture(fixture, host)
}

fn test_launcher_protocol_roundtrip_and_argument_errors() {
	println('CASE launcher_protocol_roundtrip_and_argument_errors')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.existing = {
		'/allowed': true
	}
	bridge := '/zed'
	program := '/bin/task'
	proxy := '/host/proxy'
	validation := '/host/validation'
	destination := '/tmp/validation'
	cwd := '/allowed'
	writable := ['/allowed'.to_owned()]
	args := ['--flag'.to_owned(), 'two words'.to_owned()]
	line := wrap_invocation(&host, &bridge, SandboxPermissions{ network: NetworkAccess{ kind: .localhost_port, port: 8080 } }, &writable, &[]string{}, &cwd, &program, &args, &proxy, ValidationSocket{ host_socket_path: &validation, sandbox_socket_path: &destination }) or { panic(err) }
	assert line.program == '/bin/bwrap'
	flag_at := line.args.index(launcher_flag)
	assert flag_at > 0
	mut argv := [bridge.clone()]
	for i := flag_at; i < line.args.len; i++ { argv << line.args[i].clone() }
	parsed := parse_launcher_args(argv)
	assert parsed.invoked && parsed.errors.len == 0 && parsed.invocations.len == 1
	assert parsed.invocations[0].validation_socket == [destination]
	assert parsed.invocations[0].validation_paths == writable
	assert parsed.invocations[0].bridge[0].port == 8080 && parsed.invocations[0].bridge[0].socket_path.starts_with('/tmp/zed-sandbox-1234-')
	assert parsed.invocations[0].program == program && parsed.invocations[0].args == args
	drop_owned(parsed)
	drop_owned(line)
	if result := wrap_invocation(&host, &bridge, SandboxPermissions{ network: NetworkAccess{ kind: .localhost_port } }, &writable, &[]string{}, none, &program, &args, none, none) {
		drop_owned(result)
		assert false
	} else {
		assert err.msg().contains('requires a proxy')
	}
	state.existing['/allowed'] = false
	if result := wrap_invocation(&host, &bridge, SandboxPermissions{}, &writable, &[]string{}, none, &program, &args, none, none) {
		drop_owned(result)
		assert false
	} else {
		assert err.msg().contains('no longer exists')
	}
	assert op_count(state, .create_directory) == 0
	drop_owned(writable)
	drop_owned(args)
	finish_fixture(fixture, host)
}

fn test_launcher_decode_numeric_utf8_and_optional_boundaries() {
	println('CASE launcher_decode_numeric_utf8_and_optional_boundaries')
	for argv in [[]string{}, ['zed'.to_owned()], ['zed'.to_owned(), 'other'.to_owned()]] {
		parsed := parse_launcher_args(argv)
		assert !parsed.invoked
		drop_owned(parsed)
	}
	expect_decode_error([]string{}, 'missing validation socket')
	expect_decode_error(['-', '-'], 'missing bridge port')
	expect_decode_error(['-', '/proxy', '-', '0', '--', 'x'], 'set together')
	expect_decode_error(['-', '-', '80', '0', '--', 'x'], 'set together')
	expect_decode_error(['-', '/proxy', '65536', '0', '--', 'x'], 'invalid bridge port')
	expect_decode_error(['-', '/proxy', '-1', '0', '--', 'x'], 'invalid bridge port')
	expect_decode_error(['-', '/proxy', [u8(255)].bytestr(), '0', '--', 'x'], 'not valid UTF-8')
	expect_decode_error(['-', '-', '-', '201', '--', 'x'], 'exceeds 200')
	expect_decode_error(['-', '-', '-', '18446744073709551616', '--', 'x'], 'invalid validation path count')
	expect_decode_error(['-', '-', '-', ' 0', '--', 'x'], 'invalid validation path count')
	expect_decode_error(['-', '-', '-', [u8(255)].bytestr(), '--', 'x'], 'count is not valid UTF-8')
	expect_decode_error(['-', '-', '-', '1'], 'missing validation path')
	expect_decode_error(['-', '-', '-', '0', 'bad', 'x'], 'separator')
	expect_decode_error(['-', '-', '-', '0', '--'], 'missing program')
	values := ['-', '/proxy', '+65535', '+0', '--', [u8(255)].bytestr(), 'arg']
	decoded := decode_launcher_args(&values) or { panic(err) }
	assert decoded.bridge[0].port == 65535 && decoded.program.bytes() == [u8(255)] && decoded.args == ['arg']
	drop_owned(decoded)
	drop_owned(values)
}

fn test_validation_sender_pins_fds_sends_once_and_cancels() {
	println('CASE validation_sender_pins_fds_sends_once_and_cancels')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	first := fixture_native(mut state, 'grant_a', 80)
	second := fixture_native(mut state, 'grant_b', 81)
	sender := spawn_validation_sender(&host, [first, second]) or { panic(err) }
	assert sender.host_socket_path().starts_with('/tmp/zed-sandbox-validate-1234-')
	assert sender.host_socket_path().ends_with('/validate.sock')
	assert sender.sandbox_socket_path().starts_with('/tmp/zed-sandbox-validate-1234-')
	weak_shutdown := sender.shutdown.owner.downgrade()
	assert sender.shutdown.owner.strong_count() == 2
	assert state.jobs.len == 1 && state.counters[0].get().released == 0 && state.counters[1].get().released == 0
	assert state.thread_names == ['zed-sandbox-validation'] && state.thread_stacks[0] == none
	run_queued(mut state)
	assert op_count(state, .socket_accept) == 1 && op_count(state, .send_fds) == 1
	assert state.counters[0].get().released == 1 && state.counters[1].get().released == 1
	for i := 0; i < state.calls.len; i++ {
		call := &state.calls[i]
		if call.op == .create_directory {
			assert call.mode == 0o700
		}
		if call.op == .chmod {
			assert call.mode == 0o600
		}
		if call.op == .send_fds {
			assert call.fds == [80, 81]
		}
	}
	assert sender.shutdown.owner.strong_count() == 1
	drop_owned(sender)
	assert weak_shutdown.upgrade() == none
	drop_owned(weak_shutdown)
	assert op_count(state, .unix_connect) == 1 && op_count(state, .remove_file) == 2
	third := fixture_native(mut state, 'cancelled_grant', 82)
	cancelled := spawn_validation_sender(&host, [third]) or { panic(err) }
	drop_owned(cancelled)
	assert state.jobs.len == 1 && state.jobs[0].flags[0].load()
	run_queued(mut state)
	assert op_count(state, .send_fds) == 1
	finish_fixture(fixture, host)
}

fn sender_setup_failure(op ?NativeOperation, thread_failure bool, oversized bool) {
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	if operation := op { state.failing = [operation] }
	if thread_failure { state.spawn_failure = ThreadKind.validation }
	mut fds := []NativeResource{}
	for i in 0 .. (if oversized { 201 } else { 1 }) {
		fds << fixture_native(mut state, 'grant_${i}', i)
	}
	if sender := spawn_validation_sender(&host, fds) {
		drop_owned(sender)
		assert false
	} else {
		if oversized {
			assert err.msg().contains('201 > 200') && op_count(state, .create_directory) == 0
		}
	}
	assert state.jobs.len == 0
	finish_fixture(fixture, host)
}

fn test_validation_sender_construction_errors_release_all_owners() {
	println('CASE validation_sender_construction_errors_release_all_owners')
	sender_setup_failure(none, false, true)
	sender_setup_failure(NativeOperation.create_directory, false, false)
	sender_setup_failure(NativeOperation.unix_bind, false, false)
	sender_setup_failure(NativeOperation.chmod, false, false)
	sender_setup_failure(none, true, false)
}

fn assert_validation_failure(host &Host, paths &[]string, message string) {
	defer { drop_owned(message) }
	socket := '/validation'
	mut failed := false
	validate_binds(host, &socket, paths) or {
		failed = true
		assert err.msg().contains(message), err.msg()
	}
	assert failed
}

fn test_received_descriptors_count_identity_truncation_and_failure_cleanup() {
	println('CASE received_descriptors_count_identity_truncation_and_failure_cleanup')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.received_count = 2
	state.extra_control = true
	state.mounted = {
		'/first':  Identity{ device: 7, inode: 100 }
		'/second': Identity{ device: 7, inode: 101 }
	}
	paths := ['/first'.to_owned(), '/second'.to_owned()]
	socket := '/validation'
	validate_binds(&host, &socket, &paths) or { panic(err) }
	assert op_count(state, .fd_stat) == 2 && op_count(state, .path_lstat) == 2
	state.received_count = 1
	assert_validation_failure(&host, &paths, 'expected 2 validation descriptor(s), received 1')
	state.received_count = 2
	state.control_truncated = true
	assert_validation_failure(&host, &paths, 'truncated in transit')
	state.control_truncated = false
	state.control_error = ['ancillary parse error']
	assert_validation_failure(&host, &paths, 'ancillary parse error')
	state.control_error = []string{}
	state.mounted['/second'] = Identity{ device: 7, inode: 999 }
	assert_validation_failure(&host, &paths, 'was redirected')
	state.failing = [.fd_stat]
	assert_validation_failure(&host, &paths, 'fstat of captured descriptor')
	state.failing = [.path_lstat]
	assert_validation_failure(&host, &paths, 'lstat of mounted bind')
	state.failing = [.recv_fds]
	assert_validation_failure(&host, &paths, 'receiving validation descriptors')
	state.failing = [.unix_connect]
	assert_validation_failure(&host, &paths, 'connecting to validation socket')
	drop_owned(paths)
	finish_fixture(fixture, host)
}

fn test_seccomp_local_rules_and_direct_exec_fail_closed() {
	println('CASE seccomp_local_rules_and_direct_exec_fail_closed')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	program := '/task'
	args := ['arg'.to_owned()]
	outcome := exec_command(&host, &program, &args)
	assert outcome.kind == .replaced && state.filter_specs_checked == 1 && state.filter_apply_count == 1 && !state.filter_in_child
	state.filter_apply_failure = true
	failed := exec_command(&host, &program, &args)
	assert failed.kind == .exit && failed.code == 126 && op_count(state, .exec_command) == 1
	state.filter_apply_failure = false
	state.failing = [.compile_filter]
	compile_failed := exec_command(&host, &program, &args)
	assert compile_failed.code == 126 && state.messages.last().contains('compiling sandbox command seccomp filter')
	state.failing = [.build_filter]
	build_failed := exec_command(&host, &program, &args)
	assert build_failed.code == 126 && state.messages.last().contains('building sandbox command seccomp filter')
	state.failing = []NativeOperation{}
	state.architecture_supported = false
	state.architecture_name = 'other'
	unsupported := exec_command(&host, &program, &args)
	assert unsupported.kind == .replaced && state.messages.last().contains('seccomp is unavailable on other')
	state.failing = [.exec_command]
	exec_failed := exec_command(&host, &program, &args)
	assert exec_failed.code == 126 && state.messages.last().contains('failed to exec')
	drop_owned(args)
	finish_fixture(fixture, host)
}

fn test_launcher_entry_errors_validation_and_native_exit_boundary() {
	println('CASE launcher_entry_errors_validation_and_native_exit_boundary')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.argv = ['zed', 'ordinary']
	run_launcher_if_invoked(&host)
	assert state.exit_codes.len == 0 && op_count(state, .architecture) == 0
	state.argv = ['zed', launcher_flag]
	run_launcher_if_invoked(&host)
	assert state.exit_codes == [127]
	state.argv = ['zed', launcher_flag, '-', '-', '-', '0', '--', '/task']
	run_launcher_if_invoked(&host)
	assert state.exit_codes == [127] && op_count(state, .exec_command) == 1
	state.received_count = 1
	state.mounted = {
		'/approved': Identity{ device: 7, inode: 999 }
	}
	outcome := run_launcher(&host, LauncherInvocation{ validation_socket: ['/validation'], validation_paths: ['/approved'], program: '/task' })
	assert outcome.code == 126 && op_count(state, .exec_command) == 1
	assert state.messages.last().contains('sandbox bind validation failed')
	finish_fixture(fixture, host)
}

fn bridge_failure_case(operation ?NativeOperation, thread_failure bool, command_failure bool, apply_failure bool) {
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	if op := operation { state.failing = [op] }
	if thread_failure { state.spawn_failure = ThreadKind.bridge_listener }
	state.command_spawn_failure = command_failure
	state.filter_apply_failure = apply_failure
	program := '/task'
	result := run_bridge(&host, '/proxy'.to_owned(), 9000, &program, &[]string{})
	assert result.kind == .exit && result.code == 126
	finish_fixture(fixture, host)
}

fn test_bridge_child_only_filter_exit_status_and_failures() {
	println('CASE bridge_child_only_filter_exit_status_and_failures')
	for status in [0, 1, 2] {
		fixture := new_fixture()
		host := fixture_host(&fixture)
		mut state := unsafe { fixture.get() }
		state.child_code = if status == 0 { ?int(7) } else { ?int(none) }
		state.child_signal = if status == 1 { ?int(9) } else { ?int(none) }
		program := '/task'
		result := run_bridge(&host, '/proxy'.to_owned(), 9000, &program, &[]string{})
		assert result.kind == .exit && result.code == (if status == 0 {
			7
		} else if status == 1 {
			137
		} else {
			129
		})
		assert state.filter_apply_count == 1 && state.filter_in_child
		assert state.thread_names == ['zed-sandbox-bridge']
		stack := state.thread_stacks[0] or { panic('missing stack size') }
		assert stack == 128 * 1024
		assert state.jobs.len == 1
		finish_fixture(fixture, host)
	}
	bridge_failure_case(NativeOperation.tcp_bind, false, false, false)
	bridge_failure_case(none, true, false, false)
	bridge_failure_case(NativeOperation.build_filter, false, false, false)
	bridge_failure_case(NativeOperation.compile_filter, false, false, false)
	bridge_failure_case(none, false, true, false)
	bridge_failure_case(none, false, false, true)
	bridge_failure_case(NativeOperation.wait_child, false, false, false)
}

fn pump_case(operation ?NativeOperation, occurrence int, thread_failure bool, join_panics bool) {
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.tcp_chunks = ['request'.bytes(), 'body'.bytes()]
	state.unix_chunks = ['response'.bytes()]
	if op := operation {
		state.failing = [op]
		state.fail_occurrence = occurrence
	}
	if thread_failure { state.spawn_failure = ThreadKind.bridge_pump }
	state.join_panics = join_panics
	tcp := fixture_native(mut state, 'tcp_stream', 10)
	unix := fixture_native(mut state, 'unix_stream', 11)
	copy_bidirectional(&host, tcp, unix)
	if operation == none && !thread_failure {
		assert op_count(state, .write_all) == 3 && op_count(state, .shutdown_tcp) == 1 && op_count(state, .shutdown_unix) == 1
		mut writes := []string{}
		for i := 0; i < state.calls.len; i++ {
			if state.calls[i].op == .write_all { writes << state.calls[i].data.bytestr() }
			if state.calls[i].op in [.shutdown_tcp, .shutdown_unix] {
				assert state.calls[i].shutdown == .write
			}
		}
		assert writes == ['response', 'request', 'body']
		drop_owned(writes)
		if join_panics {
			assert state.messages.last().contains('pump thread panicked')
		}
	}
	if operation_value := operation {
		if operation_value in [.read, .write_all] {
			assert op_count(state, .shutdown_tcp) == 1 && op_count(state, .shutdown_unix) == 1
		}
	}
	finish_fixture(fixture, host)
}

fn test_bidirectional_pumps_half_close_and_release_on_all_exits() {
	println('CASE bidirectional_pumps_half_close_and_release_on_all_exits')
	pump_case(none, 1, false, false)
	pump_case(none, 1, false, true)
	pump_case(NativeOperation.stream_clone, 1, false, false)
	pump_case(NativeOperation.stream_clone, 2, false, false)
	pump_case(none, 1, true, false)
	pump_case(NativeOperation.read, 1, false, false)
	pump_case(NativeOperation.write_all, 1, false, false)
	pump_case(NativeOperation.shutdown_tcp, 1, false, false)
}

fn test_bridge_listener_connections_accept_errors_and_cancelled_captures() {
	println('CASE bridge_listener_connections_accept_errors_and_cancelled_captures')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	state.accepts = [-1, 1, 0]
	listener := fixture_native(mut state, 'tcp_listener', 22)
	run_bridge_listener(&host, listener, '/proxy'.to_owned())
	assert state.messages.len == 1 && state.messages[0].contains('bridge accept failed')
	assert state.jobs.len == 1 && state.thread_names == ['zed-sandbox-bridge-conn']
	run_queued(mut state)
	assert op_count(state, .unix_connect) == 1 && op_count(state, .shutdown_tcp) == 1 && op_count(state, .shutdown_unix) == 1
	state.failing = [.unix_connect]
	stream := fixture_native(mut state, 'tcp_failed_connect', 25)
	forward_bridge_connection(&host, stream, '/bad-proxy'.to_owned())
	assert state.messages.last().contains('/bad-proxy')
	state.failing = []NativeOperation{}
	state.spawn_failure = ThreadKind.bridge_connection
	state.accepts = [1, 0]
	state.accept_at = 0
	second := fixture_native(mut state, 'tcp_listener', 26)
	run_bridge_listener(&host, second, '/proxy'.to_owned())
	assert state.messages.last().contains('connection thread') && state.jobs.len == 0
	tcp := TcpStream{ resource: fixture_native(mut state, 'tcp_shutdown', 27) }
	unix := UnixStream{ resource: fixture_native(mut state, 'unix_shutdown', 28) }
	tcp.shutdown(&host, .both) or { panic(err) }
	unix.shutdown(&host, .read) or { panic(err) }
	drop_owned(tcp)
	drop_owned(unix)
	finish_fixture(fixture, host)
}

fn test_exact_writable_limit_invalid_path_utf8_and_unique_destinations() {
	println('CASE exact_writable_limit_invalid_path_utf8_and_unique_destinations')
	fixture := new_fixture()
	host := fixture_host(&fixture)
	mut state := unsafe { fixture.get() }
	bridge := '/zed'
	program := '/task'
	too_many := []string{len: 201, init: '/allowed'.to_owned()}
	if result := wrap_invocation(&host, &bridge, SandboxPermissions{ allow_fs_write: true }, &too_many, &[]string{}, none, &program, &[]string{}, none, none) {
		drop_owned(result)
		assert false
	} else {
		assert err.msg().contains('201 > 200')
	}
	drop_owned(too_many)
	directory := [u8(`/`), 255].bytestr()
	candidate := directory + '/bwrap'
	state.path = [directory.clone()]
	state.files = {
		candidate.clone(): Metadata{ mode: 0o755 }
	}
	if result := wrap_invocation(&host, &bridge, SandboxPermissions{}, &[]string{}, &[]string{}, none, &program, &[]string{}, none, none) {
		drop_owned(result)
		assert false
	} else {
		assert err.msg().contains('bwrap path contains invalid UTF-8')
	}
	drop_owned(candidate)
	drop_owned(directory)
	first := unique_proxy_socket_sandbox_path(&host)
	second := unique_proxy_socket_sandbox_path(&host)
	assert first != second && first.starts_with('/tmp/zed-sandbox-1234-')
	drop_owned(first)
	drop_owned(second)
	truncated := [u8(0xe2), 0x82].bytestr()
	overlong := [u8(0xf0), 0x80, 0x80, 0x80].bytestr()
	assert lossy(&truncated) == '�' && lossy(&overlong) == '����'
	drop_owned(truncated)
	drop_owned(overlong)
	finish_fixture(fixture, host)
}
