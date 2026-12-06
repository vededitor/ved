// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservercore

import sync.arc

pub const remote_server_log_max_bytes = u64(1024 * 1024)
pub const idle_timeout_ms = i64(10 * 60 * 1000)
pub const default_path = '/usr/local/bin:/bin:/usr/bin'
pub const remote_server_project_id = u64(0)

pub enum Platform {
	unix
	windows
	linux
}

pub enum ReleaseChannel {
	stable
	preview
	nightly
	dev
}

pub struct BuildInfo implements IClone {
pub:
	channel         ReleaseChannel
	package_version string
	commit_sha      ?string
	build_id        ?string
	os              string
	arch            string
}

pub fn (info &BuildInfo) channel_name() string { return info.channel.str() }

pub fn (info &BuildInfo) version() string {
	if info.channel in [.stable, .preview] { return info.package_version }
	commit := info.commit_sha or { 'missing-zed-commit-sha' }
	if id := info.build_id { return '${id}+${commit}' }
	return commit
}

pub struct ServerPaths implements IClone {
pub:
	log_file      string
	pid_file      string
	stdin_socket  string
	stdout_socket string
	stderr_socket string
}

pub struct Paths implements IClone {
pub:
	config            string
	extensions        string
	languages         string
	logs              string
	temp              string
	hang_traces       string
	remote_extensions string
	remote_uploads    string
	server_state      string
	server_binaries   string
	wsl_binaries      string
	settings          string
}

pub enum CommandKind {
	run
	proxy
	version
	tcp
	exec
}

pub struct Command implements IClone {
pub:
	kind       CommandKind
	paths      ServerPaths
	identifier string
	reconnect  bool
	address    string
	timeout_ms u64
	command    []string
}

pub struct RemoteCommand implements IClone {
pub:
	program     string
	args        []string
	env         map[string]string
	working_dir ?string
}

pub struct ProcessCommand implements IClone {
pub:
	program        string
	args           []string
	env            map[string]string
	null_stdio     bool
	creation_flags u32
}

pub struct Metadata implements IClone {
pub:
	size u64
}

// NativeFile and NativeStream are missing OS services. Their owning wrappers
// call close once and expose lifetime-bound borrows to synchronous operations.
pub interface NativeFile {
	close()
	metadata() !Metadata
	write_all(bytes &[]u8) !
	flush() !
}

pub struct FileOwner implements Drop {
mut:
	file     []NativeFile
	released bool
}

pub fn own_file(file NativeFile) FileOwner { return FileOwner{ file: [file] } }

pub fn (owner &'a FileOwner) borrow['a]() &'a NativeFile {
	assert !owner.released
	return &owner.file[0]
}

@[markused]
pub fn (mut owner FileOwner) drop() {
	if owner.released { return }
	owner.released = true
	mut native := owner.file.pop()
	native.close()
	drop_owned(native)
	owner.file = []NativeFile{}
}

pub interface NativeStream {
	close()
	read(maximum int) ![]u8
	write_all(bytes &[]u8) !
	flush() !
}

pub struct StreamOwner implements Drop {
mut:
	stream   []NativeStream
	released bool
}

pub fn own_stream(stream NativeStream) StreamOwner { return StreamOwner{ stream: [stream] } }

pub fn (owner &'a StreamOwner) borrow['a]() &'a NativeStream {
	assert !owner.released
	return &owner.stream[0]
}

@[markused]
pub fn (mut owner StreamOwner) drop() {
	if owner.released { return }
	owner.released = true
	mut native := owner.stream.pop()
	native.close()
	drop_owned(native)
	owner.stream = []NativeStream{}
}

pub interface NativeListener {
	close()
	accept() !StreamOwner
}

pub struct ListenerOwner implements Drop {
mut:
	listener []NativeListener
	released bool
}

pub fn own_listener(listener NativeListener) ListenerOwner {
	return ListenerOwner{ listener: [listener] }
}

