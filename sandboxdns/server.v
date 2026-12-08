// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxdns

import sync.arc
import sync.stdatomic

pub fn serve_udp(execution &arc.Arc[Execution], socket &arc.Arc[Resource]) {
 in_flight := arc.new(FlightCounter{})
 mut buffer := []u8{len: 4096}
 runtime := execution.get().runtime.get()
 for !runtime.closed(runtime.context.id) {
  datagram := runtime.receive(runtime.context.id, socket.get().id, mut buffer) or {
   if err.code() == 4 { continue }
   message := 'zed sandbox supervisor: receiving DNS queries: ${err.msg()}'
   runtime.log(runtime.context.id, &message)
   return
  }
  if !datagram.present { continue }
  assert datagram.length >= 0 && datagram.length <= buffer.len
  query := buffer[..datagram.length].clone()
  dispatch_udp(execution, socket, query, datagram, &in_flight)
 }
}
fn dispatch_udp(execution &arc.Arc[Execution], socket &arc.Arc[Resource], query []u8, datagram Datagram, in_flight &arc.Arc[FlightCounter]) {
 runtime := execution.get().runtime.get()
 // Answering may wait for a host lookup, so answer concurrently (up
 // to a limit).
 concurrent := stdatomic.fetch_add_u64(&in_flight.get().count, 1) < max_concurrent_queries
 job := Job{kind: .udp, execution: execution.clone(), socket: socket.clone(), query: query, datagram: datagram, in_flight: in_flight.clone()}
 if concurrent {
  name := 'zed-sandbox-dns-query'
  runtime.spawn_job(runtime.context.id, &name, job) or {
   // The source leaves this count incremented when thread creation fails.
   message := 'zed sandbox supervisor: answering a DNS query: ${err.msg()}'
   runtime.log(runtime.context.id, &message)
  }
 } else {
  stdatomic.fetch_sub_u64(&in_flight.get().count, 1)
  defer { drop_owned(job) }
  respond(&job)
 }
}
fn respond(job &Job) {
 runtime := job.execution.get().runtime.get()
 if reply := answer(&job.execution.get().sandbox, &job.query) {
  // The reply comes from the address that was asked.
  runtime.send(runtime.context.id, job.socket.get().id, &reply, job.datagram.source, job.datagram.destination) or {
   message := 'zed sandbox supervisor: answering a DNS query: ${err.msg()}'
   runtime.log(runtime.context.id, &message)
  }
 }
}
pub fn serve_tcp(execution &arc.Arc[Execution], socket &arc.Arc[Resource]) {
 runtime := execution.get().runtime.get()
 listener := runtime.duplicate(runtime.context.id, socket.get().id) or {
  message := 'zed sandbox supervisor: serving DNS over TCP: ${err.msg()}'
  runtime.log(runtime.context.id, &message)
  return
 }
 defer { drop_owned(listener) }
 for !runtime.closed(runtime.context.id) {
  stream := runtime.accept(runtime.context.id, listener.id) or {
   if err.code() == 4 { continue }
   // Shut down with the execution.
   return
  }
  job := Job{kind: .tcp, execution: execution.clone(), socket: arc.new(stream), in_flight: arc.new(FlightCounter{})}
  name := 'zed-sandbox-dns-tcp'
  runtime.spawn_job(runtime.context.id, &name, job) or {
   message := 'zed sandbox supervisor: serving DNS over TCP: ${err.msg()}'
   runtime.log(runtime.context.id, &message)
  }
 }
}
/// Length-prefixed queries and answers, until the client stops.
pub fn serve_tcp_connection(sandbox &Sandbox, runtime &Runtime, stream Resource) {
 defer { drop_owned(stream) }
 serve_tcp_borrowed(sandbox, runtime, &stream)
}
fn serve_tcp_borrowed(sandbox &Sandbox, runtime &Runtime, stream &Resource) {
 // Ending (or timing out, or a malformed length) closes the connection,
 // which is all a DNS client needs to know.
 runtime.timeout(runtime.context.id, stream.id, tcp_idle_timeout_ms) or { return }
 for {
  length := runtime.read_exact(runtime.context.id, stream.id, 2) or { return }
  if length.len != 2 { return }
  count := int((u16(length[0]) << 8) | u16(length[1]))
  query := runtime.read_exact(runtime.context.id, stream.id, count) or { return }
  if query.len != count { return }
  reply := answer(sandbox, &query) or { return }
  mut message := []u8{}
  append_u16(mut message, u16(reply.len))
  message << reply
  runtime.write_all(runtime.context.id, stream.id, &message) or { return }
 }
}
pub fn (job Job) run() {
 defer { drop_owned(job) }
 match job.kind {
  .udp { respond(&job); stdatomic.fetch_sub_u64(&job.in_flight.get().count, 1) }
  .tcp { serve_tcp_borrowed(&job.execution.get().sandbox, job.execution.get().runtime.get(), job.socket.get()) }
 }
}
