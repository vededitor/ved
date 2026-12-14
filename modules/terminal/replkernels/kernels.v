module replkernels

import json2
import os
import sync.arc

// Translation of crates/repl/src/kernels/mod.rs.
pub const venv_dir_names = ['.venv', 'venv', '.env', 'env']

pub fn build_python_exec_shell_script(python_args string, cd_command string, env_command string) string {
	return 'set -e; ${cd_command}${env_command}for venv_dir in ${venv_dir_names.join(' ')}; do if [ -f "\$venv_dir/pyvenv.cfg" ] || [ -f "\$venv_dir/bin/activate" ]; then if [ -x "\$venv_dir/bin/python" ]; then exec "\$venv_dir/bin/python" ${python_args}; elif [ -x "\$venv_dir/bin/python3" ]; then exec "\$venv_dir/bin/python3" ${python_args}; fi; fi; done; if command -v python3 >/dev/null 2>&1; then exec python3 ${python_args}; elif command -v python >/dev/null 2>&1; then exec python ${python_args}; else echo \'Error: Python not found in virtual environment or PATH\' >&2; exit 127; fi'
}

pub fn build_python_discovery_shell_script() string {
	return 'for venv_dir in ${venv_dir_names.join(' ')}; do if [ -f "\$venv_dir/pyvenv.cfg" ] || [ -f "\$venv_dir/bin/activate" ]; then if [ -x "\$venv_dir/bin/python" ]; then echo "\$venv_dir/bin/python"; exit 0; elif [ -x "\$venv_dir/bin/python3" ]; then echo "\$venv_dir/bin/python3"; exit 0; fi; fi; done; if command -v python3 >/dev/null 2>&1; then echo python3; exit 0; elif command -v python >/dev/null 2>&1; then echo python; exit 0; fi; exit 1'
}

pub enum MessageKind { debug_request interrupt_request shutdown_request other }
pub struct Message implements IClone {
pub:
	kind MessageKind
	content string
}
pub enum ReceiveKind { pending message parse_error serde_error transport_error }
pub struct Receive {
pub:
	kind ReceiveKind
	message Message
	error string
}

// A socket adapter supplies a nonblocking read and a send. The task host may
// repeatedly poll this object or schedule it on its own asynchronous loop.
pub struct Socket {
pub:
	read fn () Receive = fn () Receive { return Receive{} }
	send fn (Message) ! = fn (_ Message) ! { return error('socket send adapter unavailable') }
}

pub interface KernelSession {
mut:
	route(message &Message)
	kernel_errored(message string)
}

pub struct SessionHooks {
pub:
	route fn (&Message) = fn (_ &Message) {}
	kernel_errored fn (string) = fn (_ string) {}
	notify fn () = fn () {}
}

pub struct KernelTasks {
pub:
	request_sender chan Message
	stdin_sender chan Message
mut:
	session arc.Arc[SessionHooks]
	iopub Socket
	shell Socket
	control Socket
	stdin_socket Socket
	recv_finished bool
	routing_finished bool
	stdin_finished bool
}

pub fn start_kernel_tasks(session arc.Arc[SessionHooks], iopub Socket, shell Socket, control Socket, stdin_socket Socket) KernelTasks {
	return KernelTasks{session: session, iopub: iopub, shell: shell, control: control,
		stdin_socket: stdin_socket, request_sender: chan Message{cap: 100}, stdin_sender: chan Message{cap: 100}}
}

pub fn with_name(name string, failure string) string {
	return 'handling failed for ${name}: ${failure}'
}

fn (tasks &KernelTasks) report_failure(name string, message string) {
	hooks := tasks.session.get()
	hooks.kernel_errored(with_name(name, message))
	hooks.notify()
}

