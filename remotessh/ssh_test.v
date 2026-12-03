// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module remotessh

import encoding.base64
import sync.arc

__global (
	ssh_fixture FixtureState
)

struct FixtureState {
mut:
	outputs              []ProcessOutput
	output_index         int
	execute_error_at     int = -1
	commands             []CommandTemplate
	inputs               []CommandInput
	reads                []ReadPoll
	read_index           int
	askpass_outcome      AskpassOutcome
	process_status       ExitState
	stderr               string
	resources            []string
	process_releases     []u64
	process_contexts     []u64
	resource_contexts    []u64
	kill_calls           int
	waits                int
	slot_process         u64
	sftp_available       bool
	askpass_error        bool
	built                Text
	download_url         Text
	local_download       string = '/local/server.gz'
	build_calls          int
	local_download_calls int
	rpc_start_error      bool
	rpc_channels         []u64
	rpc_process          u64
	context_closes       int
	api_witness_drops    int
}

struct FixtureApi {
	UnlinkedApi
}

struct ApiDropWitness implements Owned, Drop {
mut:
	id int
}

@[markused]
fn (mut witness ApiDropWitness) drop() {
	if witness.id != 0 {
		ssh_fixture.api_witness_drops++
		witness.id = 0
	}
}

struct OwnedFixtureApi {
	FixtureApi
	witness ApiDropWitness
	payload []string
}

fn retain_and_drop_host_context() {
	host := new_host(0, OwnedFixtureApi{ witness: ApiDropWitness{ id: 1 }, payload: ['owned interface payload'.to_owned()] })
	second := host.clone()
	third := second.clone()
	assert host.strong_count() == 3 && third.strong_count() == 3
	assert ssh_fixture.context_closes == 0 && ssh_fixture.api_witness_drops == 0
}

fn test_shared_host_releases_context_and_dynamic_payload_once() {
	ssh_fixture = FixtureState{}
	retain_and_drop_host_context()
	assert ssh_fixture.context_closes == 1
	assert ssh_fixture.api_witness_drops == 1
}

fn (_ &FixtureApi) release_context(context u64) { ssh_fixture.context_closes++ }

fn (_ &FixtureApi) release_resource(context u64, kind ResourceKind, id u64) {
	ssh_fixture.resources << '${kind}:${id}'
	ssh_fixture.resource_contexts << context
	if kind == .rpc_task {
		ssh_fixture.process_releases << ssh_fixture.rpc_process
		for i, token in ssh_fixture.rpc_channels {
			channel_kind := [ResourceKind.rpc_incoming, .rpc_outgoing, .rpc_activity][i]
			ssh_fixture.resources << '${channel_kind}:${token}'
		}
	}
	if kind == .master_slot && ssh_fixture.slot_process != 0 {
		ssh_fixture.process_releases << ssh_fixture.slot_process
		ssh_fixture.slot_process = 0
	}
}

fn (_ &FixtureApi) release_process(context u64, id u64, kill_on_drop bool) {
	ssh_fixture.process_releases << id
	ssh_fixture.process_contexts << context
}

fn (_ &FixtureApi) parse_ip(value &string) ?SshConnectionHost {
	if *value in ['127.0.0.1', '0.0.0.0'] {
		return SshConnectionHost{ kind: .ipv4, value: value.clone() }
	}
	if *value in ['::1', '2001:db8::1'] {
		return SshConnectionHost{ kind: .ipv6, value: value.clone() }
	}
	return none
}

