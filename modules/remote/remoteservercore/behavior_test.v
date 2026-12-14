module remoteservercore

import sync.arc
import json2 as json

struct TestState {
mut:
	files                map[string]string
	sizes                map[string]u64
	removed              []string
	renamed              []string
	created              []string
	file_closes          []string
	stream_closes        []string
	listener_closes      []string
	channel_closes       []string
	written              []string
	flushed              []string
	commands             []ProcessCommand
	exec_codes           []int
	processes            []ProcessInfo
	kill_ok              bool = true
	process_running      bool = true
	existing_after_spawn bool = true
	spawned              bool
	slept                i64
	lines                []string
	logs                 []string
	ready                []Ready
	jobs                 []Job
	logger               []MultiWrite
	formatters           []LogFormatter
	panic_hooks          []PanicHook
	observers            []NodeObserver
	projects             []arc.Arc[ProjectOwner]
	crash_handlers       []CrashHandler
	quit_senders         []arc.Arc[ChannelOwner]
	retained_channels    []arc.Arc[ChannelOwner]
	settings_values      []Envelope
	settings_fail        bool
	settings_applied     []string
	refreshes            int
	node_settings        NodeSettings
	node_options         []NodeBinaryOptions
	proxy                ?string
	env_proxy            ?string
	frames               [][]u8
	read_bytes           [][]u8
	envelopes            []Envelope
	outgoing_messages    []Envelope
	fail_bind            string
	remove_fail          string
	file_write_fail      bool
	flush_fail           bool
	channel_send_fail    bool
	shutdowns            int
	quits                int
	cancellations        int
	project_releases     int
	panic_releases       int
	panic_calls          int
}

struct TestFs {
	state arc.Arc[TestState]
}

struct TestFile {
	state arc.Arc[TestState]
	path  string
}

fn (file &TestFile) close() {
	mut state := unsafe { file.state.get() }
	state.file_closes << file.path.clone()
}

fn (file &TestFile) metadata() !Metadata {
	return Metadata{ size: file.state.get().sizes[file.path] }
}

fn (file &TestFile) write_all(bytes &[]u8) ! {
	mut state := unsafe { file.state.get() }
	if state.file_write_fail { return error('write') }
	state.written << bytes.bytestr()
	state.sizes[file.path] += u64(bytes.len)
}

fn (file &TestFile) flush() ! {
	mut state := unsafe { file.state.get() }
	if state.flush_fail { return error('flush') }
	state.flushed << file.path.clone()
}

fn (fs &TestFs) metadata(path &string) !Metadata {
	if *path !in fs.state.get().sizes { return error_with_code('missing', 2) }
	return Metadata{ size: fs.state.get().sizes[*path] }
}

fn (fs &TestFs) open_append(path &string) !FileOwner {
	return own_file(TestFile{ state: fs.state.clone(), path: path.clone() })
}

fn (fs &TestFs) remove_file(path &string) ! {
	mut state := unsafe { fs.state.get() }
	if *path == state.remove_fail { return error_with_code('denied', 13) }
	state.removed << *path
	state.files.delete(*path)
	state.sizes.delete(*path)
}

fn (fs &TestFs) rename(from &string, to &string) ! {
	mut state := unsafe { fs.state.get() }
	state.renamed << '${*from}->${*to}'
	state.sizes[*to] = state.sizes[*from]
	state.sizes.delete(*from)
}

fn (fs &TestFs) create_dir_all(path &string) ! {
	mut state := unsafe { fs.state.get() }
	state.created << *path
}

fn (fs &TestFs) read_text(path &string) !string {
	return fs.state.get().files[*path] or { return error_with_code('missing', 2) }
}

fn (fs &TestFs) read_bytes(path &string) ![]u8 { return fs.read_text(path)!.bytes() }

fn (fs &TestFs) write_text(path &string, contents &string) ! {
	mut state := unsafe { fs.state.get() }
	state.files[*path] = contents.clone()
}

