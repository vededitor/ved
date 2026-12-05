// SPDX-License-Identifier: GPL-3.0-or-later
module daptransport

import json2

pub fn new_pending_requests() PendingRequests { return PendingRequests{} }

pub fn (mut requests PendingRequests) flush(reason string) {
 if requests.closed { return }
 ids := requests.entries.keys()
 for id in ids {
  mut senders := requests.remove(id) or { continue }
  if senders.len > 0 { senders.pop().send(ResponseResult{failure: reason.clone()}) }
 }
}
pub fn (mut requests PendingRequests) insert(sequence_id u64, callback ResponseSender) ! {
 if requests.closed { return error('client is closed') }
 requests.entries[sequence_id] = callback
}
pub fn (mut requests PendingRequests) remove(sequence_id u64) ![]ResponseSender {
 if requests.closed { return error('client is closed') }
 entry := requests.entries[sequence_id] or { return []ResponseSender{} }
 requests.entries.delete(sequence_id)
 return [entry]
}
pub fn (mut requests PendingRequests) shutdown() {
 requests.flush('transport shutdown')
 requests.closed = true
}

pub fn start(binary &DebugAdapterBinary, mut host Host) !StartTask {
 if connection := binary.connection {
  if connection.stdio_proxy == none {
   tcp := start_tcp(binary, mut host)!
   return StartTask{ready:[Transport{kind:.tcp, tcp:[tcp]}]}
  }
 }
 return start_stdio(binary, mut host)
}

/// Get an open port to use with the tcp client when not supplied by debug config
pub fn tcp_port(arguments &TcpArgumentsTemplate, mut host Host) !u16 {
 if port := arguments.port { return port }
 return unused_port(&arguments.host, mut host)
}
pub fn unused_port(address &string, mut host Host) !u16 { return host.unused_port(address) }

pub fn start_tcp(binary &DebugAdapterBinary, mut host Host) !TcpTransport {
 connection := binary.connection or { return error('No connection arguments provided') }
 mut process := []Handle{}
 mut tasks := []Handle{}
 if _ := binary.command {
  spawned := host.spawn_process(binary, false) or { return error('failed to start debug adapter.: ${err}') }
  process << spawned.process.clone()
  for i in 0 .. spawned.stdout.len { tasks << host.spawn_adapter_log(spawned.stdout[i].clone(), .stdout) }
  for i in 0 .. spawned.stderr.len { tasks << host.spawn_adapter_log(spawned.stderr[i].clone(), .stderr) }
 }
 return TcpTransport{host:connection.host.clone(), port:connection.port, timeout:connection.timeout or {host.default_timeout()}, process:process, log_tasks:tasks}
}

// #[allow(dead_code, reason = "This is used in non test builds of Zed")]
pub fn start_stdio(binary &DebugAdapterBinary, mut host Host) !StartTask {
 if binary.command == none {
  return error('When using the `stdio` transport, the path to a debug adapter binary must be set by Zed.')
 }
 spawned := host.spawn_process(binary, true)!
 if spawned.stderr.len == 0 { return error('Missing debug adapter stderr') }
 mut transport := StdioTransport{process:spawned.process.clone()}
 for i in 0 .. spawned.stdin.len { transport.stdin << spawned.stdin[i].clone() }
 for i in 0 .. spawned.stdout.len { transport.stdout << spawned.stdout[i].clone() }
 if connection := binary.connection {
  if connection.stdio_proxy != none {
   timeout := connection.timeout or {host.default_timeout()}
   // Give Docker time to start the helper in addition to the in-container TCP deadline.
   deadline := saturating_add(host.now_millis(), saturating_add(timeout, 5000))
   startup := ProxyStartup{stderr:spawned.stderr[0].clone(), address:'${connection.host}:${connection.port}', deadline:deadline}
   return StartTask{stdio:[transport], proxy:[startup]}
  }
 }
 transport.log_tasks << host.spawn_adapter_log(spawned.stderr[0].clone(), .stderr)
 return StartTask{ready:[Transport{kind:.stdio, stdio:[transport]}]}
}

fn saturating_add(a u64, b u64) u64 { return if b > max_u64 - a {max_u64} else {a + b} }

