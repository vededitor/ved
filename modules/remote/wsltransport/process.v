// SPDX-License-Identifier: GPL-3.0-or-later
module wsltransport

import encoding.utf8
import log as stdlog
import unicode

/// Creates a new `wsl.exe` command that runs the given program with the given arguments.
///
/// If `exec` is true, the command will be executed in the WSL environment without spawning a new shell.
pub fn wsl_command_impl(options &WslConnectionOptions, program &string, args &[]string, exec bool) ProcessCommand {
	mut argv := []string{}
	if user := options.user { argv << ['--user', user.clone()] }
	argv << ['--distribution', options.distro_name.clone(), '--cd', '~']
	if exec { argv << '--exec' }
	argv << program.clone()
	argv << args.clone()
	command := ProcessCommand{ program: 'wsl.exe', args: argv }
	stdlog.debug('wsl ${command_debug(&command)}')
	return command
}

pub fn run_wsl_command_with_output_impl(options &WslConnectionOptions, program &string, args &[]string) OutputTask {
	// Both command descriptions are owned before the future leaves its caller.
	return OutputTask{
		commands: [wsl_command_impl(options, program, args, true),
			wsl_command_impl(options, program, args, false)]
	}
}

pub fn run_output_task(task OutputTask, mut host Host) !string {
	assert task.commands.len in [1, 2]
	first := task.commands[0].clone()
	if value := run_wsl_command_impl(first, mut host) {
		return value
	} else {
		first_error := err.msg()
		if task.commands.len == 1 { return error(first_error) }
		return run_wsl_command_impl(task.commands[1].clone(), mut host) or { return error('${first_error}: ${err.msg()}') }
	}
}

pub fn run_wsl_command_impl(command ProcessCommand, mut host Host) !string {
	description := command_debug(&command)
	output := host.run_output(&command) or { return error("Failed to run command '${description}': ${err.msg()}") }
	if !output.success {
		stderr := utf8_lossy(&output.stderr)
		return error("Command '${description}' failed: ${trim_output(&stderr)}")
	}
	stdout := utf8_lossy(&output.stdout)
	return trim_output(&stdout)
}

// Rust's str::trim follows Unicode White_Space, including non-ASCII separators.
fn trim_output(value &string) string {
	runes := value.runes()
	mut first := 0
	mut last := runes.len
	for first < last && unicode.is_space(runes[first]) { first++ }
	for last > first && unicode.is_space(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

fn command_debug(command &ProcessCommand) string {
	mut output := '"${command.program}"'
	for arg in command.args { output += ' "${arg.replace('\\', '\\\\').replace('"', '\\"')}"' }
	return output
}

// from_utf8_lossy consumes one maximal invalid subsequence, matching Rust.
fn utf8_lossy(bytes &[]u8) string {
	mut output := []u8{}
	mut index := 0
	for index < bytes.len {
		first := (*bytes)[index]
		if first < 0x80 {
			output << first
			index++
			continue
		}
		length := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if length == 0 {
			output << [u8(0xef), 0xbf, 0xbd]
			index++
			continue
		}
		mut valid := 1
		for valid < length && index + valid < bytes.len {
			byte := (*bytes)[index + valid]
			if byte < 0x80 || byte > 0xbf || (valid == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte > 0x9f) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f))) {
				break
			}
			valid++
		}
		if valid == length {
			output << (*bytes)[index..index + length]
			index += length
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
			index += valid
		}
	}
	text := output.bytestr()
	assert utf8.validate_str(text)
	return text
}

/// `wslpath` is a executable available in WSL, it's a linux binary.
/// So it doesn't support Windows style paths.
pub fn sanitize_path(path &string, mut host Host) !string {
	canonical := host.canonicalize(path) or { return error('Failed to canonicalize path ${*path}: ${err.msg()}') }
	return strip_windows_prefix(&canonical)
}

fn strip_windows_prefix(path &string) string {
	value := if path.starts_with('\\\\?\\') { (*path)[4..] } else { path.clone() }
	return value.replace('\\', '/')
}

pub fn (options &WslConnectionOptions) abs_windows_path_to_wsl_path(path &string) OutputTask {
	return absolute_path_task(options, path)
}

fn absolute_path_task(options &WslConnectionOptions, path &string) OutputTask {
	value := strip_windows_prefix(path)
	program := 'wslpath'
	args := ['-u', value]
	return run_wsl_command_with_output_impl(options, &program, &args)
}

pub fn windows_path_to_wsl_path_impl(options &WslConnectionOptions, path &string, mut host Host) !string {
	value := sanitize_path(path, mut host)!
	program := 'wslpath'
	args := ['-u', value]
	return run_output_task(run_wsl_command_with_output_impl(options, &program, &args), mut host)!
}

/// Converts a WSL/POSIX path to a Windows path using `wslpath -w`.
///
/// For example, `/home/user/project` becomes `\\wsl.localhost\Ubuntu\home\user\project`
pub fn wsl_path_to_windows_path(options &WslConnectionOptions, path &string) OutputTask {
	program := 'wslpath'
	args := ['-w', path.clone()]
	return OutputTask{ commands: [wsl_command_impl(options, &program, &args, true)] }
}
