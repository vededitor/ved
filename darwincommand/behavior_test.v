// vtest vflags: -ownership
module darwincommand

import sync.arc

struct Counters {
	sequence             arc.Atomic[int]
	closed               arc.Atomic[int]
	cloexec              arc.Atomic[int]
	attributes_destroyed arc.Atomic[int]
	actions_destroyed    arc.Atomic[int]
	spawned              arc.Atomic[int]
	released             arc.Atomic[int]
	killed               arc.Atomic[int]
	environments         arc.Atomic[int]
	inherit_mask         arc.Atomic[int]
	flags                arc.Atomic[int]
}

fn counters() Counters {
	return Counters{ sequence: arc.new_atomic(10), closed: arc.new_atomic(0), cloexec: arc.new_atomic(0), attributes_destroyed: arc.new_atomic(0), actions_destroyed: arc.new_atomic(0), spawned: arc.new_atomic(0), released: arc.new_atomic(0), killed: arc.new_atomic(0), environments: arc.new_atomic(0), inherit_mask: arc.new_atomic(0), flags: arc.new_atomic(0) }
}

struct FixtureKernel {
	counts               Counters
	fail                 string
	expected_program     string = 'echo'
	expected_environment Environment
}

fn (kernel &FixtureKernel) environment() []EnvPair {
	kernel.counts.environments.add(1)
	return [EnvPair{ key: 'KEEP', value: 'yes' }, EnvPair{ key: 'REMOVE', value: 'old' }]
}

fn (kernel &FixtureKernel) absolute(value &string) !string {
	return '/absolute/' + value.trim_left('./').replace('/./', '/')
}

fn (kernel &FixtureKernel) which(program &string, search_path &string, _ &string) !string {
	return *search_path + '/' + *program
}

fn (kernel &FixtureKernel) pipe() ![2]int {
	start := kernel.counts.sequence.load()
	kernel.counts.sequence.add(2)
	return [start, start + 1]!
}

fn (kernel &FixtureKernel) set_cloexec(_ int) ! {
	kernel.counts.cloexec.add(1)
	if kernel.fail == 'cloexec' { return error('ioctl failed') }
}

fn (kernel &FixtureKernel) open_null(_ bool, cloexec bool) !int {
	assert cloexec
	start := kernel.counts.sequence.load()
	kernel.counts.sequence.add(1)
	return start
}

fn (kernel &FixtureKernel) close(_ int) { kernel.counts.closed.add(1) }

fn (kernel &FixtureKernel) attr_init() !u64 { return 100 }

fn (kernel &FixtureKernel) actions_init() !u64 {
	if kernel.fail == 'actions' { return error('actions init failed') }
	return 200
}

fn (kernel &FixtureKernel) attr_destroy(_ u64) { kernel.counts.attributes_destroyed.add(1) }

fn (kernel &FixtureKernel) actions_destroy(_ u64) { kernel.counts.actions_destroyed.add(1) }

fn (kernel &FixtureKernel) empty_signal_set() !SignalSet { return SignalSet{} }

fn (kernel &FixtureKernel) add_sigpipe(mut set SignalSet) ! { set.sigpipe = true }

fn (kernel &FixtureKernel) attr_sigdefault(_ u64, set &SignalSet) ! {
	assert set.sigpipe
}

fn (kernel &FixtureKernel) attr_flags(_ u64, cloexec bool, sigdef bool) ! {
	assert cloexec && sigdef
	kernel.counts.flags.add(1)
}

fn (kernel &FixtureKernel) exception_ports(_ u64, ports ExceptionPorts) ! {
	assert ports.all_exceptions && ports.port == 0 && ports.default_behavior && ports.no_thread_state
}

fn (kernel &FixtureKernel) chdir_action(_ u64, _ &string) ! {
	if kernel.fail == 'chdir' { return error('chdir failed') }
}

fn (kernel &FixtureKernel) inherit_action(_ u64, fd int) ! {
	kernel.counts.inherit_mask.add(1 << fd)
}

fn (kernel &FixtureKernel) dup2_action(_ u64, from int, to int) ! {
	assert from >= 10 && to >= 0 && to <= 2
}

fn (kernel &FixtureKernel) spawnp(program &string, argv &[]string, environment &Environment, _ u64, _ u64) !u32 {
	assert *program == kernel.expected_program
	assert argv.len > 0 && argv[0].len > 0
	assert *environment == kernel.expected_environment
	if kernel.fail == 'spawn' { return error('spawn failed') }
	kernel.counts.spawned.add(1)
	return 42
}

fn (kernel &FixtureKernel) adopt(pid u32, _ bool) ! {
	assert pid == 42
}

fn (kernel &FixtureKernel) configure_async(_ int) ! {
	if kernel.fail == 'async' { return error('async failed') }
}

fn (kernel &FixtureKernel) kill(_ u32) ! { kernel.counts.killed.add(1) }

fn (kernel &FixtureKernel) try_status(_ u32) !PollStatus { return PollStatus{} }

fn (kernel &FixtureKernel) wait(_ u32) !ExitStatus { return ExitStatus{} }

fn (kernel &FixtureKernel) read_outputs(stdout_fd int, stderr_fd int) !OutputBuffers {
	assert stdout_fd >= 10 && stderr_fd >= 10
	return OutputBuffers{ stdout: 'out'.bytes(), stderr: 'err'.bytes() }
}

fn (kernel &FixtureKernel) release_child(_ u32, kill_on_drop bool) {
	kernel.counts.released.add(1)
	if kill_on_drop { kernel.counts.killed.add(1) }
}

