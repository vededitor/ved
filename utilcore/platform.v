// SPDX-License-Identifier: GPL-3.0-or-later
module utilcore

import sync.arc

@[noinit]
pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut value NativeResource) drop() { value.release(value.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeResource{ id: id, release: release }) }
}

pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }

pub fn (value &Handle) identity() u64 { return value.owner.get().id }

pub fn (value &Handle) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &'a Handle) native['a]() &'a NativeResource { return value.owner.get() }

pub fn (mut value Handle) drop() { value.owner.drop() }

const env_allow_root = 'ZED_ALLOW_ROOT'
const env_shell = 'SHELL'
const env_path = 'PATH'

pub struct ContextError implements IError {
pub:
	context string
	cause   string
}

pub fn (problem &ContextError) msg() string { return problem.context.clone() }

pub fn (problem &ContextError) code() int { return 0 }

pub fn (problem &ContextError) debug_message() string {
	return '${problem.context}: ${problem.cause}'
}

pub enum Platform {
	macos
	windows
	linux
	freebsd
	other_unix
	other
}

pub enum ShellKind {
	posix
	fish
	powershell
	cmd
	other
}

pub struct Path implements Owned, IClone, Drop {
pub mut:
	display string
	native  []Handle
}

pub fn (mut path Path) drop() {
	unsafe {
		path.native.free()
		path.display.free()
	}
	path.display = ''
}

pub struct OpenFileLimits implements Copy {
pub:
	soft u64
	hard u64
}

pub struct PasswdEntry implements Owned {
pub:
	found  bool
	status int
	uid    u64
	shell  string
}

pub struct EnvironmentEntry implements Owned, IClone {
pub:
	name  string
	value string
}

pub struct EnvironmentPoll implements Owned {
pub:
	pending bool
	entries []EnvironmentEntry
}

pub interface EnvironmentFuture {
mut:
	poll() !EnvironmentPoll
	drop()
}

pub struct Command implements Owned, Drop {
pub:
	native Handle @[required]
}

pub fn (mut command Command) drop() { command.native.drop() }

// Only imported OS, path, shell, executor and logging operations belong here.
pub interface PlatformHost {
mut:
	platform() Platform
	effective_uid_is_root() bool
	env(name &string) ?string
	set_env(name &string, value &string)
	write_stderr(message &string)
	exit_process(code int)
	open_file_limits() !OpenFileLimits
	set_open_file_limits(soft u64, hard u64) !
	invalid_argument_code() int
	passwd_buffer_size() i64
	current_uid() u64
	passwd_entry(uid u64, buffer_size u64) PasswdEntry
	current_exe() !Path
	current_directory() !Path
	parent(path &Path) ?Path
	join(path &Path, suffix &string) Path
	file_name_utf8(path &Path) ?string
	with_file_name(path &Path, name &string) Path
	path_from_string(value &string) Path
	path_exists(path &Path) bool
	is_file(path &Path) bool
	canonicalize(path &Path) !Path
	paths_equal(left &Path, right &Path) bool
	shell_safe(path &Path, kind ShellKind) !string
	system_shell() string
	home_directory() Path
	capture_environment(shell string, arguments []string, directory Path) EnvironmentFuture
	register_pre_exec(command &Command, action PreExecAction)
	setsid() int
	log_info(message string)
	log_error(message string)
}

fn is_unix(platform Platform) bool { return platform in [.macos, .linux, .freebsd, .other_unix] }

// Prevents execution of the application with root privileges on Unix systems.
//
// This function checks if the current process is running with root privileges
// and terminates the program with an error message unless explicitly allowed via the
// `ZED_ALLOW_ROOT` environment variable.
pub fn prevent_root_execution(mut host PlatformHost) {
	if !is_unix(host.platform()) { return }
	is_root := host.effective_uid_is_root()
	allow_root := if value := host.env(&env_allow_root) { value == 'true' } else { false }
	if is_root && !allow_root {
		message := "Error: Running Zed as root or via sudo is unsupported.\n       Doing so (even once) may subtly break things for all subsequent non-root usage of Zed.\n       It is untested and not recommended, don't complain when things break.\n       If you wish to proceed anyways, set `ZED_ALLOW_ROOT=true` in your environment.\n"
		host.write_stderr(&message)
		host.exit_process(1)
	}
}

// Raises the soft limit on open file descriptors without changing the hard limit.
//
// Call during startup, before spawning children that will inherit the limit.
pub fn increase_open_file_limit(mut host PlatformHost) ! {
	if !is_unix(host.platform()) { return }
	limits := host.open_file_limits() or { return ContextError{ context: 'getrlimit(RLIMIT_NOFILE)', cause: err.msg() } }
	// These are startup targets, not OS ceilings. Preserve higher inherited limits.
	target := if host.platform() == .macos { u64(10240) } else { u64(65536) }
	mut requested := if limits.hard < target { limits.hard } else { target }
	for requested > limits.soft {
		host.set_open_file_limits(requested, limits.hard) or {
			// Some systems enforce a ceiling below the reported hard limit.
			if err.code() != host.invalid_argument_code() || requested == limits.soft + 1 {
				return ContextError{ context: 'setrlimit(RLIMIT_NOFILE)', cause: err.msg() }
			}
			requested = limits.soft + (requested - limits.soft) / 2
			continue
		}
		host.log_info('raised open file soft limit from ${limits.soft} to ${requested}')
		return
	}
}