fn (_ &FixtureApi) split_shell(value &string) ![]string {
	mut tokens := []string{}
	mut current := ''
	mut quote := u8(0)
	mut escaped := false
	mut active := false
	for c in value.bytes() {
		if escaped {
			current += c.ascii_str()
			escaped = false
			active = true
			continue
		}
		if c == `\\` && quote != `'` {
			escaped = true
			active = true
			continue
		}
		if quote != 0 {
			if c == quote { quote = 0 } else { current += c.ascii_str() }
			continue
		}
		if c == `'` || c == `"` {
			quote = c
			active = true
			continue
		}
		if c in [u8(` `), `\t`, `\n`] {
			if active {
				tokens << current.clone()
				current = ''
				active = false
			}
		} else {
			current += c.ascii_str()
			active = true
		}
	}
	if quote != 0 || escaped { return error('unmatched quote') }
	if active { tokens << current }
	return tokens
}

fn (_ &FixtureApi) quote(shell ShellKind, value &string) !string {
	if value.contains('\x00') { return error('shell quoting') }
	mut safe := value.len > 0
	for c in value.bytes() {
		if !(c >= `a` && c <= `z`) && !(c >= `A` && c <= `Z`) && !(c >= `0` && c <= `9`) && c !in '-_./:,+@%'.bytes() {
			safe = false
		}
	}
	if safe { return value.clone() }
	if shell in [.powershell, .pwsh] { return "'" + value.replace("'", "''") + "'" }
	return "'" + value.replace("'", '\'"\'"\'') + "'"
}

fn (api &FixtureApi) quote_program(shell ShellKind, value &string) !string {
	if shell in [.powershell, .pwsh] && value.starts_with('&') {
		rest := (*value)[1..]
		return '&' + api.quote(shell, &rest)!
	}
	return api.quote(shell, value)
}

fn (_ &FixtureApi) prepend_program(shell ShellKind, value &string) string {
	if shell in [.powershell, .pwsh] && !value.starts_with('&') { return '&${*value}' }
	return value.clone()
}

fn (_ &FixtureApi) shell_kind(value &string, windows bool) ShellKind {
	return if windows { .powershell } else { .posix }
}

fn (_ &FixtureApi) normalize_path(value &string, style PathStyle) string {
	return if style == .windows { value.replace('/', '\\') } else { value.clone() }
}

fn (api &FixtureApi) home_relative(shell ShellKind, remainder &Text) !string {
	if !remainder.present { return '"\$HOME"' }
	return '"\$HOME"/' + api.quote(shell, &remainder.value)!
}

fn (_ &FixtureApi) stdio_launcher(shell ShellKind, home &Text, binary &string) !string {
	return 'exec launcher ${*binary}'
}

fn (_ &FixtureApi) retain_valid_env(mut command RemoteCommand) { command.env.delete('BAD=KEY') }

fn (_ &FixtureApi) encode_command(command &RemoteCommand) ![]u8 {
	return '${command.program}|${command.args}|${command.working_dir.present}|${command.env}'.bytes()
}

fn (_ &FixtureApi) parse_platform(value &string) !RemotePlatform {
	if *value == 'Linux x86_64' { return RemotePlatform{ os: .linux, arch: .x86_64 } }
	if *value == 'Darwin arm64' { return RemotePlatform{ os: .macos, arch: .aarch64 } }
	return error('unsupported platform')
}

fn (_ &FixtureApi) parse_os_version(os RemoteOs, value &string) Text {
	return text(value.trim_space())
}

fn (_ &FixtureApi) parse_shell(value &string, fallback &string) string {
	return if value.trim_space().len == 0 { fallback.clone() } else { value.trim_space() }
}

fn (_ &FixtureApi) parse_home_dir(value &string) Text { return text(value.trim_space()) }

fn (_ &FixtureApi) os_version_command(os RemoteOs) CommandTemplate {
	return CommandTemplate{ program: 'cmd.exe', args: ['/c', 'ver'] }
}

fn (_ &FixtureApi) home_dir_command() CommandTemplate {
	return CommandTemplate{ program: 'print-home' }
}

fn (_ &FixtureApi) remote_server_dir() string { return '.zed_server' }

fn (_ &FixtureApi) release_name(channel ReleaseChannel) string { return channel.str() }

