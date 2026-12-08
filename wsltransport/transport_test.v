module wsltransport

import json2
import relpath
import remotetransport
import shellutil
import sync.arc
import utilpaths

#include "@VMODROOT/wsltransport/fixture.h"

fn C.wsl_fixture_reset()
fn C.wsl_fixture_release(u64)
fn C.wsl_fixture_event(u64)
fn C.wsl_fixture_count(u64) u64
fn C.wsl_fixture_event_at(u32) u64

fn fixture_release(id u64) { C.wsl_fixture_release(id) }

struct ProcessStep implements IClone {
	output  ProcessOutput
	failure ?string
}

struct TestHost {
	MissingHost
mut:
	steps           []ProcessStep
	step_index      int
	commands        []ProcessCommand
	spawned         []ProcessCommand
	statuses        []string
	logs            []string
	canonical       string = '\\\\?\\C:\\temp\\server.gz'
	canonical_error bool
	metadata_error  bool
	open_error      bool
	spawn_error     bool
	stdin_error     bool
	copy_error      bool
	flush_error     bool
	wait_error      bool
	cp_error        bool
	existing        bool          = true
	stream_output   ProcessOutput = ProcessOutput{ success: true, status_code: 0 }
	built           OptionalText
	built_exists    []bool
	downloads       []OptionalText
	versions        Globals = Globals{ channel: .stable, version: '1.2.3', server_directory: '.local/share/zed' }
	directory_tasks []DirectoryTask
	encoded         []RemoteCommand
	proxy_spawned   int
	ticks           u64
	env             map[string]string
}

fn (mut host TestHost) globals() Globals { return host.versions.clone() }

fn (mut host TestHost) current_version() string { return '9.9.9' }

fn (mut host TestHost) process_id() u32 { return 42 }

fn (mut host TestHost) monotonic_millis() u64 {
	host.ticks += 25
	return host.ticks
}

fn (mut host TestHost) release_dev_name(channel ReleaseChannel) string { return channel.str() }

fn (mut host TestHost) status(delegate &WslResource, text &string) {
	assert delegate.id == 4
	host.statuses << text.clone()
}

fn (mut host TestHost) log(level &string, text &string) { host.logs << '${*level}: ${*text}' }

fn (mut host TestHost) environment(name &string) ?string {
	if value := host.env[*name] { return value.clone() }
	return none
}

fn (mut host TestHost) canonicalize(path &string) !string {
	_ = path.len
	if host.canonical_error { return error('canonical failure') }
	return host.canonical.clone()
}

fn (mut host TestHost) metadata_size(path &string) !u64 {
	_ = path.len
	if host.metadata_error { return error('no file') }
	return 3072
}

fn (mut host TestHost) open_file(path &string) !WslResource {
	_ = path.len
	if host.open_error { return error('open failure') }
	return WslResource{ id: 1, release: fixture_release }
}

fn (mut host TestHost) spawn_process(command &ProcessCommand) !remotetransport.Child {
	host.spawned << command.clone()
	if host.spawn_error { return error('spawn failure') }
	return remotetransport.Child{ id: 2, release: fixture_release }
}

fn (mut host TestHost) take_stdin(child &remotetransport.Child) !WslResource {
	assert child.id == 2
	if host.stdin_error { return error('no stdin') }
	return WslResource{ id: 3, release: fixture_release }
}

fn (mut host TestHost) copy(file &WslResource, stdin &WslResource) !u64 {
	assert file.id == 1 && stdin.id == 3
	C.wsl_fixture_event(10)
	if host.copy_error { return error('copy failure') }
	return 3072
}

fn (mut host TestHost) flush(stdin &WslResource) ! {
	assert stdin.id == 3
	C.wsl_fixture_event(11)
	if host.flush_error { return error('flush failure') }
}

fn (mut host TestHost) wait_output(child &remotetransport.Child) !ProcessOutput {
	assert child.id == 2 && C.wsl_fixture_count(3) > 0
	C.wsl_fixture_event(12)
	if host.wait_error { return error('wait failure') }
	return host.stream_output.clone()
}

fn process_step_at(steps &[]ProcessStep, index int) !ProcessOutput {
	step := &(*steps)[index]
	if failure := step.failure { return error(failure) }
	return step.output.clone()
}

fn ok_output(text string) ProcessOutput {
	return ProcessOutput{ success: true, status_code: 0, stdout: text.bytes() }
}

