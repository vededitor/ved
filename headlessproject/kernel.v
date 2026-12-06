// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

import json2

struct ConnectionInfo {
	shell_port       u16
	iopub_port       u16
	stdin_port       u16
	control_port     u16
	hb_port          u16
	ip               string
	key              string
	transport        string
	signature_scheme string
	kernel_name      string
}

pub fn find_venv_python(host &Host, working_directory &string) ?string {
	for name in ['.venv', 'venv', '.env', 'env'] {
		directory := host.api.join_path(working_directory, name)
		config_name := 'pyvenv.cfg'
		config := host.api.join_path(directory, config_name)
		activate_name := 'bin/activate'
		activate := host.api.join_path(directory, activate_name)
		if host.api.is_file(config) || host.api.is_file(activate) {
			python_name := 'bin/python'
			python := host.api.join_path(directory, python_name)
			if host.api.is_file(python) { return python }
			python3_name := 'bin/python3'
			python3 := host.api.join_path(directory, python3_name)
			if host.api.is_file(python3) { return python3 }
		}
	}
	return none
}

fn kernel_command(host &Host, binary string, args &[]string, connection_file string, working_directory ?string) KernelCommand {
	mut argv := []string{}
	if args.len > 0 {
		for argument in args {
			argv << if *argument == '{connection_file}' {
				connection_file.clone()
			} else {
				argument.clone()
			}
		}
	} else {
		argv = ['-m', 'ipykernel_launcher', '-f', connection_file]
	}
	mut environment := map[string]string{}
	if binary_directory := path_parent(host, binary) {
		if path := host.api.environment('PATH') {
			mut paths := [binary_directory.clone()]
			paths << path.split(if host.windows { ';' } else { ':' })
			if joined := host.api.join_environment_paths(paths) { environment['PATH'] = joined }
		}
		if root := path_parent(host, binary_directory) { environment['VIRTUAL_ENV'] = root }
	}
	return KernelCommand{ program: binary, args: argv, environment: environment, working_directory: working_directory }
}

fn spawn_kernel_process(host &Host, request &SpawnKernelRequest, connection_path string, working_directory ?string) !ChildOwner {
	if request.command != '' {
		command := kernel_command(host, request.command, &request.args, connection_path, working_directory)
		return host.api.spawn_process(&command) or { return error('failed to spawn kernel process (command: ${request.command}): ${err}') }
	}
	if directory := working_directory {
		if binary := find_venv_python(host, directory) {
			command := kernel_command(host, binary, []string{}, connection_path, working_directory)
			return host.api.spawn_process(&command) or { return error('failed to spawn kernel process (venv: ${binary}): ${err}') }
		}
	}
	first := kernel_command(host, 'python3', []string{}, connection_path.clone(), working_directory)
	return host.api.spawn_process(&first) or {
		second := kernel_command(host, 'python', []string{}, connection_path, working_directory)
		host.api.spawn_process(&second) or { return error('failed to spawn kernel process (tried python3 and python): ${err}') }
	}
}

// Spawn kernel (Assuming python for now, or we'd need to parse kernelspec logic here or pass the command)
// Spawn kernel
// This ensures subprocesses spawned from the kernel use the correct Python environment
// We need to manage the child process lifecycle
pub fn (project &HeadlessProject) handle_spawn_kernel(request &SpawnKernelRequest) !SpawnKernelResponse {
	host := project.state.get().host.get()
	mut ports := []u16{}
	for _ in 0 .. 5 {
		mut listener := host.api.bind_loopback()!
		port := listener.number() or {
			listener.drop()
			return err
		}
		ports << port
		listener.drop()
	}
	info := ConnectionInfo{ shell_port: ports[0], iopub_port: ports[1], stdin_port: ports[2], control_port: ports[3], hb_port: ports[4], ip: '127.0.0.1', key: host.api.uuid(), transport: 'tcp', signature_scheme: 'hmac-sha256', kernel_name: request.kernel_name }
	content := json2.encode(info, prettify: true)
	id := host.api.uuid()
	connection_name := 'kernel-${id}.json'
	connection_path := host.api.join_path(host.temp_path, connection_name)
	mut fs := project.service(.filesystem)
	defer { fs.drop() }
	host.api.save(&fs, connection_path, content, true)!
	working_directory := if request.working_directory == '' {
		host.api.current_dir()
	} else {
		?string(request.working_directory)
	}
	child := spawn_kernel_process(host, request, connection_path, working_directory)!
	mut state := unsafe { project.state.get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	state.kernels << KernelEntry{ id: id.clone(), children: [child] }
	return SpawnKernelResponse{ kernel_id: id, connection_file: content }
}

pub fn (project &HeadlessProject) handle_kill_kernel(kernel_id string) {
	mut state := unsafe { project.state.get() }
	state.mutex.lock()
	mut retained := []KernelEntry{}
	mut removed := []ChildOwner{}
	for state.kernels.len > 0 {
		mut entry := state.kernels.pop()
		if entry.id == kernel_id { removed << entry.children.pop() } else { retained << entry }
	}
	state.kernels = retained
	state.mutex.unlock()
	for mut child in removed {
		child.borrow().kill() or { state.host.get().api.log('error', '${err}') }
		child.drop()
	}
}