pub fn (owner &'a ListenerOwner) borrow['a]() &'a NativeListener {
	assert !owner.released
	return &owner.listener[0]
}

@[markused]
pub fn (mut owner ListenerOwner) drop() {
	if owner.released { return }
	owner.released = true
	mut native := owner.listener.pop()
	native.close()
	drop_owned(native)
	owner.listener = []NativeListener{}
}

pub interface FileSystem {
	metadata(path &string) !Metadata
	open_append(path &string) !FileOwner
	remove_file(path &string) !
	rename(from &string, to &string) !
	create_dir_all(path &string) !
	read_text(path &string) !string
	read_bytes(path &string) ![]u8
	write_text(path &string, contents &string) !
	exists(path &string) bool
	read_dir(path &string) ![]string
	remove_dir_all(path &string) !
}

pub struct ProcessInfo implements IClone {
pub:
	pid        u32
	executable ?string
}

pub interface ProcessHost {
	pid() u32
	current_exe() !string
	environment(name string) ?string
	set_current_dir(path &string) !
	home_dir() string
	read_remote_command() !RemoteCommand
	exec(command &ProcessCommand) IError
	spawn(command &ProcessCommand) !
	command_success(command &ProcessCommand) !bool
	processes(with_executable bool) []ProcessInfo
	kill(pid u32) bool
	sleep_ms(milliseconds i64)
	now_ms() i64
	parallelism() ?int
	print_line(line string)
	log(level string, message string)
}

pub interface NativeCancellation {
	cancel()
	result() !
}

pub struct TaskLease implements Drop {
mut:
	native    []NativeCancellation
	cancelled bool
}

pub fn task_lease(native NativeCancellation) TaskLease { return TaskLease{ native: [native] } }

@[markused]
pub fn (mut task TaskLease) drop() {
	if task.cancelled { return }
	task.cancelled = true
	mut native := task.native.pop()
	native.cancel()
	drop_owned(native)
	task.native = []NativeCancellation{}
}

pub struct Envelope implements IClone {
pub:
	project_id      u64
	kind            string
	json            string
	notification_id string
	message         string
}

pub struct TelemetryEvent implements IClone {
pub:
	json string
}

pub struct LogRecord implements IClone {
pub:
	metadata map[string]string
pub mut:
	message string
}

pub struct LogFormatter {
pub:
	host   arc.Arc[Host]
	prefix string
}

pub fn (formatter &LogFormatter) format(record LogRecord) ![]u8 {
	mut value := record
	value.message = formatter.prefix + value.message
	return (formatter.host.get().runtime.serialize_log(&value)! + '\n').bytes()
}

pub struct PanicInfo implements IClone {
pub:
	payload     ?string
	location    ?string
	thread_name ?string
	backtrace   string
}

pub interface NativePanicHook {
	call(info &PanicInfo)
	release()
}

pub struct PanicHook implements Drop {
pub mut:
	host     arc.Arc[Host]
	previous []NativePanicHook
	released bool
}

pub fn (hook &PanicHook) call(info &PanicInfo) {
	message := info.payload or { 'Box<Any>' }
	location := info.location or { '<unknown>' }
	thread_name := info.thread_name or { '<unnamed>' }
	hook.host.get().process.log('error', "thread '${thread_name}' panicked at ${location}:\n${message}\n${info.backtrace}")
	hook.previous[0].call(info)
}

@[markused]
pub fn (mut hook PanicHook) drop() {
	if hook.released { return }
	hook.released = true
	mut previous := hook.previous.pop()
	previous.release()
	drop_owned(previous)
	hook.host.drop()
	hook.previous = []NativePanicHook{}
}

pub interface NativeChannel {
	close()
	send(message &Envelope) !
	receive() !ChannelValue
}

pub struct ChannelValue implements IClone {
pub:
	closed  bool
	message Envelope
}

