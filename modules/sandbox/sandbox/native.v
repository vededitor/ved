// SPDX-License-Identifier: GPL-3.0-or-later
module sandbox

import sync.arc

// These are the only boundaries for missing util, http_proxy, platform
// enforcement, process, and filesystem modules. Defaults fail explicitly.
// This module never launches an unsandboxed fallback on an adapter failure.
pub struct NativeHost {
pub:
	path_components           fn (&string, Platform) ![]PathComponent   = missing_path_components
	parse_host                fn (string) !HostPattern                  = missing_parse_host
	parse_upstream            fn (?string, ?string) !ParsedUpstream     = missing_parse_upstream
	spawn_proxy               fn (ProxyConfig, bool) !ProxyStart        = missing_spawn_proxy
	start_validator           fn ([]NativeResource) !ValidationFdSender = missing_start_validator
	current_executable        fn () !string                                   = missing_current_executable
	wrap_linux                fn (&LinuxWrapRequest) !Invocation              = missing_wrap_linux
	wrap_macos                fn (&MacosWrapRequest) !MacosInvocation         = missing_wrap_macos
	build_windows_spec        fn (&FsSetup, NetworkAccess) !WindowsSpec       = missing_build_windows_spec
	wrap_windows              fn (&WindowsSpec, string, []string) !Invocation = missing_wrap_windows
	execute                   fn (&WrappedCommand) !CommandOutput             = missing_execute
	probe_linux               fn (SandboxPermissions) !LinuxProbeResult       = missing_probe_linux
	probe_windows             fn () !                             = missing_probe_windows
	windows_supports_fs_deny  fn () bool                          = missing_windows_supports_fs_deny
	run_linux_launcher        fn ()                               = missing_linux_launcher
	run_windows_launcher      fn ()                               = missing_windows_launcher
	set_windows_launcher_path fn (string)                         = missing_set_windows_launcher
	create_dir                fn (&string) !CreateDirectoryResult = missing_create_dir
	remove_dir                fn (&string) !                      = missing_remove_dir
	create_dir_all            fn (&string) !                      = missing_create_dir_all
	pinned_canonical_path     fn (&string) !string                = missing_canonical_path
	canonicalize_missing_leaf fn (&string) string                 = missing_canonicalize_missing_leaf
}

pub struct ProxyConfig {
pub:
	allowlist []HostPattern
	upstream  ?UpstreamProxy
}

pub struct ProxyHandle {
pub:
	resource    NativeResource
	port        u16
	socket_path ?string
}

pub struct ParsedUpstream {
pub:
	value ?UpstreamProxy
}

pub struct NextProxyEvent {
pub:
	value ?ProxyEvent
}

pub struct ProxyEventStream {
pub:
	resource NativeResource
	next     fn (i64) !NextProxyEvent = missing_next_event
}

pub struct ProxyStart {
pub:
	handle ProxyHandle
	events ProxyEventStream
}

pub struct EventSinkResource implements Drop {
pub mut:
	resource NativeResource
	send     fn (i64, ProxyEvent) ! = missing_send_event
}

fn (mut resource EventSinkResource) drop() {
	resource.resource = NativeResource{}
	resource.send = missing_send_event
}

pub struct EventSink {
	owner arc.Arc[EventSinkResource]
}

pub fn new_event_sink(resource EventSinkResource) EventSink {
	return EventSink{ owner: arc.new(resource) }
}

pub fn (sink &EventSink) clone() EventSink {
	return EventSink{ owner: sink.owner.clone() }
}

fn (sink &EventSink) send(event ProxyEvent) ! {
	data := sink.owner.get()
	data.send(data.resource.id, event)!
}

pub struct ValidationFdSender {
pub:
	resource NativeResource
	// Transferred duplicate fds remain alive as long as the sender does.
	descriptors         []NativeResource
	host_socket_path    string
	sandbox_socket_path string
}

pub struct ValidationSocket implements IClone {
pub:
	host_socket_path    string
	sandbox_socket_path string
}

pub struct LinuxWrapRequest {
pub:
	bridge_program    string
	permissions       SandboxPermissions
	writable          []string
	protected         []string
	cwd               ?string
	program           string
	args              []string
	proxy_socket_path ?string
	validation_socket ?ValidationSocket
}

pub struct MacosWrapRequest {
pub:
	program                 string
	args                    []string
	writable                []string
	protected               []string
	protected_file_names    []ProtectedFileName
	paths_disallowing_reads []string
	paths_allowing_reads    []string
	allowed_unix_sockets    []string
	allowed_tcp_ports       []u16
	permissions             SandboxPermissions
}

pub struct SeatbeltConfigFile {
pub:
	resource NativeResource
	path     string
}

pub struct MacosInvocation {
pub:
	invocation Invocation
	config     SeatbeltConfigFile
}

pub struct WindowsSpec implements IClone {
pub:
	serialized []u8
}

