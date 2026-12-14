module sandboxbroker

import sync.arc

pub const notif_recv = u64(0xc0502100)
pub const notif_send = u64(0xc0182101)
pub const notif_id_valid = u64(0x40082102)
pub const notif_addfd = u64(0x40182103)
pub const addfd_flag_send = u32(2)
pub const notif_flag_continue = u32(1)
pub const at_fdcwd = -100
pub const at_removedir = 0x200
pub const at_symlink_nofollow = 0x100
pub const at_symlink_follow = 0x400
pub const at_empty_path = 0x1000
pub const at_eaccess = 0x200
pub const rename_exchange = u32(2)
pub const o_rdonly = 0
pub const o_wronly = 1
pub const o_rdwr = 2
pub const o_accmode = 3
pub const o_creat = 0x40
pub const o_excl = 0x80
pub const o_noctty = 0x100
pub const o_trunc = 0x200
pub const o_directory = 0x10000
pub const o_nofollow = 0x20000
pub const o_cloexec = 0x80000
pub const o_path = 0x200000
pub const s_ifmt = u32(0xf000)
pub const s_ifdir = u32(0x4000)
pub const s_ifchr = u32(0x2000)
pub const s_iflnk = u32(0xa000)
pub const s_ifsock = u32(0xc000)
pub const af_unix = 1
pub const af_inet = 2
pub const af_inet6 = 10
pub const sock_stream = 1
pub const sock_dgram = 2
pub const ipproto_tcp = 6
pub const ipproto_udp = 17
pub const ipproto_mptcp = 262
pub const eperm = 1
pub const enoent = 2
pub const esrch = 3
pub const eio = 5
pub const enxio = 6
pub const ebadf = 9
pub const eacces = 13
pub const efault = 14
pub const eexist = 17
pub const enotdir = 20
pub const einval = 22
pub const erofs = 30
pub const enametoolong = 36
pub const eloop = 40
pub const eaddrinuse = 98
pub const econnrefused = 111

pub fn errno(code int) IError { return error_with_code('errno ${code}', code) }

pub struct Notification implements Copy {
pub:
	id     u64
	pid    u32
	number i64
	args   [6]u64
}

pub struct NotificationResponse implements Copy {
pub mut:
	id    u64
	val   i64
	error i32
	flags u32
}

pub struct AddFd implements Copy {
pub mut:
	id          u64
	flags       u32
	srcfd       u32
	newfd       u32
	newfd_flags u32
}

pub struct FileStat implements Copy {
pub:
	mode         u32
	device_major u32
	device_minor u32
}

pub struct ThreadStatus implements Copy {
pub:
	tgid  int
	umask u32
}

pub struct ProcessInfo implements Copy {
pub:
	pid   int
	group int
}

pub struct Device implements Copy {
pub:
	major u32
	minor u32
}

pub enum View {
	sandbox
	host
}

pub enum UnixCall {
	connect
	bind
}

pub enum SocketOption {
	domain
	socket_type
	protocol
}

pub enum Permission {
	read
	write
	connect
}

pub enum AccessKind {
	allow
	deny
	ask
}

pub struct WireAccess implements Copy {
pub:
	kind    AccessKind
	handler u64
}

pub enum AskOutcome {
	granted
	denied
	retry
}

pub enum TcpOutcome {
	continue_call
	relayed
}

pub struct RequestedAccess implements IClone {
pub:
	permission Permission
	path       string
}

pub struct PolicySnapshot implements IClone {
pub:
	revision u64
}

pub struct Destination implements IClone {
pub:
	address []u8
	family  int
	port    u16
}

pub enum ResolveKind {
	object
	entry
}

pub struct ResolveMode implements Copy {
pub:
	kind   ResolveKind
	follow bool
}

pub struct ResolvedSpec implements IClone {
pub:
	kind ResolveKind
	fd   int
	name string
}

pub struct PathArg implements Copy {
pub:
	dirfd int
	index int
}

pub enum FsOperation {
	fchmod
	mkdirat
	fchmodat
	unlinkat
	renameat2
	linkat
	symlinkat
	truncate
	faccessat
	utimensat
}

pub struct TimeSpec implements Copy {
pub:
	seconds     i64
	nanoseconds i64
}

pub struct FsCall implements IClone {
pub:
	kind       FsOperation
	fd         int
	other_fd   int
	path       string
	other_path string
	mode       u32
	flags      int
	length     i64
	times      []TimeSpec
}

pub enum Brokered {
	open_at
	open
	creat
	mkdir_at
	mkdir
	unlink_at
	unlink
	rmdir
	rename_at
	rename_at2
	rename
	link_at
	link
	symlink_at
	symlink
	fchmod_at
	chmod
	truncate
	faccess_at
	faccess_at2
	access
	utimens_at
	kill
	tkill
	tgkill
	rt_sigqueueinfo
	rt_tgsigqueueinfo
	pidfd_open
	prlimit64
	sched_setaffinity
	sched_setscheduler
	sched_setparam
	sched_setattr
	setpriority
	ioprio_set
	connect
	bind
}

// Required adapters for sibling sys/process/seccomp modules. Successful fd
// acquisition transfers exactly one native descriptor to the caller.
pub interface NativeApi {
	close_fd(fd int)
	receive(listener int) !Notification
	read_memory(tid int, address u64, length int) ![]u8
	read_status_head(tid int) ?string
	still_valid(listener int, id u64) bool
	open(path &string, flags int, mode u32) !int
	open_at(parent int, name &string, flags int, mode u32) !int
	read_link(path &string) !string
	fd_path(fd int) !string
	fstat(fd int) !FileStat
	fstat_at(parent int, name &string, flags int) !FileStat
	socket_option(fd int, option SocketOption) !int
	unix_call(fd int, address &[]u8, call UnixCall) !
	filesystem(call &FsCall) !
	thread_group(tid int) ?int
	process_info(pid int) ?ProcessInfo
	all_processes() []ProcessInfo
	controlling_terminal(pid int) ?Device
	kill(pid int, signal int)
	add_fd(listener int, request &AddFd) !int
	send_response(listener int, response &NotificationResponse) !
}

