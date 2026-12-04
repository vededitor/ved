// SPDX-License-Identifier: GPL-3.0-or-later
module sandbox

import encoding.utf8

// Single-element owning arrays implement Rust Option::take for native resources.
// pop transfers the unique owner; clearing/replacing releases the old resource.
pub struct Sandbox implements Drop {
	platform Platform
	fs FsSetup
	network NetSetup
	allowed_unix_sockets []HostFilesystemLocation
	host NativeHost
mut:
	proxies []ProxyHandle
	network_events []EventSink
	validation_fd_senders []ValidationFdSender
	seatbelt_configs []SeatbeltConfigFile
}

pub fn new_sandbox(policy SandboxPolicy, platform Platform, host NativeHost) !Sandbox {
	if policy.fs.mode == .restricted {
		validate_writable_paths_do_not_overlap_protected_paths(&policy.fs.writable_paths, &policy.fs.protected_paths)!
	}
	validate_paths_disallowing_reads_have_effect(&policy.fs.paths_disallowing_reads, &policy.fs.paths_allowing_reads)!

	// Bubblewrap only protects existing inodes, so later names cannot be denied.
	// Refuse unenforceable policies until the syscall-interception backend exists.
	if platform != .macos && policy.fs.protected_file_names.len > 0 {
		return failure(.unsupported_policy, "protected file names are not yet supported by this platform's sandbox")
	}
	// Mounting over a path cannot cover later paths or expose exceptions below it.
	read_restrictions_supported := platform == .macos ||
		(platform == .windows && (policy.fs.paths_disallowing_reads.len == 0 || host.windows_supports_fs_deny()))
	if !read_restrictions_supported && (policy.fs.paths_disallowing_reads.len > 0 || policy.fs.paths_allowing_reads.len > 0) {
		return failure(.unsupported_policy, "paths disallowing reads are not yet supported by this platform's sandbox")
	}
	// AF_UNIX seccomp denial and the proxy-only namespace cannot honor these grants.
	if platform != .macos && policy.allowed_unix_sockets.len > 0 {
		return failure(.unsupported_policy, "Unix socket grants are not yet supported by this platform's sandbox")
	}
	if platform != .macos && policy.network.mode == .restricted && policy.network.allowed_tcp_ports.len > 0 {
		return failure(.unsupported_policy, "TCP port grants are not yet supported by this platform's sandbox")
	}
	network := if policy.network.mode == .restricted {
		resolve_restricted_network(&policy.network.allowed_domains, &policy.network.allowed_tcp_ports,
			policy.network.allow_system_network_services, &host)!
	} else {
		NetSetup{mode: policy.network.mode}
	}
	fs := FsSetup{
		allow_fs_write: policy.fs.mode == .unrestricted
		writable_paths: if policy.fs.mode == .restricted { policy.fs.writable_paths } else { []HostFilesystemLocation{} }
		protected_paths: policy.fs.protected_paths
		protected_file_names: policy.fs.protected_file_names
		paths_disallowing_reads: policy.fs.paths_disallowing_reads
		paths_allowing_reads: policy.fs.paths_allowing_reads
	}
	return Sandbox{
		platform: platform
		fs: fs
		network: network
		allowed_unix_sockets: policy.allowed_unix_sockets
		host: host
	}
}

pub fn with_network_events(policy SandboxPolicy, platform Platform, host NativeHost, events EventSink) !Sandbox {
	mut sandbox := new_sandbox(policy, platform, host)!
	sandbox.network_events << events
	return sandbox
}

// This is an environmental probe only: grants and cwd do not affect it.
pub fn can_create(policy &SandboxPolicy, platform Platform, host &NativeHost) ! {
	match platform {
		.linux {
			host.probe_linux(SandboxPermissions{
				network: linux_probe_network(&policy.network)
				allow_fs_write: policy.fs.mode == .unrestricted
			})!
		}
		.windows { host.probe_windows()! }
		else {}
	}
}

pub fn (mut sandbox Sandbox) wrap(command &CommandAndArgs) !WrappedCommand {
	return match sandbox.platform {
		.linux { sandbox.wrap_linux(command)! }
		.macos { sandbox.wrap_macos(command)! }
		.windows { sandbox.wrap_windows_psec(command)! }
		.unsupported { return failure(.unsupported_platform, '') }
	}
}

// The blocking convenience API keeps sandbox-owned resources alive for output().
pub fn (mut sandbox Sandbox) execute(command &CommandAndArgs) !CommandOutput {
	wrapped := sandbox.wrap(command)!
	return sandbox.host.execute(&wrapped) or {
		return failure(.io, err.msg())
	}
}