fn (fs &TestFs) exists(path &string) bool {
	return *path in fs.state.get().files || fs.state.get().spawned && fs.state.get().existing_after_spawn && path.ends_with('.sock')
}

fn (fs &TestFs) read_dir(path &string) ![]string {
	mut names := []string{}
	for name in fs.state.get().files.keys() { if parent_path(name) == *path { names << name } }
	names.sort()
	return names
}

fn (fs &TestFs) remove_dir_all(path &string) ! {
	mut state := unsafe { fs.state.get() }
	state.removed << *path
}

struct TestProcess {
	state arc.Arc[TestState]
}

fn (process &TestProcess) pid() u32 { return 44 }

fn (process &TestProcess) current_exe() !string { return '/bin/server' }

fn (process &TestProcess) environment(name string) ?string {
	if name == 'PATH' { return '/a:/b' }
	return none
}

fn (process &TestProcess) set_current_dir(path &string) ! {
	mut state := unsafe { process.state.get() }
	state.created << *path
}

fn (process &TestProcess) home_dir() string { return '/home/test' }

fn (process &TestProcess) read_remote_command() !RemoteCommand {
	return RemoteCommand{ program: 'script', working_dir: '~/work' }
}

fn (process &TestProcess) exec(command &ProcessCommand) IError {
	mut state := unsafe { process.state.get() }
	state.commands << command.clone()
	if state.exec_codes.len == 0 { return error_with_code('exec', 2) }
	code := state.exec_codes[0]
	state.exec_codes.delete(0)
	return error_with_code('exec', code)
}

fn (process &TestProcess) spawn(command &ProcessCommand) ! {
	mut state := unsafe { process.state.get() }
	state.commands << command.clone()
	state.spawned = true
}

fn (process &TestProcess) command_success(command &ProcessCommand) !bool {
	mut state := unsafe { process.state.get() }
	state.commands << command.clone()
	return state.process_running
}

fn (process &TestProcess) processes(with_executable bool) []ProcessInfo {
	return process.state.get().processes.clone()
}

fn (process &TestProcess) kill(pid u32) bool { return process.state.get().kill_ok }

fn (process &TestProcess) sleep_ms(milliseconds i64) {
	mut state := unsafe { process.state.get() }
	state.slept += milliseconds
}

fn (process &TestProcess) now_ms() i64 { return process.state.get().slept }

fn (process &TestProcess) parallelism() ?int { return 5 }

fn (process &TestProcess) print_line(line string) {
	mut state := unsafe { process.state.get() }
	state.lines << line
}

fn (process &TestProcess) log(level string, message string) {
	mut state := unsafe { process.state.get() }
	state.logs << '${level}:${message}'
}

struct TestStream {
	state arc.Arc[TestState]
	name  string
}

fn (stream &TestStream) close() {
	mut state := unsafe { stream.state.get() }
	state.stream_closes << stream.name.clone()
}

fn (stream &TestStream) read(maximum int) ![]u8 {
	mut state := unsafe { stream.state.get() }
	if state.read_bytes.len == 0 { return []u8{} }
	value := state.read_bytes[0].clone()
	state.read_bytes.delete(0)
	return value
}

fn (stream &TestStream) write_all(bytes &[]u8) ! {
	mut state := unsafe { stream.state.get() }
	state.written << bytes.bytestr()
}

fn (stream &TestStream) flush() ! {
	mut state := unsafe { stream.state.get() }
	state.flushed << stream.name.clone()
}

struct TestListener {
	state arc.Arc[TestState]
	name  string
}

fn (listener &TestListener) close() {
	mut state := unsafe { listener.state.get() }
	state.listener_closes << listener.name.clone()
}

fn (listener &TestListener) accept() !StreamOwner {
	return own_stream(TestStream{ state: listener.state.clone(), name: listener.name.clone() })
}

struct TestChannelState {
mut:
	values []Envelope
}

