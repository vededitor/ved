// SPDX-License-Identifier: GPL-3.0-or-later
module nativekernel

import encoding.utf8
import json2
import os
import sync.arc

pub fn (spec &LocalKernelSpecification) equals(other &LocalKernelSpecification) bool {
	return spec.name == other.name && spec.path == other.path
}

pub fn (spec &LocalKernelSpecification) command(connection_path &string) !Command {
	argv := &spec.kernelspec.argv
	if argv.len == 0 { return error('Empty argv in kernelspec ${spec.name}') }
	if argv.len < 2 { return error('Invalid argv in kernelspec ${spec.name}') }
	if '{connection_file}' !in argv { return error("Missing 'connection_file' in argv in kernelspec ${spec.name}") }
	mut args := []string{}
	for arg in argv[1..] { args << if arg == '{connection_file}' { connection_path.clone() } else { arg.clone() } }
	env := if values := spec.kernelspec.env { values.clone() } else { map[string]string{} }
	return Command{program: spec.kernelspec.argv[0].clone(), args: args, env: env}
}

// Find a set of open ports. This creates a listener with port set to 0. The listener will be closed at the end when it goes out of scope.
// There's a race condition between closing the ports and usage by a kernel, but it's inherent to the Jupyter protocol.
pub fn peek_ports(ip &string, mut host Host) ![5]u16 {
	mut ports := [5]u16{}
	for index in 0 .. 5 { ports[index] = host.reserve_ephemeral_port(ip)! }
	return ports
}

pub fn (kernel &NativeRunningKernel) str() string { return 'RunningKernel { process: ${kernel.process.get().api().id()} }' }

pub fn new_kernel(spec LocalKernelSpecification, entity_id u64, working_directory string, fs arc.Arc[SharedFilesystem], session arc.Arc[Session], mut host Host) !NativeRunningKernel {
	// todo: convert to weak view
	ip := '127.0.0.1'
	ports := peek_ports(&ip, mut host)!
	info := ConnectionInfo{ip: ip, stdin_port: ports[0], control_port: ports[1], hb_port: ports[2], shell_port: ports[3], iopub_port: ports[4], key: host.uuid(), kernel_name: 'zed-${spec.name}'}
	runtime_dir := host.runtime_dir()
	fs.get().api.create_dir(&runtime_dir) or { return error('Failed to create jupyter runtime dir ${runtime_dir}: ${err.msg()}') }
	connection_path := os.join_path(runtime_dir, 'kernel-zed-${entity_id}.json')
	fs.get().api.atomic_write(connection_path.clone(), json2.encode(&info))!
	mut command := spec.command(&connection_path)!
	command.cwd = working_directory.clone()
	if env := spec.kernelspec.env {
		keys := env.keys()
		message := 'LocalKernelSpecification: applying env to command: ${keys}'
		host.log(.info, &message)
	} else {
		message := 'LocalKernelSpecification: no env in kernelspec'
		host.log(.info, &message)
	}
	process := arc.new(own_process(host.spawn_process(command, true, true, true)!))
	session_id := host.uuid()
	topic := ''
	iopub := host.connect_iopub(&info, &topic, &session_id)!
	control := host.connect_control(&info, &session_id)!
	identity := host.peer_identity(&session_id)!
	shell := host.connect_shell(&info, &session_id, identity.clone())!
	stdin_socket := host.connect_stdin(&info, &session_id, identity)!
	request_tx, stdin_tx := host.start_kernel_tasks(session.clone(), iopub, shell, control, stdin_socket)!
	host.spawn_logs(LogTask{process: process.clone()})
	cancelled := arc.new_atomic(false)
	host.spawn_status(StatusTask{process: process.clone(), session: session, cancelled: cancelled.clone()})
	return NativeRunningKernel{process: process, connection_path: connection_path, process_status_task: [StatusTaskGuard{cancelled: cancelled}], working_directory: working_directory, request_sender: request_tx, stdin_sender: stdin_tx, execution_state: .idle, fs: fs}
}

pub fn (task LogTask) run(mut host Host) {
	defer { drop_owned(task) }
	for {
		line := task.process.get().api().next_output()
		if line.done || line.failure != none { break }
		message := 'kernel: ${line.text}'
		host.log(line.level, &message)
	}
}

pub fn (task StatusTask) run(mut host Host) {
	defer { drop_owned(task) }
	if task.cancelled.load() { return }
	mut message := ''
	if status := task.process.get().api().wait_status() {
		if task.cancelled.load() { return }
		if status.success {
			log := 'kernel process exited successfully'
			host.log(.info, &log)
			return
		}
		message = 'kernel process exited with status: ${status.debug}'
	} else {
		if task.cancelled.load() { return }
		message = 'kernel process exited with error: ${err.msg()}'
	}
	host.log(.error, &message)
	task.session.get().api.kernel_errored(&message)
	task.session.get().api.notify()
}

