// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/sandbox_linux/src/helper.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 880).
module sandboxhelper

import sync.arc

// The helper becomes the sandbox command's parent. It receives setup and attach
// sockets, creates namespaces and a read-only mount view, becomes a subreaper,
// forks the command with capability removal and seccomp attachment, serves the
// namespace socket factory, waits, and kills remaining descendants.
pub const helper_flag = '--zed-sandbox-linux-helper'
pub const setup_fd = 3
pub const attach_fd = 4
// Exit status for failures before the command runs (as with env/bwrap).
pub const setup_failed = 126
pub const sigterm = 15
pub const sigkill = 9
pub const eintr = 4
pub const echild = 10
pub const namespace_flags = u64(0x10000000 | 0x00020000 | 0x40000000 | 0x08000000)
pub const mount_private_flags = u64(16384 | 262144)

// NativeHost.exit terminates the helper process. The typed host keeps process
// termination out of test execution while preserving the source's exit paths.
pub fn run(mut host NativeHost) {
	if code := run_helper(mut host) { host.exit(code) }
	else { host.print_error('zed sandbox: ${err}'); host.exit(setup_failed) }
}

pub fn run_helper(mut host NativeHost) !int {
	host.set_parent_death_signal()!
	// Zed supplies exactly these inherited descriptors, which become owners.
	mut setup_socket := host.inherited_fd(setup_fd) or { return error('missing setup socket: ${err}') }
	defer { setup_socket.drop() }
	attach_socket := host.inherited_fd(attach_fd) or { return error('missing attach socket: ${err}') }
	mut attachment := FdOwners{values: [attach_socket]}
	defer { attachment.drop() }
	mut received := host.receive_setup(&setup_socket)!
	defer { received.drop() }
	if !received.present { return error('Zed closed the setup channel') }
	for mut descriptor in received.descriptors { descriptor.drop() }
	setup_socket.drop()
	// getuid/getgid cannot fail; keep these IDs inside the new user namespace.
	uid := host.getuid(); gid := host.getgid()
	host.unshare(namespace_flags) or {
		return error('creating sandbox namespaces failed: ${err}. Unprivileged user namespaces may be disabled, or (on Ubuntu 23.10+) restricted by AppArmor')
	}
	// Namespace creation supplies capabilities; the child command drops them.
	host.write_file('/proc/self/setgroups', 'deny') or { return error('writing setgroups: ${err}') }
	host.write_file('/proc/self/uid_map', '${uid} ${uid} 1') or { return error('writing uid_map: ${err}') }
	host.write_file('/proc/self/gid_map', '${gid} ${gid} 1') or { return error('writing gid_map: ${err}') }
	bring_up_loopback(mut host)!
	host.configure_namespace()!
	dns_sockets := host.create_dns_sockets()!
	mut dns := FdOwners{values: dns_sockets}
	defer { dns.drop() }
	// Nothing done here may propagate back to the host.
	host.mount(MountRequest{target: '/', flags: mount_private_flags}) or { return error('making mounts private: ${err}') }
	host.mount_setattr('/', 1, true) or { return error('making the filesystem read-only: ${err}') }
	host.prctl(36, 1) or { return error('becoming a subreaper: ${err}') }
	mut terminate := arc.new_atomic(false)
	defer { terminate.drop() }
	install_terminate_handler(&terminate, mut host)!
	mut transferred := []OwnedFd{}
	for dns.values.len > 0 { transferred.prepend(dns.values.pop()) }
	command := spawn_command(&received.setup, &attachment.values[0], transferred, mut host)!
	start_factory(attachment.values.pop(), mut host)!
	status := wait_for_command(command, &terminate, mut host)!
	kill_remaining(mut host)
	return status
}

pub fn on_terminate(terminate &arc.Atomic[bool], _signal int) {
	terminate.store(true)
}

/// SIGTERM stops the command and all descendants. No SA_RESTART means it
/// interrupts waitpid; exec restores the command's default signal dispositions.
pub fn install_terminate_handler(terminate &arc.Atomic[bool], mut host NativeHost) ! {
	// The native adapter installs a zeroed sigaction, empty mask and flags=0.
	// Its signal handler retains this shared atomic owner for the registration.
	host.install_signal(sigterm, terminate.clone(), 0, true) or { return error('installing the SIGTERM handler: ${err}') }
}