fn (mut host TestHost) run_output(command &ProcessCommand) !ProcessOutput {
	host.commands << command.clone()
	if host.step_index < host.steps.len {
		index := host.step_index
		host.step_index++
		return process_step_at(&host.steps, index)!
	}
	if command.args.contains('echo \$SHELL') { return ok_output('/bin/bash\n') }
	if command.args.contains('/proc/sys/fs/binfmt_misc/WSLInterop') {
		return ok_output('enabled\n')
	}
	if command.args.contains('-sm') { return ok_output('Linux x86_64\n') }
	if command.args.contains('/etc/os-release') {
		return ok_output('NAME="Ubuntu"\nVERSION_ID="24.04"\n')
	}
	if command.args.contains(remotetransport.home_dir_args[1]) {
		return ok_output('ZED_HOME_BEGIN\n/home/user\nZED_HOME_END')
	}
	if command.args.len > 0 && command.args[command.args.len - 1] == 'version' && !host.existing {
		return ProcessOutput{ stderr: 'not installed'.bytes(), status_code: 1 }
	}
	if command.args.contains('wslpath') { return ok_output('/mnt/c/temp/server.gz\n') }
	if command.args.contains('cp') && host.cp_error { return error('copy command failure') }
	return ok_output('')
}

fn (mut host TestHost) build_from_source(platform &remotetransport.Platform, delegate &WslResource, exists bool) !OptionalText {
	assert platform.os == .linux && delegate.id == 4
	host.built_exists << exists
	return host.built.clone()
}

fn (mut host TestHost) download_server(platform remotetransport.Platform, channel ReleaseChannel, version &OptionalText, delegate &WslResource) !string {
	assert platform.os == .linux && delegate.id == 4
	_ = channel
	host.downloads << version.clone()
	return 'C:\\temp\\server.gz'.to_owned()
}

fn (mut host TestHost) native_file_name(path &string) string {
	return path.replace('\\', '/').all_after_last('/')
}

fn drop_rpc_inputs(child remotetransport.Child, channels RpcChannels) {
	_ = child.id
	_ = channels.outgoing.id
}

fn (mut host TestHost) spawn_rpc_stdio(child remotetransport.Child, channels RpcChannels) TaskHandle {
	host.proxy_spawned++
	drop_rpc_inputs(child, channels)
	return TaskHandle{ owner: WslResource{ id: 8, release: fixture_release } }
}

fn (mut host TestHost) spawn_directory(task DirectoryTask) TaskHandle {
	host.directory_tasks << task
	return TaskHandle{ owner: WslResource{ id: 9, release: fixture_release } }
}

fn (mut host TestHost) await_proxy(task &WslResource) !int {
	assert task.id == 8
	return 17
}

fn (mut host TestHost) await_directory(task &WslResource) ! {
	assert task.id == 9 && host.directory_tasks.len == 1
	work := host.directory_tasks.pop()
	run_directory_upload(work, mut host)!
}

fn (mut host TestHost) retain_valid_env(mut command RemoteCommand) {
	for key in command.env.keys() {
		if key.contains('=') || key.contains('\x00') || command.env[key].contains('\x00') {
			command.env.delete(key)
		}
	}
}

fn (mut host TestHost) home_stdio_launcher(kind shellutil.ShellKind, home &OptionalText, binary &string) !string {
	if value := home.value {
		path := '${value.trim_right('/')}/${*binary}'
		quoted := kind.try_quote(&path) or { return error('quote failed') }
		return 'exec ${quoted.to_string()} exec'
	}
	quoted := kind.try_quote(binary) or { return error('quote failed') }
	if kind == .nushell { return 'exec (\$env.HOME | path join ${quoted.to_string()}) exec' }
	return 'exec "\$HOME"/${quoted.to_string()} exec'
}

fn (mut host TestHost) encode_remote_command(command &RemoteCommand) ![]u8 {
	host.encoded << command.clone()
	return json2.encode(*command).bytes()
}

fn fixture_connection() WslRemoteConnection {
	return WslRemoteConnection{ options: WslConnectionOptions{ distro_name: 'Ubuntu' }, login_shell: '/bin/bash' }
}

fn fixture_binary(path string) arc.Arc[relpath.RelPathBuf] {
	parsed := relpath.from_unix_str(&path) or { panic(err) }
	return parsed.into_arc()
}

