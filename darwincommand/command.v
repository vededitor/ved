module darwincommand

import sync.arc

pub enum Stdio {
	piped
	inherit
	null_device
}

pub fn piped() Stdio { return .piped }

pub fn inherit() Stdio { return .inherit }

pub fn null_stdio() Stdio { return .null_device }

pub struct EnvPair implements IClone {
pub:
	key   string
	value string
}

struct EnvChange implements IClone {
	key    string
	value  string
	remove bool
}

pub struct Environment implements IClone {
pub:
	inherited bool = true
	values    []EnvPair
}

pub struct Command implements Owned, Drop {
mut:
	program           string
	arguments         []string
	environment       []EnvChange
	clear_environment bool
	directory         ?string
	stdin_cfg         ?Stdio
	stdout_cfg        ?Stdio
	stderr_cfg        ?Stdio
	kill_when_dropped bool
}

pub fn new_command(program &string) Command { return Command{ program: program.clone() } }

pub fn (mut command Command) arg(value &string) &Command {
	command.arguments << value.clone()
	return command
}

pub fn (mut command Command) args(values &[]string) &Command {
	for value in values { command.arguments << value.clone() }
	return command
}

pub fn (command &'a Command) get_args['a]() &'a []string { return &command.arguments }

pub fn (command &'a Command) get_program['a]() &'a string { return &command.program }

fn (mut command Command) set_env(change EnvChange) {
	for i, item in command.environment {
		if item.key == change.key {
			command.environment[i] = change
			return
		}
	}
	command.environment << change
}

pub fn (mut command Command) env(key &string, value &string) &Command {
	command.set_env(EnvChange{ key: key.clone(), value: value.clone() })
	return command
}

pub fn (mut command Command) envs(values &[]EnvPair) &Command {
	for pair in values { command.env(&pair.key, &pair.value) }
	return command
}

pub fn (mut command Command) env_remove(key &string) &Command {
	if command.clear_environment {
		for i, item in command.environment {
			if item.key == *key {
				command.environment.delete(i)
				break
			}
		}
	} else {
		command.set_env(EnvChange{ key: key.clone(), remove: true })
	}
	return command
}

pub fn (mut command Command) env_clear() &Command {
	command.clear_environment = true
	command.environment.clear()
	return command
}

pub fn (mut command Command) current_dir(directory &string) &Command {
	command.directory = directory.clone()
	return command
}

pub fn (mut command Command) stdin(mode Stdio) &Command {
	command.stdin_cfg = mode
	return command
}

pub fn (mut command Command) stdout(mode Stdio) &Command {
	command.stdout_cfg = mode
	return command
}

pub fn (mut command Command) stderr(mode Stdio) &Command {
	command.stderr_cfg = mode
	return command
}

pub fn (mut command Command) kill_on_drop(enabled bool) &Command {
	command.kill_when_dropped = enabled
	return command
}

fn replace_env(mut pairs []EnvPair, key &string, value &string) {
	for i, pair in pairs {
		if pair.key == *key {
			pairs[i] = EnvPair{ key: key.clone(), value: value.clone() }
			return
		}
	}
	pairs << EnvPair{ key: key.clone(), value: value.clone() }
}

fn (command &Command) prepared_environment(kernel &arc.Arc[Kernel]) Environment {
	// With no modifications, preserve direct use of environ and avoid copying the
	// whole environment, matching std::process::Command.
	if !command.clear_environment && command.environment.len == 0 { return Environment{} }
	mut result := if command.clear_environment { []EnvPair{} } else { kernel.get().environment() }
	for change in command.environment {
		if change.remove {
			for i, item in result {
				if item.key == change.key {
					result.delete(i)
					break
				}
			}
		} else {
			replace_env(mut result, &change.key, &change.value)
		}
	}
	result.sort(a.key < b.key)
	return Environment{ inherited: false, values: result }
}