// Required policy/resolver/network/supervisor contracts. Request validity is
// available through the borrowed listener throughout any prompt or relay wait.
pub interface Services {
	brokered_syscall(number i64) ?Brokered
	policy(sandbox u64) PolicySnapshot
	fs_access(policy &PolicySnapshot, path &string, permission Permission) WireAccess
	same_beneath(policy &PolicySnapshot, from &string, to &string, permission Permission) bool
	widens(policy &PolicySnapshot, from &string, to &string, permission Permission) bool
	ask(sandbox u64, handler u64, requests &[]RequestedAccess, tid int, listener &OwnedFd, id u64) AskOutcome
	report_denial(sandbox u64, requests &[]RequestedAccess, tid int)
	resolve(root &OwnedFd, request &Request, tree u64, path &string, mode ResolveMode) !ResolvedSpec
	tree_contains(tree u64, pid int) bool
	tree_members(tree u64) []ProcessInfo
	proc_path_pid(path &string) ?int
	fetch_fd(execution u64, tgid int, fd int) !int
	decode_address(bytes &[]u8) ?Destination
	connect_tcp(execution u64, socket &OwnedFd, destination &Destination, tid int, listener &OwnedFd, id u64) !TcpOutcome
	connect_udp(execution u64, destination &Destination)
}

pub struct Native {
pub:
	api NativeApi
}

pub struct ServiceHost {
pub:
	api Services
}

pub struct OwnedFd implements Owned, Drop {
mut:
	native arc.Arc[Native]
	number int
	active bool
}

pub fn own_fd(native &arc.Arc[Native], number int) OwnedFd {
	assert number >= 0
	return OwnedFd{ native: native.clone(), number: number, active: true }
}

pub fn (fd &OwnedFd) raw() int {
	assert fd.active, 'descriptor ${fd.number} is already closed'
	return fd.number
}

pub fn (fd &OwnedFd) is_valid(id u64) bool { return fd.native.get().api.still_valid(fd.raw(), id) }

pub fn (fd &'a OwnedFd) borrowed['a]() &'a OwnedFd { return fd }

@[markused]
pub fn (mut fd OwnedFd) drop() {
	if !fd.active { return }
	fd.active = false
	fd.native.get().api.close_fd(fd.number)
	fd.native.drop()
}

pub struct Shared implements Drop {
pub:
	native   arc.Arc[Native]
	services arc.Arc[ServiceHost]
mut:
	host_root OwnedFd
}

pub fn new_shared(native arc.Arc[Native], services arc.Arc[ServiceHost], host_root int) Shared {
	root := own_fd(&native, host_root)
	return Shared{ native: native, services: services, host_root: root }
}

@[markused]
pub fn (mut shared_state Shared) drop() {
	shared_state.host_root.drop()
	shared_state.native.drop()
	shared_state.services.drop()
}

struct ExecutionRoot {
mut:
	handles []OwnedFd
}

pub struct Execution implements Drop {
pub:
	id       u64
	sandbox  u64
	tree     u64
	listener OwnedFd
mut:
	root shared ExecutionRoot
}

pub fn new_execution(id u64, sandbox u64, tree u64, listener OwnedFd) Execution {
	return Execution{ id: id, sandbox: sandbox, tree: tree, listener: listener }
}

@[markused]
pub fn (mut execution Execution) drop() {
	execution.listener.drop()
	lock execution.root {
		execution.root.handles = []OwnedFd{}
	}
}

struct StatusCache {
mut:
	read  bool
	value ?ThreadStatus
}

pub struct Request['a] {
pub:
	listener &'a OwnedFd
	id       u64
	tid      int
	number   i64
	args     [6]u64
mut:
	cached shared StatusCache
}

pub struct Broker['a] {
	shared_state &'a Shared
	execution    &'a Execution
	request      &'a Request['a]
	policy       &'a PolicySnapshot
}

pub enum ResponseKind {
	continue_call
	errno
	success
	install_fd
}

pub struct Response implements Owned, Drop {
pub:
	kind    ResponseKind
	code    int
	cloexec bool
mut:
	handles []OwnedFd
}

pub fn continue_response() Response { return Response{ kind: .continue_call } }

pub fn success_response() Response { return Response{ kind: .success } }

pub fn error_response(code int) Response { return Response{ kind: .errno, code: code } }

pub fn install_response(fd OwnedFd, cloexec bool) Response {
	return Response{ kind: .install_fd, cloexec: cloexec, handles: [fd] }
}

@[markused]
pub fn (mut response Response) drop() { response.handles = []OwnedFd{} }

pub struct Resolved implements Drop {
pub:
	kind ResolveKind
pub mut:
	name string
mut:
	handles []OwnedFd
}

pub fn (value &'a Resolved) fd['a]() &'a OwnedFd { return &value.handles[0] }

@[markused]
pub fn (mut value Resolved) drop() {
	value.handles = []OwnedFd{}
	value.name = ''.to_owned()
}

pub struct Entry implements Drop {
pub mut:
	name string
	path string
mut:
	handles []OwnedFd
}

pub fn (value &'a Entry) parent['a]() &'a OwnedFd { return &value.handles[0] }

@[markused]
pub fn (mut value Entry) drop() {
	value.handles = []OwnedFd{}
	value.name = ''.to_owned()
	value.path = ''.to_owned()
}

pub struct OptionalPath implements IClone {
pub:
	present bool
	value   string
}
