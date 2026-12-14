module remotetransport

import strconv
import modules.foundation.utilcore
import log

pub struct Maybe[T] {
pub:
	value ?T
}

pub enum RemoteOs {
	macos
	linux
	windows
}

pub enum RemoteArch {
	aarch64
	x86_64
}

pub struct Platform {
pub:
	os   RemoteOs
	arch RemoteArch
}

pub fn (platform Platform) os_name() string {
	return match platform.os {
		.macos { 'macos' }
		.linux { 'linux' }
		.windows { 'windows' }
	}
}

pub fn (platform Platform) arch_name() string {
	return match platform.arch {
		.aarch64 { 'aarch64' }
		.x86_64 { 'x86_64' }
	}
}

pub fn parse_platform(output &string) !Platform {
	trimmed := output.trim_space()
	uname := trimmed.all_after_last('\n')
	space := uname.index(' ') or { return error('unknown uname: "${uname}"') }
	os_name := uname[..space]
	arch_name := uname[space + 1..]
	os := match os_name {
		'Darwin' { RemoteOs.macos }
		'Linux' { RemoteOs.linux }
		else {
			return error('Prebuilt remote servers are not yet available for "${os_name}". See https://zed.dev/docs/remote-development')
		}
	}
	// exclude armv5,6,7 as they are 32-bit.
	arch := if arch_name.starts_with('armv8') || arch_name.starts_with('armv9') || arch_name.starts_with('arm64') || arch_name.starts_with('aarch64') {
		RemoteArch.aarch64
	} else if arch_name.starts_with('x86') {
		RemoteArch.x86_64
	} else {
		return error('Prebuilt remote servers are not yet available for "${arch_name}". See https://zed.dev/docs/remote-development')
	}
	return Platform{ os: os, arch: arch }
}

pub struct Command implements IClone {
pub:
	program        string
	args           []string
	env            map[string]string
	directory      string
	kill_on_drop   bool = true
	inherit_stdout bool = true
	inherit_stderr bool = true
}

pub fn os_version_command(os RemoteOs) Command {
	return match os {
		// Matches the `/etc/os-release` parsing in `client::telemetry::os_version`.
		.linux { Command{ program: 'cat', args: ['/etc/os-release'] } }
		.macos { Command{ program: 'sw_vers', args: ['-productVersion'] } }
		// Prints e.g. "Microsoft Windows [Version 10.0.19045.5011]".
		.windows { Command{ program: 'cmd.exe', args: ['/c', 'ver'] } }
	}
}

pub fn parse_os_version(os RemoteOs, output &string) ?string {
	trimmed := output.trim_space()
	if trimmed.len == 0 { return none }
	match os {
		.linux { return utilcore.parse_os_release(&trimmed) }
		.macos {
			// `sw_vers -productVersion` prints a single version line.
			last := trimmed.all_after_last('\n').trim_space()
			if last.len == 0 { return none }
			return last.clone()
		}
		.windows { return parse_windows_version(&trimmed) }
	}
}

pub fn parse_windows_version(output &string) ?string {
	mut start := 0
	for i in 0 .. output.len + 1 {
		if i < output.len && ((*output)[i].is_digit() || (*output)[i] == `.`) { continue }
		if i > start {
			token := output[start..i]
			parts := token.split('.').filter(it.len > 0)
			if parts.len >= 3 {
				mut valid := true
				for part in parts {
					strconv.parse_uint(part, 10, 32) or {
						valid = false
						continue
					}
				}
				if valid { return parts[..3].join('.') }
			}
		}
		start = i + 1
	}
	return none
}

pub fn parse_shell(output &string, fallback_shell &string) string {
	trimmed := output.trim_space()
	shell := trimmed.all_after_last('\n')
	if shell.len == 0 {
		log.error('\$SHELL is not set, falling back to ${*fallback_shell}')
		return fallback_shell.clone()
	}
	return shell.clone()
}

pub const home_dir_program = '/bin/sh'
pub const home_dir_args = ['-c', 'printf ZED_HOME_BEGIN; echo; pwd; printf ZED_HOME_END']

pub fn parse_home_dir(output &string) ?string {
	begin := output.index('ZED_HOME_BEGIN') or { return none }
	after_begin := output[begin + 'ZED_HOME_BEGIN'.len..]
	end := after_begin.last_index('ZED_HOME_END') or { return none }
	framed := after_begin[..end]
	ending := if framed.starts_with('\r\n') { '\r\n' } else { '\n' }
	if !framed.starts_with(ending) || !framed.ends_with(ending) || framed.len < ending.len * 2 {
		return none
	}
	home := framed[ending.len..framed.len - ending.len]
	if !home.starts_with('/') || home.contains('�') { return none }
	return home.clone()
}

