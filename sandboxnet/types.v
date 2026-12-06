// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxnet

import sync
import sync.arc
import sync.stdatomic

pub const dns_port = u16(53)
pub const upstream_connect_timeout = i64(30000)
pub const bridge_timeout = i64(5000)
pub const flow_idle_timeout = i64(60000)
pub const denied_flow_timeout = i64(5000)
pub const max_queued_datagrams = 16
pub const max_datagram_size = 65536
const netlink_header = 16
const af_inet = 2
const af_inet6 = 10
const af_netlink = 16
const eio = 5
const eintr = 4
const eagain = 11
const eacces = 13
const epipe = 32
const eproto = 71
const eafnosupport = 97
const eaddrinuse = 98
const enetdown = 100
const econnaborted = 103
const eisconn = 106
const etimedout = 110
const econnrefused = 111
const ehostunreach = 113
const einprogress = 115
const sock_stream = 1
const sock_dgram = 2
const sock_raw = 3
const sock_nonblock = 2048
const pollin = 1
const pollout = 4

pub enum IpFamily {
	ipv4
	ipv6
}

pub struct IpAddress implements IClone {
pub:
	family IpFamily
	octets [16]u8
}

pub fn ipv4(a u8, b u8, c u8, d u8) IpAddress {
	mut bytes := [16]u8{}
	bytes[0] = a
	bytes[1] = b
	bytes[2] = c
	bytes[3] = d
	return IpAddress{ family: .ipv4, octets: bytes }
}

pub fn ipv6(bytes [16]u8) IpAddress {
	return IpAddress{ family: .ipv6, octets: bytes }
}

pub fn (ip IpAddress) canonical() IpAddress {
	if ip.family == .ipv6 {
		mut mapped := ip.octets[10] == 255 && ip.octets[11] == 255
		for index in 0 .. 10 { mapped = mapped && ip.octets[index] == 0 }
		if mapped { return ipv4(ip.octets[12], ip.octets[13], ip.octets[14], ip.octets[15]) }
	}
	return ip
}

pub fn (ip IpAddress) is_unspecified() bool {
	for index in 0 .. if ip.family == .ipv4 { 4 } else { 16 } {
		if ip.octets[index] != 0 { return false }
	}
	return true
}

pub fn (ip IpAddress) str() string {
	if ip.family == .ipv4 {
		return '${ip.octets[0]}.${ip.octets[1]}.${ip.octets[2]}.${ip.octets[3]}'
	}
	mut words := []string{}
	for index in 0 .. 8 {
		words << '${(u16(ip.octets[index * 2]) << 8) | u16(ip.octets[index * 2 + 1]):x}'
	}
	return words.join(':')
}

pub struct SocketAddress implements IClone {
pub:
	ip       IpAddress
	port     u16
	scope_id u32
}

pub fn (address SocketAddress) str() string {
	return if address.ip.family == .ipv4 {
		'${address.ip}:${address.port}'
	} else {
		'[${address.ip}%${address.scope_id}]:${address.port}'
	}
}

pub enum SocketKind {
	tcp_listener
	udp
	diagnostics
}

pub enum Shutdown {
	read
	write
	both
}

pub enum Protocol {
	tcp
	udp
}

pub enum AddressClass {
	public_address
	local_network
	loopback
}

pub enum HostKind {
	ip
	domain
}

pub struct NetHost implements IClone {
pub:
	kind HostKind
	ip   IpAddress
	name string
}

pub struct AccessRequest implements IClone {
pub:
	host     NetHost
	port     u16
	protocol Protocol
}

pub interface Validity {
	valid() bool
}

pub struct AlwaysValid {}

pub fn (_ AlwaysValid) valid() bool { return true }

pub struct Caller['a] {
pub:
	tid         int
	still_valid &'a Validity
}

// The raw integer is confined to the native adapter. Moving OwnedFd transfers
// the one close obligation; Arc<OwnedFd> explicitly shares that obligation.
pub struct OwnedFd implements Drop {
mut:
	handle   int
	kernel   arc.Arc[KernelHolder]
	released bool
}

pub struct KernelHolder {
pub:
	api Kernel
}

pub fn kernel_owner(api Kernel) arc.Arc[KernelHolder] {
	return arc.new(KernelHolder{ api: api })
}

pub fn owned_fd(handle int, kernel arc.Arc[KernelHolder]) OwnedFd {
	return OwnedFd{ handle: handle, kernel: kernel }
}

pub fn (fd &'a OwnedFd) borrow['a]() &'a OwnedFd { return fd }

