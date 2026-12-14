// SPDX-License-Identifier: GPL-3.0-or-later
module replsshkernel

import sync.arc
import modules.foundation.utilpaths

pub fn new_kernel[H](spec SshRemoteKernelSpecification, working_directory string, project arc.Arc[NativeLease], session arc.Arc[NativeLease], mut host H) KernelTask {
	client := host.project_client(project.get().id)
	remote := host.project_remote_client(project.get().id)
	project_id := host.project_remote_id(project.get().id) or { remote_server_project_id }
	return KernelTask{spec, working_directory, project, session, client, remote, project_id, host.new_kernel_task()}
}

fn spawn_response[H](task &KernelTask, mut host H) !SpawnKernelResponse {
	command := if task.spec.argv.len > 0 { task.spec.argv[0].clone() } else { ''.to_owned() }
	mut args := []string{}
	for index in 1 .. task.spec.argv.len { args << task.spec.argv[index].clone() }
	request := SpawnKernelRequest{task.spec.name.clone(), utilpaths.lossy(&task.working_directory), task.project_id, command, args}
	client := if task.remote_client.len > 0 { host.remote_proto_client(task.remote_client[0].get().id) } else { task.client.clone() }
	defer { drop_owned(client) }
	pending := host.start_spawn_kernel(client.get().id, request)
	defer { drop_owned(pending) }
	return host.await_spawn_kernel(pending.id)
}

fn allocate_port[H](mut host H) !u16 {
	listener := host.bind_loopback_ephemeral()!
	defer { drop_owned(listener) }
	return host.listener_port(listener.id)
}

fn (mut process TunnelProcess) take_stdout() []NativeLease {
	if process.stdout.len == 0 { return []NativeLease{} }
	return [process.stdout.pop()]
}

fn (mut process TunnelProcess) take_stderr() []NativeLease {
	if process.stderr.len == 0 { return []NativeLease{} }
	return [process.stderr.pop()]
}

pub fn (task StreamTask) run[H](mut host H) { run_stream(task, mut host) }

fn run_stream[H](task StreamTask, mut host H) {
	defer { drop_owned(task) }
	if task.stream.len == 0 { return }
	for {
		next := host.read_line(task.stream[0].id) or { break }
		line := next.line or { break }
		if task.kind == .stderr { host.warn('ssh tunnel stderr: ${line}') }
		else { host.debug('ssh tunnel stdout: ${line}') }
	}
}

fn wait_for_tunnel[H](shell_port u16, kernel_id &string, mut host H) ! {
	max_attempts := 100
	for attempt in 0 .. max_attempts {
		if connection := host.connect_loopback(shell_port) {
			drop_owned(connection)
			host.info('SSH tunnel established for kernel ${*kernel_id} on attempt ${attempt + 1}')
			host.delay_milliseconds(2000)
			return
		} else {
			if attempt % 10 == 0 {
				host.debug('Waiting for SSH tunnel (attempt ${attempt + 1}/${max_attempts}): ${err.msg()}')
			}
			if attempt < max_attempts - 1 { host.delay_milliseconds(100) }
		}
	}
	return error('SSH tunnel failed to establish after ${max_attempts} attempts')
}

fn connect_iopub[H](info &ConnectionInfo, session_id &string, mut host H) !NativeLease {
	max_retries := 5
	mut retry := 0
	for {
		socket := host.create_iopub(info, '', session_id) or {
			if retry >= max_retries {
				return error('Failed to create iopub connection: ${err.msg()}. Is `ipykernel` installed in the remote environment? Try running `pip install ipykernel` on the remote host.')
			}
			host.debug('Retrying iopub connection (attempt ${retry + 1}/${max_retries})')
			host.delay_milliseconds(200 << retry)
			retry++
			continue
		}
		return socket
	}
}

pub fn (task KernelTask) wait[H](mut host H) !SshRunningKernel { return start_kernel(task, mut host) }