pub fn (mut tasks KernelTasks) poll() {
	if !tasks.recv_finished {
		for index in 0 .. 4 {
			result := match index { 0 { tasks.iopub.read() } 1 { tasks.shell.read() } 2 { tasks.control.read() } else { tasks.stdin_socket.read() } }
			channel := ['iopub', 'shell', 'control', 'stdin'][index]
			match result.kind {
				.pending {}
				.message { tasks.session.get().route(&result.message) }
				.parse_error, .serde_error {
					tasks.session.get().kernel_errored('Kernel issue on ${channel} channel\n\n${result.error}')
					tasks.session.get().notify()
				}
				.transport_error {
					tasks.recv_finished = true
					tasks.report_failure('recv task', '${channel} recv: ${result.error}')
					break
				}
			}
		}
	}
	if !tasks.routing_finished {
		select {
			message := <-tasks.request_sender {
				if message.kind in [.debug_request, .interrupt_request, .shutdown_request] {
					tasks.control.send(message) or { tasks.routing_finished = true; tasks.report_failure('routing task', err.msg()) }
				} else {
					tasks.shell.send(message) or { tasks.routing_finished = true; tasks.report_failure('routing task', err.msg()) }
				}
			}
			else {}
		}
	}
	if !tasks.stdin_finished {
		select {
			message := <-tasks.stdin_sender { tasks.stdin_socket.send(message) or { tasks.stdin_finished = true; tasks.report_failure('stdin routing task', err.msg()) } }
			else {}
		}
	}
}

pub struct JupyterKernelspec implements IClone {
pub:
	argv []string
	display_name string
	language string
	interrupt_mode ?string
	env ?map[string]string
	metadata ?string
}
pub struct LocalKernelSpecification implements IClone {
pub:
	name string
	path string
	kernelspec JupyterKernelspec
}
pub struct RemoteKernelSpecification implements IClone {
pub:
	name string
	url string
	kernelspec JupyterKernelspec
}
pub struct PythonEnvKernelSpecification implements IClone {
pub:
	name string
	path string
	kernelspec JupyterKernelspec
	has_ipykernel bool
	environment_kind ?string
}
pub struct SshRemoteKernelSpecification implements IClone {
pub:
	name string
	path string
	kernelspec JupyterKernelspec
}
pub struct WslKernelSpecification implements IClone {
pub:
	name string
	kernelspec JupyterKernelspec
	distro string
}

pub fn (spec &PythonEnvKernelSpecification) eq(other &PythonEnvKernelSpecification) bool {
	return spec.name == other.name && spec.path == other.path
}
pub fn (spec &SshRemoteKernelSpecification) eq(other &SshRemoteKernelSpecification) bool {
	return spec.name == other.name && spec.path == other.path && spec.kernelspec == other.kernelspec
}
pub fn (spec &WslKernelSpecification) eq(other &WslKernelSpecification) bool {
	return spec.name == other.name && spec.distro == other.distro && spec.kernelspec == other.kernelspec
}
pub fn (spec &PythonEnvKernelSpecification) as_local_spec() LocalKernelSpecification {
	return LocalKernelSpecification{name: spec.name.clone(), path: spec.path.clone(), kernelspec: spec.kernelspec.clone()}
}
pub fn (spec &PythonEnvKernelSpecification) is_uv() bool {
	if kind := spec.environment_kind { return kind in ['uv', 'uv (Workspace)'] }
	return false
}

pub type KernelSpecification = LocalKernelSpecification | RemoteKernelSpecification | PythonEnvKernelSpecification | SshRemoteKernelSpecification | WslKernelSpecification

pub fn (spec &KernelSpecification) name() string {
	return match spec { WslKernelSpecification { spec.kernelspec.display_name.clone() } else { spec.name.clone() } }
}
pub fn (spec &KernelSpecification) kernel_type_name() string {
	return match spec {
		LocalKernelSpecification { 'Jupyter' }
		RemoteKernelSpecification { 'Jupyter Server' }
		SshRemoteKernelSpecification { 'SSH Remote' }
		WslKernelSpecification { 'WSL Remote' }
		PythonEnvKernelSpecification { (spec.environment_kind or { 'Python Environment' }).clone() }
	}
}
pub fn (spec &KernelSpecification) path() string {
	return match spec {
		RemoteKernelSpecification { spec.url.clone() }
		WslKernelSpecification { spec.distro.clone() }
		LocalKernelSpecification, PythonEnvKernelSpecification, SshRemoteKernelSpecification { spec.path.clone() }
	}
}
pub fn (spec &KernelSpecification) language() string {
	return match spec {
		LocalKernelSpecification, RemoteKernelSpecification, SshRemoteKernelSpecification,
		WslKernelSpecification, PythonEnvKernelSpecification { spec.kernelspec.language.clone() }
	}
}
pub fn (spec &KernelSpecification) has_ipykernel() bool {
	return match spec { PythonEnvKernelSpecification { spec.has_ipykernel } else { true } }
}
pub fn (spec &KernelSpecification) environment_kind_label() ?string {
	if spec is PythonEnvKernelSpecification {
		if kind := spec.environment_kind { return kind.clone() }
		return none
	}
	return spec.kernel_type_name()
}
pub fn (spec &KernelSpecification) icon(icons map[string]string) string {
	return (icons[spec.language().to_lower()] or { 'ReplNeutral' }).clone()
}

