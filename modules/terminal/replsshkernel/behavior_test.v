module replsshkernel

import sync.arc

#include "@VMODROOT/modules/terminal/replsshkernel/fixture.h"
fn C.zed_ssh_kernel_reset()
fn C.zed_ssh_kernel_release(u64)
fn C.zed_ssh_kernel_count(int) int
fn release_native(id u64) { C.zed_ssh_kernel_release(id) }

const connection_json = '{"shell_port":9001,"iopub_port":9002,"stdin_port":9003,"control_port":9004,"hb_port":9005,"ip":"192.0.2.1","transport":"tcp","key":"secret","signature_scheme":"hmac-sha256","extra":{"large":18446744073709551615,"values":[true,null,"x"]}}'

struct Host {
mut:
	clients []arc.Arc[NativeLease]
	remotes []arc.Arc[NativeLease]
	proto_clients []arc.Arc[NativeLease]
	remote_project_id ?u64 = u64(42)
	request_client u64
	spawn_requests []SpawnKernelRequest
	connection string = connection_json
	fail_stage string
	listeners int
	forwards []PortForward
	commands []CommandTemplate
	log_tasks []StreamTask
	line_counts map[u64]int
	line_error bool
	connect_success_at int = 1
	connect_attempts int
	iopub_failures int
	iopub_attempts int
	delays []int
	warnings []string
	debugs []string
	infos []string
	errors []string
	written_path string
	written_contents string
	shell_identity []u8
	stdin_identity []u8
	socket_order []string
	running_sockets []NativeLease
	started_session []arc.Arc[NativeLease]
	kill_requests []KillKernelRequest
	kill_client u64
	killed_processes []u64
}