struct TestChannel {
	state arc.Arc[TestState]
	inner arc.Arc[TestChannelState]
	name  string
}

fn (channel &TestChannel) close() {
	mut state := unsafe { channel.state.get() }
	state.channel_closes << channel.name.clone()
}

fn (channel &TestChannel) send(message &Envelope) ! {
	if channel.state.get().channel_send_fail { return error('send') }
	mut state := unsafe { channel.inner.get() }
	state.values << message.clone()
}

fn (channel &TestChannel) receive() !ChannelValue {
	mut state := unsafe { channel.inner.get() }
	if state.values.len == 0 { return ChannelValue{ closed: true } }
	value := state.values[0].clone()
	state.values.delete(0)
	return ChannelValue{ message: value }
}

fn mock_channel(state &arc.Arc[TestState], name string, values []Envelope) arc.Arc[ChannelOwner] {
	return arc.new(own_channel(TestChannel{ state: state.clone(), inner: arc.new(TestChannelState{ values: values }), name: name }))
}

struct TestTaskState {
mut:
	jobs []Job
	done bool
}

struct TestTask {
	state arc.Arc[TestState]
	inner arc.Arc[TestTaskState]
}

fn (task &TestTask) cancel() {
	mut inner := unsafe { task.inner.get() }
	if inner.done { return }
	inner.done = true
	for mut job in inner.jobs { job.drop() }
	inner.jobs = []Job{}
	mut state := unsafe { task.state.get() }
	state.cancellations++
}

fn (task &TestTask) result() ! {
	mut inner := unsafe { task.inner.get() }
	if inner.done { return }
	inner.done = true
	for inner.jobs.len > 0 {
		job := inner.jobs.pop()
		job.run()!
	}
}

struct TestProject {
	state arc.Arc[TestState]
}

fn (project &TestProject) release() {
	mut state := unsafe { project.state.get() }
	state.project_releases++
}

struct TestPanicHook {
	state arc.Arc[TestState]
}

fn (hook &TestPanicHook) release() {
	mut state := unsafe { hook.state.get() }
	state.panic_releases++
}

fn (hook &TestPanicHook) call(info &PanicInfo) {
	mut state := unsafe { hook.state.get() }
	state.panic_calls++
}

struct TestRuntime {
	state arc.Arc[TestState]
}

fn (runtime &TestRuntime) bind(path string) !ListenerOwner {
	if path == runtime.state.get().fail_bind { return error('bind') }
	return own_listener(TestListener{ state: runtime.state.clone(), name: path })
}

fn (runtime &TestRuntime) connect(path string) !StreamOwner {
	return own_stream(TestStream{ state: runtime.state.clone(), name: path })
}

fn (runtime &TestRuntime) stdio(which string) !StreamOwner {
	return own_stream(TestStream{ state: runtime.state.clone(), name: which })
}

fn (runtime &TestRuntime) read_frame(stream &StreamOwner) ![]u8 {
	mut state := unsafe { runtime.state.get() }
	if state.frames.len == 0 { return error('eof') }
	bytes := state.frames[0].clone()
	state.frames.delete(0)
	return bytes
}

fn (runtime &TestRuntime) write_frame(stream &StreamOwner, bytes &[]u8) ! {
	stream.borrow().write_all(bytes)!
}

fn (runtime &TestRuntime) read_envelope(stream &StreamOwner) !Envelope {
	mut state := unsafe { runtime.state.get() }
	if state.envelopes.len == 0 { return error('eof') }
	value := state.envelopes[0].clone()
	state.envelopes.delete(0)
	return value
}

fn (runtime &TestRuntime) write_envelope(stream &StreamOwner, envelope &Envelope) ! {
	stream.borrow().write_all(envelope.json.bytes())!
}