pub enum CreateDirectoryResult {
	created
	already_exists
}

pub enum LauncherStatus {
	bwrap_not_found
	setuid_rejected
	sandbox_probe_failed
}

pub struct LinuxProbeResult {
pub:
	status ?LauncherStatus
}

pub fn map_linux_status(status LauncherStatus) SandboxError {
	return SandboxError{
		kind: match status {
			.bwrap_not_found { .bwrap_not_found }
			.setuid_rejected { .bwrap_setuid_rejected }
			.sandbox_probe_failed { .sandbox_probe_failed }
		}
	}
}

pub fn map_anyhow_error(message string) SandboxError {
	return SandboxError{ kind: .other, detail: message }
}

// A missing close operation is a programming error: an adapter must never hand
// out a live native handle without its matching destructor.
fn missing_release(id i64) {
	panic('sandbox native resource ${id} has no release adapter')
}

fn missing_duplicate(fd int) !NativeResource {
	return failure(.other, 'util linux_dup_fd adapter is not connected')
}

fn missing_parent(fd int) !NativeResource {
	return failure(.other, 'openat O_PATH/O_DIRECTORY/O_CLOEXEC adapter is not connected')
}

fn missing_identity(fd int) !FileIdentity {
	return failure(.other, 'util linux_fd_identity adapter is not connected')
}

fn missing_parse_host(domain string) !HostPattern {
	return failure(.other, 'http_proxy HostPattern.parse adapter is not connected')
}

fn missing_parse_upstream(url ?string, no_proxy ?string) !ParsedUpstream {
	if url == none {
		return ParsedUpstream{}
	}
	return failure(.other, 'http_proxy UpstreamProxy.parse adapter is not connected')
}

fn missing_spawn_proxy(config ProxyConfig, unix_socket bool) !ProxyStart {
	return failure(.io, 'http_proxy ProxyHandle.spawn adapter is not connected')
}

fn missing_start_validator(descriptors []NativeResource) !ValidationFdSender {
	return failure(.io, 'linux_bubblewrap ValidationFdSender.spawn adapter is not connected')
}

fn missing_current_executable() !string {
	return failure(.bridge_executable_unavailable, 'current_exe adapter is not connected')
}

fn missing_wrap_linux(request &LinuxWrapRequest) !Invocation {
	return failure(.unsupported_policy, 'linux_bubblewrap wrap_invocation adapter is not connected')
}

fn missing_wrap_macos(request &MacosWrapRequest) !MacosInvocation {
	return failure(.unsupported_policy, 'macos_seatbelt wrap_invocation adapter is not connected')
}

fn missing_build_windows_spec(fs &FsSetup, network NetworkAccess) !WindowsSpec {
	return failure(.unsupported_policy, 'windows_psec build_spec adapter is not connected')
}

fn missing_wrap_windows(spec &WindowsSpec, program string, args []string) !Invocation {
	return failure(.unsupported_policy, 'windows_psec wrap_invocation adapter is not connected')
}

fn missing_execute(command &WrappedCommand) !CommandOutput {
	return failure(.io, 'process output adapter is not connected')
}

fn missing_probe_linux(permissions SandboxPermissions) !LinuxProbeResult {
	return failure(.other, 'linux_bubblewrap check_can_create_sandbox adapter is not connected')
}

fn missing_probe_windows() ! {
	return failure(.other, 'windows_psec check_available adapter is not connected')
}

fn missing_windows_supports_fs_deny() bool {
	return false
}

fn missing_linux_launcher() {
	panic('linux_bubblewrap launcher adapter is not connected')
}

fn missing_windows_launcher() {
	panic('windows_psec launcher adapter is not connected')
}

fn missing_set_windows_launcher(path string) {
	panic('windows_psec set_launcher_path adapter is not connected')
}

fn missing_create_dir(path &string) !CreateDirectoryResult {
	return failure(.io, 'filesystem create_dir adapter is not connected')
}

fn missing_remove_dir(path &string) ! {
	return failure(.io, 'filesystem remove_dir adapter is not connected')
}

fn missing_create_dir_all(path &string) ! {
	return failure(.io, 'filesystem create_dir_all adapter is not connected')
}

fn missing_canonical_path(path &string) !string {
	return failure(.io, 'util CanonicalPathBuf.resolve adapter is not connected')
}

fn missing_canonicalize_missing_leaf(path &string) string {
	panic('util canonicalize_allowing_missing_leaf adapter is not connected')
}

fn missing_next_event(id i64) !NextProxyEvent {
	return failure(.other, 'proxy event stream adapter is not connected')
}

fn missing_send_event(id i64, event ProxyEvent) ! {
	return failure(.other, 'proxy event sink adapter is not connected')
}

fn missing_path_components(path &string, platform Platform) ![]PathComponent {
	return failure(.io, 'native Path.components/PathBuf.push adapter is not connected')
}
