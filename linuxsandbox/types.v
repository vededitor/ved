// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

import sync.arc

pub const launcher_flag = '--zed-linux-sandbox-launcher'
pub const launcher_none = '-'
pub const sandbox_setup_failed_exit_code = 126
pub const pump_buffer_size = 64 * 1024
pub const max_validated_binds = 200

pub enum NetworkKind {
	none
	localhost_port
	all
}

pub struct NetworkAccess {
pub:
	kind NetworkKind
	port u16
}

pub struct SandboxPermissions {
pub:
	network        NetworkAccess
	allow_fs_write bool
}

pub enum LauncherStatus {
	bwrap_not_found
	setuid_rejected
	sandbox_probe_failed
}

pub fn (status LauncherStatus) describe() string {
	return match status {
		.bwrap_not_found { 'no usable `bwrap` binary was found on PATH' }
		.setuid_rejected { 'the only available `bwrap` is setuid-root, which Zed refuses to run' }
		.sandbox_probe_failed {
			'`bwrap` is present but failed to create a sandbox (unprivileged user namespaces may be disabled)'
		}
	}
}

pub struct LauncherError {
pub:
	status LauncherStatus
}

pub fn (error LauncherError) msg() string { return error.status.describe() }

pub fn (_ LauncherError) code() int { return 0 }

pub enum LocationKind {
	found
	only_setuid
	not_found
}

pub struct BwrapLocation implements Owned {
pub:
	kind LocationKind
	path string
}

pub struct PreparedSandbox implements Owned {
pub:
	bwrap string
	args  []string
}

pub struct CommandLine implements Owned {
pub:
	program string
	args    []string
}

// Linux OsString and PathBuf values are carried as byte-preserving V strings.
// Only the same Rust to_str() boundaries validate UTF-8; display/bind arguments
// use the Rust-compatible lossy conversion in strings.v.
pub struct ValidationSocket['a] {
pub:
	host_socket_path    &'a string
	sandbox_socket_path &'a string
}

pub struct Bridge implements Owned {
pub:
	socket_path string
	port        u16
}

pub struct LauncherInvocation implements Owned {
pub:
	validation_socket []string
	validation_paths  []string
	bridge            []Bridge
	program           string
	args              []string
}

pub struct LauncherParse implements Owned {
pub:
	invoked bool
pub mut:
	invocations []LauncherInvocation
	errors      []string
}

pub enum ProcessOutcomeKind {
	not_invoked
	replaced
	exit
}

pub struct ProcessOutcome {
pub:
	kind ProcessOutcomeKind
	code int
}

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	raw_fd  int           = -1
	release fn (u64, int) = missing_release
mut:
	released bool
}

fn missing_release(id u64, _ int) {
	if id != 0 { panic('linuxsandbox: missing native resource release adapter') }
}

@[markused]
fn (mut resource NativeResource) drop() {
	if !resource.released {
		resource.released = true
		if resource.id != 0 { resource.release(resource.id, resource.raw_fd) }
	}
}

pub struct BorrowedFd['a] {
	owner &'a NativeResource
}

pub fn (owner &'a NativeResource) borrow_fd['a]() BorrowedFd['a] {
	return BorrowedFd{ owner: owner }
}

pub fn (fd &BorrowedFd['a]) raw['a]() int { return fd.owner.raw_fd }

pub struct Identity {
pub:
	device u64
	inode  u64
}

pub struct Metadata {
pub:
	mode u32
	uid  u32
}

pub struct ExitStatus {
pub:
	success bool
	code    ?int
	signal  ?int
	display string
}

pub enum StreamKind {
	tcp
	unix
}

pub struct Stream implements Owned {
pub:
	kind StreamKind
pub mut:
	resource NativeResource
}

pub enum Shutdown {
	read
	write
	both
}

pub interface BridgeStream {
	shutdown(host &Host, how Shutdown) !
}

pub struct TcpStream implements Owned {
pub:
	resource NativeResource
}

pub struct UnixStream implements Owned {
pub:
	resource NativeResource
}

pub struct FdBatch implements Owned {
pub mut:
	fds []NativeResource
}

pub enum ControlKind {
	rights
	other
}

pub struct ControlMessage implements Owned {
pub:
	kind ControlKind
pub mut:
	fds []NativeResource
}

pub enum Syscall {
	socket
	socketpair
	io_uring_setup
	io_uring_enter
	io_uring_register
	ptrace
	process_vm_readv
	process_vm_writev
}

pub struct Architecture implements Owned {
pub:
	name      string
	supported bool
	syscalls  [8]i64
}

pub struct Condition {
pub:
	argument  u32
	bits      u32 = 32
	not_equal u64
}

pub struct SeccompRule implements Owned {
pub:
	conditions []Condition
}

pub struct SyscallRules implements Owned {
pub:
	number i64
	rules  []SeccompRule
}

pub struct FilterSpec implements Owned {
pub:
	architecture  string
	rules         []SyscallRules
	default_allow bool = true
	match_errno   u32  = 1
}

pub struct ProgramBatch implements Owned {
pub mut:
	programs []NativeResource
}

pub struct PreExec implements Owned {
pub:
	host Host
pub mut:
	programs []NativeResource
}

struct AtomicFlag {
	value u64
}

pub struct ShutdownFlag implements IClone, Drop {
	owner arc.Arc[linuxsandbox.AtomicFlag]
}

pub struct ValidationFdSender implements Owned, Drop {
	host           Host
	host_directory string
	host_path      string
	sandbox_path   string
	shutdown       ShutdownFlag
mut:
	released bool
}

pub struct HostSocketPaths implements Owned {
pub:
	directory string
	socket    string
}

pub enum ThreadKind {
	validation
	bridge_listener
	bridge_connection
	bridge_pump
}

pub struct ThreadSpec implements Owned {
pub:
	name       string
	stack_size ?uint
}

pub struct ThreadJob implements Owned, Drop {
pub:
	kind        ThreadKind
	host        Host
	socket_path string
pub mut:
	resources []NativeResource
	fds       []NativeResource
	flags     []ShutdownFlag
	streams   []Stream
	released  bool
}
