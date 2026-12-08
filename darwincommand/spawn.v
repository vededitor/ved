module darwincommand

import sync.arc

pub struct SignalSet {
pub mut:
	sigpipe bool
}

pub struct ExceptionPorts {
pub:
	all_exceptions   bool = true
	port             u32
	default_behavior bool = true
	no_thread_state  bool = true
}

// Typed adapter for Darwin libc/Mach, smol process adoption and async files.
// Implementations return real OS errors; spawnp must use environ directly when
// Environment.inherited is true, and read_outputs must drain both fds concurrently.
pub interface Kernel {
	environment() []EnvPair
	absolute(path &string) !string
	which(program &string, search_path &string, directory &string) !string
	pipe() ![2]int
	set_cloexec(fd int) !
	open_null(write bool, cloexec bool) !int
	close(fd int)
	attr_init() !u64
	actions_init() !u64
	attr_destroy(id u64)
	actions_destroy(id u64)
	empty_signal_set() !SignalSet
	add_sigpipe(mut set SignalSet) !
	attr_sigdefault(id u64, set &SignalSet) !
	attr_flags(id u64, cloexec_default bool, setsigdef bool) !
	exception_ports(id u64, ports ExceptionPorts) !
	chdir_action(id u64, path &string) !
	inherit_action(id u64, fd int) !
	dup2_action(id u64, from int, to int) !
	spawnp(program &string, argv &[]string, environment &Environment, actions u64, attr u64) !u32
	adopt(pid u32, kill_on_drop bool) !
	configure_async(fd int) !
	kill(pid u32) !
	try_status(pid u32) !PollStatus
	wait(pid u32) !ExitStatus
	read_outputs(stdout_fd int, stderr_fd int) !OutputBuffers
	release_child(pid u32, kill_on_drop bool)
}

// These wrappers preserve the three declarations imported from Darwin's native
// API. Their implementation is supplied by the platform Kernel adapter.
pub fn posix_spawnattr_setexceptionports_np(kernel &arc.Arc[Kernel], attr u64, ports ExceptionPorts) ! {
	kernel.get().exception_ports(attr, ports)!
}

pub fn posix_spawn_file_actions_addchdir_np(kernel &arc.Arc[Kernel], actions u64, path &string) ! {
	kernel.get().chdir_action(actions, path)!
}

pub fn posix_spawn_file_actions_addinherit_np(kernel &arc.Arc[Kernel], actions u64, fd int) ! {
	kernel.get().inherit_action(actions, fd)!
}

struct SpawnResource implements Owned, Drop {
mut:
	id      u64
	actions bool
	kernel  arc.Arc[Kernel]
}

fn (mut resource SpawnResource) close() {
	if resource.id != 0 {
		if resource.actions {
			resource.kernel.get().actions_destroy(resource.id)
		} else {
			resource.kernel.get().attr_destroy(resource.id)
		}
		resource.id = 0
	}
}

fn (mut resource SpawnResource) drop() {
	resource.close()
	resource.kernel.drop()
}

pub fn create_pipe(kernel &arc.Arc[Kernel]) !(OwnedFd, OwnedFd) {
	descriptors := kernel.get().pipe()!
	// Set close-on-exec on both ends so unrelated posix_spawn calls do not retain
	// pipe writers. On either ioctl failure, close both newly allocated descriptors.
	kernel.get().set_cloexec(descriptors[0]) or {
		kernel.get().close(descriptors[0])
		kernel.get().close(descriptors[1])
		return err
	}
	kernel.get().set_cloexec(descriptors[1]) or {
		kernel.get().close(descriptors[0])
		kernel.get().close(descriptors[1])
		return err
	}
	return OwnedFd{ fd: descriptors[0], kernel: kernel.clone() }, OwnedFd{ fd: descriptors[1], kernel: kernel.clone() }
}

pub fn open_dev_null(write bool, kernel &arc.Arc[Kernel]) !OwnedFd {
	// O_CLOEXEC is required for the same reason as the pipe descriptors above.
	fd := kernel.get().open_null(write, true)!
	return OwnedFd{ fd: fd, kernel: kernel.clone() }
}