fn make_host() Host {
	return Host{clients: [handle(3, release_native)], remotes: [handle(4, release_native)], proto_clients: [handle(5, release_native)]}
}
fn specification() SshRemoteKernelSpecification { return SshRemoteKernelSpecification{'python', ['python3'.to_owned(), '-m'.to_owned(), 'ipykernel_launcher'.to_owned()] } }
fn (host &Host) project_client(id u64) arc.Arc[NativeLease] { assert id == 1; return host.clients[0].clone() }
fn (host &Host) project_remote_client(id u64) []arc.Arc[NativeLease] { assert id == 1; return host.remotes.clone() }
fn (host &Host) project_remote_id(id u64) ?u64 { assert id == 1; return host.remote_project_id }
fn (mut host Host) new_kernel_task() NativeLease { return NativeLease{10, release_native} }
fn (mut host Host) new_shutdown_task() NativeLease { return NativeLease{70, release_native} }
fn (host &Host) remote_proto_client(id u64) arc.Arc[NativeLease] { assert id == 4; return host.proto_clients[0].clone() }
fn (mut host Host) start_spawn_kernel(client u64, request SpawnKernelRequest) NativeLease {
	host.request_client = client
	host.spawn_requests << request
	return NativeLease{20, release_native}
}
fn (host &Host) await_spawn_kernel(id u64) !SpawnKernelResponse {
	assert id == 20
	if host.fail_stage == 'spawn' { return error('spawn RPC failed') }
	return SpawnKernelResponse{'child'.to_owned(), host.connection.clone()}
}
fn (mut host Host) bind_loopback_ephemeral() !NativeLease {
	if host.fail_stage == 'bind' { return error('bind failed') }
	host.listeners++
	return NativeLease{u64(30 + host.listeners), release_native}
}
fn (host &Host) listener_port(id u64) !u16 {
	if host.fail_stage == 'local_addr' { return error('local address failed') }
	return u16(10000 + id - 30)
}
fn (mut host Host) build_forward_ports_command(remote u64, forwards []PortForward) !CommandTemplate {
	assert remote == 4
	host.forwards = forwards
	if host.fail_stage == 'forwards' { return error('forward command failed') }
	return CommandTemplate{'ssh'.to_owned(), ['-N'.to_owned(), '-v'.to_owned()], {'A': 'B'.to_owned()}}
}
fn (mut host Host) spawn_tunnel(command CommandTemplate) !TunnelProcess {
	defer { drop_owned(command) }
	host.commands << command.clone()
	if host.fail_stage == 'tunnel' { return error('spawn process failed') }
	return TunnelProcess{process: NativeLease{40, release_native}, stderr: [NativeLease{41, release_native}], stdout: [NativeLease{42, release_native}]}
}
fn (mut host Host) spawn_log_task(task StreamTask) { host.log_tasks << task }
fn (mut host Host) read_line(id u64) !ReadLine {
	count := host.line_counts[id] or { 0 }
	host.line_counts[id] = count + 1
	if count == 1 && host.line_error { return error('stream read failed') }
	if count > 0 { return ReadLine{} }
	return ReadLine{line: if id == 41 { 'warning'.to_owned() } else { 'output'.to_owned() }}
}
fn (mut host Host) connect_loopback(port u16) !NativeLease {
	assert port == 10001
	host.connect_attempts++
	if host.connect_success_at == 0 || host.connect_attempts < host.connect_success_at { return error('refused') }
	return NativeLease{43, release_native}
}
fn (mut host Host) delay_milliseconds(milliseconds int) { host.delays << milliseconds }
fn (mut host Host) info(message string) { host.infos << message }
fn (mut host Host) warn(message string) { host.warnings << message }
fn (mut host Host) debug(message string) { host.debugs << message }
fn (mut host Host) log_error(message string) { host.errors << message }
fn (host &Host) temp_dir_join(filename string) string { return '/fixture/${filename}' }
fn (mut host Host) write_connection_file(path &string, content string) ! {
	if host.fail_stage == 'write' { return error('write failed') }
	host.written_path = path.clone()
	host.written_contents = content
}
fn (host &Host) parse_jupyter_connection_info(document &ConnectionDocument) !ConnectionInfo {
	if host.fail_stage == 'parse' { return error('Jupyter connection parse failed') }
	assert document.port('shell_port')! == 10001
	return ConnectionInfo{document.clone()}
}
fn (host &Host) new_session_id() string { return 'session-uuid'.to_owned() }
fn (mut host Host) create_iopub(info &ConnectionInfo, topic string, session &string) !NativeLease {
	assert info.document.port('iopub_port')! == 10002
	assert topic == '' && *session == 'session-uuid'
	host.iopub_attempts++
	if host.iopub_attempts <= host.iopub_failures || host.fail_stage == 'iopub' { return error('not ready') }
	host.socket_order << 'iopub'
	return NativeLease{50, release_native}
}
fn (host &Host) peer_identity_for_session(session &string) ![]u8 {
	assert *session == 'session-uuid'
	if host.fail_stage == 'identity' { return error('identity failed') }
	return [u8(1), 2, 3]
}
fn (mut host Host) create_shell(info &ConnectionInfo, session &string, identity []u8) !NativeLease {
	assert info.document.port('shell_port')! == 10001
	assert *session == 'session-uuid'
	host.shell_identity = identity
	if host.fail_stage == 'shell' { return error('shell failed') }
	host.socket_order << 'shell'
	return NativeLease{51, release_native}
}
fn (mut host Host) create_control(info &ConnectionInfo, session &string) !NativeLease {
	assert info.document.port('control_port')! == 10004
	assert *session == 'session-uuid'
	if host.fail_stage == 'control' { return error('control failed') }
	host.socket_order << 'control'
	return NativeLease{52, release_native}
}
fn (mut host Host) create_stdin(info &ConnectionInfo, session &string, identity []u8) !NativeLease {
	assert info.document.port('stdin_port')! == 10003
	assert *session == 'session-uuid'
	host.stdin_identity = identity
	if host.fail_stage == 'stdin' { return error('stdin failed') }
	host.socket_order << 'stdin'
	return NativeLease{53, release_native}
}
fn (mut host Host) start_kernel_tasks(session arc.Arc[NativeLease], output NativeLease, shell NativeLease, control NativeLease, stdin NativeLease) Senders {
	assert session.get().id == 2
	assert output.id == 50 && shell.id == 51 && control.id == 52 && stdin.id == 53
	host.started_session << session
	host.running_sockets << output
	host.running_sockets << shell
	host.running_sockets << control
	host.running_sockets << stdin
	return Senders{handle(60, release_native), handle(61, release_native)}
}
fn (mut host Host) start_kill_kernel(client u64, request KillKernelRequest) NativeLease {
	host.kill_client = client
	host.kill_requests << request
	return NativeLease{71, release_native}
}
fn (host &Host) await_kill_kernel(id u64) ! {
	assert id == 71
	if host.fail_stage == 'kill_request' { return error('kill RPC failed') }
}
fn (mut host Host) kill_tunnel(id u64) ! {
	host.killed_processes << id
	if host.fail_stage == 'kill_tunnel' { return error('kill tunnel failed') }
}