fn exercise_default_child(kernel &arc.Arc[Kernel], counts &Counters) {
	program := 'echo'
	mut command := new_command(&program)
	mut child := command.spawn(kernel) or { panic(err) }
	assert child.id() == 42 && child.stdin_fd() >= 10 && child.stdout_fd() >= 10 && child.stderr_fd() >= 10
	assert counts.closed.load() == 3
	assert !(child.try_status() or { panic(err) }).ready
	status := child.status() or { panic(err) }
	assert status.success() && counts.closed.load() == 4
}

fn test_default_pipes_environment_fastpath_and_cleanup() {
	counts := counters()
	kernel := arc.new(Kernel(FixtureKernel{ counts: counts.clone() }))
	exercise_default_child(&kernel, &counts)
	assert counts.closed.load() == 6
	assert counts.cloexec.load() == 6
	assert kernel.strong_count() == 1
	assert counts.environments.load() == 0 && counts.released.load() == 1
	assert counts.inherit_mask.load() == 7 && counts.flags.load() == 1
	assert counts.attributes_destroyed.load() == 1 && counts.actions_destroyed.load() == 1
}

fn test_environment_overlay_remove_clear_and_path_resolution() {
	counts := counters()
	env := Environment{ inherited: false, values: [EnvPair{ key: 'KEEP', value: 'yes' },
		EnvPair{ key: 'PATH', value: '/custom' }, EnvPair{ key: 'SET', value: 'new' }] }
	kernel := arc.new(Kernel(FixtureKernel{ counts: counts.clone(), expected_program: '/custom/echo', expected_environment: env }))
	program := 'echo'
	mut command := new_command(&program)
	key := 'SET'
	value := 'new'
	remove := 'REMOVE'
	path_key := 'PATH'
	path_value := '/custom'
	command.env(&key, &value).env_remove(&remove).env(&path_key, &path_value)
	command.stdin(.inherit).stdout(.inherit).stderr(.inherit)
	child := command.spawn(&kernel) or { panic(err) }
	assert child.id() == 42 && counts.environments.load() == 1
	assert counts.inherit_mask.load() == 7 && counts.closed.load() == 0
	command.env_clear().env(&key, &value).env_remove(&key)
	assert command.environment.len == 0 && command.clear_environment
}

fn test_relative_program_and_output_default_stdin_null() {
	counts := counters()
	kernel := arc.new(Kernel(FixtureKernel{ counts: counts.clone(), expected_program: '/absolute/work/tool' }))
	program := './tool'
	mut command := new_command(&program)
	directory := 'work'
	command.current_dir(&directory)
	output := command.output(&kernel) or { panic(err) }
	assert output.status.success() && output.stdout.bytestr() == 'out' && output.stderr.bytestr() == 'err'
	assert (command.stdin_cfg or { Stdio.inherit }) == Stdio.null_device && (command.stdout_cfg or { Stdio.inherit }) == Stdio.piped
	assert counts.cloexec.load() == 4 && counts.closed.load() == 5 && counts.released.load() == 1
}

fn test_pipe_failure_closes_both_raw_descriptors() {
	counts := counters()
	kernel := arc.new(Kernel(FixtureKernel{ counts: counts.clone(), fail: 'cloexec' }))
	mut message := ''
	_, _ := create_pipe(&kernel) or {
		message = err.msg()
		empty_fd(&kernel), empty_fd(&kernel)
	}
	assert message == 'ioctl failed' && counts.closed.load() == 2
	assert counts.spawned.load() == 0
}

fn failed_spawn(kernel &arc.Arc[Kernel]) string {
	program := 'echo'
	mut command := new_command(&program)
	command.kill_on_drop(true)
	child := command.spawn(kernel) or { return err.msg() }
	return child.id().str()
}

fn test_spawn_and_async_failure_release_owned_resources() {
	counts := counters()
	kernel := arc.new(Kernel(FixtureKernel{ counts: counts.clone(), fail: 'spawn' }))
	assert failed_spawn(&kernel) == 'spawn failed'
	assert counts.closed.load() == 6 && counts.actions_destroyed.load() == 1 && counts.attributes_destroyed.load() == 1
	other := counters()
	failing_async := arc.new(Kernel(FixtureKernel{ counts: other.clone(), fail: 'async' }))
	assert failed_spawn(&failing_async) == 'async failed'
	assert other.closed.load() == 6 && other.released.load() == 1 && other.killed.load() == 1
}

fn test_invalid_null_argument_fails_before_opening_descriptors_and_raw_errors() {
	counts := counters()
	kernel := arc.new(Kernel(FixtureKernel{ counts: counts.clone() }))
	program := 'echo'
	mut command := new_command(&program)
	argument := 'bad\x00argument'
	command.arg(&argument)
	mut failed := false
	_ := command.spawn(&kernel) or {
		failed = true
		Child{ kernel: kernel.clone(), input: empty_fd(&kernel), output_fd: empty_fd(&kernel), error_fd: empty_fd(&kernel) }
	}
	assert failed && counts.sequence.load() == 10 && counts.spawned.load() == 0
	cvt_nz(0) or { panic(err) }
	mut raw := 0
	cvt_nz(37) or { raw = err.code() }
	assert raw == 37
}

fn (counts &Counters) clone() Counters {
	return Counters{ sequence: counts.sequence.clone(), closed: counts.closed.clone(), cloexec: counts.cloexec.clone(), attributes_destroyed: counts.attributes_destroyed.clone(), actions_destroyed: counts.actions_destroyed.clone(), spawned: counts.spawned.clone(), released: counts.released.clone(), killed: counts.killed.clone(), environments: counts.environments.clone(), inherit_mask: counts.inherit_mask.clone(), flags: counts.flags.clone() }
}
