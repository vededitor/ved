// SPDX-License-Identifier: GPL-3.0-or-later
module utilshellenv

import json2
import os
import modules.foundation.shellutil
import encoding.utf8

pub fn parse_env_map_from_noisy_output(output &string) !map[string]string {
	for position in 0 .. output.len {
		if (*output)[position] != `{` { continue }
		mut depth := 0
		mut quoted := false
		mut escaped := false
		for end in position .. output.len {
			byte := (*output)[end]
			if quoted {
				if escaped { escaped = false } else if byte == `\\` { escaped = true } else if byte == `"` { quoted = false }
				continue
			}
			if byte == `"` { quoted = true; continue }
			if byte == `{` { depth++ }
			if byte == `}` {
				depth--
				if depth == 0 {
					candidate := (*output)[position..end + 1]
					mut values := map[string]string{}
                    if decode_string_map(&candidate, mut values) { return values }
					break
				}
			}
		}
	}
	return error('Failed to find JSON in shell output: ${*output}')
}

fn decode_string_map(candidate &string, mut values map[string]string) bool {
	if candidate.len < 2 || (*candidate)[0] != `{` { return false }
	mut position := skip_json_space(candidate, 1)
	if position < candidate.len && (*candidate)[position] == `}` {
		return skip_json_space(candidate, position + 1) == candidate.len
	}
	for position < candidate.len {
		key, key_end := decode_json_string(candidate, position) or { return false }
		position = skip_json_space(candidate, key_end)
		if position >= candidate.len || (*candidate)[position] != `:` { return false }
		position = skip_json_space(candidate, position + 1)
		value, value_end := decode_json_string(candidate, position) or { return false }
		// Validate each member before insertion: an invalid earlier duplicate
		// must not disappear when a later string overwrites the same key.
		values[key] = value
		position = skip_json_space(candidate, value_end)
		if position >= candidate.len { return false }
		if (*candidate)[position] == `}` {
			return skip_json_space(candidate, position + 1) == candidate.len
		}
		if (*candidate)[position] != `,` { return false }
		position = skip_json_space(candidate, position + 1)
	}
	return false
}

fn skip_json_space(source &string, start int) int {
	mut position := start
	for position < source.len && (*source)[position] in [u8(` `), `\t`, `\r`, `\n`] { position++ }
	return position
}

fn decode_json_string(source &string, start int) !(string, int) {
	if start >= source.len || (*source)[start] != `"` { return error('expected a JSON string') }
	mut escaped := false
	for position in start + 1 .. source.len {
		byte := (*source)[position]
		if escaped { escaped = false; continue }
		if byte == `\\` { escaped = true; continue }
		if byte != `"` { continue }
		value := json2.decode[string]((*source)[start..position + 1], strict: true)!
		// json2 represents lone UTF-16 surrogates as WTF-8. Rust String
		// deserialization requires Unicode scalar values in keys and values.
		if !utf8.validate_str(value) { return error('invalid Unicode scalar value in JSON string') }
		return value, position + 1
	}
	return error('unterminated JSON string')
}

pub struct PrintRuntime {
pub:
	environment fn () map[string]string = os.environ
	serialize fn (&map[string]string) !string = serialize_environment
	stdout fn (&string) = native_stdout
	stderr fn (&string) = native_stderr
	exit fn (int) = native_exit
}

fn serialize_environment(values &map[string]string) !string { return json2.encode(*values, prettify: true) }
fn native_exit(code int) { exit(code) }
fn native_stdout(text &string) { println(*text) }
fn native_stderr(text &string) { eprintln(*text) }
pub fn print_env() { print_env_with_runtime(&PrintRuntime{}) }
pub fn print_env_with_runtime(runtime &PrintRuntime) {
	values := runtime.environment()
	text := runtime.serialize(&values) or {
		message := 'Error serializing environment variables: ${err}'
		runtime.stderr(&message)
		runtime.exit(1)
		return
	}
	runtime.stdout(&text)
}

pub struct ExitStatus { pub: code int display string }
pub fn (status &ExitStatus) success() bool { return status.code == 0 }
pub fn (status &ExitStatus) str() string { return if status.display.len > 0 { status.display.clone() } else { 'exit status: ${status.code}' } }

