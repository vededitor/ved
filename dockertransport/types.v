// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/remote/src/transport/docker.rs
module dockertransport

import sync.arc

pub enum PathStyle { unix windows }
pub enum RemoteOs { linux macos windows }
pub enum RemoteArch { x86_64 aarch64 }
pub struct RemotePlatform implements Copy { pub: os RemoteOs; arch RemoteArch }
pub enum ReleaseChannel { dev nightly preview stable }
pub enum Interactive { yes no }
pub enum Stdio { inherited null piped }

pub struct DockerConnectionOptions implements IClone {
pub:
	name string
	container_id string
	remote_user string
	upload_binary_over_docker_exec bool
	use_podman bool
	remote_env map[string]string
}

pub struct DockerExecConnection implements IClone {
pub mut:
	remote_dir_for_server string = '/'
	remote_binary_relpath ?arc.Arc[RelPath]
	options DockerConnectionOptions
	platform ?RemotePlatform
	os_version ?string
	style ?PathStyle
	login_shell string = 'sh'
}

pub struct CommandTemplate implements IClone { pub: program string; args []string; env map[string]string }
pub struct RemoteCommand implements IClone { pub mut: program string; args []string; env map[string]string; working_dir ?string }
pub struct PortForward implements IClone { pub: local_port u16; host string; remote_port u16 }
pub struct ProxyCommands { pub: proxy CommandTemplate; attach CommandTemplate }
pub struct StdioCommand { pub: command CommandTemplate; payload []u8 }
pub struct ProcessSpec implements IClone {
pub:
	command CommandTemplate
	kill_on_drop bool
	stdin Stdio
	stdout Stdio
	stderr Stdio
}
pub struct ProcessOutput implements IClone { pub: success bool; status string; stdout string; stderr string }
// Native paths retain their OS representation. Display is delegated separately.
pub struct NativePath implements IClone { pub: bytes []u8; windows bool }
pub struct DirectoryEntry implements IClone { pub: path NativePath; file_name string; is_directory bool }
pub struct FileUpload implements IClone { pub: source NativePath; destination string }
pub struct Globals implements IClone { pub: release_channel ReleaseChannel; version string; commit ?string }
pub struct OsVersionCommand implements IClone { pub: program string; args []string }

// Arc-backed imported services retain native identity and release exactly once.
pub interface NativeResource { mut: drop() }
pub struct Resource implements Drop { pub: id u64; mut: native []NativeResource }
pub fn resource(id u64, native NativeResource) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, native: [native] })
}
@[markused]
fn (mut value Resource) drop() {
	for value.native.len > 0 { drop_owned(value.native.pop()) }
	unsafe { value.native.free() }
}
pub struct RpcChannels {
pub:
	incoming arc.Arc[Resource] @[required]
	outgoing arc.Arc[Resource] @[required]
	activity arc.Arc[Resource] @[required]
}

// Imported async operations suspend the current worker at await_* calls, keep
// native handles alive, and register cancellation/wakeups in the native executor.
pub enum UploadFirst { copied exited }
pub struct UploadSelection implements IClone { pub: first UploadFirst; copy_error ?string; output ?ProcessOutput; output_error ?string }
pub struct TimedOutput implements IClone { pub: timed_out bool; output ?ProcessOutput; error ?string }
pub interface Host {
	globals() Globals
	current_version() string
	process_id() u32
	now_millis() i64
	log(level string, message string)
	set_status(message string)
	environment(name &string) ?string
	valid_environment_name(name &string) bool
	redact_command(command &string) string
	debug_string(value &string) string
	parse_platform(uname &string) !RemotePlatform
	os_version_command(os RemoteOs) OsVersionCommand
	parse_os_version(os RemoteOs, output &string) ?string
	normalize_remote_path(path &string, style PathStyle) string
	display_relative_path(path &string, style PathStyle) string
	server_directory() string
	release_dev_name(channel ReleaseChannel) string
	quote_posix(value &string) !string
	build_from_source(platform RemotePlatform, binary_exists bool) !OptionalPath
	native_file_name(path &NativePath) string
	debug_path(path &NativePath) string
	get_download_url(platform RemotePlatform, channel ReleaseChannel, version &OptionalText) !OptionalText
	download_server_locally(platform RemotePlatform, channel ReleaseChannel, version &OptionalText) !NativePath
	metadata_size(path &NativePath) !u64
	read_directory(path &NativePath) ![]DirectoryEntry
	open_file(path &NativePath) !arc.Arc[Resource]
	file_size(file &arc.Arc[Resource]) !u64
	run_output(spec ProcessSpec) !ProcessOutput
	spawn_process(spec ProcessSpec) !arc.Arc[Resource]
	start_copy(file arc.Arc[Resource], child &arc.Arc[Resource]) !arc.Arc[Resource]
	start_output(child arc.Arc[Resource]) arc.Arc[Resource]
	select_copy_output(copy &arc.Arc[Resource], output &arc.Arc[Resource]) !UploadSelection
	await_output_timeout(output &arc.Arc[Resource], seconds u64) !TimedOutput
	await_copy(copy &arc.Arc[Resource]) !
	spawn_upload(work UploadWork) arc.Arc[Resource]
	await_upload(task &arc.Arc[Resource]) !
	await_any_upload(tasks &[]arc.Arc[Resource]) !int
	spawn_directory(work DirectoryWork) arc.Arc[Resource]
	spawn_proxy(work ProxyWork) arc.Arc[Resource]
	rpc_over_stdio(child arc.Arc[Resource], channels RpcChannels) !int
	encode_remote_command(command &RemoteCommand) ![]u8
}

pub struct UploadWork { pub: docker_cli string; options DockerConnectionOptions; source NativePath; destination string; exit_timeout u64 = 600 }
pub fn (work UploadWork) run(host &Host) ! {
	upload_file_as_remote_user(&work.docker_cli, &work.options, &work.source, &work.destination, work.exit_timeout, host)!
}
pub struct DirectoryWork { pub: docker_cli string; options DockerConnectionOptions; source NativePath; destination string }
pub fn (work DirectoryWork) run(host &Host) ! {
	upload_directory_as_remote_user(work.docker_cli, work.options, work.source, work.destination, host)!
}
pub struct ProxyWork { pub: child arc.Arc[Resource] @[required]; channels RpcChannels }
pub fn (work ProxyWork) run(host &Host) !int {
	status := host.rpc_over_stdio(work.child, work.channels)!
	if status != 0 { return error('Remote server exited with status ${status}') }
	return 0
}

pub struct OptionalPath { pub: value ?NativePath }
pub struct OptionalText { pub mut: value ?string }
pub fn (command &RemoteCommand) working_directory() ?string { if value := command.working_dir { return value.clone() }; return none }


pub struct RelPath { pub: value string }
pub fn relative_path(value string) arc.Arc[RelPath] { return arc.new(RelPath{ value: value }) }

fn (value &UploadSelection) copy_failure() ?string { if message := value.copy_error { return message.clone() }; return none }
fn (value &UploadSelection) output_failure() ?string { if message := value.output_error { return message.clone() }; return none }
fn (value &UploadSelection) result() !ProcessOutput { if output := value.output { return output.clone() }; return error('output future returned no result') }
fn (value &TimedOutput) failure() ?string { if message := value.error { return message.clone() }; return none }
fn (value &TimedOutput) result() !ProcessOutput { if output := value.output { return output.clone() }; return error('output future returned no result') }