pub struct ChannelOwner implements Drop {
mut:
	native   []NativeChannel
	released bool
}

pub fn own_channel(native NativeChannel) ChannelOwner { return ChannelOwner{ native: [native] } }

pub fn (owner &'a ChannelOwner) borrow['a]() &'a NativeChannel {
	assert !owner.released
	return &owner.native[0]
}

@[markused]
pub fn (mut owner ChannelOwner) drop() {
	if owner.released { return }
	owner.released = true
	mut native := owner.native.pop()
	native.close()
	drop_owned(native)
	owner.native = []NativeChannel{}
}

pub struct ChannelPair {
pub:
	sender   arc.Arc[ChannelOwner]
	receiver arc.Arc[ChannelOwner]
}

pub struct CrashReport implements IClone {
pub:
	metadata          string
	minidump_contents []u8
}

pub struct NodeSettings implements IClone {
pub:
	ignore_system_version bool
	path                  ?string
	npm_path              ?string
}

pub struct NodePaths implements IClone {
pub:
	node string
	npm  string
}

pub struct NodeBinaryOptions implements IClone {
pub:
	allow_path_lookup     bool
	allow_binary_download bool
	use_paths             ?NodePaths
}

pub enum InitStage {
	settings
	release_channel
	gpui_tokio
	headless_project
	trusted_worktrees
	git_registry
	git_providers
	dap_adapters
	extension
	json_schema_store
	languages
}

pub struct CrashConfig implements IClone {
pub:
	session_id  string
	version     string
	binary      string
	channel     string
	commit      string
	file_prefix string
}

pub struct ProjectConfig implements IClone {
pub:
	user_agent            string
	proxy                 ?string
	language_download_dir string
	startup_ms            i64
	settings_path         string
}

pub interface NativeProject {
	release()
}

pub struct ProjectOwner implements Drop {
pub mut:
	native   []NativeProject
	released bool
}

pub fn own_project(native NativeProject) ProjectOwner { return ProjectOwner{ native: [native] } }

@[markused]
pub fn (mut project ProjectOwner) drop() {
	if project.released { return }
	project.released = true
	mut native := project.native.pop()
	native.release()
	drop_owned(native)
	project.native = []NativeProject{}
}

pub struct CrashHandler {
pub:
	host    arc.Arc[Host]
	project arc.Weak[ProjectOwner]
	session arc.Arc[ChannelOwner]
}

pub fn (handler &CrashHandler) handle() ![]CrashReport {
	mut owner := handler.project.upgrade() or { return error('project has been destroyed') }
	defer { owner.drop() }
	return collect_crash_files(handler.host.get())
}

pub enum Ready {
	first
	second
	third
	timeout
	closed
}