// Try to parse the environment output before checking the exit status.
// The user's shell rc files may contain commands that fail (e.g. editor
// integrations that call posix_spawnp outside a real PTY), causing a
// non-zero exit status even though `zed --printenv` ran successfully and
// produced valid output on its separate fd.
pub fn parse_env_output(output &string, status &ExitStatus, successful_capture_warning fn () string, failed_capture_error fn () string, warn fn (&string)) !map[string]string {
	result := parse_env_map_from_noisy_output(output) or {
		if !status.success() {
			return error('${failed_capture_error()}. Failed to deserialize environment variables from json: ${err}. output: ${*output}')
		}
		return error('Failed to deserialize environment variables from json: ${err}. output: ${*output}')
	}
	if !status.success() { message := successful_capture_warning(); warn(&message) }
	return result
}

pub enum Stdio { inherit null_device piped }
pub struct Descriptor implements Owned, Drop {
pub:
	id int = -1
	close fn (int) = ignore_close
mut:
	closed bool
}
fn ignore_close(_ int) {}
pub fn (mut descriptor Descriptor) drop() {
	if descriptor.closed || descriptor.id < 0 { return }
	descriptor.closed = true
	descriptor.close(descriptor.id)
}
pub struct FdMapping { pub: parent_fd Descriptor child_fd int }
pub struct Command {
pub mut:
	program string
	args []string
	arg0 ?string
	new_session bool
	stdin Stdio
	stdout Stdio
	stderr Stdio
	fd_mappings []FdMapping
}
pub struct Process implements Owned, Drop {
pub:
	id u64
	release fn (u64) = ignore_process_release
mut:
	released bool
}
fn ignore_process_release(_ u64) {}
pub fn (mut process Process) drop() {
	if process.released { return }
	process.released = true
	process.release(process.id)
}
pub struct ProcessOutput { pub: status ExitStatus stdout []u8 stderr []u8 }
pub struct CaptureOutput { pub: environment []u8 process ProcessOutput }

// Native process primitives live behind this boundary until command_fds and
// the async process module are connected. Descriptor ownership moves with the
// command; spawn/read_to_end/output borrow native owners. Capture orchestration
// retains those owners and releases them on each success or error path.
// The Process release callback closes its pipes and releases/reaps the native
// registration on success or early errors; it does not imply killing the child.
pub interface ProcessHost {
mut:
	pipe() !(Descriptor, Descriptor)
	spawn(command &Command) !Process
	read_to_end(reader &Descriptor) ![]u8
	output(process &Process) !ProcessOutput
}

pub struct UnavailableProcessHost {}
pub fn (mut _ UnavailableProcessHost) pipe() !(Descriptor, Descriptor) { return error('native pipe adapter is not connected') }
pub fn (mut _ UnavailableProcessHost) spawn(command &Command) !Process { return error('native process spawn adapter is not connected: ${command.program}') }
pub fn (mut _ UnavailableProcessHost) read_to_end(reader &Descriptor) ![]u8 { return error('native pipe reader adapter is not connected: ${reader.id}') }
pub fn (mut _ UnavailableProcessHost) output(process &Process) !ProcessOutput { return error('native process output adapter is not connected: ${process.id}') }

pub struct CaptureRuntime {
pub:
	shell shellutil.ShellRuntime
	is_windows bool
	current_exe fn () !string = native_current_exe
	get_shell_safe_zed_path fn (shellutil.ShellKind) !string = native_shell_safe_path
	warning fn (&string) = native_stderr
}
fn native_current_exe() !string { return os.executable() }
fn native_shell_safe_path(kind shellutil.ShellKind) !string {
	path := os.executable()
	quoted := kind.try_quote(&path) or { return error('unexpected null in executable name') }
	return shellutil.into_owned(quoted)
}

// Capture all environment variables from the login shell in the given directory.
pub fn capture(shell_path &string, args &[]string, directory &string, runtime &CaptureRuntime, mut host ProcessHost) !map[string]string {
	return if runtime.is_windows { capture_windows(shell_path, args, directory, runtime, mut host)! } else { capture_unix(shell_path, args, directory, runtime, mut host)! }
}

