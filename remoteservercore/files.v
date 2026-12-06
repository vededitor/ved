// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservercore

import sync.arc

fn path_join(parent string, child string) string {
	if child.starts_with('/') || (child.len > 2 && child[1] == `:`) { return child }
	if parent == '' { return child }
	return '${parent.trim_right('/\\')}/${child}'
}

fn file_name(path &string) string { return path.replace('\\', '/').all_after_last('/') }

fn parent_path(path &string) string {
	value := path.replace('\\', '/')
	if !value.contains('/') { return '' }
	return value.all_before_last('/')
}

fn extension(path &string) string {
	name := file_name(path)
	if !name.contains('.') || name.starts_with('.') && name.count('.') == 1 { return '' }
	return name.all_after_last('.')
}

fn with_extension(path &string, replacement string) string {
	name := file_name(path)
	if extension(path) == '' { return '${*path}.${replacement}' }
	return path[..path.len - name.len] + name.all_before_last('.') + '.' + replacement
}

fn tilde(host &Host, path &string) string {
	if *path == '~' { return host.process.home_dir() }
	if path.starts_with('~/') { return path_join(host.process.home_dir(), path[2..]) }
	return path.clone()
}

pub fn server_paths_new(host &Host, identifier string) !ServerPaths {
	server_dir := path_join(host.paths.server_state, identifier)
	host.fs.create_dir_all(server_dir) or { return error('Failed to create server_dir `${server_dir}`: ${err}') }
	host.fs.create_dir_all(host.paths.logs) or { return error('Failed to create logs_dir `${host.paths.logs}`: ${err}') }
	return ServerPaths{ log_file: path_join(host.paths.logs, 'server-${identifier}.log'), pid_file: path_join(server_dir.clone(), 'server.pid'), stdin_socket: path_join(server_dir.clone(), 'stdin.sock'), stdout_socket: path_join(server_dir.clone(), 'stdout.sock'), stderr_socket: path_join(server_dir.clone(), 'stderr.sock') }
}

pub fn init_paths(host &Host) ! {
	for path in [host.paths.config, host.paths.extensions, host.paths.languages, host.paths.logs,
		host.paths.temp, host.paths.hang_traces, host.paths.remote_extensions,
		host.paths.remote_uploads] {
		host.fs.create_dir_all(path) or { return error('creating directory ${path}: ${err}') }
	}
}

pub struct RotatingLogFile implements Drop {
mut:
	path       string
	file       FileOwner
	size_bytes u64
	host       arc.Arc[Host]
	released   bool
}

pub fn open_rotating_log(host &arc.Arc[Host], path string) !RotatingLogFile {
	if metadata := host.get().fs.metadata(path) {
		if metadata.size >= remote_server_log_max_bytes {
			rotate_log_file(host.get(), path, rotated_log_path(path)) or { return error('failed to rotate existing remote server log: ${err}') }
		}
	}
	mut file := open_log_file(host.get(), path) or { return error('failed to open remote server log: ${err}') }
	metadata := file.borrow().metadata() or {
		file.drop()
		return error('failed to read remote server log metadata: ${err}')
	}
	return RotatingLogFile{ path: path, file: file, size_bytes: metadata.size, host: host.clone() }
}

@[markused]
pub fn (mut log RotatingLogFile) drop() {
	if log.released { return }
	log.released = true
	log.file.drop()
	log.host.drop()
	log.path = ''
}

pub fn (mut log RotatingLogFile) rotate() ! {
	log.file.borrow().flush()!
	rotate_log_file(log.host.get(), log.path, rotated_log_path(log.path))!
	replacement := open_log_file(log.host.get(), log.path)!
	log.file.drop()
	log.file = replacement
	log.size_bytes = 0
}

pub fn (mut log RotatingLogFile) write(bytes &[]u8) !int {
	// Avoid overflow in Rust's saturating_add comparison.
	if log.size_bytes > remote_server_log_max_bytes || u64(bytes.len) > remote_server_log_max_bytes - log.size_bytes {
		log.rotate()!
	}
	log.file.borrow().write_all(bytes)!
	log.size_bytes += u64(bytes.len)
	return bytes.len
}

pub fn (mut log RotatingLogFile) flush() ! { log.file.borrow().flush()! }