pub fn (fd &OwnedFd) raw() int {
	assert !fd.released
	return fd.handle
}

@[markused]
pub fn (mut fd OwnedFd) drop() {
	if fd.released { return }
	fd.released = true
	fd.kernel.get().api.close(fd.handle)
	fd.kernel.drop()
}

pub struct Accepted {
pub:
	socket OwnedFd
	peer   SocketAddress
}

pub struct PacketInfo implements IClone {
pub:
	family  IpFamily
	address IpAddress
}

pub struct ReceivedMessage implements IClone {
pub:
	payload []u8
	source  []u8
	control []PacketInfo
}

pub enum FactoryRequestKind {
	create_socket
	fetch_fd
}

pub struct FactoryRequest implements IClone {
pub:
	kind        FactoryRequestKind
	socket_kind SocketKind
	address     SocketAddress
	pid         int
	fd          int
}

pub enum FactoryResponseKind {
	created
	fetched
	failed
}

pub struct FactoryResponse implements IClone {
pub:
	kind         FactoryResponseKind
	native_errno int
}

pub struct FactoryPacket {
pub:
	eof      bool
	request  FactoryRequest
	response FactoryResponse
pub mut:
	fds []OwnedFd
}

// Missing nix/libc, sys, filesystem and FactoryRequest serialization services.
// Implementations must return owned descriptors and may use the borrowed ones
// only for the duration of a call. All higher-level decisions live in this port.
pub interface Kernel {
	socket(domain int, kind int, protocol int) !int
	close(fd int)
	set_option(fd int, level int, option int, value int) !
	get_option(fd int, level int, option int) !int
	bind(fd int, address &[]u8) !
	listen(fd int, backlog int) !
	name(fd int, peer bool) ![]u8
	connect(fd int, address &[]u8) !
	wait_for(fd int, events int, timeout_ms i64, validity &Validity) !
	set_nonblocking(fd int, enabled bool) !
	flags(fd int) !int
	accept(fd int, owner &arc.Arc[KernelHolder]) !Accepted
	shutdown(fd int, how Shutdown) !
	set_linger(fd int, enabled bool, seconds int) !
	send(fd int, bytes &[]u8) !int
	receive(fd int, length int) ![]u8
	receive_message(fd int, maximum int) !ReceivedMessage
	send_message(fd int, payload &[]u8, to &[]u8, from PacketInfo, no_signal bool) !
	pipe(owner &arc.Arc[KernelHolder]) ![]OwnedFd
	splice(from int, to int, length int) !int
	set_read_timeout(fd int, milliseconds i64) !
	interface_index(name string) !u32
	exists(path string) bool
	read_file(path string) !string
	read_links(path string) ![]string
	now_ms() i64
	sleep_ms(milliseconds i64)
	resolve(name string, port u16) ![]SocketAddress
	factory_receive(fd int, request bool, owner &arc.Arc[KernelHolder]) !FactoryPacket
	factory_send_request(fd int, request FactoryRequest) !
	factory_send_response(fd int, response FactoryResponse, descriptors &[]int) !
	pidfd_getfd(pid int, fd int) !int
	log(message string)
}

pub interface SandboxPolicy {
	udp_ports() []u16
	udp_may_allow(port u16) bool
	is_fake(address IpAddress) bool
	name_for(address IpAddress) ?string
	classify(address IpAddress) AddressClass
	name_reaches_local_network(name string, port u16, protocol Protocol) bool
}

pub interface Authorizer {
	authorize(policy &SandboxPolicy, request &AccessRequest, tid int, validity &Validity) bool
}

pub interface DnsServer {
	serve_tcp(execution &Execution, socket &OwnedFd)
	serve_udp(execution &Execution, socket &OwnedFd)
}

pub interface Executor {
	spawn(name string, job Job) !
}

pub struct Services {
pub:
	kernel     arc.Arc[KernelHolder]
	authorizer Authorizer
	dns        DnsServer
	executor   Executor
}

pub struct ProcessTree implements IClone {
pub:
	helper  int
	members []int
}

pub struct Execution {
pub:
	network Network
	policy  SandboxPolicy
	tree    ProcessTree
}

struct MutexOwner implements Drop {
mut:
	native    &sync.Mutex
	destroyed bool
}

@[markused]
fn (mut owner MutexOwner) drop() {
	if owner.destroyed { return }
	owner.destroyed = true
	owner.native.destroy()
	unsafe { free(owner.native) }
}

pub struct NativeMutex implements IClone, Drop {
mut:
	owner arc.Arc[MutexOwner]
}