fn (runtime &TestRuntime) channel(kind string) ChannelPair {
	inner := arc.new(TestChannelState{
		values: if kind == 'outgoing' {
			runtime.state.get().outgoing_messages.clone()
		} else {
			[]Envelope{}
		}
	})
	return ChannelPair{ sender: arc.new(own_channel(TestChannel{ state: runtime.state.clone(), inner: inner.clone(), name: kind + ':tx' })), receiver: arc.new(own_channel(TestChannel{ state: runtime.state.clone(), inner: inner, name: kind + ':rx' })) }
}

fn (runtime &TestRuntime) spawn(job Job) TaskLease {
	return task_lease(TestTask{ state: runtime.state.clone(), inner: arc.new(TestTaskState{ jobs: [job] }) })
}

fn (runtime &TestRuntime) detach(job Job) {
	mut state := unsafe { runtime.state.get() }
	state.jobs << job
}

fn (runtime &TestRuntime) select_ready(kind SelectKind, timeout_ms i64, channels &[]arc.Arc[ChannelOwner], tasks &[]TaskLease, listeners &[]ListenerOwner) !Ready {
	mut state := unsafe { runtime.state.get() }
	if state.ready.len == 0 { return .timeout }
	ready := state.ready[0]
	state.ready.delete(0)
	return ready
}

fn (runtime &TestRuntime) task_result(task &TaskLease) ! { task.native[0].result()! }

fn (runtime &TestRuntime) register_quit(sender arc.Arc[ChannelOwner]) {
	mut state := unsafe { runtime.state.get() }
	state.quit_senders << sender
}

fn (runtime &TestRuntime) shutdown() {
	mut state := unsafe { runtime.state.get() }
	state.shutdowns++
}

fn (runtime &TestRuntime) quit() {
	mut state := unsafe { runtime.state.get() }
	state.quits++
}

fn (runtime &TestRuntime) proto_client(incoming arc.Arc[ChannelOwner], outgoing arc.Arc[ChannelOwner], name string, is_wsl bool) arc.Arc[ChannelOwner] {
	mut state := unsafe { runtime.state.get() }
	state.retained_channels << incoming
	state.retained_channels << outgoing
	return mock_channel(&runtime.state, 'session', []Envelope{})
}

fn (runtime &TestRuntime) install_proxy_logger(formatter LogFormatter) {
	mut state := unsafe { runtime.state.get() }
	state.formatters << formatter
}

fn (runtime &TestRuntime) install_server_logger(writer MultiWrite, formatter LogFormatter) {
	mut state := unsafe { runtime.state.get() }
	state.logger << writer
	state.formatters << formatter
}

fn (runtime &TestRuntime) serialize_log(record &LogRecord) !string { return json.encode(record) }

fn (runtime &TestRuntime) take_panic_hook() NativePanicHook {
	return TestPanicHook{ state: runtime.state.clone() }
}

fn (runtime &TestRuntime) install_panic_hook(hook PanicHook) {
	mut state := unsafe { runtime.state.get() }
	state.panic_hooks << hook
}

fn (runtime &TestRuntime) should_install_crash_handler(channel ReleaseChannel) bool { return false }

fn (runtime &TestRuntime) start_crash_handler(config &CrashConfig) TaskLease {
	return task_lease(TestTask{ state: runtime.state.clone(), inner: arc.new(TestTaskState{}) })
}

fn (runtime &TestRuntime) force_backtrace() {}

fn (runtime &TestRuntime) thread_pool(threads int, stack_bytes int, name_prefix string) ! {
	assert threads == 3
	assert stack_bytes == 10 * 1024 * 1024
	assert name_prefix == 'RayonWorker'
}

fn (runtime &TestRuntime) load_shell_environment() ! {}

fn (runtime &TestRuntime) initialize(stage InitStage, build &BuildInfo) ! {}