fn resolved_program(program &string, directory &string, environment &Environment, kernel &arc.Arc[Kernel]) string {
	// posix_spawnp resolves against the parent's cwd/PATH, not the child's cwd.
	if program.contains('/') {
		return resolve_relative_program(program, directory, kernel)
	}
	if !environment.inherited {
		for pair in environment.values {
			if pair.key == 'PATH' {
				return kernel.get().which(program, &pair.value, directory) or { program.clone() }
			}
		}
	}
	return program.clone()
}

fn validate_cstring(value &string) ! { if value.contains('\x00') { return invalid_input_error() } }

pub fn spawn_posix_spawn(program &string, args &[]string, directory &string, environment &Environment, input_mode Stdio, output_mode Stdio, error_mode Stdio, kill_on_drop bool, kernel &arc.Arc[Kernel]) !Child {
	resolved := resolved_program(program, directory, environment, kernel)
	validate_cstring(&resolved)!
	validate_cstring(program)!
	validate_cstring(directory)!
	mut argv := [program.clone()]
	for arg in args {
		validate_cstring(arg)!
		argv << arg.clone()
	}
	for pair in environment.values {
		value := '${pair.key}=${pair.value}'
		validate_cstring(&value)!
	}
	mut input_read := empty_fd(kernel)
	mut input_write := empty_fd(kernel)
	match input_mode {
		.piped { input_read, input_write = create_pipe(kernel)! }
		.null_device { input_read = open_dev_null(false, kernel)! }
		.inherit {}
	}
	mut output_read := empty_fd(kernel)
	mut output_write := empty_fd(kernel)
	match output_mode {
		.piped { output_read, output_write = create_pipe(kernel)! }
		.null_device { output_write = open_dev_null(true, kernel)! }
		.inherit {}
	}
	mut error_read := empty_fd(kernel)
	mut error_write := empty_fd(kernel)
	match error_mode {
		.piped { error_read, error_write = create_pipe(kernel)! }
		.null_device { error_write = open_dev_null(true, kernel)! }
		.inherit {}
	}
	mut attr := SpawnResource{ id: kernel.get().attr_init()!, kernel: kernel.clone() }
	mut actions := SpawnResource{ id: kernel.get().actions_init()!, actions: true, kernel: kernel.clone() }
	// Rust ignores SIGPIPE before main; ignored dispositions survive exec. Reset
	// SIGPIPE to SIG_DFL while preserving the parent's deliberately blocked mask.
	mut defaults := kernel.get().empty_signal_set()!
	kernel.get().add_sigpipe(mut defaults)!
	kernel.get().attr_sigdefault(attr.id, &defaults)!
	kernel.get().attr_flags(attr.id, true, true)!
	posix_spawnattr_setexceptionports_np(kernel, attr.id, ExceptionPorts{})!
	posix_spawn_file_actions_addchdir_np(kernel, actions.id, directory)!
	// CLOEXEC_DEFAULT requires explicit inherit actions even for stdin/out/err,
	// otherwise a child's first open() may silently reuse descriptor 0, 1 or 2.
	child_fds := [input_read.raw(), output_write.raw(), error_write.raw()]
	modes := [input_mode, output_mode, error_mode]
	for i, fd in child_fds {
		if fd >= 0 { kernel.get().dup2_action(actions.id, fd, i)! }
		if fd >= 0 || modes[i] == .inherit {
			posix_spawn_file_actions_addinherit_np(kernel, actions.id, i)!
		}
	}
	pid := kernel.get().spawnp(&resolved, &argv, environment, actions.id, attr.id)!
	attr.close()
	actions.close()
	kernel.get().adopt(pid, kill_on_drop)!
	mut child := Child{ pid: pid, kernel: kernel.clone(), kill_when_dropped: kill_on_drop, input: input_write, output_fd: output_read, error_fd: error_read }
	for fd in [child.stdin_fd(), child.stdout_fd(), child.stderr_fd()] {
		if fd >= 0 { kernel.get().configure_async(fd)! }
	}
	return child
}

// Zero means success; every other value is a raw OS error, not errno.
pub fn cvt_nz(code int) ! { if code != 0 { return error_with_code('OS error ${code}', code) } }

pub fn invalid_input_error() IError {
	return error('invalid argument: path or argument contains null byte')
}

fn resolve_relative_program(program &string, directory &string, kernel &arc.Arc[Kernel]) string {
	joined := if program.starts_with('/') {
		program.clone()
	} else {
		directory.trim_right('/') + '/' + *program
	}
	resolved := kernel.get().absolute(&joined) or { program.clone() }
	return resolved
}
