// vtest vflags: -ownership
module nativekernel

import json2
import sync.arc

struct Trace {
mut:
	files map[string]string
	removed []string
	created []string
	errors []string
	notifications int
}
struct TestFs { trace arc.Arc[Trace] }
fn (fs &TestFs) is_dir(path &string) bool {
	for file, _ in fs.trace.get().files { if file.starts_with(*path + '/') { return true } }
	return false
}
fn (fs &TestFs) load(path &string) !string { if value := fs.trace.get().files[*path] { return value.clone() }; return error('not found') }
fn (fs &TestFs) read_dir(path &string) ![]DirectoryEntry {
	mut found := []DirectoryEntry{}
	for file, _ in fs.trace.get().files {
		if file.starts_with(*path + '/') {
			rest := file[path.len + 1..]
			name := rest.all_before('/')
			found << DirectoryEntry{path: '${*path}/${name}'}
		}
	}
	if found.len == 0 { return error('missing directory') }
	return found
}
fn (fs &TestFs) create_dir(path &string) ! { mut trace := unsafe { fs.trace.get() }; trace.created << path.clone() }
fn (fs &TestFs) atomic_write(path string, content string) ! { mut trace := unsafe { fs.trace.get() }; trace.files[path] = content }
fn (fs &TestFs) remove_file(path &string) ! { mut trace := unsafe { fs.trace.get() }; trace.files.delete(*path); trace.removed << path.clone() }

struct ProcessMock { killed arc.Atomic[int] released arc.Atomic[int] success bool failure bool }
fn (process &ProcessMock) id() int { return 42 }
fn (process &ProcessMock) next_output() OutputLine { return OutputLine{done: true} }
fn (process &ProcessMock) wait_status() !ExitStatus { if process.failure { return error('wait failed') }; return ExitStatus{success: process.success, debug: 'exit status: 1'} }
fn (process &ProcessMock) kill() ! { process.killed.add(1) }
fn (process &ProcessMock) close() { process.released.add(1) }

struct SessionMock { trace arc.Arc[Trace] }
fn (session &SessionMock) kernel_errored(message &string) { mut trace := unsafe { session.trace.get() }; trace.errors << message.clone() }
fn (session &SessionMock) notify() { mut trace := unsafe { session.trace.get() }; trace.notifications++ }

struct SinkMock { closed arc.Atomic[int] }
fn (sink &SinkMock) send(message string) ! { if sink.closed.load() > 0 { return error('closed') } }
fn (sink &SinkMock) close_channel() { sink.closed.add(1) }
struct SocketMock { closed arc.Atomic[int] }
fn (socket &SocketMock) close() { socket.closed.add(1) }

struct TestHost {
mut:
	port int = 9000
	uuid_counter int
	commands []Command
	steps []string
	logs []string
	log_tasks []LogTask
	status_tasks []StatusTask
	killed arc.Atomic[int] = arc.new_atomic(0)
	released arc.Atomic[int] = arc.new_atomic(0)
	sockets_closed arc.Atomic[int] = arc.new_atomic(0)
	channels_closed arc.Atomic[int] = arc.new_atomic(0)
	prefix ?string
	python PythonPrefix
	directories []string
}
fn (mut host TestHost) reserve_ephemeral_port(ip &string) !u16 { assert *ip == '127.0.0.1'; host.port++; return u16(host.port) }
fn (mut host TestHost) runtime_dir() string { return '/run/jupyter' }
fn (mut host TestHost) data_dirs() []string { return host.directories.clone() }
fn (mut host TestHost) environment(name &string) ?string { if value := host.prefix { return value.clone() }; return none }
fn (mut host TestHost) python_prefix() !PythonPrefix { return PythonPrefix{success: host.python.success, stdout: host.python.stdout.clone()} }
fn (mut host TestHost) uuid() string { host.uuid_counter++; return 'uuid-${host.uuid_counter}' }
fn (mut host TestHost) spawn_process(command Command, piped_stdin bool, piped_stdout bool, piped_stderr bool) !ProcessApi {
	assert piped_stdin && piped_stdout && piped_stderr
	host.commands << command
	return ProcessMock{killed: host.killed.clone(), released: host.released.clone(), success: true}
}
fn (mut host TestHost) connect_iopub(info &ConnectionInfo, topic &string, session_id &string) !Socket { assert *topic == ''; assert info.stdin_port == 9001 && info.iopub_port == 9005; host.steps << 'iopub'; return own_socket(SocketMock{closed: host.sockets_closed.clone()}) }
fn (mut host TestHost) connect_control(info &ConnectionInfo, session_id &string) !Socket { host.steps << 'control'; return own_socket(SocketMock{closed: host.sockets_closed.clone()}) }
fn (mut host TestHost) peer_identity(session_id &string) !string { host.steps << 'identity'; return 'peer-${*session_id}' }
fn (mut host TestHost) connect_shell(info &ConnectionInfo, session_id &string, identity string) !Socket { assert identity == 'peer-uuid-2'; host.steps << 'shell'; return own_socket(SocketMock{closed: host.sockets_closed.clone()}) }
fn (mut host TestHost) connect_stdin(info &ConnectionInfo, session_id &string, identity string) !Socket { assert identity == 'peer-uuid-2'; host.steps << 'stdin'; return own_socket(SocketMock{closed: host.sockets_closed.clone()}) }
fn (mut host TestHost) start_kernel_tasks(session arc.Arc[Session], iopub Socket, shell Socket, control Socket, stdin_socket Socket) !(Sender, Sender) {
	host.steps << 'start'
	drop_owned(iopub)
	drop_owned(shell)
	drop_owned(control)
	drop_owned(stdin_socket)
	drop_owned(session)
	return Sender{channel: arc.new(Channel{api: SinkMock{closed: host.channels_closed.clone()}})}, Sender{channel: arc.new(Channel{api: SinkMock{closed: host.channels_closed.clone()}})}
}
fn (mut host TestHost) spawn_logs(task LogTask) { host.log_tasks << task }
fn (mut host TestHost) spawn_status(task StatusTask) { host.status_tasks << task }
fn (mut host TestHost) log(level LogLevel, message &string) { host.logs << '${level}: ${*message}' }

