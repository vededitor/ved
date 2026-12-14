// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of Zed remote/src/transport/ssh.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module remotessh

import sync.arc

pub const ssh_connection_prompt_timeout_ms = u64(17000)
pub const connection_established_magic = 'ZED_SSH_CONNECTION_ESTABLISHED'

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn text(value string) Text { return Text{true, value} }

pub struct Port implements Copy {
pub:
	present bool
	value   u16
}

pub struct Texts implements IClone {
pub:
	present bool
	values  []string
}

pub enum HostKind {
	hostname
	ipv4
	ipv6
}

pub struct SshConnectionHost implements IClone {
pub:
	kind  HostKind
	value string
}

// Rust stores IP values numerically and formats an owned Cow string. This port
// stores canonical IP text in the host itself, so the lifetime-bound view can
// borrow that root safely and defer its independent allocation to into_owned.
pub fn (value &SshConnectionHost) into_owned() string { return value.value.clone() }

pub fn (value &SshConnectionHost) source_was_borrowed() bool { return value.kind == .hostname }

pub struct SshPortForwardOption implements IClone {
pub:
	local_host  Text
	local_port  u16
	remote_host Text
	remote_port u16
}

pub struct Forwards implements IClone {
pub:
	present bool
	values  []SshPortForwardOption
}

pub struct SshConnectionOptions implements IClone {
pub mut:
	host                   SshConnectionHost
	username               Text
	port                   Port
	password               Text
	args                   Texts
	port_forwards          Forwards
	connection_timeout     Port
	nickname               Text
	upload_binary_over_ssh bool
}

pub struct SettingsConnection implements IClone {
pub:
	host                   string
	username               Text
	port                   Port
	args                   []string
	nickname               Text
	upload_binary_over_ssh bool
	port_forwards          Forwards
	connection_timeout     Port
}

pub enum RemoteOs {
	linux
	macos
	windows
}

pub enum RemoteArch {
	x86_64
	aarch64
}

pub struct RemotePlatform implements Copy {
pub:
	os   RemoteOs
	arch RemoteArch
}

pub struct KnownOs implements Copy {
pub:
	present bool
	value   RemoteOs
}

pub enum PathStyle {
	unix
	windows
}

pub enum ShellKind {
	posix
	csh
	tcsh
	rc
	fish
	powershell
	pwsh
	nushell
	cmd
	xonsh
	elvish
}

pub enum Interactive {
	no
	yes
}

pub enum ReleaseChannel {
	dev
	nightly
	preview
	stable
}

pub struct Release implements IClone {
pub:
	channel           ReleaseChannel
	version           string
	build_from_source bool
	process_id        u32
}

pub struct RemoteEnvironment implements IClone {
pub:
	shell      string
	platform   RemotePlatform
	os_version Text
}

pub struct PortForward implements IClone {
pub:
	present     bool
	local_port  u16
	host        string
	remote_port u16
}

pub enum Stdio {
	inherited
	null_io
	piped
}

pub struct CommandTemplate implements IClone {
pub mut:
	program      string
	args         []string
	env          map[string]string
	stdin        Stdio
	stdout       Stdio
	stderr       Stdio
	kill_on_drop bool
}

pub struct RemoteCommand implements IClone {
pub mut:
	program     string
	args        []string
	env         map[string]string
	working_dir Text
}

pub struct CommandInput implements IClone {
pub:
	present bool
	bytes   []u8
	// SFTP skips its write if the process does not expose a stdin pipe.
	optional_stdin bool
}

pub struct ProcessOutput implements IClone {
pub:
	status      int
	stdout      string
	stderr      string
	write_error Text
}

pub struct ExitState implements Copy {
pub:
	present bool
	code    int
}

pub enum ReadState {
	pending
	bytes
	eof
}

pub struct ReadPoll implements IClone {
pub:
	state ReadState
	data  string
}