pub fn extract_environment_kind(toolchain_json string) ?string {
	value := json2.decode[map[string]json2.Any](toolchain_json) or { return none }
	kind := value['kind'] or { return none }
	if kind !is string { return none }
	return match kind {
		'Conda' { 'Conda' } 'Pixi' { 'pixi' } 'Homebrew' { 'Homebrew' }
		'Pyenv' { 'global (Pyenv)' } 'GlobalPaths', 'LinuxGlobal' { 'global' }
		'PyenvVirtualEnv' { 'Pyenv' } 'Pipenv' { 'Pipenv' } 'Poetry' { 'Poetry' }
		'MacPythonOrg' { 'global (Python.org)' } 'MacCommandLineTools' { 'global (Command Line Tools for Xcode)' }
		'MacXCode' { 'global (Xcode)' } 'Venv' { 'venv' } 'VirtualEnv' { 'virtualenv' }
		'VirtualEnvWrapper' { 'virtualenvwrapper' } 'WindowsStore' { 'global (Windows Store)' }
		'WindowsRegistry' { 'global (Windows Registry)' } 'Uv' { 'uv' } 'UvWorkspace' { 'uv (Workspace)' }
		else { kind.clone() }
	}
}

pub struct Toolchain {
pub:
	name string
	path string
	metadata string
}
pub struct Discovery {
pub:
	available bool = true
	remote bool
	wsl_distro ?string
	user_toolchains []Toolchain
	toolchains []Toolchain
	path_env ?string
	path_separator string = ':'
	windows bool
	worktree_root ?string
	probe fn (string, []string) !CommandOutput = fn (_ string, _ []string) !CommandOutput { return error('command adapter unavailable') }
}
pub struct CommandOutput {
pub:
	success bool
	stdout string
}

fn default_spec(name string, path string, env ?map[string]string) JupyterKernelspec {
	return JupyterKernelspec{argv: [path, '-m', 'ipykernel_launcher', '-f', '{connection_file}'], display_name: name, language: 'python', env: env}
}

pub fn python_env_kernel_specifications(discovery &Discovery) []KernelSpecification {
	if !discovery.available { return []KernelSpecification{} }
	mut specs := []KernelSpecification{}
	// A host may run the command adapter with up to four workers, matching
	// buffer_unordered(4). Result order is intentionally not part of the API.
	for group in [discovery.user_toolchains, discovery.toolchains] {
		for toolchain in group {
			if discovery.remote {
				kernel := default_spec(toolchain.name.clone(), toolchain.path.clone(), none)
				if distro := discovery.wsl_distro {
					specs << WslKernelSpecification{name: toolchain.name.clone(), kernelspec: kernel, distro: distro.clone()}
				} else {
					specs << SshRemoteKernelSpecification{name: 'Remote ${toolchain.name}', path: toolchain.path.clone(), kernelspec: kernel}
				}
				continue
			}
			checked := discovery.probe(toolchain.path.clone(), ['-c', 'import ipykernel']) or { CommandOutput{} }
			mut env := map[string]string{}
			parent := os.dir(toolchain.path)
			if path := discovery.path_env {
				if !parent.contains(discovery.path_separator) { env['PATH'] = '${parent}${discovery.path_separator}${path}' }
			}
			if parent != '.' && parent != '' { env['VIRTUAL_ENV'] = os.dir(parent) }
			specs << PythonEnvKernelSpecification{name: toolchain.name.clone(), path: toolchain.path.clone(),
				kernelspec: default_spec(toolchain.name.clone(), toolchain.path.clone(), env), has_ipykernel: checked.success,
				environment_kind: extract_environment_kind(toolchain.metadata.clone())}
		}
	}
	if specs.len == 0 && discovery.windows && !discovery.remote {
		if root := discovery.worktree_root {
			prefix := if root.starts_with('\\\\wsl$\\') { '\\\\wsl$\\' } else if root.starts_with('\\\\wsl.localhost\\') { '\\\\wsl.localhost\\' } else { '' }
			if prefix != '' {
				remainder := root[prefix.len..]
				parts := remainder.split_nth('\\', 2)
				distro := parts[0].clone()
				internal := if parts.len > 1 { '/' + parts[1].replace('\\', '/') } else { '/' }
				script := 'cd \'${internal.replace("'", "'\\''")}\' && ${build_python_discovery_shell_script()}'
				output := discovery.probe('wsl', ['-d', distro.clone(), 'bash', '-l', '-c', script]) or { CommandOutput{} }
				if output.success {
					command := output.stdout.trim_space()
					path := if command.contains('/') { '${internal}/${command}' } else { command.clone() }
					suffix := if command.contains('/') { '(' + command.split('/')[0] + ')' } else { '(System)' }
					name := 'WSL: ${distro} ${suffix}'
					specs << WslKernelSpecification{name: name.clone(), kernelspec: default_spec(name, path, none), distro: distro}
				}
			}
		}
	}
	return specs
}