fn (_ &FixtureApi) execute(context u64, command &CommandTemplate, input &CommandInput) !ProcessOutput {
	index := ssh_fixture.output_index
	ssh_fixture.output_index++
	ssh_fixture.commands << command.clone()
	ssh_fixture.inputs << input.clone()
	if index == ssh_fixture.execute_error_at { return error('native execute failed') }
	if index >= ssh_fixture.outputs.len {
		return error('unexpected execute ${index}: ${command.program} ${command.args}')
	}
	return ssh_fixture.outputs[index].clone()
}

fn (_ &FixtureApi) spawn_process(context u64, command CommandTemplate) !u64 {
	ssh_fixture.commands << command.clone()
	return 3
}

fn (_ &FixtureApi) take_stdout(context u64, process u64) ! {}

fn (_ &FixtureApi) poll_stdout(context u64, process u64) !ReadPoll {
	if ssh_fixture.read_index >= ssh_fixture.reads.len { return ReadPoll{ state: .eof } }
	result := ssh_fixture.reads[ssh_fixture.read_index].clone()
	ssh_fixture.read_index++
	return result
}

fn (_ &FixtureApi) wait_readiness(context u64, process u64, askpass u64) ! {
	ssh_fixture.waits++
	if ssh_fixture.waits > 20 { return error('fixture stalled') }
}

fn (_ &FixtureApi) read_stderr(context u64, process u64) !string {
	return ssh_fixture.stderr.clone()
}

fn (_ &FixtureApi) kill_process(context u64, process u64) ! { ssh_fixture.kill_calls++ }

fn (_ &FixtureApi) try_status(context u64, process u64) !ExitState {
	return ssh_fixture.process_status
}

fn (_ &FixtureApi) wait_status(context u64, process u64) !int { return 0 }

fn (_ &FixtureApi) create_master_slot(context u64, process u64) u64 {
	ssh_fixture.slot_process = process
	return 4
}

fn (_ &FixtureApi) take_master(context u64, slot u64) u64 {
	id := ssh_fixture.slot_process
	ssh_fixture.slot_process = 0
	return id
}

fn (_ &FixtureApi) create_temp_dir(context u64, prefix &string) !TempDirInfo {
	return TempDirInfo{ id: 1, path: '/temp/zed-ssh-session' }
}

fn (_ &FixtureApi) create_askpass(context u64) !AskpassInfo {
	if ssh_fixture.askpass_error { return error('askpass unavailable') }
	return AskpassInfo{ id: 2, script_path: '/askpass.sh', socket_path: '/askpass.sock' }
}

fn (_ &FixtureApi) poll_askpass(context u64, askpass u64, timeout_ms u64) AskpassOutcome {
	assert timeout_ms == 17000
	return ssh_fixture.askpass_outcome
}

fn (_ &FixtureApi) askpass_password(context u64, askpass u64) Text { return Text{} }

fn (_ &FixtureApi) encrypt_empty_password(context u64) Text { return text('encrypted-empty') }

fn (_ &FixtureApi) create_password_proxy(context u64, password Text) !PasswordProxyInfo {
	assert password.present
	return PasswordProxyInfo{ id: 5, script_path: '/proxy.sh', socket_path: '/proxy.sock' }
}

fn (_ &FixtureApi) executable_available(context u64, program &string) bool {
	return ssh_fixture.sftp_available
}

fn (_ &FixtureApi) environment_variable(context u64, name &string) Text { return Text{} }

fn (_ &FixtureApi) metadata_size(context u64, path &string) !u64 { return 1024 }

fn (_ &FixtureApi) now_millis(context u64) u64 { return 10 }

fn (_ &FixtureApi) build_remote_server(context u64, platform RemotePlatform, exists bool) !Text {
	ssh_fixture.build_calls++
	return ssh_fixture.built.clone()
}

fn (_ &FixtureApi) download_url(context u64, platform RemotePlatform, channel ReleaseChannel, version &Text) !Text {
	return ssh_fixture.download_url.clone()
}

