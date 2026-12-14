module sandboxhelper

import sync.arc

// A descriptor has one owner and closes exactly once. Borrowed references and
// synchronous pre_exec contract keep it alive until the native operation ends.
pub struct OwnedFd implements Owned, Drop {
mut:
	fd int = -1
	close_callback fn (int) @[required]
}
pub fn owned_fd(fd int, close_callback fn (int)) OwnedFd { return OwnedFd{fd: fd, close_callback: close_callback} }
pub fn (fd &OwnedFd) raw() int { return fd.fd }
pub fn (mut fd OwnedFd) drop() {
	if fd.fd < 0 { return }
	value := fd.fd; fd.fd = -1; fd.close_callback(value)
}
struct FdOwners implements Drop { mut: values []OwnedFd }
fn (mut owners FdOwners) drop() { for mut value in owners.values { value.drop() } }

pub struct CommandSetup implements IClone { pub: cmd string; args []string; env map[string]string; cwd string }
pub struct HelperSetup implements IClone { pub: command CommandSetup }
pub struct SetupMessage implements Drop {
pub:
	present bool
	setup HelperSetup
pub mut:
	descriptors []OwnedFd
}
pub fn (mut message SetupMessage) drop() { for mut descriptor in message.descriptors { descriptor.drop() } }
pub struct CommandSpec { pub: command string; args []string; clear_environment bool; environment map[string]string; cwd string }
pub struct MountRequest { pub: source ?string; target string; filesystem ?string; flags u64; data ?string }
pub struct WaitStatus implements IClone { pub: pid int; status int; error_number int; error_message string }
pub struct Process { pub: pid int; parent int }
pub struct BorrowedFd { pub: fd int }
pub struct AttachInfo { pub: helper_pid int }
pub struct CapabilityHeader { pub: version u32; pid int }
pub struct CapabilityData { pub: effective u32; permitted u32; inheritable u32 }

// Explicit placeholders for the missing protocol/sys/net/process/seccomp modules.
// Each callback corresponds to one external operation; helper ordering, errors,
// loops, descriptor ownership and capability policy remain in helper.v.
pub interface NativeHost {
mut:
	set_parent_death_signal() !
	inherited_fd(number int) !OwnedFd
	receive_setup(socket &OwnedFd) !SetupMessage
	getuid() u32
	getgid() u32
	getpid() int
	getppid() int
	unshare(flags u64) !
	write_file(path string, contents string) !
	socket(domain int, kind int, protocol int) !OwnedFd
	interface_flags(socket &OwnedFd, name string) !int
	set_interface_flags(socket &OwnedFd, name string, flags int) !
	configure_namespace() !
	create_dns_sockets() ![]OwnedFd
	mount(request MountRequest) !
	mount_setattr(path string, attributes u64, recursive bool) !
	prctl(operation int, value u64) !
	install_signal(signal int, state arc.Atomic[bool], flags int, empty_mask bool) !
	waitpid(pid int, flags int) WaitStatus
	all_processes() []Process
	kill(pid int, signal int) !
	signal_mask(block bool, signal int)
	spawn_factory(name string, socket OwnedFd) !
	build_filter() []u8
	spawn(command &CommandSpec, child &ChildSetup) !int
	install_filter(filter &[]u8) !OwnedFd
	send_attach(socket BorrowedFd, info AttachInfo, fds &[]int) !
	capset(header CapabilityHeader, data [2]CapabilityData) !
	print_error(message string)
	exit(code int)
}