pub enum AskpassOutcome {
	pending
	cancelled
	timed_out
}

pub struct AskpassInfo implements IClone {
pub:
	id          u64
	script_path string
	socket_path string
}

pub struct TempDirInfo implements IClone {
pub:
	id   u64
	path string
}

pub struct PasswordProxyInfo implements IClone {
pub:
	id          u64
	script_path string
	socket_path string
}

pub enum ResourceKind {
	temp_dir
	askpass
	password_proxy
	master_slot
	rpc_task
	rpc_incoming
	rpc_outgoing
	rpc_activity
}

// NativeApi contains only operations supplied by other modules: process/pipe I/O,
// askpass, executor waiting, shell/path helpers, release/delegate services and RPC.
// Implementations must honour the documented ownership of every native token.
pub interface NativeApi {
	release_context(context u64)
	release_resource(context u64, kind ResourceKind, id u64)
	release_process(context u64, id u64, kill_on_drop bool)
	parse_ip(value &string) ?SshConnectionHost
	split_shell(value &string) ![]string
	quote(shell ShellKind, value &string) !string
	quote_program(shell ShellKind, value &string) !string
	prepend_program(shell ShellKind, value &string) string
	shell_kind(value &string, windows bool) ShellKind
	normalize_path(value &string, style PathStyle) string
	home_relative(shell ShellKind, remainder &Text) !string
	stdio_launcher(shell ShellKind, home &Text, binary &string) !string
	retain_valid_env(mut command RemoteCommand)
	encode_command(command &RemoteCommand) ![]u8
	parse_platform(value &string) !RemotePlatform
	parse_os_version(os RemoteOs, value &string) Text
	parse_shell(value &string, fallback &string) string
	parse_home_dir(value &string) Text
	os_version_command(os RemoteOs) CommandTemplate
	home_dir_command() CommandTemplate
	remote_server_dir() string
	release_name(channel ReleaseChannel) string
	execute(context u64, command &CommandTemplate, input &CommandInput) !ProcessOutput
	spawn_process(context u64, command CommandTemplate) !u64
	poll_stdout(context u64, process u64) !ReadPoll
	wait_readiness(context u64, process u64, askpass u64) !
	take_stdout(context u64, process u64) !
	read_stderr(context u64, process u64) !string
	kill_process(context u64, process u64) !
	try_status(context u64, process u64) !ExitState
	wait_status(context u64, process u64) !int
	create_master_slot(context u64, process u64) u64
	take_master(context u64, slot u64) u64
	create_temp_dir(context u64, prefix &string) !TempDirInfo
	create_askpass(context u64) !AskpassInfo
	poll_askpass(context u64, askpass u64, timeout_ms u64) AskpassOutcome
	askpass_password(context u64, askpass u64) Text
	encrypt_empty_password(context u64) Text
	create_password_proxy(context u64, encrypted_password Text) !PasswordProxyInfo
	set_status(context u64, status &string)
	log(context u64, level &string, message &string)
	executable_available(context u64, program &string) bool
	environment_variable(context u64, name &string) Text
	metadata_size(context u64, path &string) !u64
	now_millis(context u64) u64
	build_remote_server(context u64, platform RemotePlatform, exists bool) !Text
	download_url(context u64, platform RemotePlatform, channel ReleaseChannel, version &Text) !Text
	download_local(context u64, platform RemotePlatform, channel ReleaseChannel, version &Text) !string
	start_rpc(context u64, process MasterProcess, channels RpcChannels) !u64
	wait_rpc(context u64, task u64) !int
}

pub struct Host implements Owned, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Owned, Drop {
	id   u64
	apis []NativeApi
}

pub struct Resource implements Owned, Drop {
	host Host
	kind ResourceKind
pub mut:
	id u64
}

pub struct MasterProcess implements Owned, Drop {
	host Host
pub mut:
	id           u64
	kill_on_drop bool = true
}