pub struct Child implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

pub fn ignore_release(_ u64) {}

pub fn (mut child Child) drop() { child.release(child.id) }

pub struct Envelope {
pub:
	bytes []u8
}

pub enum IoKind {
	outgoing
	stdout_data
	stderr_data
	outgoing_closed
	stdout_eof
	stderr_eof
	failure
}

pub struct IoEvent implements IClone {
pub:
	kind          IoKind
	bytes         []u8
	stream        string
	error_message string
}

pub struct StdioTask {
pub:
	child Child
}

// Protocol methods are typed placeholders for the sibling protocol module.
// Native polling selects whichever of stdin/stdout/stderr becomes ready first.
pub interface StdioHost {
mut:
	poll(child_id u64) !IoEvent
	write_message(child_id u64, message &Envelope, mut scratch []u8) !
	message_len_size() int
	message_len(header &[]u8) !int
	decode_envelope(body &[]u8) !Envelope
	incoming(envelope Envelope) !
	activity()
	structured_log(line &[]u8) bool
	raw_log(line &string)
	wait_exit(child_id u64) !ExitStatus
}

pub fn handle_rpc_messages_over_child_process_stdio(child Child) StdioTask {
	return StdioTask{ child: child }
}

pub fn run_stdio_task(task StdioTask, mut host StdioHost) !int {
	mut stdin_buffer := []u8{}
	mut stdout_buffer := []u8{}
	mut stderr_buffer := []u8{}
	mut stream_error := ''.to_owned()
	header_size := host.message_len_size()
	if header_size <= 0 { return error('invalid protocol message length size') }
	mut expected_body := -1
	mut finished := false
	for !finished {
		event := host.poll(task.child.id) or {
			stream_error = err.msg()
			break
		}
		match event.kind {
			.outgoing {
				envelope := Envelope{ bytes: event.bytes.clone() }
				host.write_message(task.child.id, &envelope, mut stdin_buffer) or {
					stream_error = 'stdin: ${err.msg()}'
					finished = true
				}
			}
			.stdout_data {
				stdout_buffer << event.bytes
				for {
					if expected_body < 0 {
						if stdout_buffer.len < header_size { break }
						header := stdout_buffer[..header_size].clone()
						expected_body = host.message_len(&header) or {
							stream_error = 'stdout: ${err.msg()}'
							finished = true
							break
						}
						if expected_body < 0 {
							stream_error = 'stdout: invalid message length'
							finished = true
							break
						}
						stdout_buffer = stdout_buffer[header_size..].clone()
					}
					if stdout_buffer.len < expected_body { break }
					body := stdout_buffer[..expected_body].clone()
					envelope := host.decode_envelope(&body) or {
						stream_error = 'stdout: ${err.msg()}'
						finished = true
						break
					}
					stdout_buffer = stdout_buffer[expected_body..].clone()
					expected_body = -1
					host.activity()
					host.incoming(envelope) or {}
				}
			}
			.stderr_data {
				stderr_buffer << event.bytes
				mut consumed := 0
				for i, byte in stderr_buffer {
					if byte != `\n` { continue }
					line := stderr_buffer[consumed..i].clone()
					if !host.structured_log(&line) {
						message := '(remote) ${lossy_utf8(&line)}\n'
						host.raw_log(&message)
					}
					consumed = i + 1
				}
				stderr_buffer = stderr_buffer[consumed..].clone()
				host.activity()
			}
			.stdout_eof {
				if stdout_buffer.len > 0 || expected_body >= 0 {
					stream_error = 'stdout: unexpected end of file'
				}
				finished = true
			}
			.outgoing_closed, .stderr_eof { finished = true }
			.failure {
				stream_error = '${event.stream}: ${event.error_message}'
				finished = true
			}
		}
	}
	// Child status is awaited even when one of the stream futures failed.
	exit_status := host.wait_exit(task.child.id)!
	status := exit_status.code or { if exit_status.unix { exit_status.signal or { 1 } } else { 1 } }
	if stream_error.len > 0 { return error(stream_error) }
	return status
}

pub enum RemoteServerBuildMode {
	native
	xwin
	zig
}

pub fn (mode RemoteServerBuildMode) build_command() []string {
	return match mode {
		.native { ['build'] }
		.xwin { ['xwin', 'build'] }
		.zig { ['zigbuild'] }
	}
}

pub struct CommandOutput {
pub:
	success bool
	stderr  string
}

