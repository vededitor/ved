module remotetransport

import sync.arc

fn test_platform_shell_and_framed_home_parsers() {
	output := 'shell banner\nLinux armv8l\n'
	platform := parse_platform(&output) or { panic(err) }
	assert platform.os == .linux && platform.arch == .aarch64
	unsupported := 'Linux armv7l'
	parse_platform(&unsupported) or { assert err.msg().contains('armv7l') }
	bare := 'Linux'
	parse_platform(&bare) or { assert err.msg().contains('unknown uname') }
	shell := 'banner\n/bin/zsh\n'
	fallback := '/bin/sh'
	empty := '  '
	assert parse_shell(&shell, &fallback) == '/bin/zsh'
	assert parse_shell(&empty, &fallback) == '/bin/sh'
	home := 'noise\nZED_HOME_BEGIN\r\n/home/user with spaces\r\nZED_HOME_END\nnoise'
	assert (parse_home_dir(&home) or { '' }) == '/home/user with spaces'
	bad := 'ZED_HOME_BEGIN\nrelative/path\nZED_HOME_END'
	assert parse_home_dir(&bad) == none
	replacement := 'ZED_HOME_BEGIN\n/home/�\nZED_HOME_END'
	assert parse_home_dir(&replacement) == none
}

fn test_os_versions_localized_windows_and_rolling_linux() {
	linux := 'ID=arch'
	assert (parse_os_version(.linux, &linux) or { '' }) == 'arch'
	mac := 'noise\n15.6.1'
	assert (parse_os_version(.macos, &mac) or { '' }) == '15.6.1'
	windows := 'Localized text [10.0.19045.5011]'
	assert (parse_windows_version(&windows) or { '' }) == '10.0.19045'
	invalid := '4294967296.1.2 then 6.2.3'
	assert (parse_windows_version(&invalid) or { '' }) == '6.2.3'
	assert os_version_command(.windows).args == ['/c', 'ver']
}

struct MockStdio {
mut:
	events            []IoEvent
	next              int
	incoming_messages []string
	logs              []string
	activity_count    int
	waits             int
}

fn (mut h MockStdio) poll(_ u64) !IoEvent {
	if h.next >= h.events.len { return IoEvent{ kind: .outgoing_closed } }
	event := h.events[h.next].clone()
	h.next++
	return event
}

fn (mut h MockStdio) write_message(_ u64, message &Envelope, mut scratch []u8) ! {
	scratch = message.bytes.clone()
}

fn (mut h MockStdio) message_len_size() int { return 2 }

fn (mut h MockStdio) message_len(header &[]u8) !int {
	return int((*header)[0]) * 256 + int((*header)[1])
}

fn (mut h MockStdio) decode_envelope(bytes &[]u8) !Envelope {
	return Envelope{ bytes: bytes.clone() }
}

fn (mut h MockStdio) incoming(envelope Envelope) ! {
	h.incoming_messages << envelope.bytes.bytestr()
}

fn (mut h MockStdio) activity() { h.activity_count++ }

fn (mut h MockStdio) structured_log(line &[]u8) bool { return line.bytestr().starts_with('{') }

fn (mut h MockStdio) raw_log(line &string) { h.logs << line.clone() }

fn (mut h MockStdio) wait_exit(_ u64) !ExitStatus {
	h.waits++
	return ExitStatus{ signal: 15 }
}

fn test_partial_stdio_frames_lines_activity_and_child_release() {
	mut host := MockStdio{
		events: [
			IoEvent{ kind: .stdout_data, bytes: [u8(0)] },
			IoEvent{ kind: .stdout_data, bytes: [u8(3), 97] },
			IoEvent{ kind: .stdout_data, bytes: [u8(98), 99, 0, 1, 100] },
			IoEvent{ kind: .stderr_data, bytes: 'one'.bytes() },
			IoEvent{ kind: .stderr_data, bytes: '\ntwo\n{"structured":true}\ntrailing'.bytes() },
			IoEvent{ kind: .stdout_eof },
		]
	}
	releases := arc.new_atomic(0)
	captured := releases.clone()
	task := handle_rpc_messages_over_child_process_stdio(Child{
		id:      1
		release: fn [captured] (_ u64) {
			captured.add(1)
		}
	})
	status := run_stdio_task(task, mut host) or { panic(err) }
	assert status == 15 && host.waits == 1
	assert host.incoming_messages == ['abc', 'd']
	assert host.logs == ['(remote) one\n', '(remote) two\n']
	assert host.activity_count == 4
	assert releases.load() == 1
}

fn test_truncated_frame_reports_stdout_error_after_waiting_for_child() {
	mut host := MockStdio{
		events: [
			IoEvent{ kind: .stdout_data, bytes: [u8(0), 4, 97] },
			IoEvent{ kind: .stdout_eof },
		]
	}
	task := handle_rpc_messages_over_child_process_stdio(Child{ id: 1 })
	run_stdio_task(task, mut host) or {
		assert err.msg() == 'stdout: unexpected end of file'
		assert host.waits == 1
		return
	}
	assert false
}