pub fn (mut task StartTask) poll(handlers &[]LogHandler, mut host Host) ![]Transport {
 if task.ready.len > 0 { return [task.ready.pop()] }
 if task.proxy.len == 0 { return []Transport{} }
 if !task.proxy[0].read_tcp_proxy_startup(handlers, mut host)! { return []Transport{} }
 task.stdio[0].log_tasks << host.spawn_adapter_log(task.proxy[0].stderr.clone(), .stderr)
 task.proxy = []ProxyStartup{}
 return [Transport{kind:.stdio, stdio:[task.stdio.pop()]}]
}

pub const dap_tcp_proxy_startup_prefix = '\x00zed-dap-proxy-startup:'

pub fn (mut startup ProxyStartup) read_tcp_proxy_startup(handlers &[]LogHandler, mut host Host) !bool {
 if startup.complete { return true }
 // Adapter log handlers attach after startup, so failures need their own copy of recent stderr.
 for {
  if host.now_millis() >= startup.deadline {
   return error(startup.startup_error('Timed out waiting for the TCP debug adapter proxy for ${startup.address}'))
  }
  read := host.read_line(&startup.stderr) or { return error(startup.startup_error(err.msg())) }
  if read.state == .pending { return false }
  if read.state == .closed { return error(startup.startup_error('TCP debug adapter proxy exited before reporting startup')) }
  // Native read_line is byte based and does not reject non UTF-8 diagnostics.
  line := read.bytes.bytestr().runes().string().trim_right('\r\n')
  if line.starts_with(dap_tcp_proxy_startup_prefix) {
   status := line[dap_tcp_proxy_startup_prefix.len..]
   if status.trim_space() != 'null' {
    failure := json2.decode[string](status, strict: true) or {
     return error(startup.startup_error('Invalid TCP debug adapter proxy startup response: ${err}'))
    }
    return error(startup.startup_error(failure))
   }
   startup.complete = true
   return true
  }
  if line.trim_space().len > 0 {
   if startup.tail.len == 20 { startup.tail.delete(0) }
   startup.tail << line.clone()
  }
  cleaned := line.trim_space()
  log_adapter_line(handlers, .stderr, &cleaned)
 }
 return false
}
fn (startup &ProxyStartup) startup_error(reason string) string {
 if startup.tail.len == 0 { return reason }
 return '${reason}\nStartup stderr:\n${startup.tail.join("\n")}'
}

pub fn (transport &TcpTransport) has_adapter_logs() bool { return true }
pub fn (mut transport TcpTransport) kill(mut host Host) {
 if transport.process.len > 0 { host.kill_process(&transport.process[0]) or {host.log_error(err.msg())} }
}
pub fn (transport &TcpTransport) tcp_arguments() ?TcpArguments {
 return TcpArguments{host:transport.host.clone(), port:transport.port, timeout:transport.timeout}
}
pub fn (transport &TcpTransport) connect(mut host Host) ConnectTask {
 mut owners := []Handle{}
 for i in 0 .. transport.process.len { owners << transport.process[i].clone() }
 return ConnectTask{host:transport.host.clone(), port:transport.port, timeout:transport.timeout, start_time:host.now_millis(), process:owners}
}
pub fn (mut transport TcpTransport) drop() {
 for i in 0 .. transport.process.len { transport.process[i].cancel() }
 transport.process = []Handle{}
 transport.log_tasks = []Handle{}
}

pub fn (transport &StdioTransport) has_adapter_logs() bool { return true }
pub fn (mut transport StdioTransport) kill(mut host Host) { host.kill_process(&transport.process) or {host.log_error(err.msg())} }
pub fn (mut transport StdioTransport) connect(mut host Host) !ConnectTask {
 _ = host
 if transport.stdin.len == 0 { return error('Cannot reconnect') }
 input := transport.stdin.pop()
 if transport.stdout.len == 0 { return error('Cannot reconnect') }
 output := transport.stdout.pop()
 transport.connected = true
 return ConnectTask{ready:[Duplex{input:input, output:output}]}
}
pub fn (transport &StdioTransport) tcp_arguments() ?TcpArguments { return none }
pub fn (mut transport StdioTransport) drop() {
 transport.process.cancel()
 transport.process.release()
 transport.stdin = []Handle{}
 transport.stdout = []Handle{}
 transport.log_tasks = []Handle{}
}