pub fn (mut command Command) spawn(kernel &arc.Arc[Kernel]) !Child {
	directory := command.directory or { '.' }
	environment := command.prepared_environment(kernel)
	return spawn_posix_spawn(&command.program, &command.arguments, &directory, &environment, command.stdin_cfg or { Stdio.piped }, command.stdout_cfg or { Stdio.piped }, command.stderr_cfg or { Stdio.piped }, command.kill_when_dropped, kernel)
}

pub fn (mut command Command) output(kernel &arc.Arc[Kernel]) !Output {
	if command.stdin_cfg == none { command.stdin_cfg = .null_device }
	if command.stdout_cfg == none { command.stdout_cfg = .piped }
	if command.stderr_cfg == none { command.stderr_cfg = .piped }
	child := command.spawn(kernel)!
	return child.output()
}

pub fn (mut command Command) status(kernel &arc.Arc[Kernel]) !ExitStatus {
	mut child := command.spawn(kernel)!
	return child.status()
}

pub struct PollStatus {
pub:
	ready  bool
	status ExitStatus
}

pub struct ExitStatus {
pub:
	code   int
	signal int
}

pub fn (status ExitStatus) success() bool { return status.code == 0 && status.signal == 0 }

pub struct Output {
pub:
	status ExitStatus
	stdout []u8
	stderr []u8
}

pub struct OutputBuffers {
pub:
	stdout []u8
	stderr []u8
}

// An owned descriptor closes exactly once. Parent and child pipe ends are
// distinct owners; no descriptor value is cloned when ownership is transferred.
pub struct OwnedFd implements Owned, Drop {
mut:
	fd     int = -1
	kernel arc.Arc[Kernel]
}

pub fn (descriptor &OwnedFd) raw() int { return descriptor.fd }

fn empty_fd(kernel &arc.Arc[Kernel]) OwnedFd { return OwnedFd{ kernel: kernel.clone() } }

fn (mut descriptor OwnedFd) close() {
	if descriptor.fd >= 0 {
		descriptor.kernel.get().close(descriptor.fd)
		descriptor.fd = -1
	}
}

fn (mut descriptor OwnedFd) drop() {
	descriptor.close()
	descriptor.kernel.drop()
}

pub struct Child implements Owned, Drop {
mut:
	pid               u32
	kernel            arc.Arc[Kernel]
	kill_when_dropped bool
	input             OwnedFd
	output_fd         OwnedFd
	error_fd          OwnedFd
}

fn (mut child Child) drop() {
	if child.pid != 0 {
		child.kernel.get().release_child(child.pid, child.kill_when_dropped)
		child.pid = 0
	}
	child.input.drop()
	child.output_fd.drop()
	child.error_fd.drop()
	child.kernel.drop()
}

pub fn (child &Child) id() u32 { return child.pid }

pub fn (mut child Child) kill() ! { child.kernel.get().kill(child.pid)! }

pub fn (mut child Child) try_status() !PollStatus {
	return child.kernel.get().try_status(child.pid)
}

pub fn (mut child Child) status() !ExitStatus {
	child.input.close()
	return child.kernel.get().wait(child.pid)
}

pub fn (child Child) output() !Output {
	return collect_output(child)
}

fn collect_output(value Child) !Output {
	mut child := value
	// Closing stdin prevents commands waiting for input from deadlocking. The
	// executor reads stdout and stderr concurrently before awaiting child status.
	child.input.close()
	buffers := child.kernel.get().read_outputs(child.output_fd.raw(), child.error_fd.raw())!
	status := child.kernel.get().wait(child.pid)!
	return Output{ status: status, stdout: buffers.stdout.clone(), stderr: buffers.stderr.clone() }
}

pub fn (child &Child) stdin_fd() int { return child.input.raw() }

pub fn (child &Child) stdout_fd() int { return child.output_fd.raw() }

pub fn (child &Child) stderr_fd() int { return child.error_fd.raw() }

fn (mut command Command) drop() {
	command.program = ''
	command.arguments = []string{}
	command.environment = []EnvChange{}
	command.directory = none
}
