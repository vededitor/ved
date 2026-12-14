// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/remote/src/command.rs at 1ee5d079.
module remotecommand

import encoding.binary
import encoding.utf8
import io
import json2
import log
import modules.foundation.shellutil
import modules.foundation.utiljson

const max_command_size = 16 * 1024 * 1024

pub struct RemoteCommand implements Owned, IClone {
pub mut:
	program string @[required]
	args []string @[required]
	env map[string]string @[required]
	working_dir ?string @[json_null]
}

pub fn (mut command RemoteCommand) retain_valid_env() {
	for name in command.env.keys() {
		if name.len == 0 || name.contains('=') || name.contains('\x00') {
			log.warn('Skipping environment variable with invalid name')
			command.env.delete(name)
		}
	}
}

pub fn (command &RemoteCommand) encode() ![]u8 {
	mut frame := []u8{len: 4}
	json2.encode_append(*command, mut frame)
	length := frame.len - 4
	if length > max_command_size { return error('Remote command exceeds 16 MiB') }
	binary.little_endian_put_u32(mut frame, u32(length))
	return frame
}

pub fn read(mut reader io.Reader) !RemoteCommand {
	mut header := []u8{len: 4}
	io.read_full(mut reader, mut header) or { return error('Failed to read remote command length') }
	length := binary.little_endian_u32(header)
	if length > max_command_size { return error('Remote command exceeds 16 MiB') }
	mut body := []u8{len: int(length)}
	io.read_full(mut reader, mut body) or { return error('Failed to read remote command') }
	if !utf8.validate(body.data, body.len) { return error('Invalid remote command') }
	text := body.bytestr()
	command := json2.decode[RemoteCommand](text, strict: true) or {
		return error('Invalid remote command')
	}
	fields := ['program', 'args', 'env', 'working_dir']
	utiljson.reject_duplicate_fields(&text, &fields) or {
		return error('Invalid remote command')
	}
	return command
}

fn quote(kind shellutil.ShellKind, path &string) !string {
	quoted := kind.try_quote(path) or { return error('shell quoting') }
	return shellutil.into_owned(quoted)
}

pub fn stdio_launcher_command(kind shellutil.ShellKind, binary_path &string) !string {
	return 'exec ' + quote(kind, binary_path)! + ' exec'
}

pub fn home_stdio_launcher_command(kind shellutil.ShellKind, home ?string, relative &string) !string {
	if directory := home {
		path := directory.trim_right('/') + '/' + *relative
		return stdio_launcher_command(kind, &path)
	}
	return 'exec ' + home_relative_path(kind, relative.clone())! + ' exec'
}

pub fn home_relative_path(kind shellutil.ShellKind, relative ?string) !string {
	if path := relative {
		quoted := quote(kind, &path)!
		if kind == .nushell { return r'($env.HOME | path join ' + quoted + ')' }
		return r'"$HOME"/' + quoted
	}
	return if kind == .nushell { r'$env.HOME' } else { r'"$HOME"' }
}