pub fn load_shell_from_passwd(mut host PlatformHost) ! {
	buflen := host.passwd_buffer_size()
	buffer_size := if buflen < 0 { u64(1024) } else { u64(buflen) }
	uid := host.current_uid()
	entry := host.passwd_entry(uid, buffer_size)
	if !entry.found { return error('passwd entry for uid ${uid} not found') }
	// SAFETY: If `getpwuid_r` doesn't error, we have the entry here.
	if entry.status != 0 {
		return error('call to getpwuid_r failed. uid: ${uid}, status: ${entry.status}')
	}
	if entry.uid != uid {
		return error('passwd entry has different uid (${entry.uid}) than getuid (${uid}) returned')
	}
	mut should_set := true
	if current := host.env(&env_shell) {
		if current == entry.shell {
			should_set = false
		} else {
			path := host.path_from_string(&current)
			should_set = !host.path_exists(&path)
		}
	}
	if should_set {
		host.log_info('updating SHELL environment variable to value from passwd entry: "${entry.shell}"')
		host.set_env(&env_shell, &entry.shell)
	}
}

// Returns a shell escaped path for the current zed executable
pub fn get_shell_safe_zed_path(kind ShellKind, mut host PlatformHost) !string {
	mut path := host.current_exe() or { return ContextError{ context: 'Failed to determine current zed executable path.', cause: err.msg() } }
	if host.platform() == .linux && !host.is_file(&path) {
		if name := host.file_name_utf8(&path) {
			if name.ends_with(' (deleted)') {
				// Might have been deleted during update; let's use the new binary if there is one.
				truncated := name[..name.len - ' (deleted)'.len]
				path = host.with_file_name(&path, &truncated)
			}
		}
	}
	return host.shell_safe(&path, kind) or { return ContextError{ context: 'Failed to shell-escape Zed executable path.', cause: err.msg() } }
}

// Returns a path for the zed cli executable, this function
// should be called from the zed executable, not zed-cli.
pub fn get_zed_cli_path(mut host PlatformHost) !Path {
	zed_path := host.current_exe() or { return ContextError{ context: 'Failed to determine current zed executable path.', cause: err.msg() } }
	parent := host.parent(&zed_path) or { return error('Failed to determine parent directory of zed executable path.') }
	locations := match host.platform() {
		.macos {
			// On macOS, the zed executable and zed-cli are inside the app bundle,
			// so here ./cli is for both installed and development builds.
			['./cli']
		}
		.windows {
			// bin/zed.exe is for installed builds, ./cli.exe is for development builds.
			['bin/zed.exe', './cli.exe']
		}
		.linux, .freebsd {
			// bin is the standard, ./cli is for the target directory in development builds.
			['../bin/zed', './cli']
		}
		else { return error('unsupported platform for determining zed-cli path') }
	}
	for location in locations {
		candidate := host.join(&parent, &location)
		resolved := host.canonicalize(&candidate) or { continue }
		if !host.paths_equal(&resolved, &zed_path) { return resolved }
	}
	return error('could not find zed-cli from any of: ${locations.join(', ')}')
}

pub struct LoginEnvironmentTask implements Owned, Drop {
mut:
	future        []EnvironmentFuture
	started       bool
	done          bool
	errors        []string
	error_context string
}

pub fn load_login_shell_environment() LoginEnvironmentTask { return LoginEnvironmentTask{} }

pub fn (mut task LoginEnvironmentTask) drop() {
	unsafe {
		task.future.free()
		task.errors.free()
		task.error_context.free()
	}
	task.error_context = ''
}

pub fn (mut task LoginEnvironmentTask) poll(mut host PlatformHost) !bool {
	if task.done {
		if task.errors.len > 0 {
			return ContextError{ context: task.error_context.clone(), cause: task.errors[0].clone() }
		}
		return true
	}
	if !task.started {
		task.started = true
		load_shell_from_passwd(mut host) or { host.log_error(err.msg()) }
		// If possible, we want to `cd` in the user's `$HOME` to trigger programs
		// such as direnv, asdf, mise, ... to adjust the PATH. These tools often hook
		// into shell's `cd` command (and hooks) to manipulate env.
		// We do this so that we get the env a user would have when spawning a shell
		// in home directory.
		task.future << host.capture_environment(host.system_shell(), []string{}, host.home_directory())
	}
	response := task.future[0].poll() or {
		task.done = true
		task.error_context = 'capturing environment with "${host.system_shell()}"'
		task.errors << err.msg()
		unsafe { task.future.free() }
		return ContextError{ context: task.error_context.clone(), cause: task.errors[0].clone() }
	}
	if response.pending { return false }
	for entry in &response.entries {
		// Skip SHLVL to prevent it from polluting Zed's process environment.
		// The login shell used for env capture increments SHLVL, and if we propagate it,
		// terminals spawned by Zed will inherit it and increment again, causing SHLVL
		// to start at 2 instead of 1 (and increase by 2 on each reload).
		if entry.name == 'SHLVL' { continue }
		host.set_env(&entry.name, &entry.value)
	}
	shell := host.env(&env_shell) or { ''.to_owned() }
	path := host.env(&env_path) or { ''.to_owned() }
	host.log_info('set environment variables from shell:${shell}, path:${path}')
	task.done = true
	unsafe { task.future.free() }
	return true
}

pub enum PreExecAction {
	start_new_session
}

pub fn (action PreExecAction) run(mut host PlatformHost) ! {
	match action {
		.start_new_session { host.setsid() }
	}
}

// Configures the process to start a new session, to prevent interactive shells from taking control
// of the terminal.
//
// For more details: <https://registerspill.thorstenball.com/p/how-to-lose-control-of-your-shell>
pub fn set_pre_exec_to_start_new_session['a](command &'a Command, mut host PlatformHost) &'a Command {
	// safety: code in pre_exec should be signal safe.
	// https://man7.org/linux/man-pages/man7/signal-safety.7.html
	if is_unix(host.platform()) { host.register_pre_exec(command, .start_new_session) }
	return command
}
