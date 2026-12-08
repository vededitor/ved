// SPDX-License-Identifier: GPL-3.0-or-later
module wsltransport

import os
import remotetransport
import shellutil

pub struct MissingHost {}

fn missing() IError {
	return error('WSL native process/filesystem/delegate/command adapter is not connected')
}

pub fn (_ &MissingHost) globals() Globals {
	panic('WSL application globals adapter is not connected')
}

pub fn (_ &MissingHost) current_version() string {
	panic('WSL application version adapter is not connected')
}

pub fn (_ &MissingHost) process_id() u32 { return u32(os.getpid()) }

pub fn (_ &MissingHost) monotonic_millis() u64 {
	panic('WSL monotonic clock adapter is not connected')
}

pub fn (_ &MissingHost) release_dev_name(channel ReleaseChannel) string {
	_ = channel
	panic('WSL release channel adapter is not connected')
}

pub fn (_ &MissingHost) status(delegate &WslResource, text &string) {
	_ = delegate.id
	_ = text.len
	panic('WSL remote delegate status adapter is not connected')
}

pub fn (_ &MissingHost) log(level &string, text &string) { eprintln('${*level}: ${*text}') }

pub fn (_ &MissingHost) environment(name &string) ?string { return os.getenv_opt(*name) }

pub fn (_ &MissingHost) canonicalize(path &string) !string {
	_ = path.len
	return missing()
}

pub fn (_ &MissingHost) metadata_size(path &string) !u64 {
	_ = path.len
	return missing()
}

pub fn (_ &MissingHost) open_file(path &string) !WslResource {
	_ = path.len
	return missing()
}

pub fn (_ &MissingHost) spawn_process(command &ProcessCommand) !remotetransport.Child {
	_ = command.args.len
	return missing()
}

pub fn (_ &MissingHost) take_stdin(child &remotetransport.Child) !WslResource {
	_ = child.id
	return missing()
}

pub fn (_ &MissingHost) copy(file &WslResource, stdin &WslResource) !u64 {
	_ = file.id
	_ = stdin.id
	return missing()
}

pub fn (_ &MissingHost) flush(stdin &WslResource) ! {
	_ = stdin.id
	return missing()
}

pub fn (_ &MissingHost) wait_output(child &remotetransport.Child) !ProcessOutput {
	_ = child.id
	return missing()
}

pub fn (_ &MissingHost) run_output(command &ProcessCommand) !ProcessOutput {
	_ = command.args.len
	return missing()
}

pub fn (_ &MissingHost) build_from_source(platform &remotetransport.Platform, delegate &WslResource, exists bool) !OptionalText {
	_ = platform.os
	_ = delegate.id
	_ = exists
	return missing()
}

pub fn (_ &MissingHost) download_server(platform remotetransport.Platform, channel ReleaseChannel, version &OptionalText, delegate &WslResource) !string {
	_ = platform.os
	_ = channel
	_ = version.value
	_ = delegate.id
	return missing()
}

pub fn (_ &MissingHost) native_file_name(path &string) string {
	_ = path.len
	panic('WSL native path adapter is not connected')
}

pub fn (_ &MissingHost) spawn_rpc_stdio(child remotetransport.Child, channels RpcChannels) TaskHandle {
	_ = child.id
	_ = channels.outgoing.id
	panic('WSL RPC stdio scheduler adapter is not connected')
}

pub fn (_ &MissingHost) spawn_directory(task DirectoryTask) TaskHandle {
	_ = task.source.len
	panic('WSL background scheduler adapter is not connected')
}

pub fn (_ &MissingHost) await_proxy(task &WslResource) !int {
	_ = task.id
	return missing()
}

pub fn (_ &MissingHost) await_directory(task &WslResource) ! {
	_ = task.id
	return missing()
}

pub fn (_ &MissingHost) retain_valid_env(mut command RemoteCommand) {
	_ = command.env.len
	panic('WSL remote command validation adapter is not connected')
}

pub fn (_ &MissingHost) home_stdio_launcher(kind shellutil.ShellKind, home &OptionalText, binary &string) !string {
	_ = kind
	_ = home.value
	_ = binary.len
	return missing()
}

pub fn (_ &MissingHost) encode_remote_command(command &RemoteCommand) ![]u8 {
	_ = command.program.len
	return missing()
}