pub struct SshSocket {
pub:
	connection_options SshConnectionOptions
	socket_path        string
	envs               map[string]string
	local_windows      bool
pub mut:
	proxy ?Resource
}

pub struct SshRemoteConnection {
pub:
	socket SshSocket
mut:
	master_slot Resource
	killed      arc.Atomic[bool]
	host        Host
pub:
	ssh_platform             RemotePlatform
	ssh_os_version           Text
	ssh_path_style           PathStyle
	ssh_shell                string
	ssh_shell_kind           ShellKind
	ssh_default_system_shell string
	ssh_home_dir             Text
pub mut:
	remote_binary_path Text
mut:
	temp_dir Resource
}

pub struct RpcChannels implements Owned, Drop {
	host Host
pub mut:
	incoming u64
	outgoing u64
	activity u64
}

pub struct ProxyTask implements Owned, Drop {
	resource Resource
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('remotessh requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, apis: [api] }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

pub fn (host &Host) strong_count() u64 { return host.core.strong_count() }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	if core.apis.len > 0 {
		core.api().release_context(core.id)
		unsafe { core.apis.free() }
	}
}

fn (core &HostCore) api() &NativeApi { return &core.apis[0] }

fn resource(host &Host, kind ResourceKind, id u64) Resource {
	return Resource{ host: host.clone(), kind: kind, id: id }
}

@[markused]
pub fn (mut value Resource) drop() {
	if value.id != 0 {
		core := value.host.core.get()
		core.api().release_resource(core.id, value.kind, value.id)
		value.id = 0
	}
	value.host.drop()
}

@[markused]
pub fn (mut process MasterProcess) drop() {
	if process.id != 0 {
		core := process.host.core.get()
		core.api().release_process(core.id, process.id, process.kill_on_drop)
		process.id = 0
	}
	process.host.drop()
}

// Adopt the native handle only after the target task takes responsibility for
// releasing it with this process's backend/context and kill-on-drop policy.
pub fn (mut process MasterProcess) take_native() u64 {
	id := process.id
	process.id = 0
	return id
}

@[markused]
pub fn (mut task ProxyTask) drop() { task.resource.drop() }

pub fn (task &ProxyTask) wait() !int {
	core := task.resource.host.core.get()
	return core.api().wait_rpc(core.id, task.resource.id)
}

fn (host &Host) status(value string) {
	host_status(host, value)
}

fn host_status(host &Host, value string) {
	core := host.core.get()
	core.api().set_status(core.id, &value)
}

fn (host &Host) log(level string, value string) {
	host_log(host, level, value)
}

fn host_log(host &Host, level string, value string) {
	core := host.core.get()
	core.api().log(core.id, &level, &value)
}

pub fn new_rpc_channels(host Host, incoming u64, outgoing u64, activity u64) RpcChannels {
	return RpcChannels{ host: host, incoming: incoming, outgoing: outgoing, activity: activity }
}

// Transfer all queue tokens atomically to the native RPC task owner.
pub fn (mut channels RpcChannels) take_ids() (u64, u64, u64) {
	incoming, outgoing, activity := channels.incoming, channels.outgoing, channels.activity
	channels.incoming = 0
	channels.outgoing = 0
	channels.activity = 0
	return incoming, outgoing, activity
}

@[markused]
pub fn (mut channels RpcChannels) drop() {
	if channels.incoming != 0 || channels.outgoing != 0 || channels.activity != 0 {
		core := channels.host.core.get()
		if channels.incoming != 0 {
			core.api().release_resource(core.id, .rpc_incoming, channels.incoming)
		}
		if channels.outgoing != 0 {
			core.api().release_resource(core.id, .rpc_outgoing, channels.outgoing)
		}
		if channels.activity != 0 {
			core.api().release_resource(core.id, .rpc_activity, channels.activity)
		}
		channels.incoming = 0
		channels.outgoing = 0
		channels.activity = 0
	}
	channels.host.drop()
}