fn (runtime &TestRuntime) create_project(config &ProjectConfig, session arc.Arc[ChannelOwner], node_options arc.Arc[ChannelOwner], shell_ready []arc.Arc[ChannelOwner]) ProjectOwner {
	mut state := unsafe { runtime.state.get() }
	state.retained_channels << session
	state.retained_channels << node_options
	for channel in shell_ready { state.retained_channels << channel.clone() }
	return own_project(TestProject{ state: runtime.state.clone() })
}

fn (runtime &TestRuntime) retain_project(project arc.Arc[ProjectOwner]) {
	mut state := unsafe { runtime.state.get() }
	state.projects << project
}

fn (runtime &TestRuntime) app_run(job Job) ! { job.run()! }

fn (runtime &TestRuntime) register_crash_handler(handler CrashHandler) {
	mut state := unsafe { runtime.state.get() }
	state.crash_handlers << handler
}

fn (runtime &TestRuntime) watch_settings(path string) SettingsWatch {
	return SettingsWatch{ receiver: mock_channel(&runtime.state, 'settings', runtime.state.get().settings_values.clone()), tasks: [runtime.spawn(Job{ kind: .cleanup })] }
}

fn (runtime &TestRuntime) set_server_settings(contents string) ! {
	mut state := unsafe { runtime.state.get() }
	state.settings_applied << contents
	if state.settings_fail { return error('invalid json') }
}

fn (runtime &TestRuntime) observe_node_settings(observer NodeObserver) {
	mut state := unsafe { runtime.state.get() }
	state.observers << observer
}

fn (runtime &TestRuntime) node_settings() NodeSettings {
	return runtime.state.get().node_settings.clone()
}

fn (runtime &TestRuntime) send_node_options(channel &ChannelOwner, options &NodeBinaryOptions) ! {
	mut state := unsafe { runtime.state.get() }
	state.node_options << options.clone()
}

fn (runtime &TestRuntime) proxy_setting() ?string { return runtime.state.get().proxy }

fn (runtime &TestRuntime) parse_proxy_url(value string) !string {
	if !value.contains('://') { return error('url') }
	return value
}

fn (runtime &TestRuntime) environment_proxy() ?string { return runtime.state.get().env_proxy }

fn (runtime &TestRuntime) refresh_windows() {
	mut state := unsafe { runtime.state.get() }
	state.refreshes++
}

fn (runtime &TestRuntime) telemetry_channel() arc.Arc[ChannelOwner] {
	return mock_channel(&runtime.state, 'telemetry', []Envelope{})
}

fn (runtime &TestRuntime) serialize_telemetry(event &Envelope) !string {
	if event.json == 'bad' { return error('serialize') }
	return event.json
}

fn (runtime &TestRuntime) tcp_proxy(address string, timeout_ms u64, command &[]string) ! {}

fn fixture_host() (arc.Arc[TestState], arc.Arc[Host]) {
	state := arc.new(TestState{})
	host := arc.new(Host{ fs: TestFs{ state: state.clone() }, process: TestProcess{ state: state.clone() }, runtime: TestRuntime{ state: state.clone() }, paths: Paths{ config: '/cfg', extensions: '/ext', languages: '/lang', logs: '/logs', temp: '/tmp', hang_traces: '/hang', remote_extensions: '/rext', remote_uploads: '/upload', server_state: '/state', server_binaries: '/bins', wsl_binaries: '/wsl', settings: '/settings.json' }, build: BuildInfo{ channel: .stable, package_version: '1.2.3', os: 'linux', arch: 'x86_64' }, platform: .linux })
	return state, host
}

fn cleanup(state &arc.Arc[TestState]) {
	mut value := unsafe { state.get() }
	for mut job in value.jobs { job.drop() }
	value.jobs = []Job{}
	for mut writer in value.logger { writer.drop() }
	value.logger = []MultiWrite{}
	for mut hook in value.panic_hooks { hook.drop() }
	value.panic_hooks = []PanicHook{}
	for mut observer in value.observers { observer.drop() }
	value.observers = []NodeObserver{}
	for mut project in value.projects { project.drop() }
	value.projects = []arc.Arc[ProjectOwner]{}
	value.formatters = []LogFormatter{}
	value.crash_handlers = []CrashHandler{}
	for mut channel in value.quit_senders { channel.drop() }
	value.quit_senders = []arc.Arc[ChannelOwner]{}
	for mut channel in value.retained_channels { channel.drop() }
	value.retained_channels = []arc.Arc[ChannelOwner]{}
}