pub interface Runtime {
	bind(path string) !ListenerOwner
	connect(path string) !StreamOwner
	stdio(which string) !StreamOwner
	read_frame(stream &StreamOwner) ![]u8
	write_frame(stream &StreamOwner, bytes &[]u8) !
	read_envelope(stream &StreamOwner) !Envelope
	write_envelope(stream &StreamOwner, envelope &Envelope) !
	channel(kind string) ChannelPair
	spawn(job Job) TaskLease
	detach(job Job)
	select_ready(kind SelectKind, timeout_ms i64, channels &[]arc.Arc[ChannelOwner], tasks &[]TaskLease, listeners &[]ListenerOwner) !Ready
	task_result(task &TaskLease) !
	register_quit(sender arc.Arc[ChannelOwner])
	shutdown()
	quit()
	proto_client(incoming arc.Arc[ChannelOwner], outgoing arc.Arc[ChannelOwner], name string, is_wsl bool) arc.Arc[ChannelOwner]
	install_proxy_logger(formatter LogFormatter)
	install_server_logger(writer MultiWrite, formatter LogFormatter)
	serialize_log(record &LogRecord) !string
	take_panic_hook() NativePanicHook
	install_panic_hook(hook PanicHook)
	should_install_crash_handler(channel ReleaseChannel) bool
	start_crash_handler(config &CrashConfig) TaskLease
	force_backtrace()
	thread_pool(threads int, stack_bytes int, name_prefix string) !
	load_shell_environment() !
	initialize(stage InitStage, build &BuildInfo) !
	create_project(config &ProjectConfig, session arc.Arc[ChannelOwner], node_options arc.Arc[ChannelOwner], shell_ready []arc.Arc[ChannelOwner]) ProjectOwner
	retain_project(project arc.Arc[ProjectOwner])
	app_run(job Job) !
	register_crash_handler(handler CrashHandler)
	watch_settings(path string) SettingsWatch
	set_server_settings(contents string) !
	observe_node_settings(observer NodeObserver)
	node_settings() NodeSettings
	send_node_options(channel &ChannelOwner, options &NodeBinaryOptions) !
	proxy_setting() ?string
	parse_proxy_url(value string) !string
	environment_proxy() ?string
	refresh_windows()
	telemetry_channel() arc.Arc[ChannelOwner]
	serialize_telemetry(event &Envelope) !string
	tcp_proxy(address string, timeout_ms u64, command &[]string) !
}

pub enum SelectKind {
	accept_connection
	server_connection
	proxy_connection
}

pub struct Host {
pub:
	fs       FileSystem
	process  ProcessHost
	runtime  Runtime
	paths    Paths
	build    BuildInfo
	platform Platform
}

pub struct SettingsWatch {
pub:
	receiver arc.Arc[ChannelOwner]
pub mut:
	tasks []TaskLease
}

pub struct ExecuteProxyError implements IError {
pub:
	kind      ProxyErrorKind
	detail    string
	exit_code int
}

pub enum ProxyErrorKind {
	server_path
	server_not_running
	check_pid
	kill_running
	spawn_server
	stdin_task
	stdout_task
	stderr_task
}

pub fn (err ExecuteProxyError) msg() string { return err.detail }

pub fn (err ExecuteProxyError) code() int { return err.to_exit_code() }

pub fn (err ExecuteProxyError) to_exit_code() int {
	return if err.kind == .server_not_running { err.exit_code } else { 1 }
}

pub struct OptionalPid {
pub:
	value ?u32
}

pub enum JobKind {
	server
	server_input
	server_logs
	telemetry
	proxy_stdin
	proxy_stdout
	proxy_stderr
	settings
	application
	shell_environment
	await_task
	cleanup
}

// Jobs own every captured native handle. TaskLease cancellation is the missing
// executor's cancellation boundary; dropping a queued Job releases its captures.
pub struct Job implements Drop {
pub:
	kind       JobKind
	startup_ms i64
	is_wsl     bool
pub mut:
	paths              ServerPaths
	hosts              []arc.Arc[Host]
	channels           []arc.Arc[ChannelOwner]
	streams            []StreamOwner
	listeners          []ListenerOwner
	tasks              []TaskLease
	node_previous      []NodeSettings
	settings_callbacks []arc.Arc[SettingsCallback]
	released           bool
}

@[markused]
pub fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	for mut value in job.tasks { value.drop() }
	job.tasks = []TaskLease{}
	for mut value in job.streams { value.drop() }
	job.streams = []StreamOwner{}
	for mut value in job.listeners { value.drop() }
	job.listeners = []ListenerOwner{}
	for mut value in job.channels { value.drop() }
	job.channels = []arc.Arc[ChannelOwner]{}
	for mut value in job.settings_callbacks { value.drop() }
	job.settings_callbacks = []arc.Arc[SettingsCallback]{}
	for mut value in job.hosts { value.drop() }
	job.hosts = []arc.Arc[Host]{}
	job.node_previous = []NodeSettings{}
	job.paths = ServerPaths{}
}