fn fixture_channels() RpcChannels {
	return RpcChannels{ incoming: shared_resource(5, fixture_release), outgoing: WslResource{ id: 6, release: fixture_release }, activity: shared_resource(7, fixture_release) }
}

fn test_command_argument_order_owned_future_and_fallback_errors() {
	options := WslConnectionOptions{ distro_name: 'Ubuntu'.to_owned(), user: 'person'.to_owned() }
	program := 'printf'.to_owned()
	args := ['a b'.to_owned()]
	command := wsl_command_impl(&options, &program, &args, true)
	assert command.args == ['--user', 'person', '--distribution', 'Ubuntu', '--cd', '~', '--exec',
		'printf', 'a b']
	assert command.stdin_piped && command.stdout_piped && command.stderr_piped && !command.kill_on_drop
	mut host := TestHost{
		steps: [ProcessStep{ failure: 'exec unavailable' },
			ProcessStep{ output: ok_output('  result\n') }]
	}
	assert run_output_task(run_wsl_command_with_output_impl(&options, &program, &args), mut host) or { panic(err) } == 'result'
	assert host.commands.len == 2 && '--exec' in host.commands[0].args && '--exec' !in host.commands[1].args
	mut failures := TestHost{
		steps: [ProcessStep{ failure: 'exec failed' },
			ProcessStep{ output: ProcessOutput{ stderr: ' shell failed \n'.bytes(), status_code: 1 } }]
	}
	run_output_task(run_wsl_command_with_output_impl(&options, &program, &args), mut failures) or { assert err.msg().contains('exec failed') && err.msg().contains('shell failed') }
	mut unicode_host := TestHost{ steps: [ProcessStep{ output: ok_output(rune(0x00a0).str() + 'unicode result' + rune(0x3000).str()) }] }
	assert run_output_task(run_wsl_command_with_output_impl(&options, &program, &args), mut unicode_host) or { panic(err) } == 'unicode result'
	assert program == 'printf' && args[0] == 'a b' && options.distro_name == 'Ubuntu'
}

fn windows_task_from_local_inputs() OutputTask {
	options := WslConnectionOptions{ distro_name: 'Ubuntu'.to_owned() }
	path := '\\\\?\\C:\\space dir\\file'.to_owned()
	return options.abs_windows_path_to_wsl_path(&path)
}

fn test_path_sanitizing_future_independence_and_utf8_lossiness() {
	mut host := TestHost{}
	task := windows_task_from_local_inputs()
	assert task.commands[0].args[task.commands[0].args.len - 1] == 'C:/space dir/file'
	assert run_output_task(task, mut host) or { panic(err) } == '/mnt/c/temp/server.gz'
	path := 'relative'
	assert sanitize_path(&path, mut host) or { panic(err) } == 'C:/temp/server.gz'
	options := WslConnectionOptions{ distro_name: 'Ubuntu' }
	wsl := '/home/user/project'
	win := wsl_path_to_windows_path(&options, &wsl)
	assert win.commands.len == 1 && win.commands[0].args.contains('-w') && win.commands[0].args.contains('--exec')
	bytes := [u8(0x66), 0x80, 0xe2, 0x82, 0x61, 0xf0, 0x90]
	assert utf8_lossy(&bytes) == 'f��a�'
	host.canonical_error = true
	sanitize_path(&path, mut host) or {
		assert err.msg().contains('Failed to canonicalize path relative')
		return
	}
	assert false
}

fn test_detection_fallbacks_home_platform_and_connection_getters() {
	mut host := TestHost{}
	delegate := shared_resource(4, fixture_release)
	connection := new_connection(WslConnectionOptions{ distro_name: 'Ubuntu' }, delegate.clone(), mut host) or { panic(err) }
	assert connection.shell() == '/bin/bash' && connection.default_system_shell() == '/bin/sh'
	assert connection.remote_platform().os == .linux && connection.remote_platform().arch == .x86_64
	assert connection.home_dir == ?string('/home/user') && connection.has_wsl_interop()
	assert connection.remote_binary_path[0].get().text() == '.local/share/zed/zed-remote-server-stable-1.2.3'
	assert connection.path_style() == .unix && !connection.has_been_killed() && connection.shares_network_interface()
	connection.kill() or { panic(err) }
	assert connection.connection_options().options.distro_name == 'Ubuntu' && host.downloads.len == 0
	mut fallback := TestHost{ steps: [ProcessStep{ failure: 'first' },
		ProcessStep{ failure: 'second' }] }
	assert connection.detect_shell(mut fallback) or { panic(err) } == 'sh'
	mut late := TestHost{
		steps: [ProcessStep{ failure: 'first' }, ProcessStep{ failure: 'second' },
			ProcessStep{ output: ok_output('enabled') }]
	}
	assert connection.detect_has_wsl_interop(mut late) or { panic(err) }
	assert late.commands[2].args.contains('/proc/sys/fs/binfmt_misc/WSLInterop-late')
}