fn test_version_output_and_script_path_fallback_order() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	run(&host, Command{ kind: .version })!
	assert value.lines == ['1.2.3']
	assert BuildInfo{ channel: .dev }.version() == 'missing-zed-commit-sha'
	assert script_candidates('run', ?string(':/bin:relative')) == ['./run', '/bin/run', './relative/run']
	assert script_candidates('dir/run', none) == ['./dir/run']
	value.exec_codes = [8, 13, 8, 2]
	descriptor := RemoteCommand{
		program: 'run'
		args:    ['one']
		env:     {
			'PATH': '/a:/b'
			'PWD':  'override'
		}
	}
	assert exec_with_script_fallback(host.get(), &descriptor, ?string('/work')).code() == 2
	assert value.commands.len == 4
	assert value.commands[3].program == '/bin/sh'
	assert value.commands[3].args == ['/b/run', 'one']
	assert value.commands[3].env['PWD'] == 'override'
}

fn test_rotating_log_exact_boundary_and_file_lease_replacement() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.sizes['/logs/server.log'] = remote_server_log_max_bytes - 2
	mut log := open_rotating_log(&host, '/logs/server.log')!
	assert log.write([u8(1), 2])! == 2
	assert value.renamed.len == 0
	log.write([u8(3)])!
	assert value.renamed == ['/logs/server.log->/logs/server.1.log']
	assert value.file_closes == ['/logs/server.log']
	log.drop()
	assert value.file_closes == ['/logs/server.log', '/logs/server.log']
	assert host.strong_count() == 1
	assert state.strong_count() == 4
}

fn test_oversized_existing_log_and_multiwrite_flush_failure_preserves_buffer() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.sizes['/logs/a'] = remote_server_log_max_bytes
	file := open_rotating_log(&host, '/logs/a')!
	assert value.renamed == ['/logs/a->/logs/a.1.log']
	channel := mock_channel(&state, 'log', []Envelope{})
	mut writer := MultiWrite{ file: file, channel: channel.clone() }
	writer.write([u8(65)])!
	value.channel_send_fail = true
	writer.flush() or { assert err.msg() == 'send' }
	assert writer.buffer == [u8(65)]
	value.channel_send_fail = false
	writer.flush()!
	assert writer.buffer.len == 0
	assert channel.get().borrow().receive()!.message.json == 'A'
	writer.drop()
	assert channel.strong_count() == 1
}

fn test_pid_cleanup_spawn_command_and_timeout_boundary() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	paths := server_paths_new(host.get(), 'test')!
	assert paths.pid_file == '/state/test/server.pid'
	value.files[paths.pid_file] = '45\n'
	assert check_pid_file(host.get(), paths.pid_file)!.value == none
	value.files[paths.pid_file] = '45'
	assert check_pid_file(host.get(), paths.pid_file)!.value == none
	assert paths.pid_file in value.removed
	value.files[paths.pid_file] = '44'
	value.processes = [ProcessInfo{ pid: 44 }]
	assert check_pid_file(host.get(), paths.pid_file)!.value? == 44
	spawn_server_windows(host.get(), '/server', &paths)!
	assert value.commands[0].creation_flags == 0x01000008
	value.existing_after_spawn = false
	spawn_server(host.get(), &paths) or { assert err.msg().contains('ready to accept') }
	assert value.slept == 10020
}