fn (_ &FixtureApi) download_local(context u64, platform RemotePlatform, channel ReleaseChannel, version &Text) !string {
	ssh_fixture.local_download_calls++
	return ssh_fixture.local_download.clone()
}

fn fixture_host() Host { return new_host(0, FixtureApi{}) }

fn fixture_connection(options SshConnectionOptions, windows bool) SshRemoteConnection {
	host := fixture_host()
	return SshRemoteConnection{
		host:                     host.clone()
		killed:                   arc.new_atomic(false)
		master_slot:              resource(&host, .master_slot, 0)
		temp_dir:                 resource(&host, .temp_dir, 0)
		socket:                   new_socket_posix(options, '/control.sock')
		ssh_platform:             RemotePlatform{ os: if windows { .windows } else { .linux } }
		ssh_path_style:           if windows { .windows } else { .unix }
		ssh_shell:                if windows { 'powershell.exe' } else { '/bin/bash' }
		ssh_shell_kind:           if windows { .powershell } else { .posix }
		ssh_default_system_shell: '/bin/sh'
		remote_binary_path:       text('.zed_server/server')
	}
}

fn test_options_and_exact_parser_quirks() {
	host := fixture_host()
	line := "'ssh' -p2222 -lold user@nested@host:23 -Fconfig -i 'key file'"
	options := parse_command_line(&line, &host) or { panic(err) }
	assert options.username.value == 'user@nested'
	assert options.port.value == 23
	assert options.host.value == 'host'
	assert options.args.values == ['-Fconfig', '-i', 'key file']
	assert options.ssh_destination_args() == ['-l', 'user@nested', '--', 'host']
	bare := 'ssh'
	assert (parse_command_line(&bare, &host) or { panic(err) }).host.value == 'ssh'
	malformed_port := 'host -pnot-a-port'
	assert !(parse_command_line(&malformed_port, &host) or { panic(err) }).port.present
	ipv6 := '-l-user [2001:db8::1]:65535'
	six := parse_command_line(&ipv6, &host) or { panic(err) }
	assert six.host.kind == .ipv6
	assert six.connection_string() == '-user@[2001:db8::1]:65535'
	assert six.ssh_destination_args() == ['-l', '-user', '--', '2001:db8::1']
	rejected := 'host -L8080:localhost:80'
	mut error_text := ''
	parse_command_line(&rejected, &host) or { error_text = err.msg() }
	assert error_text.starts_with('unsupported argument:')
	spec := '[::1]:8080:[2001:db8::1]:443'
	forward := parse_port_forward_spec(&spec) or { panic(err) }
	assert forward.local_host.value == '::1' && forward.remote_host.value == '2001:db8::1'
	assert forward.local_port == 8080 && forward.remote_port == 443
	bad := '65536'
	mut failed := false
	parse_port_number(&bad) or { failed = true }
	assert failed
}

fn test_command_construction_and_borrows() {
	ssh_fixture = FixtureState{}
	options := SshConnectionOptions{
		host:               SshConnectionHost{ value: '-host' }
		username:           text('-user')
		port:               Port{true, 2222}
		args:               Texts{ present: true, values: ['-X', '-Y', '-v'] }
		connection_timeout: Port{true, 9}
	}
	connection := fixture_connection(options, false)
	input := CommandRequest{
		program:     text('printf')
		args:        ['hello; world']
		env:         {
			'X': 'a b'
		}
		working_dir: text('~/project;bad')
		interactive: .no
	}
	command := connection.build_command(input) or { panic(err) }
	assert command.args[command.args.len - 5..command.args.len - 1] == ['-l', '-user', '--', '-host']
	assert command.args.last() == 'cd "\$HOME"/\'project;bad\' && exec env \'X=a b\' printf \'hello; world\''
	assert '-T' in command.args
	extra := ['-C']
	source := '/tmp/a"b\\c'
	destination := 'path\\'
	scp := connection.build_scp_command(&source, &destination, &extra)
	assert '-X' !in scp.args && '-Y' !in scp.args
	assert '-P' in scp.args && '-p' !in scp.args
	assert 'ConnectTimeout=9' !in scp.args
	assert scp.args.last() == '-user@-host:path\\'
	assert sftp_put_command(&source, &destination) == 'put "/tmp/a\\"b\\\\c" "path\\\\"\n'
	remote := RemoteCommand{
		program:     'printf'
		args:        ['ok']
		env:         {
			'BAD=KEY': 'bad'
			'SAFE':    'yes'
		}
		working_dir: text('~/dir')
	}
	result := connection.build_stdio_command(remote) or { panic(err) }
	assert result.input.bytestr().contains('false')
	assert !result.input.bytestr().contains('BAD=KEY')
}