fn pending(mut host Host) KernelTask {
	return new_kernel(specification(), '/work'.to_owned(), handle(1, release_native), handle(2, release_native), mut host)
}
fn drain_logs(mut host Host) {
	for host.log_tasks.len > 0 {
		task := host.log_tasks.pop_left()
		task.run(mut host)
	}
}

fn test_pending_task_owns_captures_and_cancels_before_start() {
	C.zed_ssh_kernel_reset()
	mut host := make_host()
	project := handle(1, release_native)
	weak_project := project.downgrade()
	session := handle(2, release_native)
	weak_session := session.downgrade()
	task := new_kernel(specification(), '/work'.to_owned(), project, session, mut host)
	assert host.spawn_requests.len == 0 && host.listeners == 0
	drop_owned(task)
	assert weak_project.upgrade() == none && weak_session.upgrade() == none
	assert C.zed_ssh_kernel_count(1) == 1 && C.zed_ssh_kernel_count(2) == 1
	assert C.zed_ssh_kernel_count(10) == 1
}

fn test_success_request_forwarding_document_rewrite_and_shared_senders() {
	C.zed_ssh_kernel_reset()
	mut host := make_host()
	task := pending(mut host)
	mut kernel := task.wait(mut host) or { panic(err) }
	assert host.request_client == 5
	assert host.spawn_requests[0].kernel_name == 'python'
	assert host.spawn_requests[0].command == 'python3'
	assert host.spawn_requests[0].args == ['-m', 'ipykernel_launcher']
	assert host.spawn_requests[0].working_directory == '/work'
	assert host.spawn_requests[0].project_id == 42
	assert host.forwards.len == 5 && host.forwards[0] == PortForward{10001, '127.0.0.1', 9001}
	assert host.forwards[4] == PortForward{10005, '127.0.0.1', 9005}
	for id in 31 .. 36 { assert C.zed_ssh_kernel_count(id) == 1 }
	assert host.commands[0].program == 'ssh' && host.commands[0].args == ['-N', '-v']
	assert host.commands[0].env == {'A': 'B'}
	assert host.written_path == '/fixture/zed_ssh_kernel_child.json'
	written := parse_connection_file(host.written_contents.clone()) or { panic(err) }
	assert written.port('hb_port') or { 0 } == 10005
	assert host.written_contents.contains('18446744073709551615')
	assert host.written_contents.contains('"ip": "127.0.0.1"')
	assert host.socket_order == ['iopub', 'shell', 'control', 'stdin']
	assert host.shell_identity == [u8(1), 2, 3] && host.stdin_identity == host.shell_identity
	assert *kernel.working_directory() == '/work'
	assert kernel.execution_state().wire_name == 'idle'
	assert kernel.kernel_info() == none
	kernel.set_execution_state(ExecutionState{'busy'.to_owned()})
	kernel.set_kernel_info(KernelInfoReply{'{"implementation":"python","extension":true}'.to_owned()})
	assert kernel.execution_state().wire_name == 'busy'
	info := kernel.kernel_info() or { panic('missing info') }
	sender := kernel.request_tx()
	stdin_sender := kernel.stdin_tx()
	drop_owned(kernel)
	assert info.wire_json.contains('extension')
	assert C.zed_ssh_kernel_count(40) == 1 && C.zed_ssh_kernel_count(1) == 1
	assert C.zed_ssh_kernel_count(60) == 0 && C.zed_ssh_kernel_count(61) == 0
	drop_owned(sender)
	drop_owned(stdin_sender)
	assert C.zed_ssh_kernel_count(60) == 1 && C.zed_ssh_kernel_count(61) == 1
	drain_logs(mut host)
	assert host.warnings == ['ssh tunnel stderr: warning']
	assert 'ssh tunnel stdout: output' in host.debugs
	assert C.zed_ssh_kernel_count(41) == 1 && C.zed_ssh_kernel_count(42) == 1
}