pub fn new_mutex() NativeMutex {
	return NativeMutex{ owner: arc.new(MutexOwner{ native: sync.new_mutex() }) }
}

pub fn (mutex &NativeMutex) clone() NativeMutex { return NativeMutex{ owner: mutex.owner.clone() } }

@[markused]
pub fn (mut mutex NativeMutex) drop() { mutex.owner.drop() }

pub struct LockGuard implements Drop {
mut:
	owner    arc.Arc[MutexOwner]
	released bool
}

// std::Mutex poison recovery has no V counterpart: pthread mutexes are not
// poisoned. A guard owns the mutex allocation until it unlocks.
//! Network access from the sandbox.
//!
//! Each execution has its own network namespace in which every address is
//! local (`local` routes for `0.0.0.0/0` and `::/0` on loopback) and none
//! leads out. A packet to any address arrives back in the namespace, where
//! the supervisor picks it up:
//!
//! - TCP: `connect` is trapped. For an allowed destination the helper
//!   listens at exactly the address the command asked for, and the
//!   supervisor connects the command's socket to that listener and relays
//!   to a host connection. Blocking sockets wait for the host first;
//!   non-blocking sockets connect locally first to avoid stalling the
//!   command's event loop, and are reset if the host connection fails.
//! - UDP: the supervisor owns a wildcard socket in the namespace for each
//!   port a rule might allow, and relays each flow (source, destination)
//!   through a host socket of its own once the policy allows it. Ports are
//!   set up when the execution starts, when the policy changes, and when a
//!   UDP socket is connected; datagrams sent with `sendto` to any other
//!   port go nowhere.
//! - DNS: wildcard sockets on port 53 answer every query ([`crate::dns`]).
//!   Names map to fake addresses, so a connection says which name it's for.
//!
//! Sockets in the namespace can only be created from inside it, so the
//! helper keeps serving [`FactoryRequest`]s on its attach socket.
/// Connecting the command's socket to a listener in its own namespace.
/// How long a denied UDP flow's datagrams are dropped before the policy is
/// checked (and maybe asked) again.
/// `IPV6_FREEBIND` (Linux 4.15), missing from `libc`.
pub fn lock(mutex &NativeMutex) LockGuard {
	mut native := unsafe { mutex.owner.get().native }
	native.lock()
	return LockGuard{ owner: mutex.owner.clone() }
}

@[markused]
pub fn (mut guard LockGuard) drop() {
	if guard.released { return }
	guard.released = true
	mut native := unsafe { guard.owner.get().native }
	native.unlock()
	guard.owner.drop()
}

pub struct Network implements IClone, Drop {
mut:
	state arc.Arc[NetworkState]
}

struct NetworkState implements Drop {
mut:
	factory          OwnedFd
	factory_lock     NativeMutex
	bridge_lock      NativeMutex
	sockets_lock     NativeMutex
	ports_lock       NativeMutex
	flows_lock       NativeMutex
	diagnostics_lock NativeMutex
	sockets          []arc.Arc[OwnedFd]
	udp_ports        map[u16]bool
	flows            map[string]arc.Arc[Flow]
	diagnostics      []OwnedFd
	closed           u64
}

// The supervisor's side.
/// One execution's network: its namespace's factory, and the relays.
/// Held while connecting a command's socket to a temporary listener (and
/// while checking for the command's own listeners), so no two bridges
/// see each other's listeners.
/// Sockets threads block on, shut down when the execution ends.
/// A socket-diagnostics socket in the namespace, once created.
/// A socket in the sandbox's namespace, as socket diagnostics report it.
pub fn new_network(factory OwnedFd) Network {
	return Network{ state: arc.new(NetworkState{ factory: factory, factory_lock: new_mutex(), bridge_lock: new_mutex(), sockets_lock: new_mutex(), ports_lock: new_mutex(), flows_lock: new_mutex(), diagnostics_lock: new_mutex() }) }
}

pub fn (network &Network) clone() Network { return Network{ state: network.state.clone() } }

@[markused]
pub fn (mut network Network) drop() { network.state.drop() }

@[markused]
fn (mut state NetworkState) drop() {
	state.factory.drop()
	for mut socket in state.sockets { socket.drop() }
	state.sockets = []arc.Arc[OwnedFd]{}
	for key in state.flows.keys() {
		mut flow := state.flows[key] or { continue }
		flow.drop()
	}
	state.flows = map[string]arc.Arc[Flow]{}
	state.udp_ports = map[u16]bool{}
	for mut socket in state.diagnostics { socket.drop() }
	state.diagnostics = []OwnedFd{}
	state.factory_lock.drop()
	state.bridge_lock.drop()
	state.sockets_lock.drop()
	state.ports_lock.drop()
	state.flows_lock.drop()
	state.diagnostics_lock.drop()
}