pub enum ExecutionState { idle busy unknown starting restarting terminating auto_restarting dead other }
pub struct KernelInfo implements IClone {
pub:
	content string
}
pub interface RunningKernel {
	request_tx() chan Message
	stdin_tx() chan Message
	working_directory() string
	execution_state() ExecutionState
	kernel_info() ?KernelInfo
mut:
	set_execution_state(state ExecutionState)
	set_kernel_info(info KernelInfo)
	force_shutdown() !
	kill()
}

// Typed forwarding boundary for native implementations of the source traits.
pub fn route(mut session KernelSession, message &Message) { session.route(message) }
pub fn kernel_errored(mut session KernelSession, message string) { session.kernel_errored(message) }
pub fn request_tx(kernel &RunningKernel) chan Message { return kernel.request_tx() }
pub fn stdin_tx(kernel &RunningKernel) chan Message { return kernel.stdin_tx() }
pub fn working_directory(kernel &RunningKernel) string { return kernel.working_directory() }
pub fn execution_state(kernel &RunningKernel) ExecutionState { return kernel.execution_state() }
pub fn kernel_info(kernel &RunningKernel) ?KernelInfo { return kernel.kernel_info() }
pub fn set_execution_state(mut kernel RunningKernel, state ExecutionState) { kernel.set_execution_state(state) }
pub fn set_kernel_info(mut kernel RunningKernel, info KernelInfo) { kernel.set_kernel_info(info) }
pub fn force_shutdown(mut kernel RunningKernel) ! { kernel.force_shutdown()! }
pub fn kill(mut kernel RunningKernel) { kernel.kill() }
pub enum KernelStatus { idle busy starting error shutting_down shutdown restarting }
pub fn (status KernelStatus) is_connected() bool { return status in [.idle, .busy] }
pub fn (status KernelStatus) to_string() string {
	return match status { .idle { 'Idle' } .busy { 'Busy' } .starting { 'Starting' } .error { 'Error' } .shutting_down { 'Shutting Down' } .shutdown { 'Shutdown' } .restarting { 'Restarting' } }
}
pub enum KernelKind { running starting errored_launch shutting_down shutdown restarting }
pub struct Kernel {
pub:
	kind KernelKind
	launch_error string
pub mut:
	running ?RunningKernel
}

pub fn status_from(kernel &Kernel) KernelStatus {
	return match kernel.kind {
		.starting { .starting } .errored_launch { .error } .shutting_down { .shutting_down } .shutdown { .shutdown } .restarting { .restarting }
		.running {
			if running := kernel.running {
				match running.execution_state() { .idle { KernelStatus.idle } .busy { .busy } .starting { .starting } .restarting, .auto_restarting { .restarting } .terminating { .shutting_down } else { .error } }
			} else { KernelStatus.error }
		}
	}
}
pub fn (kernel &Kernel) status() KernelStatus { return status_from(kernel) }
pub fn (mut kernel Kernel) set_execution_state(state ExecutionState) {
	if kernel.kind == .running { if mut running := kernel.running { running.set_execution_state(state) } }
}
pub fn (mut kernel Kernel) set_kernel_info(info &KernelInfo) {
	if kernel.kind == .running { if mut running := kernel.running { running.set_kernel_info(info.clone()) } }
}
pub fn (kernel &Kernel) is_shutting_down() bool { return kernel.kind in [.restarting, .shutting_down] }