fn test_strict_semver_total_order_and_in_use_binary_cleanup() {
	assert is_new_version('1.2.3', '1.2.3')
	assert is_new_version('1.2.3+10', '1.2.3+2')
	assert !is_new_version('1.2.3+2', '1.2.3+02')
	assert is_new_version('18446744073709551615.0.0', '1.2.3')
	assert !is_new_version('18446744073709551616.0.0', '1.2.3')
	assert !is_new_version('1.2.3-01', '1.2.3-0')
	assert !is_new_version('1.2.3+', '1.2.3')
	assert !is_new_version('1.2.3-alpha.9', '1.2.3-alpha.10')
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.files = {
		'/bins/zed-remote-server-stable-1.0.0': ''
		'/bins/zed-remote-server-stable-1.1.0': ''
		'/bins/zed-remote-server-stable-1.2.3': ''
		'/bins/other':                          ''
	}
	value.processes = [ProcessInfo{ pid: 4, executable: '/any/zed-remote-server-stable-1.1.0' }]
	cleanup_old_binaries(host.get())!
	assert value.removed == ['/bins/zed-remote-server-stable-1.0.0']
}

fn test_listener_partial_failure_releases_previous_native_and_job_cancel_captures() {
	state, mut host := fixture_host()
	mut value := unsafe { state.get() }
	value.fail_bind = 'out'
	new_server_listeners(host.get(), 'in', 'out', 'err') or { assert err.msg().contains('stdout') }
	assert value.listener_closes == ['in']
	stream := own_stream(TestStream{ state: state.clone(), name: 'captured' })
	mut task := host.get().runtime.spawn(Job{ kind: .server_logs, hosts: [host.clone()], streams: [stream] })
	assert host.strong_count() == 2
	host.drop()
	assert value.stream_closes.len == 0
	task.drop()
	assert value.stream_closes == ['captured']
	assert value.cancellations == 1
	assert state.strong_count() == 1
}

fn test_server_idle_timeout_closes_listeners_and_requests_shutdown_before_quit() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	listeners := new_server_listeners(host.get(), 'in', 'out', 'err')!
	logs := mock_channel(&state, 'logs', []Envelope{})
	mut session := start_server(&host, listeners, logs, false)
	job := value.jobs.pop()
	job.run()!
	assert value.shutdowns == 1 && value.quits == 1
	assert value.listener_closes == ['in', 'out', 'err']
	session.drop()
	cleanup(&state)
	assert host.strong_count() == 1
}

fn test_handle_io_releases_both_streams_on_read_failure() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.frames = [[u8(65), 66]]
	reader := own_stream(TestStream{ state: state.clone(), name: 'reader' })
	writer := own_stream(TestStream{ state: state.clone(), name: 'writer' })
	handle_io(host.get(), reader, writer, 'stdin') or { assert err.msg() == 'failed to read message from stdin: eof' }
	assert (value.written == ['AB']) && (value.flushed == ['writer'])
	assert value.stream_closes == ['reader', 'writer']
	assert state.strong_count() == 4
}

fn test_settings_watcher_cancellation_and_reusable_node_observer() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.settings_values = [Envelope{ json: 'initial' }, Envelope{ json: 'later' }]
	session := mock_channel(&state, 'session', []Envelope{})
	mut options := initialize_settings(&host, session.clone())
	assert value.settings_applied == ['initial']
	assert value.jobs.len == 1
	value.node_settings = NodeSettings{ ignore_system_version: true, path: '~/node/bin/node' }
	first := value.observers[0].changed()?
	assert !first.allow_path_lookup && first.allow_binary_download
	assert first.use_paths?.npm == '/home/test/node/bin/npm'
	assert value.observers[0].changed() == none
	value.node_settings = NodeSettings{ path: 'node', npm_path: '~/custom/npm' }
	assert value.observers[0].changed()?.use_paths?.npm == '/home/test/custom/npm'
	assert value.node_options.len == 2
	value.settings_fail = true
	job := value.jobs.pop()
	job.run()!
	assert value.refreshes == 1
	assert session.get().borrow().receive()!.message.kind == 'Toast'
	assert value.cancellations == 1
	options.drop()
	cleanup(&state)
	assert host.strong_count() == 1
}