fn test_server_install_download_version_selection_and_build_precedence() {
	connection := fixture_connection()
	delegate := shared_resource(4, fixture_release)
	mut host := TestHost{ existing: false }
	globals := host.versions.clone()
	path := ensure_server_binary(&connection, delegate.get(), &globals, mut host) or { panic(err) }
	assert path.get().text().ends_with('stable-1.2.3') && host.downloads.len == 1 && host.downloads[0].value == ?string('9.9.9')
	assert host.commands.last().args.last().contains('gunzip -f') && host.commands.last().args.last().contains('.42.gz')
	assert host.statuses == ['Uploading remote server', 'Extracting remote server']
	mut dev := TestHost{ existing: false }
	dev_globals := Globals{ channel: .dev, version: 'irrelevant', server_directory: '.local/share/zed' }
	dev_path := ensure_server_binary(&connection, delegate.get(), &dev_globals, mut dev) or { panic(err) }
	assert dev_path.get().text().ends_with('dev-build') && dev.downloads[0].value == none
	mut built := TestHost{ built: OptionalText{ value: 'C:\\built\\server' } }
	built_globals := Globals{ channel: .nightly, version: '2.0', server_directory: '.local/share/zed', build_from_source: true }
	retained := ensure_server_binary(&connection, delegate.get(), &built_globals, mut built) or { panic(err) }
	assert retained.get().text().ends_with('nightly-2.0') && built.built_exists == [true] && built.downloads.len == 0
	assert built.commands.last().args.last().contains('download-42-server') && !built.commands.last().args.last().contains('gunzip')
}

fn test_streaming_upload_order_failure_precedence_and_exactly_once_close() {
	C.wsl_fixture_reset()
	connection := fixture_connection()
	source := 'source'
	destination := '.local/server'
	mut host := TestHost{ copy_error: true, flush_error: true, stream_output: ProcessOutput{ status_code: 7, stderr: ' child failure \n'.bytes() } }
	stream_file_into_wsl(&connection, &source, &destination, mut host) or { assert err.msg() == 'wsl.exe stdin upload failed (status Some(7)): child failure' }
	assert C.wsl_fixture_event_at(0) == 10 && C.wsl_fixture_event_at(1) == 11 && C.wsl_fixture_event_at(2) == 3 && C.wsl_fixture_event_at(3) == 12
	assert C.wsl_fixture_count(1) == 1 && C.wsl_fixture_count(2) == 1 && C.wsl_fixture_count(3) == 1
	assert host.spawned[0].kill_on_drop && host.spawned[0].args.contains('--exec') && host.spawned[0].args.contains('cat > "\$1"')
	C.wsl_fixture_reset()
	mut copy_host := TestHost{ copy_error: true, flush_error: true }
	stream_file_into_wsl(&connection, &source, &destination, mut copy_host) or { assert err.msg() == 'failed to write source into wsl.exe stdin: copy failure' }
	assert C.wsl_fixture_count(1) == 1 && C.wsl_fixture_count(2) == 1 && C.wsl_fixture_count(3) == 1
	C.wsl_fixture_reset()
	mut flush_host := TestHost{ flush_error: true }
	stream_file_into_wsl(&connection, &source, &destination, mut flush_host) or { assert err.msg() == 'failed to flush wsl.exe stdin: flush failure' }
	assert C.wsl_fixture_count(1) == 1 && C.wsl_fixture_count(2) == 1 && C.wsl_fixture_count(3) == 1
}