fn test_connect_polling_and_iopub_exponential_retry_limits() {
	mut host := make_host()
	host.connect_success_at = 12
	host.iopub_failures = 5
	task := pending(mut host)
	kernel := task.wait(mut host) or { panic(err) }
	assert host.connect_attempts == 12 && host.iopub_attempts == 6
	assert host.delays.len == 17
	assert host.delays[..11] == []int{len: 11, init: 100}
	assert host.delays[11..] == [2000, 200, 400, 800, 1600, 3200]
	assert host.debugs[0].contains('attempt 1/100')
	assert host.debugs[1].contains('attempt 11/100')
	assert host.infos == ['SSH tunnel established for kernel child on attempt 12']
	drop_owned(kernel)
	drain_logs(mut host)
}

fn test_spawn_request_uses_lossy_utf8_and_kernel_keeps_original_path_bytes() {
	mut host := make_host()
	working_directory := [u8(`/`), `w`, `/`, 0xff, `/`, 0xe2, 0x82].bytestr()
	task := new_kernel(specification(), working_directory.clone(), handle(1, release_native), handle(2, release_native), mut host)
	kernel := task.wait(mut host) or { panic(err) }
	assert host.spawn_requests[0].working_directory == '/w/�/�'
	assert *kernel.working_directory() == working_directory
	assert kernel.working_directory().bytes() == [u8(`/`), `w`, `/`, 0xff, `/`, 0xe2, 0x82]
	drop_owned(kernel)
	drain_logs(mut host)
}

fn test_connect_exhaustion_releases_process_and_has_no_final_poll_delay() {
	C.zed_ssh_kernel_reset()
	mut host := make_host()
	host.connect_success_at = 0
	task := pending(mut host)
	mut message := ''
	if _ := task.wait(mut host) { assert false } else { message = err.msg().clone() }
	assert message == 'SSH tunnel failed to establish after 100 attempts'
	assert host.connect_attempts == 100 && host.delays.len == 99 && host.debugs.len == 10
	assert C.zed_ssh_kernel_count(40) == 1 && host.written_path == ''
	drain_logs(mut host)
}

fn check_failure_cleanup(stage string, expected string, process_expected bool, sockets []int) {
	C.zed_ssh_kernel_reset()
	mut host := make_host()
	host.fail_stage = stage
	task := pending(mut host)
	mut message := ''
	if _ := task.wait(mut host) { assert false } else { message = err.msg().clone() }
	assert message.contains(expected)
	assert C.zed_ssh_kernel_count(10) == 1 && C.zed_ssh_kernel_count(20) == 1
	assert C.zed_ssh_kernel_count(1) == 1 && C.zed_ssh_kernel_count(2) == 1
	assert C.zed_ssh_kernel_count(40) == if process_expected { 1 } else { 0 }
	for socket in sockets { assert C.zed_ssh_kernel_count(socket) == 1 }
	drain_logs(mut host)
}

fn test_setup_failures_drop_every_acquired_resource() {
	check_failure_cleanup('spawn', 'spawn RPC failed', false, [])
	check_failure_cleanup('bind', 'bind failed', false, [])
	check_failure_cleanup('local_addr', 'local address failed', false, [])
	check_failure_cleanup('forwards', 'forward command failed', false, [])
	check_failure_cleanup('tunnel', 'failed to spawn ssh tunnel: spawn process failed', false, [])
	check_failure_cleanup('write', 'write failed', true, [])
	check_failure_cleanup('parse', 'Jupyter connection parse failed', true, [])
	check_failure_cleanup('iopub', 'Is `ipykernel` installed', true, [])
	check_failure_cleanup('identity', 'identity failed', true, [50])
	check_failure_cleanup('shell', 'failed to create shell connection: shell failed', true, [50])
	check_failure_cleanup('control', 'failed to create control connection: control failed', true, [50, 51])
	check_failure_cleanup('stdin', 'failed to create stdin connection: stdin failed', true, [50, 51, 52])
}