pub fn (sandbox Sandbox) drop_on_current_thread() {
	mut owner := sandbox
	// Take the proxy synchronously; Drop sees an empty option and cannot repeat it.
	if owner.proxies.len > 0 {
		dispose_proxy(owner.proxies.pop())
	}
}

fn dispose_proxy(proxy ProxyHandle) {}

// Joining the proxy's listener is offloaded so UI-thread drops never block.
// The other native resources are automatically destroyed by ownership cleanup.
fn (mut sandbox Sandbox) drop() {
	if sandbox.proxies.len > 0 {
		proxy := sandbox.proxies.pop()
		spawn dispose_proxy(proxy)
	}
}

struct ProxyEndpoint implements IClone {
	port u16
	socket_path ?string
}

fn (mut sandbox Sandbox) ensure_restricted_proxy(mut env map[string]string) !?ProxyEndpoint {
	if sandbox.network.mode != .restricted {
		return none
	}
	if sandbox.proxies.len == 0 {
		upstream := upstream_proxy_from_env(&env, &sandbox.host)
		started := sandbox.host.spawn_proxy(ProxyConfig{
			allowlist: sandbox.network.allowlist.clone()
			upstream: upstream
		}, sandbox.platform == .linux) or {
			return failure(.io, 'failed to start network proxy: ${err.msg()}')
		}
		mut forward_to := []EventSink{}
		if sandbox.network_events.len > 0 {
			forward_to << sandbox.network_events[0].clone()
		}
		spawn_proxy_event_logger(started.events, forward_to)
		sandbox.proxies << started.handle
	}
	proxy := &sandbox.proxies[0]
	apply_proxy_env(mut env, proxy.port, sandbox.platform)
	return ProxyEndpoint{
		port: proxy.port
		socket_path: if path := proxy.socket_path { path.clone() } else { none }
	}
}

fn (sandbox &Sandbox) protected_paths() []HostFilesystemLocation {
	return clone_locations(&sandbox.fs.protected_paths)
}

fn canonical_paths(locations &[]HostFilesystemLocation) []string {
	mut result := []string{cap: locations.len}
	for location in locations {
		result << location.canonical_path().clone()
	}
	return result
}

fn network_access(network &NetSetup, proxy &[]ProxyEndpoint) NetworkAccess {
	return NetworkAccess{
		mode: network.mode
		port: if proxy.len > 0 { proxy[0].port } else { 0 }
	}
}

fn (mut sandbox Sandbox) wrap_linux(command &CommandAndArgs) !WrappedCommand {
	mut env := command.env.clone()
	endpoint := sandbox.ensure_restricted_proxy(mut env)!
	mut proxy := []ProxyEndpoint{}
	if value := endpoint {
		proxy << value
	}
	network := network_access(&sandbox.network, &proxy)
	proxy_socket_path := if proxy.len > 0 {
		if path := proxy[0].socket_path { path.clone() } else { none }
	} else { none }
	protected := sandbox.protected_paths()
	// Keep verified canonical bind paths and duplicate captured fds in lockstep.
	// The native validator compares each mounted inode with its pinned fd.
	mut writable := []string{}
	mut writable_fds := []NativeResource{}
	for location in sandbox.fs.writable_paths {
		captured := location.captured.get()
		path := captured.canonical_path.clone()
		fd := captured.duplicate(captured.fd) or {
			// An unverifiable bind is dropped, never mounted without a pinned fd.
			eprintln('[sandbox] could not duplicate fd for writable bind ${path}: ${err.msg()}')
			continue
		}
		writable << path
		writable_fds << fd
	}
	// Each wrap replaces the one-shot sender; its owner pins all descriptors.
	if !sandbox.fs.allow_fs_write && writable_fds.len > 0 {
		sender := sandbox.host.start_validator(writable_fds) or {
			return failure(.io, 'failed to start sandbox bind validator: ${err.msg()}')
		}
		sandbox.validation_fd_senders.clear()
		sandbox.validation_fd_senders << sender
	}
	validation_socket := if sandbox.validation_fd_senders.len > 0 {
		sender := &sandbox.validation_fd_senders[0]
		?ValidationSocket(ValidationSocket{
			host_socket_path: sender.host_socket_path.clone()
			sandbox_socket_path: sender.sandbox_socket_path.clone()
		})
	} else { none }
	bridge := sandbox.host.current_executable() or {
		return failure(.bridge_executable_unavailable, err.msg())
	}
	if !utf8.validate_str(bridge) {
		return failure(.bridge_executable_unavailable, 'current executable path contains invalid UTF-8: ${bridge}')
	}
	request := LinuxWrapRequest{
		bridge_program: bridge
		permissions: SandboxPermissions{network: network, allow_fs_write: sandbox.fs.allow_fs_write}
		writable: writable
		protected: canonical_paths(&protected)
		cwd: if cwd := command.cwd { cwd.clone() } else { none }
		program: command.program.clone()
		args: command.args.clone()
		proxy_socket_path: proxy_socket_path
		validation_socket: validation_socket
	}
	invocation := sandbox.host.wrap_linux(&request) or { return map_anyhow_error(err.msg()) }
	return WrappedCommand{
		program: invocation.program
		args: invocation.args
		env: env
		cwd: if cwd := command.cwd { cwd.clone() } else { none }
	}
}