pub fn open_log_file(host &Host, path string) !FileOwner { return host.fs.open_append(path) }

pub fn rotated_log_path(path string) string { return with_extension(path, '1.log') }

pub fn rotate_log_file(host &Host, path string, rotated_path string) ! {
	host.fs.remove_file(rotated_path) or { if err.code() != 2 { return err } }
	host.fs.rename(path, rotated_path) or { if err.code() != 2 { return err } }
}

pub struct MultiWrite implements Drop {
mut:
	file     RotatingLogFile
	channel  arc.Arc[ChannelOwner]
	buffer   []u8
	released bool
}

@[markused]
pub fn (mut writer MultiWrite) drop() {
	if writer.released { return }
	writer.released = true
	writer.file.drop()
	writer.channel.drop()
	writer.buffer = []u8{}
}

pub fn (mut writer MultiWrite) write(bytes &[]u8) !int {
	writer.file.write(bytes)!
	writer.buffer << *bytes
	return bytes.len
}

pub fn (mut writer MultiWrite) flush() ! {
	message := Envelope{ kind: 'log', json: writer.buffer.bytestr() }
	writer.channel.get().borrow().send(&message)!
	writer.buffer = []u8{}
	writer.file.flush()!
}

pub fn init_logging_proxy(host &arc.Arc[Host]) {
	host.get().runtime.install_proxy_logger(LogFormatter{ host: host.clone(), prefix: '(remote proxy) ' })
}

pub fn init_logging_server(host &arc.Arc[Host], path string) !arc.Arc[ChannelOwner] {
	file := open_rotating_log(host, path) or { return error('Failed to open rotating remote server log file: ${err}') }
	channel := host.get().runtime.channel('log')
	host.get().runtime.install_panic_hook(PanicHook{ host: host.clone(), previous: [host.get().runtime.take_panic_hook()] })
	host.get().runtime.install_server_logger(MultiWrite{ file: file, channel: channel.sender.clone() }, LogFormatter{ host: host.clone(), prefix: '(remote server) ' })
	return channel.receiver.clone()
}

pub fn check_server_running(host &Host, pid u32) !bool {
	return host.process.command_success(&ProcessCommand{ program: 'kill', args: ['-0', '${pid}'] })
}

fn parse_pid(contents string) ?u32 {
	if contents.len == 0 { return none }
	mut value := u64(0)
	for index, byte in contents {
		if byte == `+` && index == 0 { continue }
		if byte < `0` || byte > `9` { return none }
		value = value * 10 + u64(byte - `0`)
		if value > u64(0xffffffff) { return none }
	}
	if contents == '+' { return none }
	return u32(value)
}

pub fn check_pid_file(host &Host, path string) !OptionalPid {
	contents := host.fs.read_text(path) or { return OptionalPid{} }
	pid := parse_pid(contents) or { return OptionalPid{} }
	host.process.log('debug', 'Checking if process with PID ${pid} exists...')
	for process in host.process.processes(false) {
		if process.pid == pid { return OptionalPid{ value: pid } }
	}
	host.fs.remove_file(path) or { return error('Failed to remove PID file for missing process (pid `${pid}`: ${err}') }
	return OptionalPid{}
}

pub fn write_pid_file(host &Host, path string, pid u32) ! {
	if host.fs.exists(path) { host.fs.remove_file(path)! }
	host.process.log('debug', 'writing PID ${pid} to file ${path}')
	host.fs.write_text(path, pid.str()) or { return error('Failed to write PID file: ${err}') }
}

pub fn kill_running_server(host &Host, pid u32, paths &ServerPaths) ! {
	host.process.log('info', 'killing existing server with PID ${pid}')
	for process in host.process.processes(false) {
		if process.pid == pid && !host.process.kill(pid) {
			return ExecuteProxyError{ kind: .kill_running, detail: 'Failed to kill existing server with pid `${pid}`' }
		}
	}
	for path in [paths.pid_file, paths.stdin_socket, paths.stdout_socket, paths.stderr_socket] {
		host.process.log('debug', 'cleaning up file ${path} before starting new server')
		host.fs.remove_file(path) or {}
	}
}