fn test_default_project_empty_argv_and_no_remote_client_order() {
	mut host := make_host()
	host.remotes.clear()
	host.remote_project_id = none
	task := new_kernel(SshRemoteKernelSpecification{name: 'empty'}, '/work'.to_owned(), handle(1, release_native), handle(2, release_native), mut host)
	if _ := task.wait(mut host) { assert false } else { assert err.msg() == 'no remote client' }
	assert host.request_client == 3
	assert host.spawn_requests[0].command == '' && host.spawn_requests[0].args.len == 0
	assert host.spawn_requests[0].project_id == 0 && host.listeners == 5
	assert host.commands.len == 0
}

fn test_port_validation_preserves_integer_type_and_unsigned_truncation() {
	document := parse_connection_file('{"shell_port":70000,"iopub_port":12.0,"stdin_port":-1,"control_port":"12","hb_port":18446744073709551615}') or { panic(err) }
	assert document.port('shell_port') or { 0 } == u16(4464)
	assert document.port('hb_port') or { 0 } == u16(65535)
	for name in ['iopub_port', 'stdin_port', 'control_port', 'missing'] {
		if _ := document.port(name.clone()) { assert false } else { assert err.msg() == 'missing ${name}' }
	}
	mut host := make_host()
	host.connection = '[]'
	task := pending(mut host)
	if _ := task.wait(mut host) { assert false } else { assert err.msg() == 'missing shell_port' }
	assert host.listeners == 5
}

fn test_json_numeric_overflow_rejected_before_port_allocation() {
	// Finite numbers outside u64 remain valid JSON but cannot supply a port.
	for raw in ['18446744073709551616', '-9223372036854775809', '1e308', '1e-400'] {
		document := parse_connection_file('{"shell_port":${raw}}') or { panic(err) }
		if _ := document.port('shell_port') { assert false } else { assert err.msg() == 'missing shell_port' }
	}
	for raw in ['1e400', '-1e400'] {
		mut host := make_host()
		host.connection = connection_json.replace('"large":18446744073709551615', '"large":${raw}')
		task := pending(mut host)
		if _ := task.wait(mut host) { assert false } else { assert err.msg().len > 0 }
		assert host.spawn_requests.len == 1
		assert host.listeners == 0 && host.forwards.len == 0 && host.commands.len == 0
	}
}

fn test_shutdown_retains_client_and_identifiers_after_kernel_drop_and_kill_logs() {
	C.zed_ssh_kernel_reset()
	mut host := make_host()
	task := pending(mut host)
	mut kernel := task.wait(mut host) or { panic(err) }
	host.fail_stage = 'kill_tunnel'
	kernel.kill(mut host)
	assert host.killed_processes == [u64(40)] && host.errors == ['kill tunnel failed']
	shutdown := kernel.force_shutdown(mut host)
	drop_owned(kernel)
	host.clients.clear()
	assert C.zed_ssh_kernel_count(3) == 0
	host.fail_stage = 'kill_request'
	if _ := shutdown.wait(mut host) { assert false } else { assert err.msg() == 'kill RPC failed' }
	assert host.kill_client == 3 && host.kill_requests[0] == KillKernelRequest{'child', 42}
	assert C.zed_ssh_kernel_count(3) == 1
	assert C.zed_ssh_kernel_count(70) == 1 && C.zed_ssh_kernel_count(71) == 1
	drain_logs(mut host)
}

fn test_detached_stream_errors_stop_without_logging_an_extra_line() {
	mut host := make_host()
	host.line_error = true
	host.spawn_log_task(StreamTask{.stderr, [NativeLease{41, release_native}]})
	host.spawn_log_task(StreamTask{.stdout, []NativeLease{}})
	drain_logs(mut host)
	assert host.warnings == ['ssh tunnel stderr: warning']
	assert host.errors.len == 0 && host.debugs.len == 0
}