fn test_windows_encoding_and_tty_modes() {
	ssh_fixture = FixtureState{}
	connection := fixture_connection(SshConnectionOptions{ host: SshConnectionHost{ value: 'host' } }, true)
	command := connection.build_command(CommandRequest{
		program:     text('echo')
		args:        ['café😀']
		env:         {
			'SKIPPED': 'yes'
		}
		interactive: .yes
	}) or { panic(err) }
	assert command.args.last().starts_with('"powershell.exe -E ')
	assert command.args.last().ends_with('"')
	plain := connection.build_command(CommandRequest{ program: text('echo'), args: ['hello'], interactive: .no }) or { panic(err) }
	assert plain.args.last().starts_with('powershell.exe -E ')
	unicode := 'café😀'
	encoded := encode_powershell(&unicode)
	bytes := base64.decode(encoded)
	assert bytes == [u8(99), 0, 97, 0, 102, 0, 233, 0, 61, 216, 0, 222]
}

fn test_environment_probe_retry_and_error_order() {
	ssh_fixture = FixtureState{
		outputs: [ProcessOutput{ stdout: 'banner only' },
			ProcessOutput{ stdout: '\x00/bin/bash\x00Linux x86_64\x0024.04\x000' }]
	}
	host := fixture_host()
	socket := new_socket_posix(SshConnectionOptions{ host: SshConnectionHost{ value: 'host' } }, '/socket')
	result := socket.environment_posix(&host) or { panic(err) }
	assert result.shell == '/bin/bash' && result.os_version.value == '24.04'
	assert ssh_fixture.commands.len == 2
	assert ssh_fixture.inputs[0].present && !ssh_fixture.inputs[1].present
	ssh_fixture = FixtureState{ outputs: [ProcessOutput{ status: 7, stderr: 'remote error', write_error: text('broken pipe') }] }
	mut error_text := ''
	command_output(CommandTemplate{ program: 'probe' }, CommandInput{ present: true, bytes: [u8(1)] }, &host) or { error_text = err.msg() }
	assert error_text.contains('remote error') && !error_text.contains('broken pipe')
	ssh_fixture = FixtureState{ outputs: [ProcessOutput{ status: 1, stderr: 'probe failed' }] }
	mut probe_failed := false
	socket.environment_posix(&host) or { probe_failed = true }
	assert probe_failed && ssh_fixture.commands.len == 1
	invalid_windows := '\x00powershell.exe\x00I386\x00version\x000'
	mut architecture_failed := false
	parse_windows_environment(&invalid_windows, &host) or { architecture_failed = true }
	assert architecture_failed
}