fn test_streaming_early_failures_and_copy_fallback_status() {
	C.wsl_fixture_reset()
	connection := fixture_connection()
	source := 'source'
	destination := '.local/server'
	mut spawn_failure := TestHost{ spawn_error: true }
	stream_file_into_wsl(&connection, &source, &destination, mut spawn_failure) or { assert err.msg().contains('failed to spawn wsl.exe') }
	assert C.wsl_fixture_count(1) == 1 && C.wsl_fixture_count(2) == 0
	C.wsl_fixture_reset()
	mut stdin_failure := TestHost{ stdin_error: true }
	stream_file_into_wsl(&connection, &source, &destination, mut stdin_failure) or { assert err.msg().contains('did not expose stdin') }
	assert C.wsl_fixture_count(1) == 1 && C.wsl_fixture_count(2) == 1 && C.wsl_fixture_count(3) == 0
	C.wsl_fixture_reset()
	mut fallback := TestHost{ cp_error: true }
	delegate := shared_resource(4, fixture_release)
	upload_file(&connection, &source, &destination, delegate.get(), mut fallback) or { panic(err) }
	assert fallback.statuses == ['Uploading remote server', 'Streaming remote server into WSL']
	assert C.wsl_fixture_count(1) == 1 && C.wsl_fixture_count(2) == 1 && C.wsl_fixture_count(3) == 1
}

fn test_extraction_quote_script_and_command_shell_quoting() {
	connection := fixture_connection()
	mut host := TestHost{}
	delegate := shared_resource(4, fixture_release)
	temporary := '.local/download.gz.gz'
	destination := '.local/server'
	extract_and_install(&connection, &temporary, &destination, delegate.get(), mut host) or { panic(err) }
	assert host.commands[0].args.last() == "set -e; gunzip -f '.local/download.gz.gz' && chmod 755 '.local/download' && mv -f '.local/download' '.local/server'"
	args := ['argument with spaces']
	env := {
		'API_KEY': 'secret with spaces'
	}
	command := connection.build_command(CommandInput{ program: some_text('agent'), working_dir: some_text('~/project') }, &args, &env) or { panic(err) }
	assert command.program == 'wsl.exe' && command.args[..6] == ['--distribution', 'Ubuntu', '--cd',
		'~/project', '--', '/bin/bash']
	assert command.args[6..8] == ['-i', '-c'] && command.env.len == 0
	assert command.args.last() == "exec env 'API_KEY=secret with spaces' agent 'argument with spaces'"
	empty := []string{}
	empty_env := map[string]string{}
	login := connection.build_command(CommandInput{}, &empty, &empty_env) or { panic(err) }
	assert login.args.last() == 'exec env /bin/bash -l'
	connection.build_command(CommandInput{ port_forward: PortForward{} }, &empty, &empty_env) or { assert err.msg() == 'WSL shares the network interface with the host system' }
	connection.build_forward_ports_command([]PortForward{}) or { assert err.msg() == 'WSL shares a network interface with the host' }
}

struct StdioCase {
	home     ?string
	user     ?string
	working  ?string
	shell    string
	kind     shellutil.ShellKind
	expected string
}

fn check_stdio_case(value &StdioCase) {
	mut connection := WslRemoteConnection{ options: WslConnectionOptions{ distro_name: 'Ubuntu', user: clone_optional(value.user) }, login_shell: value.shell.clone(), shell_kind: value.kind, home_dir: clone_optional(value.home) }
	connection.remote_binary_path = [fixture_binary('.local/share/zed/remote server')]
	mut host := TestHost{}
	input := RemoteCommand{
		program:     'agent'
		args:        ['--token=argument-secret']
		env:         {
			'API_KEY':    'agent-secret'
			'NAME=VALUE': 'dropped'
		}
		working_dir: clone_optional(value.working)
	}
	result := connection.build_stdio_command(input, mut host) or { panic(err) }
	assert result.template.program == 'wsl.exe' && result.template.env.len == 0 && result.template.args.last() == value.expected
	assert result.template.args.contains(value.working or { '~' })
	assert result.template.args.contains('--user') == (value.user != none)
	assert !result.template.args.join(' ').contains('secret')
	assert host.encoded.len == 1 && host.encoded[0].working_dir == none && host.encoded[0].env.len == 1
	assert host.encoded[0].args == ['--token=argument-secret'] && host.encoded[0].env['API_KEY'] == 'agent-secret'
	decoded := json2.decode[RemoteCommand](result.payload.bytestr()) or { panic(err) }
	assert decoded.working_dir == none && decoded.env.len == 1
}