pub interface BuildHost {
mut:
	env(name &string) !Maybe[string]
	exists(path &string) bool
	host_os() string
	host_arch() string
	repo_root() !string
	current_dir() !string
	which(binary &string) !Maybe[string]
	run(command &Command) !CommandOutput
	status(message &string)
	copy(source &string, destination &string) !
	remove(path &string) !
}

pub fn run_cmd(command &Command, mut host BuildHost) ! {
	output := host.run(command)!
	if !output.success {
		return error('Failed to run command: ${command.program} ${command.args}: output: ${output.stderr}')
	}
}

pub fn which(binary_name &string, mut host BuildHost) !Maybe[string] {
	return host.which(binary_name) or { return error("Failed to run 'which' to find the binary '${*binary_name}': ${err.msg()}") }
}

pub fn ensure_rustup_target(triple &string, mut host BuildHost) ! {
	borrowed_literal_0 := 'rustup'

	borrowed_literal_1 := 'Adding rustup target for cross-compilation'

	rustup_result := which(&borrowed_literal_0, mut host)!
	rustup := rustup_result.value or { return error('rustup not found on \$PATH, install rustup (see https://rustup.rs/)') }
	host.status(&borrowed_literal_1)
	log.info('adding rustup target')
	root := host.repo_root() or { return error('locating the zed checkout to add the rustup target: ${err.msg()}') }
	command := Command{ program: rustup, args: ['target', 'add', triple.clone()], directory: root }
	run_cmd(&command, mut host)!
}

fn environment(name &string, fallback &string, mut host BuildHost) string {
	value := host.env(name) or { return fallback.clone() }
	return value.value or { fallback.clone() }
}

fn with_extension(path &string, extension &string) string {
	slash := path.last_index('/') or { -1 }
	dot := path.last_index('.') or { -1 }
	stem := if dot > slash { path[..dot] } else { path.clone() }
	return if extension.len == 0 { stem.clone() } else { '${stem}.${*extension}' }
}