pub fn (mut task ConnectTask) poll(mut host Host) ![]Duplex {
 if task.ready.len > 0 { task.finished = true; return [task.ready.pop()] }
 if task.finished { return error('connection task already completed') }
 now := host.now_millis()
 if now - task.start_time >= task.timeout {
  task.finished = true
  return error('Connection to TCP DAP timeout ${task.host}:${task.port}')
 }
 if now < task.next_attempt { return []Duplex{} }
 mut result := host.try_tcp_connect(&task.host, task.port) or { []Duplex{} }
 if result.len > 0 { task.finished = true; return [result.pop()] }
 if task.process.len > 0 {
  status := host.process_status(&task.process[0]) or { []int{} }
  if status.len > 0 {
   output := host.process_output(&task.process[0])!
   text := if output.stderr.len == 0 { output.stdout.clone() } else { output.stderr.clone() }
   task.process = []Handle{}
   task.finished = true
   return error('${text}\nerror: process exited before debugger attached.')
  }
 }
 task.next_attempt = saturating_add(now, 100)
 return []Duplex{}
}

pub fn (transport &Transport) has_adapter_logs() bool {
 return if transport.kind == .tcp {transport.tcp[0].has_adapter_logs()} else {transport.stdio[0].has_adapter_logs()}
}
pub fn (transport &Transport) tcp_arguments() ?TcpArguments {
 return if transport.kind == .tcp {transport.tcp[0].tcp_arguments()} else {transport.stdio[0].tcp_arguments()}
}
pub fn (mut transport Transport) connect(mut host Host) !ConnectTask {
 if transport.kind == .tcp { return transport.tcp[0].connect(mut host) }
 return transport.stdio[0].connect(mut host)
}
pub fn (mut transport Transport) kill(mut host Host) {
 if transport.kind == .tcp {transport.tcp[0].kill(mut host)} else {transport.stdio[0].kill(mut host)}
}

pub fn start_delegate(binary &DebugAdapterBinary, mut host Host) !DelegateStartTask {
 return DelegateStartTask{task:start(binary, mut host)!}
}
pub fn (mut start DelegateStartTask) poll(mut host Host) ![]TransportDelegate {
 handlers := []LogHandler{}
 mut ready := start.task.poll(&handlers, mut host)!
 if ready.len == 0 { return []TransportDelegate{} }
 return [TransportDelegate{transport:ready.pop(), pending_requests:new_pending_requests()}]
}
pub fn (mut delegate TransportDelegate) connect(mut host Host) !ConnectTask {
 delegate.tasks = []Handle{}
 delegate.log_rpc = host.log_dap_communications()
 return delegate.transport.connect(mut host)
}
pub fn (mut delegate TransportDelegate) finish_connect(streams Duplex, mut host Host) {
 channel := host.create_channel()
 delegate.tasks << host.spawn_reader(ReaderWorker{stream:streams.output.clone()})
 delegate.tasks << host.spawn_writer(WriterWorker{stream:streams.input.clone(), receiver:channel.receiver.clone()})
 delegate.server_tx = [channel.sender.clone()]
}
pub fn (delegate &TransportDelegate) tcp_arguments() ?TcpArguments { return delegate.transport.tcp_arguments() }
pub fn (delegate &TransportDelegate) send_message(message Message, mut host Host) ! {
 if delegate.server_tx.len == 0 { return error('Server tx already dropped') }
 host.enqueue(&delegate.server_tx[0], message) or { return error('sending message: ${err}') }
}
pub fn (delegate &TransportDelegate) has_adapter_logs() bool { return delegate.transport.has_adapter_logs() }
pub fn (mut delegate TransportDelegate) add_log_handler(callback fn (&LogEntry), kind LogKind) {
 delegate.log_handlers << LogHandler{kind:kind, callback:callback}
}
pub fn (mut delegate TransportDelegate) insert_request(sequence u64, sender ResponseSender) ! {
 delegate.pending_requests.insert(sequence, sender)!
}
pub fn (mut delegate TransportDelegate) receive(mut worker ReaderWorker, mut host Host) !PollState {
 if delegate.log_rpc { return worker.recv_from_server(mut delegate.pending_requests, &delegate.log_handlers, mut host) }
 empty := []LogHandler{}
 return worker.recv_from_server(mut delegate.pending_requests, &empty, mut host)
}
pub fn (delegate &TransportDelegate) send(worker &WriterWorker, mut host Host) !PollState {
 if delegate.log_rpc { return worker.send_to_server(&delegate.log_handlers, mut host) }
 empty := []LogHandler{}
 return worker.send_to_server(&empty, mut host)
}

// The following source comments concern test-support FakeTransport and are
// retained here; production does not substitute FakeTransport for native IO.
// for sending fake response back from adapter side
// for reverse request responses
// redirect reverse requests to stdout writer/reader