fn (mut sandbox Sandbox) wrap_macos(command &CommandAndArgs) !WrappedCommand {
	mut env := command.env.clone()
	endpoint := sandbox.ensure_restricted_proxy(mut env)!
	mut proxy := []ProxyEndpoint{}
	if value := endpoint { proxy << value }
	network := network_access(&sandbox.network, &proxy)
	services := match sandbox.network.mode {
		.unrestricted { true }
		.blocked { false }
		.restricted { sandbox.network.allow_system_network_services }
	}
	ports := if sandbox.network.mode == .restricted { sandbox.network.allowed_tcp_ports.clone() } else { []u16{} }
	protected := sandbox.protected_paths()
	// Captured canonical paths pass directly to Seatbelt. Re-canonicalizing here
	// would reopen the verify-versus-enforce race fixed in the Rust source.
	request := MacosWrapRequest{
		program: command.program.clone()
		args: command.args.clone()
		writable: canonical_paths(&sandbox.fs.writable_paths)
		protected: canonical_paths(&protected)
		protected_file_names: sandbox.fs.protected_file_names.clone()
		paths_disallowing_reads: canonical_paths(&sandbox.fs.paths_disallowing_reads)
		paths_allowing_reads: canonical_paths(&sandbox.fs.paths_allowing_reads)
		allowed_unix_sockets: canonical_paths(&sandbox.allowed_unix_sockets)
		allowed_tcp_ports: ports
		permissions: SandboxPermissions{
			network: network
			allow_system_network_services: services
			allow_fs_write: sandbox.fs.allow_fs_write
		}
	}
	wrapped := sandbox.host.wrap_macos(&request) or { return map_anyhow_error(err.msg()) }
	// Retain the temporary policy file for the whole lifetime of the command.
	sandbox.seatbelt_configs.clear()
	sandbox.seatbelt_configs << wrapped.config
	return WrappedCommand{
		program: wrapped.invocation.program
		args: wrapped.invocation.args
		env: env
		cwd: if cwd := command.cwd { cwd.clone() } else { none }
	}
}

fn (mut sandbox Sandbox) wrap_windows_psec(command &CommandAndArgs) !WrappedCommand {
	mut env := command.env.clone()
	endpoint := sandbox.ensure_restricted_proxy(mut env)!
	mut proxy := []ProxyEndpoint{}
	if value := endpoint { proxy << value }
	mut network := network_access(&sandbox.network, &proxy)
	if sandbox.network.mode == .restricted && proxy.len == 0 {
		network = NetworkAccess{mode: .blocked}
	}
	spec := sandbox.host.build_windows_spec(&sandbox.fs, network) or { return map_anyhow_error(err.msg()) }
	wrapped := sandbox.host.wrap_windows(&spec, command.program.clone(), command.args.clone()) or {
		return map_anyhow_error(err.msg())
	}
	return WrappedCommand{
		program: wrapped.program
		args: wrapped.args
		env: env
		cwd: if cwd := command.cwd { cwd.clone() } else { none }
	}
}

// Invoke before normal argument parsing. Matching native launchers do not return.
pub fn run_sandbox_launcher_if_invoked(platform Platform, host &NativeHost) {
	if platform == .linux { host.run_linux_launcher() }
}

pub fn run_windows_sandbox_launcher_if_invoked(host &NativeHost) {
	host.run_windows_launcher()
}

pub fn set_windows_sandbox_launcher_path(host &NativeHost, path string) {
	host.set_windows_launcher_path(path)
}
