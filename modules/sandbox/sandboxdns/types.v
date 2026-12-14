// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxdns

//! The sandbox's DNS server.
//!
//! Every DNS query from the sandbox reaches the supervisor: port 53 of every
//! address in the sandbox's namespace is a socket it serves, whichever server
//! the command thinks it's asking. Names are answered with fake IPv4
//! addresses from `198.18.0.0/15` (one per name per sandbox), so a later
//! connection to one says which name it's for, and the policy is checked
//! against the name.
//!
//! - A name no rule could allow doesn't exist (`NXDOMAIN`).
//! - A name only `Ask` rules cover gets an address without a host lookup:
//!   nothing about it leaves the machine before the user decides.
//! - A name an `Allow` rule covers is looked up on the host first, so names
//!   that don't exist still fail to resolve.
//!
//! Only `A` queries get answers: `AAAA` and other types get none, so clients
//! fall back to IPv4. `PTR` queries for fake addresses return their names.


import sync
import sync.arc

pub const fake_base = u32(0xc6120000)
pub const fake_size = u32(1 << 17)
/// Short, so a fake address isn't used long after a policy change.
pub const ttl = u32(10)
pub const host_lookup_cache_ms = i64(10000)
pub const max_concurrent_queries = u64(32)
pub const tcp_idle_timeout_ms = i64(10000)
pub const type_a = u16(1)
pub const type_ptr = u16(12)
pub const type_any = u16(255)
pub const class_in = u16(1)
pub const format_error = u16(1)
pub const name_error = u16(3)
pub const not_implemented = u16(4)

pub struct Ipv4 implements Copy {
pub:
 value u32
}
pub fn ipv4(a u8, b u8, c u8, d u8) Ipv4 { return Ipv4{value: (u32(a) << 24) | (u32(b) << 16) | (u32(c) << 8) | u32(d)} }
pub fn (address Ipv4) octets() []u8 { return [u8(address.value >> 24), u8(address.value >> 16), u8(address.value >> 8), u8(address.value)] }
pub fn is_fake(address Ipv4) bool { return u32(u64(address.value) + u64(1 << 32) - u64(fake_base)) < fake_size }

pub struct IpAddress implements Copy {
pub:
 ipv6 bool
 octets [16]u8
}
pub struct SocketAddress implements Copy {
pub:
 address IpAddress
 port u16
 scope_id u32
}
pub struct Datagram implements Copy {
pub:
 present bool
 length int
 source SocketAddress
 destination IpAddress
}
pub enum NameVerdict { deny ask allow }

pub struct Resource implements Drop {
pub:
 id int
 release fn (int) = inert_release
mut:
 active bool
}
fn inert_release(_ int) {}
pub fn resource(id int, release fn (int)) Resource { return Resource{id: id, release: release, active: true} }
pub fn (value &'a Resource) borrow['a]() &'a Resource { return value }
@[markused]
pub fn (mut value Resource) drop() {
 if value.active { value.active = false; value.release(value.id) }
}

// The supervisor owns these adapters. They receive borrowed inputs and must
// retain an owned Resource if a callback needs native context after its call.
pub struct Host implements Drop {
pub mut:
 context Resource
pub:
 verdict fn (int, &string) NameVerdict @[required]
 lookup fn (int, &string) bool @[required]
 now_ms fn (int) i64 @[required]
 normalize fn (&string) string @[required]
}
@[markused]
pub fn (mut host Host) drop() { host.context.drop() }
pub fn missing_host() Host {
 return Host{verdict: missing_verdict, lookup: missing_lookup, now_ms: missing_now, normalize: missing_normalize}
}
fn missing_verdict(_ int, _ &string) NameVerdict { panic('missing supervisor policy.name_verdict adapter') }
fn missing_lookup(_ int, _ &string) bool { panic('missing host ToSocketAddrs adapter') }
fn missing_now(_ int) i64 { panic('missing monotonic Instant adapter') }
fn missing_normalize(_ &string) string { panic('missing sandbox policy.normalize_domain adapter') }

