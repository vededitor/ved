// SPDX-License-Identifier: GPL-3.0-or-later
module wsltransport

import relpath
import remotetransport
import shellutil
import sync.arc

pub enum ReleaseChannel {
	dev
	nightly
	preview
	stable
}

pub enum PathStyle {
	unix
	windows
}

pub enum Interactive {
	yes
	no
}

pub struct WslConnectionOptions implements Owned, IClone {
pub:
	distro_name string
	user        ?string
}

pub struct SettingsWslConnection implements Owned {
pub:
	distro_name string
	user        ?string
}

pub fn options_from(value SettingsWslConnection) WslConnectionOptions {
	return WslConnectionOptions{ distro_name: value.distro_name.clone(), user: clone_optional(value.user) }
}

pub struct WslRemoteConnection implements Owned {
pub mut:
	remote_binary_path []arc.Arc[relpath.RelPathBuf]
	platform           remotetransport.Platform = remotetransport.Platform{ os: .linux, arch: .x86_64 }
	os_version         ?string
	login_shell        string
	shell_kind         shellutil.ShellKind = .posix
	system_shell       string              = '/bin/sh'
	wsl_interop        bool
	home_dir           ?string
	options            WslConnectionOptions
}

pub struct ProcessCommand implements Owned, IClone {
pub:
	program      string
	args         []string
	stdin_piped  bool = true
	stdout_piped bool = true
	stderr_piped bool = true
pub mut:
	kill_on_drop bool
}

pub struct ProcessOutput implements Owned, IClone {
pub:
	success     bool
	status_code ?int
	stdout      []u8
	stderr      []u8
}

pub struct OutputTask implements Owned {
pub:
	commands []ProcessCommand
}

pub struct CommandTemplate implements Owned, IClone {
pub:
	program string
	args    []string
	env     map[string]string
}

pub struct RemoteCommand implements Owned, IClone {
pub mut:
	program     string
	args        []string
	env         map[string]string
	working_dir ?string
}

pub struct StdioCommand implements Owned {
pub:
	template CommandTemplate
	payload  []u8
}

pub struct PortForward implements Owned, IClone {
pub:
	local_port  u16
	host        string
	remote_port u16
}

pub struct OwnedText implements Owned {
pub:
	values []string
}

pub fn some_text(value string) OwnedText { return OwnedText{ values: [value] } }

pub struct CommandInput implements Owned {
pub:
	program      OwnedText
	working_dir  OwnedText
	port_forward ?PortForward
	interactive  Interactive
}

pub struct OptionalText implements Owned, IClone {
pub:
	value ?string
}

pub struct Globals implements Owned, IClone {
pub:
	channel           ReleaseChannel
	version           string
	server_directory  string
	build_from_source bool
}

pub struct WslResource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut value WslResource) drop() { value.release(value.id) }

pub fn shared_resource(id u64, release fn (u64)) arc.Arc[WslResource] {
	return arc.new(WslResource{ id: id, release: release })
}

pub struct RpcChannels implements Owned {
pub:
	incoming arc.Arc[WslResource]
	outgoing WslResource
	activity arc.Arc[WslResource]
}

pub struct TaskHandle implements Owned {
pub:
	owner WslResource
}

pub struct ProxyTask implements Owned {
pub:
	pending []TaskHandle
	failure ?string
}

pub fn wait_proxy(task ProxyTask, mut host Host) !int {
	if failure := task.failure { return error(failure) }
	assert task.pending.len == 1
	return host.await_proxy(&task.pending[0].owner)!
}

pub struct DirectoryTask implements Owned {
pub:
	options     WslConnectionOptions
	source      string
	destination string
}

struct StreamResults implements Owned {
	copy_failure  ?string
	flush_failure ?string
}

pub enum ConnectionKind {
	wsl
}

pub struct RemoteConnectionOptions implements Owned {
pub:
	kind    ConnectionKind
	options WslConnectionOptions
}

pub interface Host {
mut:
	globals() Globals
	current_version() string
	process_id() u32
	monotonic_millis() u64
	release_dev_name(channel ReleaseChannel) string
	status(delegate &WslResource, text &string)
	log(level &string, text &string)
	environment(name &string) ?string
	canonicalize(path &string) !string
	metadata_size(path &string) !u64
	open_file(path &string) !WslResource
	spawn_process(command &ProcessCommand) !remotetransport.Child
	take_stdin(child &remotetransport.Child) !WslResource
	copy(file &WslResource, stdin &WslResource) !u64
	flush(stdin &WslResource) !
	wait_output(child &remotetransport.Child) !ProcessOutput
	run_output(command &ProcessCommand) !ProcessOutput
	build_from_source(platform &remotetransport.Platform, delegate &WslResource, exists bool) !OptionalText
	download_server(platform remotetransport.Platform, channel ReleaseChannel, version &OptionalText, delegate &WslResource) !string
	native_file_name(path &string) string
	spawn_rpc_stdio(child remotetransport.Child, channels RpcChannels) TaskHandle
	spawn_directory(task DirectoryTask) TaskHandle
	await_proxy(task &WslResource) !int
	await_directory(task &WslResource) !
	retain_valid_env(mut command RemoteCommand)
	home_stdio_launcher(kind shellutil.ShellKind, home &OptionalText, binary &string) !string
	encode_remote_command(command &RemoteCommand) ![]u8
}

fn clone_optional(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn log(mut host Host, level string, message string) { host.log(&level, &message) }