fn test_sftp_fallback_and_process_error_boundaries() {
	connection := fixture_connection(SshConnectionOptions{}, false)
	source := '/source'
	destination := '.zed_server/file'
	ssh_fixture = FixtureState{
		sftp_available: true
		outputs:        [
			ProcessOutput{ status: 1, stderr: 'sftp failed' },
			ProcessOutput{},
		]
	}
	connection.upload_file(&source, &destination) or { panic(err) }
	assert ssh_fixture.commands.map(it.program) == ['sftp', 'scp']
	ssh_fixture = FixtureState{
		sftp_available: true
		outputs:        [
			ProcessOutput{ write_error: text('pipe failed') },
			ProcessOutput{},
		]
	}
	mut failed := false
	connection.upload_file(&source, &destination) or { failed = true }
	assert failed && ssh_fixture.commands.len == 1
	ssh_fixture = FixtureState{ sftp_available: true, execute_error_at: 0 }
	failed = false
	connection.upload_file(&source, &destination) or { failed = true }
	assert failed && ssh_fixture.commands.len == 1
}

fn test_download_fallback_only_when_executable_missing() {
	connection := fixture_connection(SshConnectionOptions{}, false)
	url := 'https://fixture.invalid/server.gz'
	temporary := 'server.gz'
	ssh_fixture = FixtureState{
		outputs: [
			ProcessOutput{ status: 1, stderr: 'curl network failure' },
			ProcessOutput{},
		]
	}
	mut error_text := ''
	connection.download_binary_on_server(&url, &temporary) or { error_text = err.msg() }
	assert error_text.contains('curl network failure') && ssh_fixture.commands.len == 2
	ssh_fixture = FixtureState{
		outputs: [ProcessOutput{ status: 1 }, ProcessOutput{ status: 1 }, ProcessOutput{}]
	}
	connection.download_binary_on_server(&url, &temporary) or { panic(err) }
	assert ssh_fixture.commands.len == 3
	assert ssh_fixture.commands[2].args.last().contains('wget')
}

fn run_cancelled_constructor() {
	host := fixture_host()
	new_connection(host, SshConnectionOptions{ host: SshConnectionHost{ value: 'host' } }, KnownOs{ present: true, value: .linux }, false, Release{ channel: .stable, version: '1.0.0' }) or {
		assert err.msg().contains('SSH connection canceled')
		return
	}
	assert false
}

fn test_biased_cancellation_and_drop_lifetimes() {
	ssh_fixture = FixtureState{ outputs: [ProcessOutput{ status: 1 }], askpass_outcome: .cancelled, reads: [ReadPoll{ state: .eof }] }
	run_cancelled_constructor()
	assert ssh_fixture.read_index == 0
	assert ssh_fixture.kill_calls == 1
	assert ssh_fixture.process_releases == [u64(3)]
	assert ssh_fixture.resources.filter(it == 'askpass:2').len == 1
	assert ssh_fixture.resources.filter(it == 'temp_dir:1').len == 1
}

fn test_kill_reused_session_and_shared_killed_state() {
	ssh_fixture = FixtureState{}
	connection := fixture_connection(SshConnectionOptions{}, false)
	assert !connection.has_been_killed()
	connection.kill() or { panic(err) }
	assert connection.has_been_killed()
	assert ssh_fixture.kill_calls == 0
}

fn test_borrowed_and_owned_cow() {
	value := SshConnectionHost{ kind: .hostname, value: 'host'.to_owned() }
	cow := value.to_cow()
	assert cow.source_was_borrowed()
	copy := cow.into_owned()
	assert copy == 'host' && value.value == 'host'
	ip := SshConnectionHost{ kind: .ipv6, value: '::1'.to_owned() }
	owned := ip.to_cow()
	assert !owned.source_was_borrowed()
	assert owned.into_owned() == '::1'
}

fn (_ &FixtureApi) start_rpc(context u64, process MasterProcess, input RpcChannels) !u64 {
	return fixture_start_rpc(process, input)
}

fn fixture_start_rpc(process MasterProcess, input RpcChannels) !u64 {
	mut child := process
	mut channels := input
	if ssh_fixture.rpc_start_error {
		return error('rpc startup failed')
	}
	incoming, outgoing, activity := channels.take_ids()
	ssh_fixture.rpc_channels = [incoming, outgoing, activity]
	ssh_fixture.rpc_process = child.take_native()
	return 6
}