fn test_weak_crash_handler_rejects_after_project_release() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.files = {
		'/logs/zed-old.panic': 'panic'
		'/logs/other.panic':   'keep'
		'/logs/a.dmp':         'bytes'
		'/logs/a.json':        'metadata'
		'/logs/orphan.dmp':    'unpaired'
	}
	mut project := arc.new(own_project(TestProject{ state: state.clone() }))
	session := mock_channel(&state, 'session', []Envelope{})
	handler := CrashHandler{ host: host.clone(), project: project.downgrade(), session: session }
	crashes := handler.handle()!
	assert crashes.len == 1 && crashes[0].metadata == 'metadata'
	assert '/logs/zed-old.panic' in value.removed
	assert '/logs/other.panic' !in value.removed
	project.drop()
	assert value.project_releases == 1
	handler.handle() or { assert err.msg() == 'project has been destroyed' }
}

fn test_logger_callbacks_retain_owner_format_records_and_chain_panic_hook() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	mut receiver := init_logging_server(&host, '/logs/server.log')!
	line := value.formatters[0].format(LogRecord{ message: 'hello' })!.bytestr()
	assert line.contains('(remote server) hello') && line.ends_with('\n')
	value.panic_hooks[0].call(&PanicInfo{ backtrace: 'trace' })
	assert value.panic_calls == 1
	assert value.logs.last() == "error:thread '<unnamed>' panicked at <unknown>:\nBox<Any>\ntrace"
	receiver.drop()
	cleanup(&state)
	assert value.panic_releases == 1
	assert host.strong_count() == 1
}

fn test_reconnect_missing_server_exit_code_and_proxy_selection_cancels_losers() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	execute_proxy(&host, 'missing', true) or { assert err.code() == 90 }
	cleanup(&state)
	value.files['/state/ok/server.pid'] = '44'
	value.processes = [ProcessInfo{ pid: 44 }]
	value.ready = [Ready.first]
	execute_proxy(&host, 'ok', true) or { assert err.msg().contains('failed to read message') }
	assert value.cancellations == 2
	assert value.stream_closes == ['stdin', '/state/ok/stdin.sock']
	cleanup(&state)
	assert host.strong_count() == 1
}

fn test_connection_rpc_output_progresses_independently_of_stderr_and_cancels_tasks() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.outgoing_messages = [Envelope{ json: 'rpc response' }]
	value.ready = [Ready.first, .third, .first]
	listeners := new_server_listeners(host.get(), 'in', 'out', 'err')!
	logs := mock_channel(&state, 'logs', [Envelope{ json: 'blocked log' }])
	mut session := start_server(&host, listeners, logs, false)
	job := value.jobs.pop()
	job.run()!
	assert value.written == ['rpc response']
	assert value.flushed == ['out']
	assert value.cancellations == 2
	assert value.stream_closes.len == 3
	assert 'err' in value.stream_closes && 'in' in value.stream_closes && 'out' in value.stream_closes
	session.drop()
	cleanup(&state)
	assert host.strong_count() == 1
}

fn test_application_initialization_retains_project_and_owned_settings_shell_channels() {
	state, host := fixture_host()
	mut value := unsafe { state.get() }
	value.settings_values = [Envelope{ json: 'initial' }]
	paths := server_paths_new(host.get(), 'app')!
	execute_run(&host, paths)!
	assert value.projects.len == 1
	assert value.crash_handlers.len == 1
	assert value.jobs.any(it.kind == .server)
	assert value.jobs.any(it.kind == .settings)
	assert value.jobs.any(it.kind == .shell_environment)
	cleanup(&state)
	assert value.project_releases == 1
	assert value.listener_closes.len == 3
	assert host.strong_count() == 1
}
