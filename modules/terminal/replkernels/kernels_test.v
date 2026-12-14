module replkernels

import sync.arc

fn test_python_scripts_keep_search_order_and_failure_codes() {
	script := build_python_exec_shell_script('-m ipykernel_launcher', 'cd /project; ', 'export A=B; ')
	assert script.contains('set -e; cd /project; export A=B; for venv_dir in .venv venv .env env')
	assert script.contains('exec python3 -m ipykernel_launcher')
	assert script.contains('exit 127')
	assert build_python_discovery_shell_script().ends_with('exit 1')
}

fn test_environment_metadata_and_identity() {
	assert extract_environment_kind('{"kind":"UvWorkspace"}') or { '' } == 'uv (Workspace)'
	assert extract_environment_kind('{"kind":"Pyenv"}') or { '' } == 'global (Pyenv)'
	assert extract_environment_kind('{"kind":123}') == none
	first := PythonEnvKernelSpecification{name: 'A', path: '/a', has_ipykernel: true, environment_kind: 'uv'}
	other := PythonEnvKernelSpecification{name: 'A', path: '/a', has_ipykernel: false}
	assert first.eq(&other)
	assert first.is_uv()
	assert first.as_local_spec().path == '/a'
	spec := KernelSpecification(first.clone())
	assert spec.kernel_type_name() == 'uv'
	assert spec.has_ipykernel()
}

fn test_local_toolchain_path_and_ipykernel_probe() {
	discovery := Discovery{toolchains: [Toolchain{name: 'Env', path: '/project/.venv/bin/python', metadata: '{"kind":"Venv"}'}], path_env: '/usr/bin',
		probe: fn (path string, args []string) !CommandOutput {
			assert path == '/project/.venv/bin/python'
			assert args == ['-c', 'import ipykernel']
			return CommandOutput{success: true}
		}}
	specs := python_env_kernel_specifications(&discovery)
	assert specs.len == 1
	assert specs[0].has_ipykernel()
	spec := &specs[0]
	if spec is PythonEnvKernelSpecification {
		env := (spec.kernelspec.env or { panic('missing env') }).clone()
		assert env['PATH'] == '/project/.venv/bin:/usr/bin'
		assert env['VIRTUAL_ENV'] == '/project/.venv'
	} else { assert false }
}

fn test_remote_toolchain_trust_and_wsl_display_name() {
	discovery := Discovery{remote: true, wsl_distro: 'Ubuntu', toolchains: [Toolchain{name: 'Python 3', path: '/usr/bin/python3'}]}
	specs := python_env_kernel_specifications(&discovery)
	assert specs[0].name() == 'Python 3'
	assert specs[0].path() == 'Ubuntu'
	assert specs[0].kernel_type_name() == 'WSL Remote'
	assert specs[0].has_ipykernel()
	assert specs[0].icon({}) == 'ReplNeutral'
}

fn test_wsl_unc_fallback() {
	discovery := Discovery{windows: true, worktree_root: '\\\\wsl.localhost\\Ubuntu\\home\\project',
		probe: fn (command string, args []string) !CommandOutput {
			assert command == 'wsl'
			assert args[1] == 'Ubuntu'
			assert args[5].contains("cd '/home/project'")
			return CommandOutput{success: true, stdout: '.venv/bin/python\n'}
		}}
	specs := python_env_kernel_specifications(&discovery)
	assert specs.len == 1
	assert specs[0].name() == 'WSL: Ubuntu (.venv)'
}

fn test_message_routing_and_parse_error_reporting() {
	hooks := arc.new(SessionHooks{
		route: fn (message &Message) { assert message.content == 'incoming' }
		kernel_errored: fn (message string) { assert message.contains('Kernel issue on shell channel') }
	})
	mut tasks := start_kernel_tasks(hooks, Socket{read: fn () Receive { return Receive{kind: .message, message: Message{content: 'incoming'}} }},
		Socket{read: fn () Receive { return Receive{kind: .parse_error, error: 'invalid json'} }},
		Socket{send: fn (message Message) ! { assert message.kind == .interrupt_request }},
		Socket{send: fn (message Message) ! { assert message.content == 'password' }})
	tasks.request_sender <- Message{kind: .interrupt_request}
	tasks.stdin_sender <- Message{content: 'password'}
	tasks.poll()
}

fn test_kernel_status_mapping() {
	kernel := Kernel{kind: .restarting}
	assert kernel.is_shutting_down()
	assert kernel.status() == .restarting
	assert KernelStatus.busy.is_connected()
	assert !KernelStatus.starting.is_connected()
	assert KernelStatus.shutting_down.to_string() == 'Shutting Down'
}