fn (_ &FixtureApi) wait_rpc(context u64, task u64) !int { return 17 }

fn test_optional_equality_ignores_inactive_storage() {
	a := SshConnectionOptions{
		username:      Text{ value: 'ignored' }
		port:          Port{ value: 42 }
		args:          Texts{ values: ['ignored'] }
		port_forwards: Forwards{ values: [SshPortForwardOption{ local_port: 1 }] }
	}
	b := SshConnectionOptions{}
	assert a.equals(&b)
	empty := SshConnectionOptions{ username: text('') }
	assert !empty.equals(&b)
	list := SshConnectionOptions{ args: Texts{ present: true } }
	assert !list.equals(&b)
}

fn start_and_drop_proxy() {
	connection := fixture_connection(SshConnectionOptions{}, false)
	task := connection.start_proxy('session'.to_owned(), true, new_rpc_channels(fixture_host(), 11, 12, 13)) or { panic(err) }
	assert task.wait() or { panic(err) } == 17
	assert ssh_fixture.process_releases.len == 0
}

fn test_proxy_task_owns_process_and_channels() {
	ssh_fixture = FixtureState{}
	start_and_drop_proxy()
	assert ssh_fixture.process_releases == [u64(3)]
	assert ssh_fixture.resources.filter(it == 'rpc_task:6').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_incoming:11').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_outgoing:12').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_activity:13').len == 1
	assert ssh_fixture.commands[0].kill_on_drop
	assert ssh_fixture.commands[0].args.last().contains('--reconnect')
}

fn test_proxy_early_failure_releases_channels() {
	ssh_fixture = FixtureState{}
	mut connection := fixture_connection(SshConnectionOptions{}, false)
	connection.remote_binary_path = Text{}
	mut failed := false
	connection.start_proxy('session'.to_owned(), false, new_rpc_channels(fixture_host(), 21, 22, 23)) or { failed = true }
	assert failed && ssh_fixture.commands.len == 0
	assert ssh_fixture.resources.filter(it == 'rpc_incoming:21').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_outgoing:22').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_activity:23').len == 1
}

fn test_master_windows_marker() {
	ssh_fixture = FixtureState{
		reads: [
			ReadPoll{ state: .bytes, data: 'banner\nZED_SSH_CON' },
			ReadPoll{ state: .bytes, data: 'NECTION_ESTABLISHED\n' },
		]
	}
	host := fixture_host()
	script, socket := '/askpass', '/askpass.sock'
	mut process := new_master_windows(&host, &script, &socket, [], ['--', 'host']) or { panic(err) }
	process.wait_connected_windows() or { panic(err) }
	assert ssh_fixture.read_index == 2
	assert ssh_fixture.commands[0].args.last() == "echo 'ZED_SSH_CONNECTION_ESTABLISHED'; exec \$0"
}

fn test_environment_parse_error_precedence() {
	host := fixture_host()
	posix := '\x00/bin/sh\x00unsupported'
	mut message := ''
	parse_posix_environment(&posix, &host) or { message = err.msg() }
	assert message == 'unsupported platform'
	windows := '\x00cmd.exe\x00I386'
	parse_windows_environment(&windows, &host) or { message = err.msg() }
	assert message.contains('windows-I386')
}

fn test_proxy_native_failure_releases_transferred_owners() {
	ssh_fixture = FixtureState{ rpc_start_error: true }
	connection := fixture_connection(SshConnectionOptions{}, false)
	mut failed := false
	connection.start_proxy('session'.to_owned(), false, new_rpc_channels(fixture_host(), 31, 32, 33)) or { failed = true }
	assert failed
	assert ssh_fixture.process_releases == [u64(3)]
	assert ssh_fixture.resources.filter(it == 'rpc_incoming:31').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_outgoing:32').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_activity:33').len == 1
}