pub fn (kernel &NativeRunningKernel) request_tx() Sender { return kernel.request_sender.clone() }
pub fn (kernel &NativeRunningKernel) stdin_tx() Sender { return kernel.stdin_sender.clone() }
pub fn (kernel &'a NativeRunningKernel) working_directory['a]() &'a string { return &kernel.working_directory }
pub fn (kernel &'a NativeRunningKernel) execution_state['a]() &'a ExecutionState { return &kernel.execution_state }
pub fn (mut kernel NativeRunningKernel) set_execution_state(state ExecutionState) { kernel.execution_state = state }
pub fn (kernel &'a NativeRunningKernel) kernel_info['a]() ?&'a KernelInfoReply { if kernel.kernel_info.len > 0 { return &kernel.kernel_info[0] }; return none }
pub fn (mut kernel NativeRunningKernel) set_kernel_info(info KernelInfoReply) { kernel.kernel_info.clear(); kernel.kernel_info << info }
pub fn (mut kernel NativeRunningKernel) force_shutdown() ! { kernel.kill() }

pub fn (mut kernel NativeRunningKernel) kill() {
	kernel.process_status_task.clear()
	kernel.request_sender.close_channel()
	kernel.stdin_sender.close_channel()
	kernel.process.get().api().kill() or {}
}

pub fn (mut kernel NativeRunningKernel) drop() {
	if kernel.dropped { return }
	kernel.dropped = true
	kernel.fs.get().api.remove_file(&kernel.connection_path) or {}
	kernel.kill()
	kernel.process.drop()
	unsafe { kernel.connection_path.free() }
	unsafe { kernel.process_status_task.free() }
	unsafe { kernel.working_directory.free() }
	kernel.request_sender.channel.drop()
	kernel.stdin_sender.channel.drop()
	for kernel.kernel_info.len > 0 { drop_owned(kernel.kernel_info.pop()) }; unsafe { kernel.kernel_info.free() }
	kernel.fs.drop()
}

pub fn read_kernelspec_at(
	// Path should be a directory to a jupyter kernelspec, as in
	// /usr/local/share/jupyter/kernels/python3
	kernel_dir string, fs &arc.Arc[SharedFilesystem]) !LocalKernelSpecification {
	trimmed := kernel_dir.trim_right('/\\')
	if trimmed == '' { return error('Invalid kernelspec directory: ${kernel_dir}') }
	name := os.file_name(trimmed)
	if name == '' || name == '.' || name == '..' { return error('Invalid kernelspec directory: ${kernel_dir}') }
	if !fs.get().api.is_dir(&kernel_dir) { return error('Not a directory: ${kernel_dir}') }
	path := os.join_path(kernel_dir, 'kernel.json')
	content := fs.get().api.load(&path)!
	spec := json2.decode[JupyterKernelspec](content, strict: true)!
	return LocalKernelSpecification{name: name, path: kernel_dir, kernelspec: spec}
}

/// Read a directory of kernelspec directories
pub fn read_kernels_dir(path string, fs &arc.Arc[SharedFilesystem], mut host Host) ![]LocalKernelSpecification {
	entries := fs.get().api.read_dir(&path)!
	mut valid := []LocalKernelSpecification{}
	for entry in entries {
		if failure := entry.failure {
			message := 'Error reading kernelspec directory: ${failure}'
			host.log(.warning, &message)
			continue
		}
		if fs.get().api.is_dir(&entry.path) {
			if spec := read_kernelspec_at(entry.path.clone(), fs) { valid << spec }
		}
	}
	return valid
}

pub fn local_kernel_specifications(fs arc.Arc[SharedFilesystem], mut host Host) ![]LocalKernelSpecification {
	mut data_dirs := host.data_dirs()
	// Pick up any kernels from conda or conda environment
	variable := 'CONDA_PREFIX'
	if prefix := host.environment(&variable) { data_dirs << os.join_path(prefix, 'share', 'jupyter') }
	// Search for kernels inside the base python environment
	if command := host.python_prefix() {
		if command.success {
			prefix := command.stdout.bytestr()
			if utf8.validate_str(prefix) { data_dirs << os.join_path(prefix.trim_space(), 'share', 'jupyter') }
		}
	}
	mut kernels := []LocalKernelSpecification{}
	for directory in data_dirs {
		if found := read_kernels_dir(os.join_path(directory, 'kernels'), &fs, mut host) { kernels << found }
	}
	return kernels
}