struct MockBuild {
	os_name      string = 'linux'
	arch_name    string = 'x86_64'
	fail_command bool
mut:
	variables map[string]string
	binaries  map[string]bool
	commands  []Command
	statuses  []string
	copies    []string
	removals  []string
}

fn (mut h MockBuild) env(name &string) !Maybe[string] {
	if value := h.variables[*name] { return Maybe[string]{ value: value.clone() } }
	return Maybe[string]{}
}

fn (mut h MockBuild) exists(path &string) bool { return *path == '/copy/server' }

fn (mut h MockBuild) host_os() string { return h.os_name.clone() }

fn (mut h MockBuild) host_arch() string { return h.arch_name.clone() }

fn (mut h MockBuild) repo_root() !string { return '/repo' }

fn (mut h MockBuild) current_dir() !string { return '/cwd' }

fn (mut h MockBuild) which(binary &string) !Maybe[string] {
	if h.binaries[*binary] { return Maybe[string]{ value: '/bin/' + *binary } }
	return Maybe[string]{}
}

fn (mut h MockBuild) run(command &Command) !CommandOutput {
	assert command.kill_on_drop && command.inherit_stdout && command.inherit_stderr
	h.commands << command.clone()
	return CommandOutput{ success: !h.fail_command, stderr: 'failed' }
}

fn (mut h MockBuild) status(message &string) { h.statuses << message.clone() }

fn (mut h MockBuild) copy(source &string, destination &string) ! {
	h.copies << source.clone() + ' -> ' + *destination
}

fn (mut h MockBuild) remove(path &string) ! { h.removals << path.clone() }

fn test_native_build_copy_override_opt_out_and_musl_flags() {
	platform := Platform{ os: .linux, arch: .x86_64 }
	mut host := MockBuild{}
	result := build_remote_server_from_source(&platform, false, mut host) or { panic(err) }
	assert (result.value or { '' }) == '/repo/target/remote_server/x86_64-unknown-linux-musl/debug/remote-server'
	assert host.commands.len == 1 && host.commands[0].program == 'cargo'
	assert host.commands[0].env['RUSTFLAGS'].contains('+crt-static')
	host.variables['ZED_BUILD_REMOTE_SERVER'] = 'never'
	assert (build_remote_server_from_source(&platform, false, mut host) or { panic(err) }).value == none
	host.variables['ZED_COPY_REMOTE_SERVER'] = '/copy/server'
	assert ((build_remote_server_from_source(&platform, false, mut host) or { panic(err) }).value or { '' }) == '/copy/server'
	assert host.commands.len == 1
}

fn test_cross_build_installs_zig_helper_after_target_and_preserves_nomusl() {
	platform := Platform{ os: .linux, arch: .aarch64 }
	mut host := MockBuild{
		variables: {
			'ZED_BUILD_REMOTE_SERVER': 'nocompress nomusl'
		}
		binaries:  {
			'zig':    true
			'rustup': true
		}
	}
	result := build_remote_server_from_source(&platform, false, mut host) or { panic(err) }
	assert (result.value or { '' }).contains('aarch64-unknown-linux-gnu')
	assert host.commands.len == 3
	assert host.commands[0].program == '/bin/rustup'
	assert host.commands[1].args == ['install', '--locked', 'cargo-zigbuild']
	assert host.commands[2].args[0] == 'zigbuild'
	assert !host.commands[2].env['RUSTFLAGS'].contains('+crt-static')
}

fn test_windows_archive_names_and_command_failure() {
	platform := Platform{ os: .windows, arch: .x86_64 }
	mut host := MockBuild{
		os_name:   'windows'
		variables: {
			'ZED_BUILD_REMOTE_SERVER': 'always'
		}
	}
	result := build_remote_server_from_source(&platform, false, mut host) or { panic(err) }
	assert (result.value or { '' }).ends_with('remote-server.zip')
	assert host.copies.len == 1 && host.copies[0].ends_with('remote_server.exe')
	assert host.commands[1].program == 'powershell.exe'
	assert host.removals[0].ends_with('remote_server.exe')
	mut failed := MockBuild{ fail_command: true }
	linux := Platform{ os: .linux, arch: .x86_64 }
	build_remote_server_from_source(&linux, false, mut failed) or {
		assert err.msg().contains('Failed to run command: cargo')
		return
	}
	assert false
}

fn test_raw_remote_logs_replace_invalid_utf8_and_empty_musl_library_keeps_flag() {
	mut host := MockStdio{
		events: [
			IoEvent{ kind: .stderr_data, bytes: [u8(0xf0), 0x9f, 0x92, 65, 10] },
			IoEvent{ kind: .stderr_eof },
		]
	}
	task := handle_rpc_messages_over_child_process_stdio(Child{ id: 1 })
	assert run_stdio_task(task, mut host) or { panic(err) } == 15
	assert host.logs == ['(remote) �A\n']
	mut build := MockBuild{ variables: {
		'ZED_ZSTD_MUSL_LIB': ''
	} }
	platform := Platform{ os: .linux, arch: .x86_64 }
	build_remote_server_from_source(&platform, false, mut build) or { panic(err) }
	assert build.commands[0].env['RUSTFLAGS'].ends_with(' -C link-arg=-L')
}