pub fn (network &Network) is_closed() bool {
	return stdatomic.load_u64(&network.state.get().closed) != 0
}

/// The execution has ended: stop serving its namespace. (Its sockets
/// would otherwise keep the namespace, and their threads, alive.)
// SAFETY: shutdown on a socket we own; wakes its readers.
pub fn (network &Network) close() {
	mut state := unsafe { network.state.get() }
	stdatomic.store_u64(&state.closed, 1)
	mut guard := lock(&state.sockets_lock)
	defer { guard.drop() }
	for index in 0 .. state.sockets.len {
		fd := state.sockets[index].get()
		fd.kernel.get().api.shutdown(fd.raw(), .both) or {}
		state.sockets[index].drop()
	}
	state.sockets = []arc.Arc[OwnedFd]{}
}

// SAFETY: as in `close`.
pub fn (network &Network) watch(socket OwnedFd) arc.Arc[OwnedFd] {
	owner := arc.new(socket)
	mut state := unsafe { network.state.get() }
	mut guard := lock(&state.sockets_lock)
	defer { guard.drop() }
	if network.is_closed() {
		fd := owner.get()
		fd.kernel.get().api.shutdown(fd.raw(), .both) or {}
	} else {
		state.sockets << owner.clone()
	}
	return owner
}

pub struct DiagnosedSocket implements IClone {
pub:
	local SocketAddress
	inode u64
}

pub struct ProcSocket implements IClone {
pub:
	local SocketAddress
	state string
}

pub struct Datagram implements IClone {
pub:
	length      int
	source      SocketAddress
	destination IpAddress
}

pub enum TcpOutcome {
	continue_kernel
	relayed
}

pub enum FlowState {
	pending
	open
	denied
}

pub struct Flow implements Drop {
mut:
	mutex       NativeMutex
	state       FlowState
	queue       [][]u8
	upstream    []arc.Arc[OwnedFd]
	last_active i64
	kernel      arc.Arc[KernelHolder]
}

fn new_flow(kernel arc.Arc[KernelHolder]) arc.Arc[Flow] {
	return arc.new(Flow{ mutex: new_mutex(), last_active: kernel.get().api.now_ms(), kernel: kernel })
}

@[markused]
pub fn (mut flow Flow) drop() {
	for mut socket in flow.upstream { socket.drop() }
	flow.upstream = []arc.Arc[OwnedFd]{}
	flow.queue = [][]u8{}
	flow.kernel.drop()
	flow.mutex.drop()
}

/// A UDP flow from a socket in the sandbox to one destination.
/// Being decided; datagrams wait.
pub fn (flow &Flow) touch() {
	mut value := unsafe { flow }
	mut guard := lock(&value.mutex)
	defer { guard.drop() }
	value.last_active = value.kernel.get().api.now_ms()
}

pub fn (flow &Flow) idle() i64 {
	mut guard := lock(&flow.mutex)
	defer { guard.drop() }
	return flow.kernel.get().api.now_ms() - flow.last_active
}

pub struct NetworkValidity {
pub:
	network Network
}

pub fn (value &NetworkValidity) valid() bool { return !value.network.is_closed() }

pub enum JobKind {
	dns_tcp
	dns_udp
	udp_port
	connect
	relay
	flow
}

// Each queued thread body owns its captures. An executor which abandons a job
// drops the job and therefore cancels it without leaking the native socket.
pub struct Job implements Drop {
pub:
	kind        JobKind
	port        u16
	tid         int
	source      SocketAddress
	destination SocketAddress
pub mut:
	host      NetHost
	services  []arc.Arc[Services]
	execution []arc.Arc[Execution]
	sockets   []arc.Arc[OwnedFd]
	flows     []arc.Arc[Flow]
	released  bool
}

@[markused]
pub fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	for mut value in job.flows { value.drop() }
	job.flows = []arc.Arc[Flow]{}
	for mut value in job.sockets { value.drop() }
	job.sockets = []arc.Arc[OwnedFd]{}
	for mut value in job.execution { value.drop() }
	job.execution = []arc.Arc[Execution]{}
	for mut value in job.services { value.drop() }
	job.services = []arc.Arc[Services]{}
	job.host = NetHost{}
}