fn start_kernel[H](task KernelTask, mut host H) !SshRunningKernel {
	defer { drop_owned(task) }
	response := spawn_response(&task, mut host)!
	document := parse_connection_file(response.connection_file.clone())!
	mut ports := [5]u16{}
	for index in 0 .. 5 { ports[index] = allocate_port(mut host)! }
	remote_ports := [document.port('shell_port')!, document.port('iopub_port')!, document.port('stdin_port')!, document.port('control_port')!, document.port('hb_port')!]!
	mut forwards := []PortForward{}
	for index in 0 .. 5 { forwards << PortForward{ports[index], '127.0.0.1', remote_ports[index]} }
	if task.remote_client.len == 0 { return error('no remote client') }
	command := host.build_forward_ports_command(task.remote_client[0].get().id, forwards)!
	// The explicit owning slot keeps the child live through every fallible step;
	// only a completed kernel takes it out of the slot.
	mut processes := []TunnelProcess{}
	defer { drop_owned(processes) }
	processes << host.spawn_tunnel(command) or { return error('failed to spawn ssh tunnel: ${err.msg()}') }
	host.spawn_log_task(StreamTask{.stderr, processes[0].take_stderr()})
	host.spawn_log_task(StreamTask{.stdout, processes[0].take_stdout()})
	wait_for_tunnel(ports[0], &response.kernel_id, mut host)!
	local_document := document.local(ports)
	filename := 'zed_ssh_kernel_${response.kernel_id}.json'
	local_connection_file := host.temp_dir_join(filename)
	host.write_connection_file(&local_connection_file, local_document.pretty_json())!
	info := host.parse_jupyter_connection_info(&local_document)!
	session_id := host.new_session_id()
	mut sockets := []NativeLease{}
	defer { drop_owned(sockets) }
	sockets << connect_iopub(&info, &session_id, mut host)!
	peer_identity := host.peer_identity_for_session(&session_id)!
	sockets << host.create_shell(&info, &session_id, peer_identity.clone()) or { return error('failed to create shell connection: ${err.msg()}') }
	sockets << host.create_control(&info, &session_id) or { return error('failed to create control connection: ${err.msg()}') }
	sockets << host.create_stdin(&info, &session_id, peer_identity) or { return error('failed to create stdin connection: ${err.msg()}') }
	output_socket := sockets.pop_left()
	shell_socket := sockets.pop_left()
	control_socket := sockets.pop_left()
	stdin_socket := sockets.pop_left()
	senders := host.start_kernel_tasks(task.session.clone(), output_socket, shell_socket, control_socket, stdin_socket)
	defer { drop_owned(senders) }
	return SshRunningKernel{
		request_sender: senders.request.clone()
		stdin_sender: senders.stdin.clone()
		execution_state_value: ExecutionState{'idle'}
		working_directory_value: task.working_directory.clone()
		ssh_tunnel_process: processes.pop()
		local_connection_file: local_connection_file
		kernel_id: response.kernel_id.clone()
		project: task.project.clone()
		project_id: task.project_id
	}
}

pub fn (kernel &SshRunningKernel) request_tx() arc.Arc[NativeLease] { return kernel.request_sender.clone() }
pub fn (kernel &SshRunningKernel) stdin_tx() arc.Arc[NativeLease] { return kernel.stdin_sender.clone() }
pub fn (kernel &'a SshRunningKernel) working_directory['a]() &'a string { return &kernel.working_directory_value }
pub fn (kernel &'a SshRunningKernel) execution_state['a]() &'a ExecutionState { return &kernel.execution_state_value }
pub fn (mut kernel SshRunningKernel) set_execution_state(state ExecutionState) { kernel.execution_state_value = state }

// An owned reply snapshot avoids an unchecked Option<&Reply> escape while
// keeping the kernel borrowed. The source only exposes immutable reply data.
pub fn (kernel &SshRunningKernel) kernel_info() ?KernelInfoReply {
	if kernel.kernel_info_value.len == 0 { return none }
	return kernel.kernel_info_value[0].clone()
}
pub fn (mut kernel SshRunningKernel) set_kernel_info(info KernelInfoReply) { kernel.kernel_info_value = [info] }

pub fn (mut kernel SshRunningKernel) force_shutdown[H](mut host H) ShutdownTask {
	return ShutdownTask{
		client: host.project_client(kernel.project.get().id)
		request: KillKernelRequest{kernel.kernel_id.clone(), kernel.project_id}
		task: host.new_shutdown_task()
	}
}

pub fn (task ShutdownTask) wait[H](mut host H) ! { wait_for_shutdown(task, mut host)! }

fn wait_for_shutdown[H](task ShutdownTask, mut host H) ! {
	defer { drop_owned(task) }
	request := host.start_kill_kernel(task.client.get().id, task.request.clone())
	defer { drop_owned(request) }
	host.await_kill_kernel(request.id)!
}

pub fn (mut kernel SshRunningKernel) kill[H](mut host H) {
	host.kill_tunnel(kernel.ssh_tunnel_process.process.id) or { host.log_error(err.msg()) }
}