pub fn build_remote_server_from_source(platform &Platform, binary_exists_on_server bool, mut host BuildHost) !Maybe[string] {
	borrowed_literal_2 := 'ZED_COPY_REMOTE_SERVER'

	borrowed_literal_4 := 'ZED_BUILD_REMOTE_SERVER'

	borrowed_literal_5 := 'nocompress'

	borrowed_literal_6 := 'RUSTFLAGS'

	borrowed_literal_8 := 'ZED_ZSTD_MUSL_LIB'

	borrowed_literal_10 := 'Building remote server binary from source'

	borrowed_literal_11 := 'zig'

	borrowed_literal_12 := 'cargo-zigbuild'

	borrowed_literal_13 := 'Installing cargo-zigbuild for cross-compilation'

	borrowed_literal_14 := 'clang'

	borrowed_literal_15 := 'cargo-xwin'

	borrowed_literal_16 := 'Adding llvm-tools for cross-compilation'

	borrowed_literal_17 := 'Compressing binary'

	borrowed_literal_18 := 'gz'

	borrowed_literal_19 := 'zip'

	copy_result := host.env(&borrowed_literal_2) or { Maybe[string]{} }
	if copy_path := copy_result.value {
		if host.exists(&copy_path) { return Maybe[string]{ value: copy_path.clone() } }
		log.warn('ZED_COPY_REMOTE_SERVER path does not exist, falling back to ZED_BUILD_REMOTE_SERVER: ${copy_path}')
	}
	// By default, we make building remote server from source opt-out and we do not force artifact compression
	// for quicker builds.
	setting := environment(&borrowed_literal_4, &borrowed_literal_5, mut host)
	if setting == 'never' { return Maybe[string]{} }
	if setting in ['false', 'no', 'off', '0'] {
		if binary_exists_on_server { return Maybe[string]{} }
		log.warn('ZED_BUILD_REMOTE_SERVER is disabled, but no server binary exists on the server')
	}
	use_musl := !setting.contains('nomusl')
	suffix := match platform.os {
		.linux {
			if use_musl { 'unknown-linux-musl' } else { 'unknown-linux-gnu' }
		}
		.macos { 'apple-darwin' }
		.windows { 'pc-windows-msvc' }
	}
	triple := '${platform.arch_name()}-${suffix}'
	rust_flags_result := host.env(&borrowed_literal_6) or {
		log.error('Failed to get env var `RUSTFLAGS` value: ${err.msg()}')
		Maybe[string]{}
	}
	mut rust_flags := rust_flags_result.value or { ''.to_owned() }
	if platform.os == .linux && use_musl {
		rust_flags += ' -C target-feature=+crt-static'
		library_result := host.env(&borrowed_literal_8) or { Maybe[string]{} }
		if library := library_result.value { rust_flags += ' -C link-arg=-L${library}' }
	}
	host_os := host.host_os()
	host_arch := host.host_arch()
	mode := if platform.os_name() == host_os && platform.arch_name() == host_arch {
		RemoteServerBuildMode.native
	} else if platform.os == .windows {
		RemoteServerBuildMode.xwin
	} else {
		RemoteServerBuildMode.zig
	}
	match mode {
		.native {
			host.status(&borrowed_literal_10)
			log.info('building remote server binary from source')
		}
		.zig {
			if (which(&borrowed_literal_11, mut host)!).value == none {
				if host_os == 'windows' {
					return error('zig not found on \$PATH, install zig (use `winget install -e --id zig.zig` or see https://ziglang.org/learn/getting-started or use zigup)')
				}
				return error('zig not found on \$PATH, install zig (see https://ziglang.org/learn/getting-started or use zigup)')
			}
			ensure_rustup_target(&triple, mut host)!
			if (which(&borrowed_literal_12, mut host)!).value == none {
				host.status(&borrowed_literal_13)
				log.info('installing cargo-zigbuild')
				run_cmd(&Command{ program: 'cargo', args: ['install', '--locked', 'cargo-zigbuild'] }, mut host)!
			}
			message := 'Building remote binary from source for ${triple} with Zig'
			host.status(&message)
			log.info('building remote binary from source for ${triple} with Zig')
		}
		.xwin {
			if (which(&borrowed_literal_14, mut host)!).value == none {
				return error('clang not found on \$PATH, install clang to cross-compile the Windows remote server (see https://clang.llvm.org/)')
			}
			if (which(&borrowed_literal_15, mut host)!).value == none {
				return error("cargo-xwin not found on \$PATH. Install it with `cargo install --locked cargo-xwin`.\n\nNote that cargo-xwin downloads Microsoft's CRT and Windows SDK; by using it you accept Microsoft's license (see https://go.microsoft.com/fwlink/?LinkId=2086102)")
			}
			ensure_rustup_target(&triple, mut host)!
			host.status(&borrowed_literal_16)
			log.info('adding llvm-tools component')
			root := host.repo_root() or { return error('locating the zed checkout to add the llvm-tools component: ${err.msg()}') }
			run_cmd(&Command{
				program:   'rustup'
				directory: root
				args:      ['component', 'add', 'llvm-tools']
			}, mut host)!
			message := 'Building remote binary from source for ${triple} with xwin'
			host.status(&message)
			log.info('building remote binary from source for ${triple} with xwin')
		}
	}
	root := host.repo_root() or { return error('locating the zed checkout to build remote_server from source: ${err.msg()}') }
	mut args := mode.build_command()
	args << ['--package', 'remote_server', '--features', 'debug-embed', '--target-dir',
		'target/remote_server', '--target', triple.clone()]
	run_cmd(&Command{
		program:   'cargo'
		directory: root.clone()
		args:      args
		env:       {
			'RUSTFLAGS': rust_flags.clone()
		}
	}, mut host)!
	binary_root := host.repo_root() or { return error('locating the zed checkout that built remote_server from source: ${err.msg()}') }
	binary := '${binary_root}/target/remote_server/${triple}/debug/remote-server' + if platform.os == .windows {
		'.exe'
	} else {
		''
	}
	if setting.contains('nocompress') { return Maybe[string]{ value: binary.clone() } }
	host.status(&borrowed_literal_17)
	mut archive := ''.to_owned()
	if host_os != 'windows' {
		run_cmd(&Command{ program: 'gzip', args: ['-f', binary.clone()] }, mut host)!
		archive = with_extension(&binary, &borrowed_literal_18)
	} else {
		archive = with_extension(&binary, &borrowed_literal_19)
		if host.exists(&archive) { host.remove(&archive)! }
		// SSH clients expect the underscore name inside the archive.
		name := if platform.os == .windows { 'remote_server.exe' } else { 'remote_server' }
		archive_binary := binary.all_before_last('/') + '/' + name
		host.copy(&binary, &archive_binary)!
		compress := "Compress-Archive -Path '${archive_binary}' -DestinationPath '${archive}' -Force"
		run_cmd(&Command{ program: 'powershell.exe', args: ['-NoProfile', '-Command', compress] }, mut host)!
		host.remove(&archive_binary)!
	}
	if archive.starts_with('/') || (archive.len > 1 && archive[1] == `:`) {
		return Maybe[string]{ value: archive }
	}
	cwd := host.current_dir()!
	return Maybe[string]{ value: '${cwd.trim_right('/')}/${archive}' }
}

pub struct ExitStatus {
pub:
	code   ?int
	signal ?int
	unix   bool = true
}
