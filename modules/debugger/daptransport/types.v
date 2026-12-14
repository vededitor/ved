// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/dap/src/transport.rs.
module daptransport

import sync.arc

pub enum LogKind { adapter rpc }
pub enum IoKind { stdin stdout stderr }
pub enum PollState { pending ready closed }
pub enum TransportKind { tcp stdio }

pub struct NativeLease implements Drop {
pub:
 id u64
 release fn (u64) @[required]
 cancel fn (u64) = no_cancel
}
fn (mut lease NativeLease) drop() { lease.release(lease.id) }
fn no_cancel(id u64) { _ = id }

// Arc clones share a Child, stream, task or channel owner; they do not duplicate
// the native resource. This is the external runtime's RAII ownership boundary.
pub struct Handle implements IClone {
 owner arc.Arc[NativeLease] @[required]
}
pub fn handle(id u64, release fn (u64)) Handle {
 return Handle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}
pub fn process_handle(id u64, release fn (u64), kill fn (u64)) Handle {
 return Handle{owner: arc.new(NativeLease{id:id, release:release, cancel:kill})}
}
pub fn (value &Handle) cancel() { value.owner.get().cancel(value.id()) }
pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }
pub fn (value &Handle) id() u64 { return value.owner.get().id }
pub fn (value &'a Handle) lease['a]() &'a NativeLease { return value.owner.get() }
pub fn (mut value Handle) release() { value.owner.drop() }

pub struct TcpArguments implements IClone {
pub:
 host string = '127.0.0.1'
 port u16
 timeout ?u64
 stdio_proxy ?string
}
pub struct TcpArgumentsTemplate {
pub:
 host string = '127.0.0.1'
 port ?u16
}
pub struct DebugAdapterBinary implements IClone {
pub:
 command ?string
 cwd ?string
 arguments []string
 envs map[string]string
 connection ?TcpArguments
}
pub struct SpawnedProcess {
pub:
 process Handle @[required]
 stdin []Handle
 stdout []Handle
 stderr []Handle
}
pub struct ProcessOutput {
pub:
 stdout string
 stderr string
}
pub struct Duplex {
pub:
 input Handle @[required]
 output Handle @[required]
}
pub struct ReadPoll {
pub:
 state PollState
 bytes []u8
}
pub struct LogEntry {
pub:
 kind LogKind
 io IoKind
 command ?string
 message string
}
pub struct LogHandler {
pub:
 kind LogKind
 callback fn (&LogEntry) @[required]
}
pub struct ResponseResult {
pub:
 response []Message
 failure string
}
pub struct ResponseSender implements Owned {
pub:
 native Handle @[required]
 deliver fn (u64, ResponseResult) bool @[required]
}
pub fn (sender ResponseSender) send(result ResponseResult) bool {
 return sender.deliver(sender.native.id(), result)
}

pub struct PendingRequests {
mut:
 closed bool
 entries map[u64]ResponseSender
}
pub struct TcpTransport implements Drop {
pub:
 host string
 port u16
 timeout u64
mut:
 process []Handle
 log_tasks []Handle
}
pub struct StdioTransport implements Drop {
mut:
 process Handle @[required]
 stdin []Handle
 stdout []Handle
 log_tasks []Handle
 connected bool
}
pub struct Transport {
pub:
 kind TransportKind
mut:
 tcp []TcpTransport
 stdio []StdioTransport
}
pub struct StartTask {
mut:
 ready []Transport
 stdio []StdioTransport
 proxy []ProxyStartup
}
pub struct ProxyStartup {
pub:
 stderr Handle @[required]
 address string
 deadline u64
mut:
 tail []string
 complete bool
}
pub struct ConnectTask {
pub:
 host string
 port u16
 timeout u64
 start_time u64
mut:
 process []Handle
 ready []Duplex
 next_attempt u64
 finished bool
}
pub struct DelegateStartTask {
mut:
 task StartTask
}
pub struct TransportDelegate {
mut:
 transport Transport
 log_handlers []LogHandler
 pending_requests PendingRequests
 server_tx []Handle
 tasks []Handle
 log_rpc bool
}
pub struct ReaderWorker {
pub:
 stream Handle @[required]
mut:
 header []u8
 content_length ?int
 content []u8
 expecting_content bool
 closed bool
}
pub struct WriterWorker {
pub:
 stream Handle @[required]
 receiver Handle @[required]
}
pub struct MessagePoll {
pub:
 state PollState
 message []Message
}
pub struct ChannelPair {
pub:
 sender Handle @[required]
 receiver Handle @[required]
}

// Typed placeholders for the missing gpui/smol/Child runtime. Worker delivery
// is serialised by the host, preserving the Rust mutex-protected shared state.
// Protocol framing, retries, response routing and startup state remain in V.
pub interface Host {
mut:
 default_timeout() u64
 log_dap_communications() bool
 now_millis() u64
 unused_port(host &string) !u16
 spawn_process(binary &DebugAdapterBinary, piped_stdin bool) !SpawnedProcess
 spawn_adapter_log(stream Handle, kind IoKind) Handle
 kill_process(process &Handle) !
 process_status(process &Handle) ![]int
 process_output(process &Handle) !ProcessOutput
 try_tcp_connect(host &string, port u16) ![]Duplex
 read_line(stream &Handle) !ReadPoll
 read_bytes(stream &Handle, maximum int) !ReadPoll
 write_all(stream &Handle, bytes &[]u8) !
 flush(stream &Handle) !
 create_channel() ChannelPair
 enqueue(sender &Handle, message Message) !
 dequeue(receiver &Handle) !MessagePoll
 spawn_reader(worker ReaderWorker) Handle
 spawn_writer(worker WriterWorker) Handle
 dispatch_message(message Message)
 log_error(message string)
}