pub struct HostLookup implements Copy { pub: at_ms i64; exists bool }
/// A sandbox's fake addresses, which last as long as it does.
pub struct Names implements Owned {
mut:
 by_name map[string]Ipv4
 by_address map[u32]string
 allocated u32
 /// Whether names exist on the host, as recently looked up.
 host_lookups map[string]HostLookup
}
pub fn (mut names Names) address_for(name &string) ?Ipv4 {
 if address := names.by_name[*name] { return address }
 if names.allocated + 1 >= fake_size { return none }
 names.allocated++
 address := Ipv4{value: fake_base + names.allocated}
 names.by_name[name.clone()] = address
 names.by_address[address.value] = name.clone()
 return address
}
pub fn (names &Names) name_for(address Ipv4) ?string {
 value := names.by_address[address.value] or { return none }
 return value.clone()
}

struct SandboxState implements Drop {
mut:
 host Host
 mutex &sync.Mutex
 names Names
}
@[markused]
fn (mut state SandboxState) drop() {
 drop_owned(state.names)
 state.host.drop()
 state.mutex.destroy()
 unsafe { free(state.mutex) }
}
pub struct Sandbox implements Owned {
 state arc.Arc[SandboxState]
}
pub fn new_sandbox(host Host) Sandbox { return Sandbox{state: arc.new(SandboxState{host: host, mutex: sync.new_mutex()})} }
pub fn (sandbox &Sandbox) clone() Sandbox { return Sandbox{state: sandbox.state.clone()} }
pub fn (sandbox &'a Sandbox) borrow['a]() &'a Sandbox { return sandbox }

// Missing socket/thread/supervisor adapters are explicit. A spawn operation
// consumes Job, running it once or dropping it if enqueueing fails. Socket
// duplication and acceptance each return a new descriptor close obligation.
pub struct Runtime implements Owned {
pub:
 context Resource
 closed fn (int) bool = missing_closed
 receive fn (int, int, mut []u8) !Datagram = missing_receive
 send fn (int, int, &[]u8, SocketAddress, IpAddress) ! = missing_send
 duplicate fn (int, int) !Resource = missing_duplicate
 accept fn (int, int) !Resource = missing_accept
 timeout fn (int, int, i64) ! = missing_timeout
 read_exact fn (int, int, int) ![]u8 = missing_read_exact
 write_all fn (int, int, &[]u8) ! = missing_write_all
 spawn_job fn (int, &string, Job) ! = missing_spawn
 log fn (int, &string) = stderr_log
}
fn missing_closed(_ int) bool { panic('missing execution.network.is_closed adapter') }
fn missing_receive(_ int, _ int, mut _ []u8) !Datagram { return error('missing net.receive_datagram adapter') }
fn missing_send(_ int, _ int, _ &[]u8, _ SocketAddress, _ IpAddress) ! { return error('missing net.send_datagram adapter') }
fn missing_duplicate(_ int, _ int) !Resource { return error('missing OwnedFd.try_clone adapter') }
fn missing_accept(_ int, _ int) !Resource { return error('missing TcpListener.accept adapter') }
fn missing_timeout(_ int, _ int, _ i64) ! { return error('missing TcpStream.set_read_timeout adapter') }
fn missing_read_exact(_ int, _ int, _ int) ![]u8 { return error('missing TcpStream.read_exact adapter') }
fn missing_write_all(_ int, _ int, _ &[]u8) ! { return error('missing TcpStream.write_all adapter') }
fn missing_spawn(_ int, _ &string, job Job) ! { defer { drop_owned(job) }; return error('missing named thread spawn adapter') }
fn stderr_log(_ int, message &string) { eprintln(*message) }

pub struct Execution implements Owned {
pub:
 sandbox Sandbox
 runtime arc.Arc[Runtime]
}
pub struct FlightCounter { mut: count u64 }
pub enum JobKind { udp tcp }
pub struct Job implements Owned {
pub:
 kind JobKind
 execution arc.Arc[Execution]
 socket arc.Arc[Resource]
 query []u8
 datagram Datagram
 in_flight arc.Arc[FlightCounter]
}