fn server_command(binary string, paths &ServerPaths, windows bool) ProcessCommand {
	return ProcessCommand{
		program:        binary
		args:           ['run', '--log-file', paths.log_file, '--pid-file', paths.pid_file,
			'--stdin-socket', paths.stdin_socket, '--stdout-socket', paths.stdout_socket,
			'--stderr-socket', paths.stderr_socket]
		null_stdio:     true
		creation_flags: if windows {
			u32(0x01000008)
		} else {
			0
		}
	}
}

// Detach from the console and break away from sshd's job so closing the SSH session doesn't kill the daemon.
pub fn spawn_server_windows(host &Host, binary string, paths &ServerPaths) ! {
	command := server_command(binary, paths, true)
	host.process.spawn(&command) or { return error('failed to launch server process: ${err}') }
}

pub fn spawn_server_normal(host &Host, binary string, paths &ServerPaths) ! {
	command := server_command(binary, paths, false)
	host.process.spawn(&command) or { return error('failed to launch server process: ${err}') }
}

pub fn spawn_server(host &Host, paths &ServerPaths) ! {
	for name, path in {
		'stdin':  paths.stdin_socket
		'stdout': paths.stdout_socket
		'stderr': paths.stderr_socket
	} {
		if host.fs.exists(path) {
			host.fs.remove_file(path) or { return error('failed to remove ${name} socket: ${err}') }
		}
	}
	binary := host.process.current_exe() or { return error('failed to get current_exe: ${err}') }
	if host.platform == .windows {
		spawn_server_windows(host, binary, paths)!
	} else {
		spawn_server_normal(host, binary, paths)!
	}
	mut waited := i64(0)
	for !host.fs.exists(paths.stdout_socket) || !host.fs.exists(paths.stdin_socket) || !host.fs.exists(paths.stderr_socket) {
		host.process.log('debug', 'waiting for server to be ready to accept connections...')
		host.process.sleep_ms(20)
		waited += 20
		if waited > 10000 {
			return error('failed to wait for server to be ready to accept connections')
		}
	}
	host.process.log('info', 'server ready to accept connections. total time waited: ${waited}ms')
}

pub fn is_new_version(version string, current_version string) bool {
	value := parse_version(version) or { return false }
	current := parse_version(current_version) or { return false }
	return compare_versions(&value, &current) >= 0
}

pub fn is_file_in_use(host &Host, name string) bool {
	for process in host.process.processes(true) {
		if executable := process.executable {
			if file_name(executable) == name { return true }
		}
	}
	return false
}

pub fn cleanup_old_binaries(host &Host) ! {
	prefix := 'zed-remote-server-${host.build.channel_name()}-'
	for path in host.fs.read_dir(host.paths.server_binaries)! {
		name := file_name(path)
		if name.starts_with(prefix) && !is_new_version(name[prefix.len..], host.build.package_version) && !is_file_in_use(host, name) {
			host.process.log('info', 'removing old remote server binary: ${path}')
			host.fs.remove_file(path)!
		}
	}
}

// Remove this once 223 goes stable, we only have this to clean up old binaries on WSL
// we no longer download them into this folder, we use the same folder as other remote servers
pub fn cleanup_old_binaries_wsl(host &Host) {
	host.fs.remove_dir_all(host.paths.wsl_binaries) or { return }
	host.process.log('info', 'removing old wsl remote server folder: ${host.paths.wsl_binaries}')
}

pub fn collect_crash_files(host &Host) ![]CrashReport {
	mut legacy_panics := []string{}
	mut crashes := []CrashReport{}
	for path in host.fs.read_dir(host.paths.logs)! {
		match extension(path) {
			'panic' {
				if !file_name(path).starts_with('zed') { continue }
				legacy_panics << host.fs.read_text(path) or { return error('error reading panic file: ${err}') }
				host.fs.remove_file(path) or { host.process.log('error', 'error removing panic: ${err}') }
			}
			'dmp' {
				json_path := with_extension(path, 'json')
				json := host.fs.read_text(json_path) or {
					host.process.log('error', "Couldn't find json metadata for crash: ${path}")
					continue
				}
				crashes << CrashReport{ metadata: json, minidump_contents: host.fs.read_bytes(path)! }
				host.fs.remove_file(path) or { host.process.log('error', '${err}') }
				host.fs.remove_file(json_path) or { host.process.log('error', '${err}') }
			}
			else {}
		}
	}
	return crashes
}