fn spec() LocalKernelSpecification { return LocalKernelSpecification{name: 'python', path: '/kernels/python', kernelspec: JupyterKernelspec{argv: ['python', '-f', '{connection_file}'], env: {'KEY': 'value'}}} }

fn test_kernelspec_command_validation_and_identity() {
	value := spec()
	path := '/run/connection.json'
	command := value.command(&path) or { panic(err) }
	assert command.program == 'python' && command.args == ['-f', path]
	assert command.env['KEY'] == 'value'
	other := LocalKernelSpecification{name: value.name.clone(), path: value.path.clone(), kernelspec: JupyterKernelspec{argv: ['different']}}
	assert value.equals(&other)
	for argv in [ []string{}, ['python'], ['python', '--file={connection_file}'] ] {
		bad := LocalKernelSpecification{name: 'bad', kernelspec: JupyterKernelspec{argv: argv.clone()}}
		bad.command(&path) or { assert err.msg().contains('kernelspec bad'); continue }
		assert false
	}
}

fn test_kernel_setup_handshake_state_and_cleanup() {
	trace := arc.new(Trace{})
	fs := arc.new(SharedFilesystem{api: TestFs{trace: trace.clone()}})
	session := arc.new(Session{api: SessionMock{trace: trace.clone()}})
	mut host := TestHost{}
	{
		mut kernel := new_kernel(spec(), 8, '/project', fs.clone(), session.clone(), mut host) or { panic(err) }
		assert host.steps == ['iopub', 'control', 'identity', 'shell', 'stdin', 'start']
		assert host.commands[0].cwd == '/project'
		assert host.commands[0].args == ['-f', '/run/jupyter/kernel-zed-8.json']
		content := trace.get().files['/run/jupyter/kernel-zed-8.json'] or { panic('missing connection') }
		info := json2.decode[ConnectionInfo](content) or { panic(err) }
		assert info.key == 'uuid-1' && info.shell_port == 9004
		assert *kernel.working_directory() == '/project'
		kernel.set_execution_state(.busy)
		assert *kernel.execution_state() == .busy
		kernel.set_kernel_info(KernelInfoReply{implementation: 'python'})
		assert (kernel.kernel_info() or { panic('info') }).implementation == 'python'
		sender := kernel.request_tx()
		sender.send('message') or { panic(err) }
		kernel.force_shutdown() or { panic(err) }
		sender.send('closed') or { assert err.msg() == 'closed' }
	}
	assert trace.get().removed == ['/run/jupyter/kernel-zed-8.json']
	assert host.killed.load() == 2
	for host.status_tasks.len > 0 { task := host.status_tasks.pop(); task.run(mut host) }
	for host.log_tasks.len > 0 { task := host.log_tasks.pop(); task.run(mut host) }
	assert trace.get().notifications == 0
	assert host.released.load() == 1 && host.sockets_closed.load() == 4
}

fn test_process_failure_notifies_once_and_success_does_not() {
	trace := arc.new(Trace{})
	session := arc.new(Session{api: SessionMock{trace: trace.clone()}})
	mut host := TestHost{}
	for success in [false, true] {
		process := arc.new(own_process(ProcessMock{killed: host.killed.clone(), released: host.released.clone(), success: success}))
		task := StatusTask{process: process, session: session.clone(), cancelled: arc.new_atomic(false)}
		task.run(mut host)
	}
	assert trace.get().notifications == 1
	assert trace.get().errors[0].contains('exit status: 1')
	process := arc.new(own_process(ProcessMock{killed: host.killed.clone(), released: host.released.clone(), failure: true}))
	task := StatusTask{process: process, session: session.clone(), cancelled: arc.new_atomic(false)}
	task.run(mut host)
	assert trace.get().notifications == 2 && trace.get().errors[1].contains('wait failed')
}

fn test_discovery_conda_python_invalid_entries_and_missing_directories() {
	json := '{"display_name":"Python","language":"python","argv":["python","{connection_file}"]}'
	trace := arc.new(Trace{files: {'/system/kernels/python/kernel.json': json.clone(), '/conda/share/jupyter/kernels/python/kernel.json': json.clone(), '/python/share/jupyter/kernels/bad/kernel.json': 'invalid'}})
	fs := arc.new(SharedFilesystem{api: TestFs{trace: trace.clone()}})
	mut host := TestHost{directories: ['/missing', '/system'], prefix: '/conda', python: PythonPrefix{success: true, stdout: '/python\n'.bytes()}}
	kernels := local_kernel_specifications(fs.clone(), mut host) or { panic(err) }
	assert kernels.len == 2 && kernels[0].name == 'python' && kernels[1].name == 'python'
	read_kernelspec_at('/', &fs) or { assert err.msg().starts_with('Invalid kernelspec directory') }
	read_kernelspec_at('/missing', &fs) or { assert err.msg().starts_with('Not a directory') }
}