pub fn capture_output_redirection(kind shellutil.ShellKind) (int, string) {
	// In some shells, file descriptors greater than 2 cannot be used in interactive mode,
	// so file descriptor 0 (stdin) is used instead. This impacts zsh, old bash; perhaps others.
	// See: https://github.com/zed-industries/zed/pull/32136#issuecomment-2999645482
	return match kind {
		.rc { 0, '>[1=0]' } // `[1=0]`
		.nushell, .tcsh { 1, '' }
		// xonsh doesn't support redirecting to stdin, and control sequences are printed to
		// stdout on startup
		.xonsh { 2, 'o>e' }
		.powershell, .pwsh { 0, '> /dev/fd/0' }
		else { 0, '>&0' } // `>&0`
	}
}

pub fn spawn_and_read_fd(command Command, child_fd int, mut host ProcessHost) !CaptureOutput {
	reader, writer := host.pipe()!
	mut configured := command
	configured.fd_mappings << FdMapping{parent_fd: writer, child_fd: child_fd}
	configured.stdin = .null_device
	configured.stdout = .piped
	configured.stderr = .piped
	mut process := host.spawn(&configured)!
	defer { process.drop() }
	// The temporary native command releases its parent-side mapped writer
	// after spawn. Keeping that writer alive would prevent the EOF read.
	configured = Command{}
	buffer := host.read_to_end(&reader)!
	return CaptureOutput{environment: buffer, process: host.output(&process)!}
}

fn shell_directory(directory &string) string {
	// Prefix with "./" if the path starts with "-" to prevent cd from interpreting it as a flag
	path := if utf8.validate_str(*directory) { directory.clone() } else {
		bytes := directory.bytes()
		lossy_utf8(&bytes)
	}
	return if path.starts_with('-') { './${path}' } else { path }
}

pub fn build_unix_command(shell_path &string, args &[]string, directory &string, runtime &CaptureRuntime) !(Command, int) {
	kind := shellutil.new_kind(shell_path, false, &runtime.shell)
	quoted_zed := runtime.get_shell_safe_zed_path(kind)!
	mut command_string := ''.to_owned()
	mut command := Command{program: shell_path.clone(), args: args.clone(), new_session: true}
	fd, redirection := capture_output_redirection(kind)
	match kind {
		.csh, .tcsh {
			// For csh/tcsh, login shell requires passing `-` as 0th argument (instead of `-l`)
			command.arg0 = '-'
		}
		.fish {
			// in fish, asdf, direnv attach to the `fish_prompt` event
			command_string += 'emit fish_prompt;'
			command.args << '-l'
		}
		else { command.args << '-l' }
	}
	// Nushell does not allow non-interactive login shells.
	// Instead of doing "-l -i -c '<command>'"
	// use "-l -e '<command>; exit'" instead
	if kind == .nushell { command.args << '-e' } else { command.args << ['-i', '-c'] }
	dir := shell_directory(directory)
	quoted := kind.try_quote(&dir) or { return error('unexpected null in directory name') }
	quoted_dir := shellutil.into_owned(quoted)
	// cd into the directory, triggering directory specific side-effects (asdf, direnv, etc)
	command_string += 'cd ${quoted_dir};'
	if prefix := kind.command_prefix() { command_string += prefix.str() }
	command_string += '${quoted_zed} --printenv ${redirection}'
	if kind == .nushell { command_string += '; exit' }
	command.args << command_string
	return command, fd
}

pub fn capture_unix(shell_path &string, args &[]string, directory &string, runtime &CaptureRuntime, mut host ProcessHost) !map[string]string {
	command, fd := build_unix_command(shell_path, args, directory, runtime)!
	output := spawn_and_read_fd(command, fd, mut host)!
	text := lossy_utf8(&output.environment)
	status := output.process.status.str()
	stdout := lossy_utf8(&output.process.stdout)
	stderr := lossy_utf8(&output.process.stderr)
	warning_status := status.clone()
 warning_stderr := stderr.clone()
 return parse_env_output(&text, &output.process.status,
		fn [warning_status, warning_stderr] () string { return 'login shell exited with ${warning_status} but environment was captured successfully. stderr: ${warning_stderr}' },
		fn [status, stdout, stderr] () string { return 'login shell exited with ${status}. stdout: ${stdout}, stderr: ${stderr}' },
		runtime.warning)
}