fn test_stdio_source_cases_secret_separation_and_missing_binary() {
	connection := fixture_connection()
	mut host := TestHost{}
	connection.build_stdio_command(RemoteCommand{}, mut host) or { assert err.msg() == 'Remote binary path not set' }
	cases := [
		StdioCase{ working: '~/project', shell: '/bin/bash', kind: .posix, expected: 'exec "\$HOME"/\'.local/share/zed/remote server\' exec' },
		StdioCase{ home: '/home/user', working: "/home/user\$UNSET/project 'x'", shell: '/bin/fish', kind: .fish, expected: "exec '/home/user/.local/share/zed/remote server' exec" },
		StdioCase{ home: '/home/user', user: 'user', shell: '/usr/bin/nu', kind: .nushell, expected: "exec '/home/user/.local/share/zed/remote server' exec" },
		StdioCase{ home: '/home/a^b', shell: '/usr/bin/nu', kind: .nushell, expected: "exec '/home/a^b/.local/share/zed/remote server' exec" },
		StdioCase{ working: '~/project', shell: '/usr/bin/nu', kind: .nushell, expected: "exec (\$env.HOME | path join '.local/share/zed/remote server') exec" },
		StdioCase{ home: '/home/bang!user', shell: '/bin/tcsh', kind: .tcsh, expected: "exec '/home/bang'\\!'user/.local/share/zed/remote server' exec" },
	]
	for value in cases { check_stdio_case(&value) }
}

fn test_proxy_ready_errors_environment_and_channel_transfer() {
	C.wsl_fixture_reset()
	mut connection := fixture_connection()
	mut host := TestHost{
		env: {
			'RUST_LOG':               'debug'
			'RUST_BACKTRACE':         '1'
			'ZED_GENERATE_MINIDUMPS': 'yes'
		}
	}
	delegate := shared_resource(4, fixture_release)
	missing := connection.start_proxy('id', false, fixture_channels(), delegate.clone(), mut host)
	wait_proxy(missing, mut host) or { assert err.msg() == 'Remote binary path not set' }
	assert C.wsl_fixture_count(5) == 1 && C.wsl_fixture_count(6) == 1 && C.wsl_fixture_count(7) == 1
	connection.remote_binary_path = [fixture_binary('.local/server')]
	proxy := connection.start_proxy('identifier'.to_owned(), true, fixture_channels(), delegate.clone(), mut host)
	assert wait_proxy(proxy, mut host) or { panic(err) } == 17
	assert host.proxy_spawned == 1 && host.spawned[0].kill_on_drop
	assert host.spawned[0].args.contains('RUST_LOG=debug') && host.spawned[0].args.contains('--reconnect') && host.spawned[0].args.contains('identifier')
	assert C.wsl_fixture_count(2) == 1 && C.wsl_fixture_count(8) == 1
	weak_delegate := cancel_owned_proxy(&connection, mut host)
	assert weak_delegate.upgrade() == none && C.wsl_fixture_count(4) == 1
	assert C.wsl_fixture_count(8) == 2 && C.wsl_fixture_count(2) == 2
}

fn drop_pending_proxy(task ProxyTask) {
	assert task.pending.len == 1
}

fn cancel_owned_proxy(connection &WslRemoteConnection, mut host Host) arc.Weak[WslResource] {
	delegate := shared_resource(4, fixture_release)
	weak := delegate.downgrade()
	task := connection.start_proxy('cancelled'.to_owned(), false, fixture_channels(), delegate.clone(), mut host)
	drop_pending_proxy(task)
	return weak
}

fn test_background_directory_captures_and_task_cleanup() {
	C.wsl_fixture_reset()
	connection := fixture_connection()
	mut host := TestHost{}
	destination := utilpaths.remote_path_new('/remote/directory'.to_owned(), .unix)
	task := connection.upload_directory('local directory'.to_owned(), destination, mut host)
	assert host.directory_tasks.len == 1 && host.directory_tasks[0].options.distro_name == 'Ubuntu'
	wait_directory(task, mut host) or { panic(err) }
	assert host.directory_tasks.len == 0 && C.wsl_fixture_count(9) == 1
	command := host.commands.last().clone()
	assert command.kill_on_drop && command.args.contains('--exec') && command.args.contains('-r') && command.args.last() == '/remote/directory'
}