pub fn wait_for_command(command int, terminate &arc.Atomic[bool], mut host NativeHost) !int {
	for {
		if terminate.load() { return 128 + sigterm }
		status := host.waitpid(-1, 0)
		if status.pid == command { return exit_code(status.status) }
		if status.pid < 0 && status.error_number != eintr { return error('waiting for the command: ${status.error_message}') }
	}
	return error('unreachable wait state')
}

/// As a subreaper, inherit every orphan and repeat until no children remain.
pub fn kill_remaining(mut host NativeHost) {
	helper := host.getpid()
	for {
		for process in host.all_processes() {
			if process.parent == helper { host.kill(process.pid, sigkill) or {} }
		}
		status := host.waitpid(-1, 0)
		if status.pid < 0 && status.error_number == echild { return }
	}
}

pub fn exit_code(status int) int {
	if status & 0x7f == 0 { return (status >> 8) & 0xff }
	signal := status & 0x7f
	return 128 + if signal != 0x7f { signal } else { 0 }
}

pub fn bring_up_loopback(mut host NativeHost) ! {
	// Freshly created SOCK_CLOEXEC socket is owned here; ifreq is zeroed by the
	// adapter and receives the two bytes "lo" before SIOCGIFFLAGS/SIOCSIFFLAGS.
	mut socket := host.socket(2, 2 | 0x80000, 0)!
	defer { socket.drop() }
	flags := host.interface_flags(&socket, 'lo')!
	host.set_interface_flags(&socket, 'lo', flags | 1) or { return error('bringing up loopback: ${err}') }
}

/// The factory thread inherits a blocked SIGTERM mask; the main thread's mask
/// is restored even when thread creation fails, so waitpid remains interruptible.
pub fn start_factory(attach_socket OwnedFd, mut host NativeHost) ! {
	host.signal_mask(true, sigterm)
	mut failure := ?string(none)
	host.spawn_factory('zed-sandbox-factory', attach_socket) or { failure = err.msg() }
	host.signal_mask(false, sigterm)
	if message := failure { return error('starting the socket factory: ${message}') }
}

pub fn spawn_command(setup &HelperSetup, attach_socket &OwnedFd, dns_sockets []OwnedFd, mut host NativeHost) !int {
	mut dns := FdOwners{values: dns_sockets}
	defer { dns.drop() }
	filter := host.build_filter()
	command := CommandSpec{command: setup.command.cmd.clone(), args: setup.command.args.clone(),
		clear_environment: true, environment: setup.command.env.clone(), cwd: setup.command.cwd.clone()}
	// Rust's pre_exec closure captures raw descriptor numbers. Their owners
	// remain live until synchronous spawn returns, and fork inherits the fds.
	mut raw_dns := []int{}
	for index in 0 .. dns.values.len { raw_dns << dns.values[index].raw() }
	hook := ChildSetup{attach: attach_socket.raw(), dns: raw_dns, filter: filter}
	child := host.spawn(&command, &hook) or { return error('running ${setup.command.cmd}: ${err}') }
	// The supervisor received DNS sockets; the child's copies are close-on-exec.
	return child
}

pub struct ChildSetup {
	attach int
	dns []int
	filter []u8
}

pub fn (hook &ChildSetup) pre_exec(mut host NativeHost) ! {
	host.set_parent_death_signal()!
	drop_capabilities(mut host)!
	helper_pid := host.getppid()
	mut listener := host.install_filter(&hook.filter)!
	defer { listener.drop() }
	// After filter installation, opening files routes to the supervisor. Send
	// its listener before any other operation that could require an answer.
	mut fds := [listener.raw()]
	for fd in hook.dns { fds << fd }
	host.send_attach(BorrowedFd{fd: hook.attach}, AttachInfo{helper_pid: helper_pid}, &fds)!
}

/// Clear every capability set explicitly, including when Zed is run as root.
pub fn drop_capabilities(mut host NativeHost) ! {
	for capability in 0 .. 64 {
		// EINVAL beyond the last capability is expected and ignored.
		host.prctl(24, u64(capability)) or {}
	}
	host.prctl(47, 4)!
	header := CapabilityHeader{version: 0x20080522, pid: 0}
	data := [CapabilityData{}, CapabilityData{}]!
	host.capset(header, data)!
}