pub fn build_windows_command(shell_path &string, args &[]string, directory &string, runtime &CaptureRuntime) !Command {
	zed_path := runtime.current_exe() or { return error('Failed to determine current zed executable path. ${err}') }
	kind := shellutil.new_kind(shell_path, true, &runtime.shell)
	dir := shell_directory(directory)
	quoted_dir_value := kind.try_quote(&dir) or { return error('unexpected null in directory name') }
	quoted_zed_value := kind.try_quote(&zed_path) or { return error('unexpected null in directory name') }
	quoted_dir := shellutil.into_owned(quoted_dir_value)
	quoted_zed := shellutil.into_owned(quoted_zed_value)
	mut command := Command{program: shell_path.clone(), args: args.clone(), stdin: .null_device, stdout: .piped, stderr: .piped}
	match kind {
		.csh, .tcsh, .rc, .fish, .xonsh, .posix { command.args << ['-l', '-i', '-c', 'cd ${quoted_dir}; ${quoted_zed} --printenv'] }
		.powershell, .pwsh { command.args << ['-NonInteractive', '-NoProfile', '-Command', 'Set-Location ${quoted_dir}; & ${quoted_zed} --printenv'] }
		.elvish { command.args << ['-c', 'cd ${quoted_dir}; ${quoted_zed} --printenv'] }
		.nushell {
			prefixed := kind.prepend_command_prefix(&quoted_zed)
			zed_command := shellutil.into_owned(prefixed)
			command.args << ['-c', 'cd ${quoted_dir}; ${zed_command} --printenv']
		}
		.cmd { command.args << ['/d', '/c', 'cd', dir.trim_right('\\'), '&&', zed_path.clone(), '--printenv'] }
	}
	return command
}

pub fn capture_windows(shell_path &string, args &[]string, directory &string, runtime &CaptureRuntime, mut host ProcessHost) !map[string]string {
	command := build_windows_command(shell_path, args, directory, runtime)!
	description := '${command.program} ${command.args}'
	mut process := host.spawn(&command) or { return error('command ${description}: ${err}') }
	defer { process.drop() }
	output := host.output(&process) or { return error('command ${description}: ${err}') }
	text := lossy_utf8(&output.stdout)
	status := output.status.str()
	stderr := lossy_utf8(&output.stderr)
	warning_status := status.clone()
 warning_stderr := stderr.clone()
 warning_command := description.clone()
 failure_text := text.clone()
 return parse_env_output(&text, &output.status,
		fn [warning_command, warning_status, warning_stderr] () string { return 'Command ${warning_command} exited with ${warning_status} but environment was captured successfully. stderr: ${warning_stderr}' },
		fn [description, status, failure_text, stderr] () string { return 'Command ${description} failed with ${status}. stdout: ${failure_text}, stderr: ${stderr}' },
		runtime.warning)
}

// Rust's String::from_utf8_lossy replaces invalid UTF-8, including a truncated
// multibyte sequence, without losing valid bytes around it.
pub fn lossy_utf8(bytes &[]u8) string {
	mut result := []u8{}
	mut index := 0
	for index < bytes.len {
		first := (*bytes)[index]
		if first < 0x80 { result << first; index++; continue }
		length := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		mut valid := length > 0
		mut consumed := 1
		if valid {
			for offset in 1 .. length {
				if index + offset >= bytes.len { valid = false; break }
				byte := (*bytes)[index + offset]
				if byte < 0x80 || byte > 0xbf || (offset == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte >= 0xa0) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte >= 0x90))) { valid = false; break }
				consumed++
			}
		}
		if valid { result << (*bytes)[index..index + length]; index += length } else { result << [u8(0xef), 0xbf, 0xbd]; index += consumed }
	}
	return result.bytestr()
}