fn test_unlinked_rpc_error_releases_consumed_owners() {
	ssh_fixture = FixtureState{}
	api := UnlinkedApi{}
	mut failed := false
	api.start_rpc(0, MasterProcess{ host: fixture_host(), id: 3 }, new_rpc_channels(fixture_host(), 41, 42, 43)) or { failed = true }
	assert failed
	assert ssh_fixture.process_releases == [u64(3)]
	assert ssh_fixture.resources.filter(it == 'rpc_incoming:41').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_outgoing:42').len == 1
	assert ssh_fixture.resources.filter(it == 'rpc_activity:43').len == 1
}

fn test_rpc_failure_preserves_distinct_process_and_channel_contexts() {
	ssh_fixture = FixtureState{}
	api := UnlinkedApi{}
	child := MasterProcess{ host: new_host(101, FixtureApi{}), id: 51 }
	channels := new_rpc_channels(new_host(202, FixtureApi{}), 61, 62, 63)
	mut failed := false
	api.start_rpc(101, child, channels) or { failed = true }
	assert failed
	assert ssh_fixture.process_releases == [u64(51)]
	assert ssh_fixture.process_contexts == [u64(101)]
	assert ssh_fixture.resource_contexts == [u64(202), 202, 202]
	assert ssh_fixture.resources == ['rpc_incoming:61', 'rpc_outgoing:62', 'rpc_activity:63']
}

fn construct_reused_session() {
	connection := new_connection(fixture_host(), SshConnectionOptions{ host: SshConnectionHost{ value: 'host' } }, KnownOs{ present: true, value: .linux }, false, Release{ channel: .stable, version: '1.0.0' }) or { panic(err) }
	assert connection.socket.socket_path == '/existing.sock'
	assert connection.remote_binary_path.value == '.zed_server/zed-remote-server-stable-1.0.0'
	connection.kill() or { panic(err) }
	assert connection.has_been_killed()
}

fn test_complete_reused_session_constructor() {
	ssh_fixture = FixtureState{
		outputs: [
			ProcessOutput{ stdout: 'controlpath /existing.sock\n' },
			ProcessOutput{},
			ProcessOutput{ stdout: '\x00/bin/bash\x00Linux x86_64\x0024.04\x000' },
			ProcessOutput{ stdout: '/home/user' },
			ProcessOutput{},
		]
	}
	construct_reused_session()
	assert ssh_fixture.commands.len == 5
	assert ssh_fixture.process_releases.len == 0 && ssh_fixture.kill_calls == 0
	assert ssh_fixture.resources == ['temp_dir:1']
}

fn construct_windows_session() {
	connection := new_connection(fixture_host(), SshConnectionOptions{ host: SshConnectionHost{ value: 'host' } }, KnownOs{ present: true, value: .windows }, true, Release{ channel: .stable, version: '1.0.0' }) or { panic(err) }
	assert connection.socket.local_windows
	assert connection.socket.envs['ZED_ASKPASS_SOCKET'] == '/proxy.sock'
	assert connection.remote_binary_path.value.ends_with('.exe')
	connection.kill() or { panic(err) }
	assert connection.has_been_killed()
}

fn test_complete_windows_constructor_and_teardown() {
	ssh_fixture = FixtureState{
		reads:   [ReadPoll{ state: .bytes, data: 'ZED_SSH_CONNECTION_ESTABLISHED\n' }]
		outputs: [
			ProcessOutput{ stdout: '\x00powershell.exe\x00AMD64\x00Windows 10\x000' },
			ProcessOutput{},
		]
	}
	construct_windows_session()
	assert ssh_fixture.kill_calls == 1
	assert ssh_fixture.process_releases == [u64(3)]
	assert ssh_fixture.resources.filter(it == 'password_proxy:5').len == 1
	assert ssh_fixture.resources.filter(it == 'master_slot:4').len == 1
	assert ssh_fixture.resources.filter(it == 'temp_dir:1').len == 1
	assert ssh_fixture.resources.index('password_proxy:5') < ssh_fixture.resources.index('temp_dir:1')
}
